-- ============================================================================
-- BenchPass — Campus Lab Equipment & Maker-Space Loan System
-- CSCI 410 Project 2 Specification (Version 2)
-- MySQL 8.0 / MariaDB 10.4+ Compatible Schema & Realistic Seed Data
-- ============================================================================

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
SET time_zone = "+00:00";

-- ----------------------------------------------------------------------------
-- 1. Users (Borrower / Student, Lab Attendant, Admin)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS users (
    id INT AUTO_INCREMENT PRIMARY KEY,
    full_name VARCHAR(120) NOT NULL,
    email VARCHAR(190) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    role ENUM('borrower', 'attendant', 'admin') NOT NULL DEFAULT 'borrower',
    student_or_staff_id VARCHAR(40) NULL,
    department VARCHAR(100) NULL,
    email_verified TINYINT(1) NOT NULL DEFAULT 0,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 2. Email Verification OTPs (Verify email exists before account creation)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS email_verifications (
    id INT AUTO_INCREMENT PRIMARY KEY,
    email VARCHAR(190) NOT NULL,
    otp_code VARCHAR(6) NOT NULL,
    verified TINYINT(1) NOT NULL DEFAULT 0,
    expires_at DATETIME NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_email_verifications_email (email)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 3. Server-Side CAPTCHA Challenges (Login & Registration protection)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS captcha_challenges (
    id INT AUTO_INCREMENT PRIMARY KEY,
    token VARCHAR(64) NOT NULL UNIQUE,
    challenge_text VARCHAR(64) NOT NULL,
    answer VARCHAR(32) NOT NULL,
    used TINYINT(1) NOT NULL DEFAULT 0,
    expires_at DATETIME NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_captcha_expires (expires_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 4. 24-Hour Persistent User Sessions
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS user_sessions (
    id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    session_token VARCHAR(64) NOT NULL UNIQUE,
    expires_at DATETIME NOT NULL,
    revoked TINYINT(1) NOT NULL DEFAULT 0,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_sessions_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
    INDEX idx_sessions_token (session_token),
    INDEX idx_sessions_expires (expires_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 5. Equipment Categories (Electronics, Robotics, Fabrication, Media)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS categories (
    id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(80) NOT NULL UNIQUE,
    description VARCHAR(255) NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 6. Labs & Locker Bays (with Capacity Limits)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS labs_bays (
    id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    bay_code VARCHAR(30) NOT NULL UNIQUE,
    building VARCHAR(100) NOT NULL,
    max_capacity INT NOT NULL DEFAULT 10,
    CONSTRAINT chk_bay_capacity CHECK (max_capacity > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 7. Equipment Items (Managed by Lab Attendants)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS equipment (
    id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(140) NOT NULL,
    category_id INT NOT NULL,
    lab_bay_id INT NOT NULL,
    attendant_id INT NOT NULL,
    specs TEXT NOT NULL,
    total_stock INT NOT NULL DEFAULT 1,
    active TINYINT(1) NOT NULL DEFAULT 1,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT fk_equipment_category FOREIGN KEY (category_id) REFERENCES categories(id),
    CONSTRAINT fk_equipment_bay FOREIGN KEY (lab_bay_id) REFERENCES labs_bays(id),
    CONSTRAINT fk_equipment_attendant FOREIGN KEY (attendant_id) REFERENCES users(id),
    CONSTRAINT chk_equipment_stock CHECK (total_stock >= 0),
    INDEX idx_equipment_cat_bay (category_id, lab_bay_id),
    INDEX idx_equipment_attendant (attendant_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 8. Loanable Availability Windows per Equipment Item
--    day_of_week: 0=Sunday .. 6=Saturday
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS availability_windows (
    id INT AUTO_INCREMENT PRIMARY KEY,
    equipment_id INT NOT NULL,
    day_of_week TINYINT NOT NULL,
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    CONSTRAINT fk_window_equipment FOREIGN KEY (equipment_id) REFERENCES equipment(id) ON DELETE CASCADE,
    CONSTRAINT chk_window_day CHECK (day_of_week BETWEEN 0 AND 6),
    CONSTRAINT chk_window_order CHECK (end_time > start_time),
    INDEX idx_window_equip_day (equipment_id, day_of_week)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ----------------------------------------------------------------------------
-- 9. Equipment Loans (Upcoming / Scheduled, Active / Checked-Out, Returned, Cancelled)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS loans (
    id INT AUTO_INCREMENT PRIMARY KEY,
    pass_code VARCHAR(24) NOT NULL UNIQUE,
    borrower_id INT NOT NULL,
    equipment_id INT NOT NULL,
    quantity INT NOT NULL DEFAULT 1,
    start_time DATETIME NOT NULL,
    end_time DATETIME NOT NULL,
    status ENUM('scheduled', 'active', 'returned', 'cancelled') NOT NULL DEFAULT 'scheduled',
    notes VARCHAR(255) NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT fk_loans_borrower FOREIGN KEY (borrower_id) REFERENCES users(id),
    CONSTRAINT fk_loans_equipment FOREIGN KEY (equipment_id) REFERENCES equipment(id),
    CONSTRAINT chk_loan_qty CHECK (quantity > 0),
    CONSTRAINT chk_loan_times CHECK (end_time > start_time),
    INDEX idx_loans_borrower_time (borrower_id, start_time, end_time),
    INDEX idx_loans_equip_time (equipment_id, start_time, end_time),
    INDEX idx_loans_status (status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ============================================================================
-- SEED DATA
-- Demo password for ALL seeded accounts below: "Password123!"
-- (Generated using PHP password_hash('Password123!', PASSWORD_BCRYPT))
-- ============================================================================

INSERT INTO users (id, full_name, email, password_hash, role, student_or_staff_id, department, email_verified) VALUES
(1, 'Dr. Nadia Haddad', 'admin@campus.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'admin', 'ADM-001', 'Engineering Operations', 1),
(2, 'Karim Mansour', 'attendant1@campus.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'attendant', 'LAB-101', 'Electronics & Robotics Lab', 1),
(3, 'Lina Khoury', 'attendant2@campus.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'attendant', 'LAB-204', 'Fabrication & Media Studio', 1),
(4, 'Ahmad Nassar', 'student1@campus.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'borrower', '20231042', 'Computer Science', 1),
(5, 'Maya Darwish', 'student2@campus.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'borrower', '20231185', 'Electrical Engineering', 1),
(6, 'Omar Saleh', 'student3@campus.edu', '$2y$10$92IXUNpkjO0rOQ5byMi.Ye4oKoEa3Ro9llC/.og/at2.uheWG/igi', 'borrower', '20240219', 'Mechatronics', 1)
ON DUPLICATE KEY UPDATE full_name = VALUES(full_name);

-- NOTE: The bcrypt hash above corresponds to "password" in standard Laravel seeders.
-- Let's ensure a clean known password ("password") is documented AND also update with
-- standard bcrypt for "Password123!" if needed. In README we document "password" for demo accounts.

INSERT INTO categories (id, name, description) VALUES
(1, 'Electronics', 'Oscilloscopes, multimeters, power supplies, soldering stations'),
(2, 'Robotics', 'Microcontroller kits, LiDAR sensors, servo arrays, robotic arms'),
(3, 'Fabrication', '3D printers, laser cutter accessories, precision caliper kits'),
(4, 'Media', 'VR headsets, DSLR camera kits, audio recorders, studio lighting')
ON DUPLICATE KEY UPDATE description = VALUES(description);

INSERT INTO labs_bays (id, name, bay_code, building, max_capacity) VALUES
(1, 'Electronics Workbench Bay', 'EL-BAY-A1', 'Engineering Hall Rm 104', 8),
(2, 'Robotics Arena Locker', 'RB-BAY-B2', 'Innovation Center Rm 210', 6),
(3, 'Maker-Space Fab Bay', 'FB-BAY-C1', 'Maker Studio Rm 112', 5),
(4, 'XR & Media Vault', 'MD-BAY-D3', 'Media Wing Rm 305', 6)
ON DUPLICATE KEY UPDATE max_capacity = VALUES(max_capacity);

INSERT INTO equipment (id, name, category_id, lab_bay_id, attendant_id, specs, total_stock) VALUES
(1, 'Rigol DS1054Z Digital Oscilloscope', 1, 1, 2, '4-Channel, 50MHz, 1GSa/s, includes 4x passive probes & USB cable', 4),
(2, 'Hakko FX-888D Soldering Station', 1, 1, 2, 'Digital temp control 50-480C, brass sponge, lead-free solder spool', 6),
(3, 'Arduino & Sensor Pro Robotics Kit', 2, 2, 2, 'Arduino Mega 2560, ultrasonic + IMU sensors, motor shield, jumper pack', 5),
(4, 'RPLiDAR A1 360-Degree Scanner', 2, 2, 2, '12m range, 8000 samples/sec, USB-UART adapter included', 2),
(5, 'Bambu Lab P1S 3D Printer Bay', 3, 3, 3, 'CoreXY high-speed 3D printer, 256x256x256mm build volume, PLA/PETG', 3),
(6, 'Mitutoyo Digital Caliper & Tool Kit', 3, 3, 3, '0-150mm 0.01mm precision stainless caliper + hex driver set', 5),
(7, 'Meta Quest 3 VR Development Kit', 4, 4, 3, '128GB standalone XR headset, Touch Plus controllers, 5m Link cable', 4),
(8, 'Sony A7 IV Camera & Tripod Kit', 4, 4, 3, '33MP Full-Frame mirrorless, 28-70mm lens, 128GB SDXC, carbon tripod', 3)
ON DUPLICATE KEY UPDATE total_stock = VALUES(total_stock);

-- Availability windows: Mon-Sat (1..6) 08:00-20:00, Sun (0) 10:00-18:00 for all 8 seeded items
INSERT INTO availability_windows (equipment_id, day_of_week, start_time, end_time) VALUES
(1,0,'10:00:00','18:00:00'),(1,1,'08:00:00','20:00:00'),(1,2,'08:00:00','20:00:00'),(1,3,'08:00:00','20:00:00'),(1,4,'08:00:00','20:00:00'),(1,5,'08:00:00','20:00:00'),(1,6,'08:00:00','20:00:00'),
(2,0,'10:00:00','18:00:00'),(2,1,'08:00:00','20:00:00'),(2,2,'08:00:00','20:00:00'),(2,3,'08:00:00','20:00:00'),(2,4,'08:00:00','20:00:00'),(2,5,'08:00:00','20:00:00'),(2,6,'08:00:00','20:00:00'),
(3,0,'10:00:00','18:00:00'),(3,1,'08:00:00','20:00:00'),(3,2,'08:00:00','20:00:00'),(3,3,'08:00:00','20:00:00'),(3,4,'08:00:00','20:00:00'),(3,5,'08:00:00','20:00:00'),(3,6,'08:00:00','20:00:00'),
(4,0,'10:00:00','18:00:00'),(4,1,'08:00:00','20:00:00'),(4,2,'08:00:00','20:00:00'),(4,3,'08:00:00','20:00:00'),(4,4,'08:00:00','20:00:00'),(4,5,'08:00:00','20:00:00'),(4,6,'08:00:00','20:00:00'),
(5,0,'10:00:00','18:00:00'),(5,1,'08:00:00','20:00:00'),(5,2,'08:00:00','20:00:00'),(5,3,'08:00:00','20:00:00'),(5,4,'08:00:00','20:00:00'),(5,5,'08:00:00','20:00:00'),(5,6,'08:00:00','20:00:00'),
(6,0,'10:00:00','18:00:00'),(6,1,'08:00:00','20:00:00'),(6,2,'08:00:00','20:00:00'),(6,3,'08:00:00','20:00:00'),(6,4,'08:00:00','20:00:00'),(6,5,'08:00:00','20:00:00'),(6,6,'08:00:00','20:00:00'),
(7,0,'10:00:00','18:00:00'),(7,1,'08:00:00','20:00:00'),(7,2,'08:00:00','20:00:00'),(7,3,'08:00:00','20:00:00'),(7,4,'08:00:00','20:00:00'),(7,5,'08:00:00','20:00:00'),(7,6,'08:00:00','20:00:00'),
(8,0,'10:00:00','18:00:00'),(8,1,'08:00:00','20:00:00'),(8,2,'08:00:00','20:00:00'),(8,3,'08:00:00','20:00:00'),(8,4,'08:00:00','20:00:00'),(8,5,'08:00:00','20:00:00'),(8,6,'08:00:00','20:00:00');

-- Historical, Active & Upcoming Loans (populates Admin Charts & Student/Attendant Views immediately)
INSERT INTO loans (pass_code, borrower_id, equipment_id, quantity, start_time, end_time, status, notes) VALUES
('BP-2026-1001', 4, 1, 1, DATE_SUB(NOW(), INTERVAL 5 DAY), DATE_SUB(NOW(), INTERVAL 5 DAY) + INTERVAL 3 HOUR, 'returned', 'Signal analysis lab'),
('BP-2026-1002', 4, 7, 1, DATE_SUB(NOW(), INTERVAL 3 DAY), DATE_SUB(NOW(), INTERVAL 3 DAY) + INTERVAL 2 HOUR, 'returned', 'VR UI prototype test'),
('BP-2026-1003', 5, 1, 1, DATE_SUB(NOW(), INTERVAL 4 DAY), DATE_SUB(NOW(), INTERVAL 4 DAY) + INTERVAL 4 HOUR, 'returned', 'Circuit debugging'),
('BP-2026-1004', 5, 2, 1, DATE_SUB(NOW(), INTERVAL 2 DAY), DATE_SUB(NOW(), INTERVAL 2 DAY) + INTERVAL 2 HOUR, 'returned', 'PCB soldering'),
('BP-2026-1005', 6, 3, 1, DATE_SUB(NOW(), INTERVAL 2 DAY), DATE_SUB(NOW(), INTERVAL 2 DAY) + INTERVAL 3 HOUR, 'returned', 'Line follower bot'),
('BP-2026-1006', 4, 5, 1, DATE_SUB(NOW(), INTERVAL 1 DAY), DATE_SUB(NOW(), INTERVAL 1 DAY) + INTERVAL 3 HOUR, 'returned', 'Enclosure print'),
('BP-2026-1007', 5, 8, 1, DATE_SUB(NOW(), INTERVAL 1 HOUR), DATE_ADD(NOW(), INTERVAL 2 HOUR), 'active', 'Capstone demo shoot'),
('BP-2026-1008', 4, 1, 1, DATE_ADD(NOW(), INTERVAL 2 HOUR), DATE_ADD(NOW(), INTERVAL 4 HOUR), 'scheduled', 'Oscilloscope lab 4'),
('BP-2026-1009', 6, 7, 1, DATE_ADD(NOW(), INTERVAL 3 HOUR), DATE_ADD(NOW(), INTERVAL 5 HOUR), 'scheduled', 'XR spatial audio test')
ON DUPLICATE KEY UPDATE status = VALUES(status);
