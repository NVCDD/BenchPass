<?php
require_once __DIR__ . '/config.php';

function json_response(array $data, int $status = 200): void {
    http_response_code($status);
    echo json_encode($data, JSON_UNESCAPED_UNICODE);
    exit;
}

function get_json_body(): array {
    $raw = file_get_contents('php://input');
    if (!$raw) {
        return [];
    }
    $decoded = json_decode($raw, true);
    return is_array($decoded) ? $decoded : [];
}

function get_bearer_token(): ?string {
    $headers = function_exists('getallheaders') ? getallheaders() : [];

    // 1. Custom header (never stripped by AwardSpace / Apache CGI)
    $xToken = $headers['X-Session-Token']
        ?? $headers['x-session-token']
        ?? ($_SERVER['HTTP_X_SESSION_TOKEN'] ?? '');
    if (preg_match('/^[a-f0-9]{64}$/i', trim($xToken))) {
        return trim($xToken);
    }

    // 2. Standard Authorization: Bearer <token>
    $auth = $headers['Authorization']
        ?? $headers['authorization']
        ?? ($_SERVER['HTTP_AUTHORIZATION'] ?? ($_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? ''));
    if (preg_match('/Bearer\s+([a-f0-9]{64})/i', $auth, $m)) {
        return $m[1];
    }

    // 3. Optional query param fallback
    $qToken = trim($_GET['token'] ?? '');
    if (preg_match('/^[a-f0-9]{64}$/i', $qToken)) {
        return $qToken;
    }

    return null;
}

/**
 * Validates the 24-hour persistent session token and optionally enforces role(s).
 */
function require_auth(PDO $pdo, array $allowedRoles = []): array {
    $token = get_bearer_token();
    if (!$token) {
        json_response(['ok' => false, 'error' => 'Authentication required.'], 401);
    }

    $stmt = $pdo->prepare(
        'SELECT s.id AS session_id, s.expires_at, u.id, u.full_name, u.email, u.role, u.student_or_staff_id, u.department
         FROM user_sessions s
         JOIN users u ON u.id = s.user_id
         WHERE s.session_token = ? AND s.revoked = 0 AND s.expires_at > NOW()
         LIMIT 1'
    );
    $stmt->execute([$token]);
    $user = $stmt->fetch();

    if (!$user) {
        json_response(['ok' => false, 'error' => 'Session expired or invalid. Please log in again.'], 401);
    }

    if (!empty($allowedRoles) && !in_array($user['role'], $allowedRoles, true)) {
        json_response(['ok' => false, 'error' => 'Forbidden: insufficient role permissions.'], 403);
    }

    return $user;
}

/**
 * Validates and consumes a one-time server-side CAPTCHA challenge.
 */
function verify_captcha(PDO $pdo, string $token, string $answer): bool {
    if ($token === '' || $answer === '') {
        return false;
    }
    $stmt = $pdo->prepare(
        'SELECT id, answer FROM captcha_challenges
         WHERE token = ? AND used = 0 AND expires_at > NOW()
         LIMIT 1'
    );
    $stmt->execute([$token]);
    $row = $stmt->fetch();
    if (!$row) {
        return false;
    }

    // Consume immediately so challenge cannot be replayed
    $upd = $pdo->prepare('UPDATE captcha_challenges SET used = 1 WHERE id = ?');
    $upd->execute([$row['id']]);

    return strcasecmp(trim($row['answer']), trim($answer)) === 0;
}

/**
 * Creates a 24-hour persistent session token for a user.
 */
function create_user_session(PDO $pdo, int $userId): array {
    $token = bin2hex(random_bytes(32));
    $stmt = $pdo->prepare(
        'INSERT INTO user_sessions (user_id, session_token, expires_at)
         VALUES (?, ?, DATE_ADD(NOW(), INTERVAL 24 HOUR))'
    );
    $stmt->execute([$userId, $token]);

    $q = $pdo->prepare('SELECT expires_at FROM user_sessions WHERE session_token = ? LIMIT 1');
    $q->execute([$token]);
    $row = $q->fetch();

    return [
        'token' => $token,
        'expires_at' => $row['expires_at'] ?? gmdate('Y-m-d H:i:s', time() + 86400),
    ];
}

/**
 * Checks if an equipment item has an availability window covering [startDt, endDt].
 * Loans must start and end on the same calendar day within a single availability window.
 */
