# BenchPass — Campus Lab Equipment & Maker-Space Loan System
**CSCI 410 • Project 2 Specification (Version 2)**

A mobile Flutter application backed by an online PHP REST API and online MySQL database for borrowing and managing campus lab & maker-space hardware (oscilloscopes, 3D printers, soldering stations, VR headsets, camera kits, etc.).

---

## Project Structure

```text
benchpass/
├── database.sql          # Complete MySQL schema (9 tables) + realistic seed data
├── api/                  # Hosted PHP REST API scripts (upload to online PHP host)
│   ├── config.php
│   ├── helpers.php
│   ├── captcha.php
│   ├── send_otp.php
│   ├── verify_otp.php
│   ├── register.php
│   ├── login.php
│   ├── session.php
│   ├── logout.php
│   ├── meta.php
│   ├── equipment_search.php
│   ├── loans.php
│   ├── attendant_inventory.php
│   ├── attendant_windows.php
│   ├── attendant_loans.php
│   └── admin_analytics.php
└── flutter_app/          # Flutter mobile app (Android & iOS physical phone ready)
```

---

## Requirement Coverage Checklist

- **Dedicated Role Panels:**
  - **Borrower (Student):** Preference-based search (category, lab/bay, date & pickup/return window), item specs & remaining counts, BenchPass loan booking, upcoming/active/completed passes, and 1-hour advance pickup & return reminders.
  - **Lab Attendant (Custodian):** Register equipment & availability windows, safe stock & window updates (blocks conflicting changes), check-out/return queue, and 1-hour reminders.
  - **Admin:** Attendant & inventory directory, filterable loan history ledger, and visual **Top-Borrower** & **Top-Item** charts (`fl_chart`).
- **Core Scheduling, Stock & Conflict Rules (Server-Side PHP + MySQL Transactions):**
  - Blocks inventory/window edits that invalidate active/scheduled loans or create overlapping availability windows.
  - Blocks overlapping borrower loans across the same date/time.
  - Enforces both equipment stock counts and lab/bay capacity limits.
  - Filtered availability search hides unavailable or conflicting items.
- **Auth, Persistence & Notifications:**
  - Server-verified **CAPTCHA** on both Login and Registration.
  - **Email existence verification** (format + DNS MX/A check + 6-digit email OTP) required before account creation.
  - **24-hour persistent login** stored in `user_sessions` + `shared_preferences`.
  - **1-hour advance local reminders** via `flutter_local_notifications` for both Borrowers and Lab Attendants.

---

## Step-by-Step Online Deployment Guide (No Localhost)

### 1. Host MySQL Database Online (e.g., AlwaysData / cPanel / Hostinger)
1. Create a new MySQL database on your online host (e.g., `youraccount_benchpass`).
2. Open **phpMyAdmin** and import `database.sql`.
3. Note your online MySQL **Host**, **Database Name**, **Username**, and **Password**.

### 2. Upload PHP API Scripts Online
1. Open `api/config.php` and fill in `DB_HOST`, `DB_NAME`, `DB_USER`, `DB_PASS`, and `MAIL_FROM`.
2. Upload the entire `api/` folder to your online web host (e.g., `https://youraccount.alwaysdata.net/benchpass/api/`).
3. Test in your browser: open `https://youraccount.alwaysdata.net/benchpass/api/meta.php` — you should see JSON with `categories` and `labs_bays`.

### 3. Connect Flutter App & Run on Physical Phone
1. Open `flutter_app/lib/config/api_config.dart` and set `baseUrl` to your hosted API URL (no trailing slash).
2. Connect your physical Android phone via USB with **USB Debugging** enabled.
3. Run:
   ```bash
   cd flutter_app
   flutter pub get
   flutter run
   ```

---

## Seeded Demo Accounts (Password for all: `password`)

| Role | Email | Panel |
|---|---|---|
| **Admin** | `admin@campus.edu` | Charts, Attendant Directory, Loan Ledger |
| **Lab Attendant 1** | `attendant1@campus.edu` | Electronics & Robotics Inventory + Loans |
| **Lab Attendant 2** | `attendant2@campus.edu` | Fabrication & Media Inventory + Loans |
| **Student 1** | `student1@campus.edu` | Search, Book & BenchPass Loans |
| **Student 2** | `student2@campus.edu` | Search, Book & BenchPass Loans |

---

## Google Classroom Deliverables
1. **SQL Database File:** `database.sql`
2. **API URL:** Your hosted URL pointing to `api/` (e.g., `https://youraccount.alwaysdata.net/benchpass/api/`)
3. **GitHub URL:** Push this `benchpass/` directory to a GitHub repository and submit the repo link.
