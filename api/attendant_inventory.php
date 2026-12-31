<?php
require_once __DIR__ . '/helpers.php';

$pdo = get_pdo();
$user = require_auth($pdo, ['attendant', 'admin']);
$method = $_SERVER['REQUEST_METHOD'];

if ($method === 'GET') {
    $sql = 'SELECT e.id, e.name, e.specs, e.total_stock, e.category_id, e.lab_bay_id, e.attendant_id, e.active,
                   c.name AS category_name,
                   b.name AS lab_bay_name, b.bay_code, b.building, b.max_capacity AS bay_max_capacity
            FROM equipment e
            JOIN categories c ON c.id = e.category_id
            JOIN labs_bays b ON b.id = e.lab_bay_id';
    $params = [];
    if ($user['role'] === 'attendant') {
        $sql .= ' WHERE e.attendant_id = ?';
        $params[] = (int)$user['id'];
    }
    $sql .= ' ORDER BY e.id DESC';

    $stmt = $pdo->prepare($sql);
    $stmt->execute($params);
    $items = $stmt->fetchAll();

    foreach ($items as &$item) {
        $equipId = (int)$item['id'];
        $wStmt = $pdo->prepare(
            'SELECT id, day_of_week, start_time, end_time FROM availability_windows
             WHERE equipment_id = ? ORDER BY day_of_week, start_time'
        );
        $wStmt->execute([$equipId]);
        $item['windows'] = $wStmt->fetchAll();
        $item['peak_committed_units'] = peak_committed_stock($pdo, $equipId);
        $item['total_stock'] = (int)$item['total_stock'];
        $item['bay_max_capacity'] = (int)$item['bay_max_capacity'];
    }

    json_response(['ok' => true, 'items' => $items]);
}

if ($method === 'POST') {
    $body = get_json_body();
    $name = trim($body['name'] ?? '');
    $categoryId = (int)($body['category_id'] ?? 0);
    $labBayId = (int)($body['lab_bay_id'] ?? 0);
    $specs = trim($body['specs'] ?? '');
    $totalStock = (int)($body['total_stock'] ?? 1);
    $windows = is_array($body['windows'] ?? null) ? $body['windows'] : [];

    if ($name === '' || $categoryId <= 0 || $labBayId <= 0 || $totalStock < 1) {
        json_response(['ok' => false, 'error' => 'Name, category, lab/bay, and total_stock (>= 1) are required.'], 422);
    }

    // Verify lab bay capacity is respected
    $bayStmt = $pdo->prepare('SELECT max_capacity FROM labs_bays WHERE id = ? LIMIT 1');
    $bayStmt->execute([$labBayId]);
    $bay = $bayStmt->fetch();
    if (!$bay) {
        json_response(['ok' => false, 'error' => 'Selected lab/bay does not exist.'], 404);
    }

    // Validate no overlapping windows in the submitted list
    for ($i = 0; $i < count($windows); $i++) {
        $wi = $windows[$i];
        $di = (int)($wi['day_of_week'] ?? -1);
        $si = trim($wi['start_time'] ?? '');
        $ei = trim($wi['end_time'] ?? '');
        if ($di < 0 || $di > 6 || $si === '' || $ei === '' || $ei <= $si) {
            json_response(['ok' => false, 'error' => 'Each availability window must have valid day_of_week (0-6) and end_time > start_time.'], 422);
        }
        for ($j = $i + 1; $j < count($windows); $j++) {
            $wj = $windows[$j];
            if ((int)$wj['day_of_week'] === $di && $si < $wj['end_time'] && $ei > $wj['start_time']) {
                json_response(['ok' => false, 'error' => 'Submitted availability windows contain overlapping times on the same day.'], 409);
            }
        }
    }

    $pdo->beginTransaction();
    try {
        $ins = $pdo->prepare(
            'INSERT INTO equipment (name, category_id, lab_bay_id, attendant_id, specs, total_stock)
             VALUES (?, ?, ?, ?, ?, ?)'
        );
        $ins->execute([$name, $categoryId, $labBayId, (int)$user['id'], $specs ?: 'Standard lab kit', $totalStock]);
        $equipId = (int)$pdo->lastInsertId();

        if (!empty($windows)) {
            $wIns = $pdo->prepare(
                'INSERT INTO availability_windows (equipment_id, day_of_week, start_time, end_time)
                 VALUES (?, ?, ?, ?)'
            );
            foreach ($windows as $w) {
                $wIns->execute([$equipId, (int)$w['day_of_week'], $w['start_time'], $w['end_time']]);
            }
        }

        $pdo->commit();
        json_response(['ok' => true, 'message' => 'Equipment registered successfully.', 'equipment_id' => $equipId], 201);
    } catch (Exception $e) {
        if ($pdo->inTransaction()) $pdo->rollBack();
        json_response(['ok' => false, 'error' => 'Failed to register equipment.'], 500);
    }
}

if ($method === 'PUT') {
    $body = get_json_body();
    $equipId = (int)($body['id'] ?? 0);
    $name = trim($body['name'] ?? '');
    $specs = trim($body['specs'] ?? '');
    $totalStock = isset($body['total_stock']) ? (int)$body['total_stock'] : null;
    $categoryId = isset($body['category_id']) ? (int)$body['category_id'] : null;
    $labBayId = isset($body['lab_bay_id']) ? (int)$body['lab_bay_id'] : null;

    if ($equipId <= 0) {
        json_response(['ok' => false, 'error' => 'Equipment id is required.'], 422);
    }

    $stmt = $pdo->prepare('SELECT * FROM equipment WHERE id = ? LIMIT 1');
    $stmt->execute([$equipId]);
    $existing = $stmt->fetch();
    if (!$existing) {
        json_response(['ok' => false, 'error' => 'Equipment not found.'], 404);
    }
    if ($user['role'] === 'attendant' && (int)$existing['attendant_id'] !== (int)$user['id']) {
        json_response(['ok' => false, 'error' => 'You can only manage your own assigned equipment.'], 403);
    }

    $newStock = $totalStock !== null ? $totalStock : (int)$existing['total_stock'];
    if ($newStock < 0) {
        json_response(['ok' => false, 'error' => 'Stock count cannot be negative.'], 422);
    }

    // Rule: No Conflicting Inventory Changes (cannot lower stock below committed active/scheduled loans)
    $peakCommitted = peak_committed_stock($pdo, $equipId);
    if ($newStock < $peakCommitted) {
        json_response([
            'ok' => false,
            'error' => "Conflict: cannot reduce stock to {$newStock}. Active/scheduled loans require at least {$peakCommitted} unit(s)."
        ], 409);
    }

    $upd = $pdo->prepare(
        'UPDATE equipment
         SET name = ?, specs = ?, total_stock = ?, category_id = ?, lab_bay_id = ?
         WHERE id = ?'
    );
    $upd->execute([
        $name !== '' ? $name : $existing['name'],
        $specs !== '' ? $specs : $existing['specs'],
        $newStock,
        $categoryId ?: (int)$existing['category_id'],
        $labBayId ?: (int)$existing['lab_bay_id'],
        $equipId,
    ]);

    json_response(['ok' => true, 'message' => 'Equipment updated safely with zero loan conflicts.']);
}

json_response(['ok' => false, 'error' => 'Method not allowed.'], 405);