function check_window_covers(PDO $pdo, int $equipmentId, string $startDt, string $endDt): bool {
    $start = new DateTime($startDt);
    $end = new DateTime($endDt);
    if ($end <= $start) {
        return false;
    }
    if ($start->format('Y-m-d') !== $end->format('Y-m-d')) {
        return false;
    }

    $dow = (int)$start->format('w'); // 0=Sunday .. 6=Saturday
    $startTime = $start->format('H:i:s');
    $endTime = $end->format('H:i:s');

    $stmt = $pdo->prepare(
        'SELECT COUNT(*) FROM availability_windows
         WHERE equipment_id = ? AND day_of_week = ?
           AND start_time <= ? AND end_time >= ?'
    );
    $stmt->execute([$equipmentId, $dow, $startTime, $endTime]);
    return (int)$stmt->fetchColumn() > 0;
}

/**
 * Returns total quantity of overlapping scheduled/active loans for an equipment item.
 */
function overlapping_equipment_qty(PDO $pdo, int $equipmentId, string $startDt, string $endDt, ?int $excludeLoanId = null): int {
    $sql = 'SELECT COALESCE(SUM(quantity), 0) FROM loans
            WHERE equipment_id = ?
              AND status IN (\'scheduled\', \'active\')
              AND start_time < ? AND end_time > ?';
    $params = [$equipmentId, $endDt, $startDt];
    if ($excludeLoanId !== null) {
        $sql .= ' AND id <> ?';
        $params[] = $excludeLoanId;
    }
    $stmt = $pdo->prepare($sql);
    $stmt->execute($params);
    return (int)$stmt->fetchColumn();
}

/**
 * Returns total quantity of overlapping scheduled/active loans across a lab/bay.
 */
function overlapping_bay_qty(PDO $pdo, int $labBayId, string $startDt, string $endDt, ?int $excludeLoanId = null): int {
    $sql = 'SELECT COALESCE(SUM(l.quantity), 0)
            FROM loans l
            JOIN equipment e ON e.id = l.equipment_id
            WHERE e.lab_bay_id = ?
              AND l.status IN (\'scheduled\', \'active\')
              AND l.start_time < ? AND l.end_time > ?';
    $params = [$labBayId, $endDt, $startDt];
    if ($excludeLoanId !== null) {
        $sql .= ' AND l.id <> ?';
        $params[] = $excludeLoanId;
    }
    $stmt = $pdo->prepare($sql);
    $stmt->execute($params);
    return (int)$stmt->fetchColumn();
}

/**
 * Checks whether a borrower already holds an overlapping scheduled/active loan.
 */
function borrower_has_overlap(PDO $pdo, int $borrowerId, string $startDt, string $endDt, ?int $excludeLoanId = null): bool {
    $sql = 'SELECT COUNT(*) FROM loans
            WHERE borrower_id = ?
              AND status IN (\'scheduled\', \'active\')
              AND start_time < ? AND end_time > ?';
    $params = [$borrowerId, $endDt, $startDt];
    if ($excludeLoanId !== null) {
        $sql .= ' AND id <> ?';
        $params[] = $excludeLoanId;
    }
    $stmt = $pdo->prepare($sql);
    $stmt->execute($params);
    return (int)$stmt->fetchColumn() > 0;
}

/**
 * Computes peak concurrent booked units for an equipment item across all active/scheduled loans.
 * Used to prevent attendants from lowering total_stock below committed loans.
 */
function peak_committed_stock(PDO $pdo, int $equipmentId): int {
    $stmt = $pdo->prepare(
        'SELECT start_time, end_time, quantity FROM loans
         WHERE equipment_id = ? AND status IN (\'scheduled\', \'active\') AND end_time > NOW()'
    );
    $stmt->execute([$equipmentId]);
    $events = [];
    foreach ($stmt->fetchAll() as $row) {
        $events[] = ['t' => $row['start_time'], 'delta' => (int)$row['quantity']];
        $events[] = ['t' => $row['end_time'], 'delta' => -(int)$row['quantity']];
    }
    usort($events, function ($a, $b) {
        $cmp = strcmp($a['t'], $b['t']);
        if ($cmp !== 0) return $cmp;
        return $a['delta'] <=> $b['delta']; // process ends before starts at same timestamp
    });
    $cur = 0;
    $peak = 0;
    foreach ($events as $ev) {
        $cur += $ev['delta'];
        if ($cur > $peak) $peak = $cur;
    }
    return $peak;
}
