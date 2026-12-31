<?php
require_once __DIR__ . '/helpers.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    json_response(['ok' => false, 'error' => 'Method not allowed.'], 405);
}

$token = get_bearer_token();
if ($token) {
    $pdo = get_pdo();
    $pdo->prepare('UPDATE user_sessions SET revoked = 1 WHERE session_token = ?')->execute([$token]);
}

json_response(['ok' => true, 'message' => 'Logged out successfully.']);
