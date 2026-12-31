<?php
require_once __DIR__ . '/helpers.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    json_response(['ok' => false, 'error' => 'Method not allowed.'], 405);
}

$body = get_json_body();
$email = strtolower(trim($body['email'] ?? ''));
$password = (string)($body['password'] ?? '');
$captchaToken = trim($body['captcha_token'] ?? '');
$captchaAnswer = trim($body['captcha_answer'] ?? '');

$pdo = get_pdo();

if (!verify_captcha($pdo, $captchaToken, $captchaAnswer)) {
    json_response(['ok' => false, 'error' => 'CAPTCHA verification failed. Please refresh and try again.'], 400);
}

$stmt = $pdo->prepare(
    'SELECT id, full_name, email, password_hash, role, student_or_staff_id, department, email_verified
     FROM users WHERE email = ? LIMIT 1'
);
$stmt->execute([$email]);
$user = $stmt->fetch();

if (!$user || !password_verify($password, $user['password_hash'])) {
    json_response(['ok' => false, 'error' => 'Invalid email or password.'], 401);
}

if ((int)$user['email_verified'] !== 1) {
    json_response(['ok' => false, 'error' => 'Email address is not verified.'], 403);
}

$session = create_user_session($pdo, (int)$user['id']);

json_response([
    'ok' => true,
    'token' => $session['token'],
    'expires_at' => $session['expires_at'],
    'user' => [
        'id' => (int)$user['id'],
        'full_name' => $user['full_name'],
        'email' => $user['email'],
        'role' => $user['role'],
        'student_or_staff_id' => $user['student_or_staff_id'],
        'department' => $user['department'],
    ],
]);
