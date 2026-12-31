<?php
require_once __DIR__ . '/helpers.php';

$pdo = get_pdo();

// Purge expired challenges opportunistically
$pdo->exec('DELETE FROM captcha_challenges WHERE expires_at < NOW()');

$a = random_int(3, 19);
$b = random_int(2, 15);
$useAdd = random_int(0, 1) === 1;
if (!$useAdd && $b > $a) {
    [$a, $b] = [$b, $a];
}

$challengeText = $useAdd ? "$a + $b = ?" : "$a - $b = ?";
$answer = (string)($useAdd ? ($a + $b) : ($a - $b));
$token = bin2hex(random_bytes(24));

$stmt = $pdo->prepare(
    'INSERT INTO captcha_challenges (token, challenge_text, answer, expires_at)
     VALUES (?, ?, ?, DATE_ADD(NOW(), INTERVAL 5 MINUTE))'
);
$stmt->execute([$token, $challengeText, $answer]);

json_response([
    'ok' => true,
    'captcha_token' => $token,
    'challenge' => $challengeText,
    'expires_in_seconds' => 300,
]);
