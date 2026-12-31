<?php
require_once __DIR__ . '/helpers.php';

$pdo = get_pdo();
$user = require_auth($pdo, ['borrower', 'attendant', 'admin']);

$categoryId = isset($_GET['category_id']) && $_GET['category_id'] !== '' ? (int)$_GET['category_id'] : null;
$labBayId = isset($_GET['lab_bay_id']) && $_GET['lab_bay_id'] !== '' ? (int)$_GET['lab_bay_id'] : null;
$startTime = trim($_GET['start_time'] ?? '');
$endTime = trim($_GET['end_time'] ?? '');
$queryText = trim($_GET['q'] ?? '');

if ($startTime === '' || $endTime === '') {
    json_response(['ok' => false, 'error' => 'start_time and end_time are required (YYYY-MM-DD HH:MM:SS).'], 422);
}

try {
    $startDt = new DateTime($startTime);
    $endDt = new DateTime($endTime);
} catch (Exception $e) {
    json_response(['ok' => false, 'error' => 'Invalid date/time format.'], 422);
}

if ($endDt <= $startDt) {
    json_response(['ok' => false, 'error' => 'Return time must be after pickup time.'], 422);
}

$startStr = $startDt->format('Y-m-d H:i:s');
$endStr = $endDt->format('Y-m-d H:i:s');

// Rule: No Overlapping Borrower Loans
$hasBorrowerConflict = false;
if ($user['role'] === 'borrower') {
    $hasBorrowerConflict = borrower_has_overlap($pdo, (int)$user['id'], $startStr, $endStr);
}

$sql = 'SELECT e.id, e.name, e.specs, e.total_stock, e.category_id, e.lab_bay_id, e.attendant_id,
               c.name AS category_name,
               b.name AS lab_bay_name, b.bay_code, b.building, b.max_capacity AS bay_max_capacity,
               u.full_name AS attendant_name
        FROM equipment e
        JOIN categories c ON c.id = e.category_id
        JOIN labs_bays b ON b.id = e.lab_bay_id
        JOIN users u ON u.id = e.attendant_id
        WHERE e.active = 1';
$params = [];

if ($categoryId !== null) {
    $sql .= ' AND e.category_id = ?';
    $params[] = $categoryId;
}
if ($labBayId !== null) {
    $sql .= ' AND e.lab_bay_id = ?';
    $params[] = $labBayId;
}
if ($queryText !== '') {
    $sql .= ' AND (e.name LIKE ? OR e.specs LIKE ?)';
    $params[] = '%' . $queryText . '%';
    $params[] = '%' . $queryText . '%';
}
$sql .= ' ORDER BY e.name ASC';

$stmt = $pdo->prepare($sql);
$stmt->execute($params);
$rows = $stmt->fetchAll();

// Filtered Availability Display: only include items with valid window, remaining stock, bay capacity, and no borrower overlap
$availableItems = [];
if (!$hasBorrowerConflict) {
    foreach ($rows as $item) {
        $equipId = (int)$item['id'];
        $bayId = (int)$item['lab_bay_id'];

        if (!check_window_covers($pdo, $equipId, $startStr, $endStr)) {
            continue;
        }

        $usedStock = overlapping_equipment_qty($pdo, $equipId, $startStr, $endStr);
        $remainingUnits = (int)$item['total_stock'] - $usedStock;
        if ($remainingUnits <= 0) {
            continue;
        }

        $usedBay = overlapping_bay_qty($pdo, $bayId, $startStr, $endStr);
        $bayRemaining = (int)$item['bay_max_capacity'] - $usedBay;
        if ($bayRemaining <= 0) {
            continue;
        }

        $winStmt = $pdo->prepare(
            'SELECT id, day_of_week, start_time, end_time FROM availability_windows
             WHERE equipment_id = ? ORDER BY day_of_week, start_time'
        );
        $winStmt->execute([$equipId]);

        $item['id'] = $equipId;
        $item['total_stock'] = (int)$item['total_stock'];
        $item['remaining_units'] = $remainingUnits;
        $item['bay_max_capacity'] = (int)$item['bay_max_capacity'];
        $item['bay_remaining_capacity'] = $bayRemaining;
        $item['max_requestable'] = min($remainingUnits, $bayRemaining);
        $item['windows'] = $winStmt->fetchAll();
        $availableItems[] = $item;
    }
}

json_response([
    'ok' => true,
    'borrower_conflict' => $hasBorrowerConflict,
    'conflict_message' => $hasBorrowerConflict
        ? 'You already have an active or scheduled loan overlapping this time window. Choose a non-overlapping time slot.'
        : null,
    'window' => ['start_time' => $startStr, 'end_time' => $endStr],
    'items' => $availableItems,
]);
