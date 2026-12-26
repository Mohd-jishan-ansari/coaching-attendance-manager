-- Coaching Attendance & Fee Manager - MySQL Schema & Seed Data
-- Run: mysql -u root -p < schema.sql

CREATE DATABASE IF NOT EXISTS coaching_manager
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE coaching_manager;

-- Drop tables in reverse dependency order for clean re-import
DROP TABLE IF EXISTS fees;
DROP TABLE IF EXISTS attendance;
DROP TABLE IF EXISTS holidays;
DROP TABLE IF EXISTS students;
DROP TABLE IF EXISTS batches;
DROP TABLE IF EXISTS admins;

-- 1. Admins (Single coaching owner/teacher role)
CREATE TABLE admins (
  id INT AUTO_INCREMENT PRIMARY KEY,
  username VARCHAR(60) NOT NULL UNIQUE,
  password_hash VARCHAR(255) NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- 2. Batches
CREATE TABLE batches (
  id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(100) NOT NULL,
  timing VARCHAR(100) NOT NULL,
  monthly_fee DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX idx_batches_name (name)
) ENGINE=InnoDB;

-- 3. Students
CREATE TABLE students (
  id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(120) NOT NULL,
  phone VARCHAR(25) NULL,
  parent_name VARCHAR(120) NOT NULL,
  parent_phone VARCHAR(25) NOT NULL,
  batch_id INT NOT NULL,
  joining_date DATE NOT NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_students_batch
    FOREIGN KEY (batch_id) REFERENCES batches(id)
    ON UPDATE CASCADE
    ON DELETE RESTRICT,
  INDEX idx_students_batch_active (batch_id, is_active),
  INDEX idx_students_name (name)
) ENGINE=InnoDB;

-- 4. Attendance
CREATE TABLE attendance (
  id INT AUTO_INCREMENT PRIMARY KEY,
  student_id INT NOT NULL,
  date DATE NOT NULL,
  status ENUM('present', 'absent', 'late') NOT NULL,
  CONSTRAINT fk_attendance_student
    FOREIGN KEY (student_id) REFERENCES students(id)
    ON UPDATE CASCADE
    ON DELETE CASCADE,
  UNIQUE KEY uq_attendance_student_date (student_id, date),
  INDEX idx_attendance_date (date)
) ENGINE=InnoDB;

-- 5. Fees
CREATE TABLE fees (
  id INT AUTO_INCREMENT PRIMARY KEY,
  student_id INT NOT NULL,
  month TINYINT NOT NULL,
  year SMALLINT NOT NULL,
  amount DECIMAL(10, 2) NOT NULL,
  status ENUM('paid', 'unpaid') NOT NULL DEFAULT 'unpaid',
  paid_date DATE NULL,
  payment_mode VARCHAR(30) NULL,
  note VARCHAR(255) NULL,
  CONSTRAINT fk_fees_student
    FOREIGN KEY (student_id) REFERENCES students(id)
    ON UPDATE CASCADE
    ON DELETE CASCADE,
  UNIQUE KEY uq_fees_student_month_year (student_id, month, year),
  INDEX idx_fees_period_status (year, month, status)
) ENGINE=InnoDB;

-- 6. Holidays
CREATE TABLE holidays (
  id INT AUTO_INCREMENT PRIMARY KEY,
  date DATE NOT NULL UNIQUE,
  title VARCHAR(150) NOT NULL,
  description VARCHAR(500) NULL,
  type ENUM('holiday', 'exam', 'event') NOT NULL DEFAULT 'holiday',
  INDEX idx_holidays_date (date)
) ENGINE=InnoDB;

-- ============================================================
-- SEED DATA
-- ============================================================

-- Default admin: username = admin, password = admin123
-- IMPORTANT: Change this password after first setup!
INSERT INTO admins (username, password_hash) VALUES
  ('admin', '$2b$10$Ze3Hr/Yq5VEt2TcKwZDXO.yfZdSANz3ZbXkV1uS4XCXP3Vy6lxp42');

-- Sample Batches
INSERT INTO batches (id, name, timing, monthly_fee) VALUES
  (1, 'Class 10 - Morning', '07:30 AM - 09:00 AM', 1500.00),
  (2, 'Class 11 - Science', '04:00 PM - 05:30 PM', 2000.00),
  (3, 'Class 12 - Math & Physics', '05:45 PM - 07:30 PM', 2500.00);

-- Sample Students (9 active + 1 inactive)
INSERT INTO students (id, name, phone, parent_name, parent_phone, batch_id, joining_date, is_active) VALUES
  (1, 'Ananya Verma', '9811010201', 'Rajesh Verma', '9811020201', 1, DATE_SUB(CURDATE(), INTERVAL 90 DAY), 1),
  (2, 'Rohan Deshmukh', '9811010202', 'Suresh Deshmukh', '9811020202', 1, DATE_SUB(CURDATE(), INTERVAL 85 DAY), 1),
  (3, 'Meera Krishnan', '9811010203', 'Lakshmi Krishnan', '9811020203', 1, DATE_SUB(CURDATE(), INTERVAL 70 DAY), 1),
  (4, 'Kabir Malhotra', '9811011301', 'Vikram Malhotra', '9811021301', 2, DATE_SUB(CURDATE(), INTERVAL 60 DAY), 1),
  (5, 'Ishita Banerjee', '9811011302', 'Subrata Banerjee', '9811021302', 2, DATE_SUB(CURDATE(), INTERVAL 55 DAY), 1),
  (6, 'Vivaan Joshi', '9811011303', 'Prakash Joshi', '9811021303', 2, DATE_SUB(CURDATE(), INTERVAL 45 DAY), 1),
  (7, 'Diya Nair', '9811012401', 'Menon Nair', '9811022401', 3, DATE_SUB(CURDATE(), INTERVAL 120 DAY), 1),
  (8, 'Aditya Kulkarni', '9811012402', 'Nitin Kulkarni', '9811022402', 3, DATE_SUB(CURDATE(), INTERVAL 110 DAY), 1),
  (9, 'Sana Siddiqui', '9811012403', 'Imran Siddiqui', '9811022403', 3, DATE_SUB(CURDATE(), INTERVAL 40 DAY), 1),
  (10, 'Arjun Mehta', '9811010204', 'Kiran Mehta', '9811020204', 1, DATE_SUB(CURDATE(), INTERVAL 150 DAY), 0);

-- Sample Holidays (past & upcoming)
INSERT INTO holidays (date, title, description, type) VALUES
  (DATE_SUB(CURDATE(), INTERVAL 6 DAY), 'Monthly Assessment Break', 'Preparation holiday after monthly unit test', 'exam'),
  (DATE_ADD(CURDATE(), INTERVAL 4 DAY), 'Founder Day Holiday', 'Annual coaching institute holiday', 'holiday'),
  (DATE_ADD(CURDATE(), INTERVAL 11 DAY), 'Parent-Teacher Open House', 'Optional review & progress discussion', 'event');

-- Sample Attendance (last 5 days + today partial)
INSERT INTO attendance (student_id, date, status) VALUES
  (1, DATE_SUB(CURDATE(), INTERVAL 3 DAY), 'present'),
  (2, DATE_SUB(CURDATE(), INTERVAL 3 DAY), 'present'),
  (3, DATE_SUB(CURDATE(), INTERVAL 3 DAY), 'absent'),
  (4, DATE_SUB(CURDATE(), INTERVAL 3 DAY), 'present'),
  (5, DATE_SUB(CURDATE(), INTERVAL 3 DAY), 'late'),
  (6, DATE_SUB(CURDATE(), INTERVAL 3 DAY), 'present'),
  (7, DATE_SUB(CURDATE(), INTERVAL 3 DAY), 'present'),
  (8, DATE_SUB(CURDATE(), INTERVAL 3 DAY), 'present'),
  (9, DATE_SUB(CURDATE(), INTERVAL 3 DAY), 'present'),

  (1, DATE_SUB(CURDATE(), INTERVAL 2 DAY), 'present'),
  (2, DATE_SUB(CURDATE(), INTERVAL 2 DAY), 'late'),
  (3, DATE_SUB(CURDATE(), INTERVAL 2 DAY), 'present'),
  (4, DATE_SUB(CURDATE(), INTERVAL 2 DAY), 'absent'),
  (5, DATE_SUB(CURDATE(), INTERVAL 2 DAY), 'present'),
  (6, DATE_SUB(CURDATE(), INTERVAL 2 DAY), 'present'),
  (7, DATE_SUB(CURDATE(), INTERVAL 2 DAY), 'present'),
  (8, DATE_SUB(CURDATE(), INTERVAL 2 DAY), 'absent'),
  (9, DATE_SUB(CURDATE(), INTERVAL 2 DAY), 'present'),

  (1, DATE_SUB(CURDATE(), INTERVAL 1 DAY), 'present'),
  (2, DATE_SUB(CURDATE(), INTERVAL 1 DAY), 'present'),
  (3, DATE_SUB(CURDATE(), INTERVAL 1 DAY), 'present'),
  (4, DATE_SUB(CURDATE(), INTERVAL 1 DAY), 'present'),
  (5, DATE_SUB(CURDATE(), INTERVAL 1 DAY), 'present'),
  (6, DATE_SUB(CURDATE(), INTERVAL 1 DAY), 'late'),
  (7, DATE_SUB(CURDATE(), INTERVAL 1 DAY), 'present'),
  (8, DATE_SUB(CURDATE(), INTERVAL 1 DAY), 'present'),
  (9, DATE_SUB(CURDATE(), INTERVAL 1 DAY), 'absent'),

  (1, CURDATE(), 'present'),
  (2, CURDATE(), 'present'),
  (3, CURDATE(), 'absent'),
  (4, CURDATE(), 'present'),
  (5, CURDATE(), 'late'),
  (7, CURDATE(), 'present');

-- Sample Fees for Current Month & Previous Month
INSERT INTO fees (student_id, month, year, amount, status, paid_date, payment_mode, note) VALUES
  (1, MONTH(CURDATE()), YEAR(CURDATE()), 1500.00, 'paid', DATE_SUB(CURDATE(), INTERVAL 2 DAY), 'UPI', 'GPay received'),
  (2, MONTH(CURDATE()), YEAR(CURDATE()), 1500.00, 'unpaid', NULL, NULL, NULL),
  (3, MONTH(CURDATE()), YEAR(CURDATE()), 1500.00, 'paid', DATE_SUB(CURDATE(), INTERVAL 1 DAY), 'Cash', 'Receipt #104'),
  (4, MONTH(CURDATE()), YEAR(CURDATE()), 2000.00, 'paid', CURDATE(), 'Bank', 'NEFT transfer'),
  (5, MONTH(CURDATE()), YEAR(CURDATE()), 2000.00, 'unpaid', NULL, NULL, NULL),
  (6, MONTH(CURDATE()), YEAR(CURDATE()), 2000.00, 'unpaid', NULL, NULL, NULL),
  (7, MONTH(CURDATE()), YEAR(CURDATE()), 2500.00, 'paid', DATE_SUB(CURDATE(), INTERVAL 3 DAY), 'UPI', 'PhonePe'),
  (8, MONTH(CURDATE()), YEAR(CURDATE()), 2500.00, 'paid', DATE_SUB(CURDATE(), INTERVAL 2 DAY), 'Cash', NULL),
  (9, MONTH(CURDATE()), YEAR(CURDATE()), 2500.00, 'unpaid', NULL, NULL, NULL),

  (1, MONTH(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), YEAR(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), 1500.00, 'paid', DATE_SUB(CURDATE(), INTERVAL 28 DAY), 'UPI', NULL),
  (2, MONTH(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), YEAR(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), 1500.00, 'paid', DATE_SUB(CURDATE(), INTERVAL 25 DAY), 'Cash', NULL),
  (3, MONTH(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), YEAR(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), 1500.00, 'paid', DATE_SUB(CURDATE(), INTERVAL 24 DAY), 'UPI', NULL),
  (4, MONTH(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), YEAR(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), 2000.00, 'paid', DATE_SUB(CURDATE(), INTERVAL 22 DAY), 'Cash', NULL),
  (5, MONTH(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), YEAR(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), 2000.00, 'paid', DATE_SUB(CURDATE(), INTERVAL 20 DAY), 'UPI', NULL),
  (6, MONTH(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), YEAR(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), 2000.00, 'unpaid', NULL, NULL, 'Promised next week'),
  (7, MONTH(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), YEAR(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), 2500.00, 'paid', DATE_SUB(CURDATE(), INTERVAL 26 DAY), 'Bank', NULL),
  (8, MONTH(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), YEAR(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), 2500.00, 'paid', DATE_SUB(CURDATE(), INTERVAL 23 DAY), 'Cash', NULL),
  (9, MONTH(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), YEAR(DATE_SUB(CURDATE(), INTERVAL 1 MONTH)), 2500.00, 'paid', DATE_SUB(CURDATE(), INTERVAL 21 DAY), 'UPI', NULL);
