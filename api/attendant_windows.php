<?php
require_once __DIR__ . '/helpers.php';

$pdo = get_pdo();
$user = require_auth($pdo, ['attendant', 'admin']);
$method = $_SERVER['REQUEST_METHOD'];
$body = get_json_body();

function assert_attendant_owns_equipment(PDO $pdo, array $user, int $equipId): void {
    $stmt = $pdo->prepare('SELECT attendant_id FROM equipment WHERE id = ? LIMIT 1');
    $stmt->execute([$equipId]);
    $row = $stmt->fetch();
    if (!$row) {
        json_response(['ok' => false, 'error' => 'Equipment item not found.'], 404);
    }
    if ($user['role'] === 'attendant' && (int)$row['attendant_id'] !== (int)$user['id']) {
        json_response(['ok' => false, 'error' => 'Forbidden: you do not manage this equipment item.'], 403);
    }
}

/**
 * Checks if all active/scheduled loans for an equipment item on a given day_of_week
 * remain covered by a candidate set of windows.
 */
function loans_stay_covered(PDO $pdo, int $equipId, int $dayOfWeek, array $candidateWindows): bool {
    // MySQL DAYOFWEEK() returns 1=Sun..7=Sat, so DAYOFWEEK(start_time) - 1 matches PHP 0=Sun..6=Sat
    $stmt = $pdo->prepare(
        'SELECT id, TIME(start_time) AS st, TIME(end_time) AS et
         FROM loans
         WHERE equipment_id = ?
           AND status IN (\'scheduled\', \'active\')
           AND end_time > NOW()
           AND (DAYOFWEEK(start_time) - 1) = ?'
    );
    $stmt->execute([$equipId, $dayOfWeek]);
    $loans = $stmt->fetchAll();

    foreach ($loans as $loan) {
        $covered = false;
        foreach ($candidateWindows as $w) {
            if ($w['start_time'] <= $loan['st'] && $w['end_time'] >= $loan['et']) {
                $covered = true;
                break;
            }
        }
        if (!$covered) {
            return false;
        }
    }
    return true;
}

if ($method === 'POST') {
    $equipId = (int)($body['equipment_id'] ?? 0);
    $dow = isset($body['day_of_week']) ? (int)$body['day_of_week'] : -1;
    $startTime = trim($body['start_time'] ?? '');
    $endTime = trim($body['end_time'] ?? '');

    if ($equipId <= 0 || $dow < 0 || $dow > 6 || $startTime === '' || $endTime === '' || $endTime <= $startTime) {
        json_response(['ok' => false, 'error' => 'Valid equipment_id, day_of_week (0-6), start_time, and end_time are required.'], 422);
    }
    assert_attendant_owns_equipment($pdo, $user, $equipId);

    // Block overlapping availability windows on the same day
    $ov = $pdo->prepare(
        'SELECT COUNT(*) FROM availability_windows
         WHERE equipment_id = ? AND day_of_week = ? AND start_time < ? AND end_time > ?'
    );
    $ov->execute([$equipId, $dow, $endTime, $startTime]);
    if ((int)$ov->fetchColumn() > 0) {
        json_response(['ok' => false, 'error' => 'Conflict: this window overlaps an existing availability window on the same day.'], 409);
    }

    $ins = $pdo->prepare(
        'INSERT INTO availability_windows (equipment_id, day_of_week, start_time, end_time) VALUES (?, ?, ?, ?)'
    );
    $ins->execute([$equipId, $dow, $startTime, $endTime]);

    json_response(['ok' => true, 'message' => 'Availability window added.', 'id' => (int)$pdo->lastInsertId()], 201);
}

if ($method === 'PUT') {
    $windowId = (int)($body['id'] ?? 0);
    $startTime = trim($body['start_time'] ?? '');
    $endTime = trim($body['end_time'] ?? '');

    if ($windowId <= 0 || $startTime === '' || $endTime === '' || $endTime <= $startTime) {
        json_response(['ok' => false, 'error' => 'Valid window id, start_time, and end_time are required.'], 422);
    }

    $wStmt = $pdo->prepare('SELECT * FROM availability_windows WHERE id = ? LIMIT 1');
    $wStmt->execute([$windowId]);
    $existing = $wStmt->fetch();
    if (!$existing) {
        json_response(['ok' => false, 'error' => 'Window not found.'], 404);
    }

    $equipId = (int)$existing['equipment_id'];
    $dow = (int)$existing['day_of_week'];
    assert_attendant_owns_equipment($pdo, $user, $equipId);

    // Check overlap with other windows on the same day
    $ov = $pdo->prepare(
        'SELECT COUNT(*) FROM availability_windows
         WHERE equipment_id = ? AND day_of_week = ? AND id <> ? AND start_time < ? AND end_time > ?'
    );
    $ov->execute([$equipId, $dow, $windowId, $endTime, $startTime]);
    if ((int)$ov->fetchColumn() > 0) {
        json_response(['ok' => false, 'error' => 'Conflict: updated window overlaps another availability window on the same day.'], 409);
    }

    // Build candidate windows for this day and verify no active/scheduled loans are invalidated
    $othersStmt = $pdo->prepare(
        'SELECT start_time, end_time FROM availability_windows
         WHERE equipment_id = ? AND day_of_week = ? AND id <> ?'
    );
    $othersStmt->execute([$equipId, $dow, $windowId]);
    $candidates = $othersStmt->fetchAll();
    $candidates[] = ['start_time' => $startTime, 'end_time' => $endTime];

    if (!loans_stay_covered($pdo, $equipId, $dow, $candidates)) {
        json_response([
            'ok' => false,
            'error' => 'Conflict: modifying this window would invalidate an existing active or scheduled student loan.'
        ], 409);
    }

    $pdo->prepare('UPDATE availability_windows SET start_time = ?, end_time = ? WHERE id = ?')
        ->execute([$startTime, $endTime, $windowId]);

    json_response(['ok' => true, 'message' => 'Availability window updated safely.']);
}

if ($method === 'DELETE') {
    $windowId = (int)($_GET['id'] ?? ($body['id'] ?? 0));
    if ($windowId <= 0) {
        json_response(['ok' => false, 'error' => 'Window id is required.'], 422);
    }

    $wStmt = $pdo->prepare('SELECT * FROM availability_windows WHERE id = ? LIMIT 1');
    $wStmt->execute([$windowId]);
    $existing = $wStmt->fetch();
    if (!$existing) {
        json_response(['ok' => false, 'error' => 'Window not found.'], 404);
    }

    $equipId = (int)$existing['equipment_id'];
    $dow = (int)$existing['day_of_week'];
    assert_attendant_owns_equipment($pdo, $user, $equipId);

    $othersStmt = $pdo->prepare(
        'SELECT start_time, end_time FROM availability_windows
         WHERE equipment_id = ? AND day_of_week = ? AND id <> ?'
    );
    $othersStmt->execute([$equipId, $dow, $windowId]);
    $remaining = $othersStmt->fetchAll();

    if (!loans_stay_covered($pdo, $equipId, $dow, $remaining)) {
        json_response([
            'ok' => false,
            'error' => 'Conflict: cannot delete this window because active or scheduled student loans depend on it.'
        ], 409);
    }

    $pdo->prepare('DELETE FROM availability_windows WHERE id = ?')->execute([$windowId]);
    json_response(['ok' => true, 'message' => 'Availability window deleted.']);
}

json_response(['ok' => false, 'error' => 'Method not allowed.'], 405);
