<?php
require_once __DIR__ . '/helpers.php';

$pdo = get_pdo();

$categories = $pdo->query('SELECT id, name, description FROM categories ORDER BY name')->fetchAll();
$labsBays = $pdo->query('SELECT id, name, bay_code, building, max_capacity FROM labs_bays ORDER BY name')->fetchAll();

json_response([
    'ok' => true,
    'categories' => $categories,
    'labs_bays' => $labsBays,
]);
