<?php
require_once __DIR__ . '/helpers.php';

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    json_response(['ok' => false, 'error' => 'Method not allowed.'], 405);
}

$body = get_json_body();
$email = strtolower(trim($body['email'] ?? ''));

if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
    json_response(['ok' => false, 'error' => 'Please enter a valid email address.'], 422);
}

// Verify email domain exists via DNS MX/A lookup
$domain = substr(strrchr($email, '@'), 1);
if (!$domain || (!checkdnsrr($domain, 'MX') && !checkdnsrr($domain, 'A'))) {
    json_response([
        'ok' => false,
        'error' => 'Email domain does not appear to exist. Please use a real email address.'
    ], 422);
}

$pdo = get_pdo();

// Reject if email is already registered
$exists = $pdo->prepare('SELECT id FROM users WHERE email = ? LIMIT 1');
$exists->execute([$email]);
if ($exists->fetch()) {
    json_response(['ok' => false, 'error' => 'An account with this email already exists.'], 409);
}

// Generate 6-digit OTP valid for 10 minutes
$otp = str_pad((string)random_int(0, 999999), 6, '0', STR_PAD_LEFT);
$pdo->prepare('DELETE FROM email_verifications WHERE email = ?')->execute([$email]);
$stmt = $pdo->prepare(
    'INSERT INTO email_verifications (email, otp_code, verified, expires_at)
     VALUES (?, ?, 0, DATE_ADD(NOW(), INTERVAL 10 MINUTE))'
);
$stmt->execute([$email, $otp]);

$subject = 'BenchPass Verification Code: ' . $otp;
$message = "Hello,\n\nYour BenchPass email verification code is: {$otp}\n\n"
         . "This code expires in 10 minutes. Enter it in the app to complete your account registration.\n\n"
         . "— BenchPass Campus Lab Equipment System";
$headers = 'From: ' . MAIL_FROM_NAME . ' <' . MAIL_FROM . ">\r\n"
         . "Content-Type: text/plain; charset=UTF-8\r\n";

$sent = @mail($email, $subject, $message, $headers);

$response = [
    'ok' => true,
    'message' => $sent
        ? 'Verification code sent to your email address. Please check your inbox.'
        : 'Verification code generated. Configure SMTP/mail on your host if not received.',
    'mail_dispatched' => (bool)$sent,
];

if (!$sent && DEV_OTP_FALLBACK) {
    $response['debug_otp'] = $otp;
}

json_response($response);
