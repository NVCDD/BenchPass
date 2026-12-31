<?php
require_once __DIR__ . '/helpers.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    json_response(['ok' => false, 'error' => 'Method not allowed.'], 405);
}

$body = get_json_body();
$fullName = trim($body['full_name'] ?? '');
$email = strtolower(trim($body['email'] ?? ''));
$password = (string)($body['password'] ?? '');
$role = trim($body['role'] ?? 'borrower');
$idNumber = trim($body['student_or_staff_id'] ?? '');
$department = trim($body['department'] ?? '');
$captchaToken = trim($body['captcha_token'] ?? '');
$captchaAnswer = trim($body['captcha_answer'] ?? '');

if (!in_array($role, ['borrower', 'attendant'], true)) {
    $role = 'borrower';
}

$pdo = get_pdo();

if (!verify_captcha($pdo, $captchaToken, $captchaAnswer)) {
    json_response(['ok' => false, 'error' => 'CAPTCHA verification failed. Please try again.'], 400);
}

if ($fullName === '' || !filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($password) < 6) {
    json_response(['ok' => false, 'error' => 'Full name, valid email, and password (min 6 chars) are required.'], 422);
}

// Ensure email was verified via OTP before creating account
$ver = $pdo->prepare(
    'SELECT id FROM email_verifications
     WHERE email = ? AND verified = 1 AND expires_at > NOW()
     ORDER BY id DESC LIMIT 1'
);
$ver->execute([$email]);
if (!$ver->fetch()) {
    json_response(['ok' => false, 'error' => 'Please verify your email address with the 6-digit code first.'], 403);
}

$dup = $pdo->prepare('SELECT id FROM users WHERE email = ? LIMIT 1');
$dup->execute([$email]);
if ($dup->fetch()) {
    json_response(['ok' => false, 'error' => 'This email is already registered.'], 409);
}

$hash = password_hash($password, PASSWORD_BCRYPT);
$ins = $pdo->prepare(
    'INSERT INTO users (full_name, email, password_hash, role, student_or_staff_id, department, email_verified)
     VALUES (?, ?, ?, ?, ?, ?, 1)'
);
$ins->execute([$fullName, $email, $hash, $role, $idNumber ?: null, $department ?: null]);
$userId = (int)$pdo->lastInsertId();

$pdo->prepare('DELETE FROM email_verifications WHERE email = ?')->execute([$email]);

$session = create_user_session($pdo, $userId);

json_response([
    'ok' => true,
    'token' => $session['token'],
    'expires_at' => $session['expires_at'],
    'user' => [
        'id' => $userId,
        'full_name' => $fullName,
        'email' => $email,
        'role' => $role,
        'student_or_staff_id' => $idNumber ?: null,
        'department' => $department ?: null,
    ],
], 201);
