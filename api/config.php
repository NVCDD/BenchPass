<?php
// ============================================================================
// BenchPass API Configuration
// Update DB_* and MAIL_* constants with your online hosting credentials.
// ============================================================================

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, PATCH, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(200);
    exit;
}

// Online MySQL Database Credentials (NO localhost in final submission)
define('DB_HOST', getenv('BP_DB_HOST') ?: 'mysql-youraccount.alwaysdata.net');
define('DB_NAME', getenv('BP_DB_NAME') ?: 'youraccount_benchpass');
define('DB_USER', getenv('BP_DB_USER') ?: 'youraccount_user');
define('DB_PASS', getenv('BP_DB_PASS') ?: 'your_strong_db_password');

// Email Verification Settings
define('MAIL_FROM', getenv('BP_MAIL_FROM') ?: 'noreply@yourdomain.com');
define('MAIL_FROM_NAME', 'BenchPass Campus Labs');

// Set to false on production hosting once email delivery is verified.
// When true, send_otp.php also returns `debug_otp` if PHP mail() is unavailable.
define('DEV_OTP_FALLBACK', false);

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
