<?php
require_once __DIR__ . '/helpers.php';

$pdo = get_pdo();
$user = require_auth($pdo, ['borrower']);
$method = $_SERVER['REQUEST_METHOD'];

if ($method === 'GET') {
    $stmt = $pdo->prepare(
        'SELECT l.id, l.pass_code, l.equipment_id, l.quantity, l.start_time, l.end_time, l.status, l.notes, l.created_at,
                e.name AS equipment_name, e.specs,
                c.name AS category_name,
                b.name AS lab_bay_name, b.bay_code, b.building,
                u.full_name AS attendant_name
         FROM loans l
         JOIN equipment e ON e.id = l.equipment_id
         JOIN categories c ON c.id = e.category_id
         JOIN labs_bays b ON b.id = e.lab_bay_id
         JOIN users u ON u.id = e.attendant_id
         WHERE l.borrower_id = ?
         ORDER BY FIELD(l.status, \'active\', \'scheduled\', \'returned\', \'cancelled\'), l.start_time ASC'
    );
    $stmt->execute([(int)$user['id']]);
    json_response(['ok' => true, 'loans' => $stmt->fetchAll()]);
}

if ($method === 'POST') {
    $body = get_json_body();
    $equipmentId = (int)($body['equipment_id'] ?? 0);
    $quantity = max(1, (int)($body['quantity'] ?? 1));
    $startTime = trim($body['start_time'] ?? '');
    $endTime = trim($body['end_time'] ?? '');
    $notes = trim($body['notes'] ?? '');

    if ($equipmentId <= 0 || $startTime === '' || $endTime === '') {
        json_response(['ok' => false, 'error' => 'equipment_id, start_time, and end_time are required.'], 422);
    }

    try {
        $startDt = new DateTime($startTime);
        $endDt = new DateTime($endTime);
    } catch (Exception $e) {
        json_response(['ok' => false, 'error' => 'Invalid pickup/return date format.'], 422);
    }

    if ($endDt <= $startDt) {
        json_response(['ok' => false, 'error' => 'Return time must be after pickup time.'], 422);
    }
    if ($startDt->format('Y-m-d') !== $endDt->format('Y-m-d')) {
        json_response(['ok' => false, 'error' => 'Pickup and return must fall within the same day loanable window.'], 422);
    }

    $startStr = $startDt->format('Y-m-d H:i:s');
    $endStr = $endDt->format('Y-m-d H:i:s');

    $pdo->beginTransaction();
    try {
        // Lock equipment row to prevent race conditions on concurrent bookings
        $eqStmt = $pdo->prepare(
            'SELECT e.id, e.name, e.total_stock, e.lab_bay_id, b.max_capacity
             FROM equipment e
             JOIN labs_bays b ON b.id = e.lab_bay_id
             WHERE e.id = ? AND e.active = 1
             FOR UPDATE'
        );
        $eqStmt->execute([$equipmentId]);
        $equip = $eqStmt->fetch();

        if (!$equip) {
            $pdo->rollBack();
            json_response(['ok' => false, 'error' => 'Equipment item not found or inactive.'], 404);
        }

        // Rule 1: Must fall inside a declared availability window
        if (!check_window_covers($pdo, $equipmentId, $startStr, $endStr)) {
            $pdo->rollBack();
            json_response(['ok' => false, 'error' => 'Selected time window is outside this item\'s loanable availability window.'], 409);
        }

        // Rule 2: No Overlapping Borrower Loans
        if (borrower_has_overlap($pdo, (int)$user['id'], $startStr, $endStr)) {
            $pdo->rollBack();
            json_response(['ok' => false, 'error' => 'Conflict: you already have an overlapping loan during this time window.'], 409);
        }

        // Rule 3: Equipment Stock Limit
        $usedStock = overlapping_equipment_qty($pdo, $equipmentId, $startStr, $endStr);
        $remaining = (int)$equip['total_stock'] - $usedStock;
        if ($quantity > $remaining) {
            $pdo->rollBack();
            json_response([
                'ok' => false,
                'error' => "Insufficient stock during this window. Remaining units: {$remaining}."
            ], 409);
        }

        // Rule 4: Lab / Bay Capacity Limit
        $usedBay = overlapping_bay_qty($pdo, (int)$equip['lab_bay_id'], $startStr, $endStr);
        $bayRemaining = (int)$equip['max_capacity'] - $usedBay;
        if ($quantity > $bayRemaining) {
            $pdo->rollBack();
            json_response([
                'ok' => false,
                'error' => "Lab/bay capacity limit reached for this window. Remaining bay slots: {$bayRemaining}."
            ], 409);
        }

        $passCode = 'BP-' . date('Y') . '-' . strtoupper(substr(bin2hex(random_bytes(3)), 0, 6));
        $ins = $pdo->prepare(
            'INSERT INTO loans (pass_code, borrower_id, equipment_id, quantity, start_time, end_time, status, notes)
             VALUES (?, ?, ?, ?, ?, ?, \'scheduled\', ?)'
        );
        $ins->execute([$passCode, (int)$user['id'], $equipmentId, $quantity, $startStr, $endStr, $notes ?: null]);
        $loanId = (int)$pdo->lastInsertId();

        $pdo->commit();

        json_response([
            'ok' => true,
            'message' => 'BenchPass loan confirmed!',
            'loan' => [
                'id' => $loanId,
                'pass_code' => $passCode,
                'equipment_id' => $equipmentId,
                'equipment_name' => $equip['name'],
                'quantity' => $quantity,
                'start_time' => $startStr,
                'end_time' => $endStr,
                'status' => 'scheduled',
            ],
        ], 201);
    } catch (Exception $e) {
        if ($pdo->inTransaction()) {
            $pdo->rollBack();
        }
        json_response(['ok' => false, 'error' => 'Failed to create loan request.'], 500);
    }
}

if ($method === 'PATCH') {
    $body = get_json_body();
    $loanId = (int)($body['loan_id'] ?? 0);
    $action = trim($body['action'] ?? '');

    if ($loanId <= 0 || !in_array($action, ['cancel', 'return'], true)) {
        json_response(['ok' => false, 'error' => 'loan_id and valid action (cancel|return) are required.'], 422);
    }

    $stmt = $pdo->prepare('SELECT id, status FROM loans WHERE id = ? AND borrower_id = ? LIMIT 1');
    $stmt->execute([$loanId, (int)$user['id']]);
    $loan = $stmt->fetch();
    if (!$loan) {
        json_response(['ok' => false, 'error' => 'Loan not found.'], 404);
    }

    if ($action === 'cancel' && $loan['status'] !== 'scheduled') {
        json_response(['ok' => false, 'error' => 'Only scheduled (upcoming) loans can be cancelled.'], 409);
    }
    if ($action === 'return' && $loan['status'] !== 'active') {
        json_response(['ok' => false, 'error' => 'Only active loans can be marked returned.'], 409);
    }

    $newStatus = $action === 'cancel' ? 'cancelled' : 'returned';
    $pdo->prepare('UPDATE loans SET status = ? WHERE id = ?')->execute([$newStatus, $loanId]);

    json_response(['ok' => true, 'message' => "Loan marked as {$newStatus}."]);
}

json_response(['ok' => false, 'error' => 'Method not allowed.'], 405);
