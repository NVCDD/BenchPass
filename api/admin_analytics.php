<?php
require_once __DIR__ . '/helpers.php';

$pdo = get_pdo();
require_auth($pdo, ['admin']);

$dateFrom = trim($_GET['date_from'] ?? '');
$dateTo = trim($_GET['date_to'] ?? '');
$categoryId = isset($_GET['category_id']) && $_GET['category_id'] !== '' ? (int)$_GET['category_id'] : null;
$labBayId = isset($_GET['lab_bay_id']) && $_GET['lab_bay_id'] !== '' ? (int)$_GET['lab_bay_id'] : null;
$status = trim($_GET['status'] ?? '');

// 1. Summary KPIs
$summary = [
    'total_loans' => (int)$pdo->query('SELECT COUNT(*) FROM loans')->fetchColumn(),
    'active_loans' => (int)$pdo->query('SELECT COUNT(*) FROM loans WHERE status = \'active\'')->fetchColumn(),
    'scheduled_loans' => (int)$pdo->query('SELECT COUNT(*) FROM loans WHERE status = \'scheduled\'')->fetchColumn(),
    'total_equipment' => (int)$pdo->query('SELECT COUNT(*) FROM equipment WHERE active = 1')->fetchColumn(),
    'total_attendants' => (int)$pdo->query('SELECT COUNT(*) FROM users WHERE role = \'attendant\'')->fetchColumn(),
    'total_borrowers' => (int)$pdo->query('SELECT COUNT(*) FROM users WHERE role = \'borrower\'')->fetchColumn(),
];

// 2. Attendant & Inventory Directory
$attendants = $pdo->query(
    'SELECT id, full_name, email, student_or_staff_id, department
     FROM users WHERE role = \'attendant\' ORDER BY full_name'
)->fetchAll();

foreach ($attendants as &$att) {
    $eqStmt = $pdo->prepare(
        'SELECT e.id, e.name, e.total_stock, c.name AS category_name, b.name AS lab_bay_name, b.bay_code
         FROM equipment e
         JOIN categories c ON c.id = e.category_id
         JOIN labs_bays b ON b.id = e.lab_bay_id
         WHERE e.attendant_id = ?
         ORDER BY e.name'
    );
    $eqStmt->execute([(int)$att['id']]);
    $equipList = $eqStmt->fetchAll();

    foreach ($equipList as &$eq) {
        $wStmt = $pdo->prepare(
            'SELECT day_of_week, start_time, end_time FROM availability_windows
             WHERE equipment_id = ? ORDER BY day_of_week, start_time'
        );
        $wStmt->execute([(int)$eq['id']]);
        $eq['windows'] = $wStmt->fetchAll();
        $eq['total_stock'] = (int)$eq['total_stock'];
    }
    $att['equipment'] = $equipList;
}

// 3. Filterable Loan History (historical, active, upcoming)
$histSql = 'SELECT l.id, l.pass_code, l.quantity, l.start_time, l.end_time, l.status, l.notes,
                   e.name AS equipment_name,
                   c.name AS category_name,
                   b.name AS lab_bay_name, b.bay_code,
                   u.full_name AS borrower_name, u.student_or_staff_id AS borrower_student_id,
                   att.full_name AS attendant_name
            FROM loans l
            JOIN equipment e ON e.id = l.equipment_id
            JOIN categories c ON c.id = e.category_id
            JOIN labs_bays b ON b.id = e.lab_bay_id
            JOIN users u ON u.id = l.borrower_id
            JOIN users att ON att.id = e.attendant_id
            WHERE 1=1';
$params = [];

if ($dateFrom !== '') {
    $histSql .= ' AND DATE(l.start_time) >= ?';
    $params[] = $dateFrom;
}
if ($dateTo !== '') {
    $histSql .= ' AND DATE(l.end_time) <= ?';
    $params[] = $dateTo;
}
if ($categoryId !== null) {
    $histSql .= ' AND e.category_id = ?';
    $params[] = $categoryId;
}
if ($labBayId !== null) {
    $histSql .= ' AND e.lab_bay_id = ?';
    $params[] = $labBayId;
}
if ($status !== '' && in_array($status, ['scheduled', 'active', 'returned', 'cancelled'], true)) {
    $histSql .= ' AND l.status = ?';
    $params[] = $status;
}
$histSql .= ' ORDER BY l.start_time DESC LIMIT 100';

$histStmt = $pdo->prepare($histSql);
$histStmt->execute($params);
$loanHistory = $histStmt->fetchAll();

// 4. Top-Borrower Chart Data
$topBorrowers = $pdo->query(
    'SELECT u.id, u.full_name, u.department, COUNT(l.id) AS loan_count
     FROM loans l
     JOIN users u ON u.id = l.borrower_id
     WHERE l.status <> \'cancelled\'
     GROUP BY u.id, u.full_name, u.department
     ORDER BY loan_count DESC
     LIMIT 6'
)->fetchAll();

// 5. Top-Item Chart Data
$topItems = $pdo->query(
    'SELECT e.id, e.name, c.name AS category_name, COUNT(l.id) AS loan_count
     FROM loans l
     JOIN equipment e ON e.id = l.equipment_id
     JOIN categories c ON c.id = e.category_id
     WHERE l.status <> \'cancelled\'
     GROUP BY e.id, e.name, c.name
     ORDER BY loan_count DESC
     LIMIT 6'
)->fetchAll();

json_response([
    'ok' => true,
    'summary' => $summary,
    'attendants_directory' => $attendants,
    'loan_history' => $loanHistory,
    'top_borrowers' => $topBorrowers,
    'top_items' => $topItems,
]);
