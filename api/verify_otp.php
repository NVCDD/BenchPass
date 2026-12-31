<?php
require_once __DIR__ . '/helpers.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    json_response(['ok' => false, 'error' => 'Method not allowed.'], 405);
}

$body = get_json_body();
$email = strtolower(trim($body['email'] ?? ''));
$otp = trim($body['otp'] ?? '');

if (!filter_var($email, FILTER_VALIDATE_EMAIL) || !preg_match('/^\d{6}$/', $otp)) {
    json_response(['ok' => false, 'error' => 'Valid email and 6-digit code are required.'], 422);
}

$pdo = get_pdo();
$stmt = $pdo->prepare(
    'SELECT id FROM email_verifications
     WHERE email = ? AND otp_code = ? AND expires_at > NOW()
     ORDER BY id DESC LIMIT 1'
);
$stmt->execute([$email, $otp]);
$row = $stmt->fetch();

if (!$row) {
    json_response(['ok' => false, 'error' => 'Invalid or expired verification code.'], 400);
}

$pdo->prepare('UPDATE email_verifications SET verified = 1 WHERE id = ?')->execute([$row['id']]);

json_response([
    'ok' => true,
    'message' => 'Email verified successfully. You can now complete registration.',
]);
