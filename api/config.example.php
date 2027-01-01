<?php
// Copy this file to config.php and fill in your online MySQL & mail credentials.
// Never commit config.php with real passwords to GitHub.

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, PATCH, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization, X-Session-Token');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(200);
    exit;
}

define('DB_HOST', getenv('BP_DB_HOST') ?: 'fdb1029.awardspace.net');
define('DB_NAME', getenv('BP_DB_NAME') ?: '4811278_benchpass');
define('DB_USER', getenv('BP_DB_USER') ?: '4811278_benchpass');
define('DB_PASS', getenv('BP_DB_PASS') ?: 'YOUR_AWARDSPACE_DB_PASSWORD');

define('MAIL_FROM', getenv('BP_MAIL_FROM') ?: 'noreply@benchpass-nvcdd.atwebpages.com');
define('MAIL_FROM_NAME', 'BenchPass Campus Labs');
define('DEV_OTP_FALLBACK', true);

date_default_timezone_set('UTC');

function get_pdo(): PDO {
    static $pdo = null;
    if ($pdo === null) {
        $dsn = 'mysql:host=' . DB_HOST . ';dbname=' . DB_NAME . ';charset=utf8mb4';
        try {
            $pdo = new PDO($dsn, DB_USER, DB_PASS, [
                PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
                PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
                PDO::ATTR_EMULATE_PREPARES => false,
            ]);
        } catch (PDOException $e) {
            http_response_code(500);
            echo json_encode([
                'ok' => false,
                'error' => 'Database connection failed. Check api/config.php credentials.'
            ]);
            exit;
        }
    }
    return $pdo;
}
