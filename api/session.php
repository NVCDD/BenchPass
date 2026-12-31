<?php
require_once __DIR__ . '/helpers.php';

$pdo = get_pdo();
$user = require_auth($pdo);

json_response([
    'ok' => true,
    'expires_at' => $user['expires_at'],
    'user' => [
        'id' => (int)$user['id'],
        'full_name' => $user['full_name'],
        'email' => $user['email'],
        'role' => $user['role'],
        'student_or_staff_id' => $user['student_or_staff_id'],
        'department' => $user['department'],
    ],
]);
