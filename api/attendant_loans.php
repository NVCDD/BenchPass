<?php
require_once __DIR__ . '/helpers.php';

$pdo = get_pdo();
$user = require_auth($pdo, ['attendant', 'admin']);
$method = $_SERVER['REQUEST_METHOD'];

if ($method === 'GET') {
    $sql = 'SELECT l.id, l.pass_code, l.equipment_id, l.quantity, l.start_time, l.end_time, l.status, l.notes,
                   e.name AS equipment_name,
                   c.name AS category_name,
                   b.name AS lab_bay_name, b.bay_code,
                   u.full_name AS borrower_name, u.email AS borrower_email, u.student_or_staff_id AS borrower_student_id
            FROM loans l
            JOIN equipment e ON e.id = l.equipment_id
            JOIN categories c ON c.id = e.category_id
            JOIN labs_bays b ON b.id = e.lab_bay_id
            JOIN users u ON u.id = l.borrower_id';
    $params = [];
    if ($user['role'] === 'attendant') {
        $sql .= ' WHERE e.attendant_id = ?';
        $params[] = (int)$user['id'];
    }
    $sql .= ' ORDER BY FIELD(l.status, \'active\', \'scheduled\', \'returned\', \'cancelled\'), l.start_time ASC';

    $stmt = $pdo->prepare($sql);
    $stmt->execute($params);
    json_response(['ok' => true, 'loans' => $stmt->fetchAll()]);
}

if ($method === 'PATCH') {
    $body = get_json_body();
    $loanId = (int)($body['loan_id'] ?? 0);
    $newStatus = trim($body['status'] ?? '');

    if ($loanId <= 0 || !in_array($newStatus, ['active', 'returned', 'cancelled'], true)) {
        json_response(['ok' => false, 'error' => 'loan_id and valid status (active|returned|cancelled) are required.'], 422);
    }

    $stmt = $pdo->prepare(
        'SELECT l.id, l.status, e.attendant_id
         FROM loans l
         JOIN equipment e ON e.id = l.equipment_id
         WHERE l.id = ? LIMIT 1'
    );
    $stmt->execute([$loanId]);
    $loan = $stmt->fetch();
    if (!$loan) {
        json_response(['ok' => false, 'error' => 'Loan not found.'], 404);
    }
    if ($user['role'] === 'attendant' && (int)$loan['attendant_id'] !== (int)$user['id']) {
        json_response(['ok' => false, 'error' => 'Forbidden: this loan belongs to another attendant\'s equipment.'], 403);
    }

    $pdo->prepare('UPDATE loans SET status = ? WHERE id = ?')->execute([$newStatus, $loanId]);
    json_response(['ok' => true, 'message' => "Loan status updated to {$newStatus}."]);
}

json_response(['ok' => false, 'error' => 'Method not allowed.'], 405);
