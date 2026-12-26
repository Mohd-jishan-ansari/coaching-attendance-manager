# Coaching Attendance & Fee Manager

Admin-only full-stack mobile application built with **Flutter (Material 3 + Provider + Dio)**, **Node.js + Express (`mysql2`)**, and **MySQL**.

> **Default Admin Credentials (Seeded):**
> - Username: `admin`
> - Password: `admin123`
>
> **Important:** Update this password hash in `admins` after your first setup.

---

## Project Structure

```text
Coaching_App/
├── README.md
├── backend/
│   ├── config/db.js
│   ├── controllers/
│   ├── middleware/
│   ├── routes/
│   ├── tests/api.test.js
│   ├── .env.example
│   ├── package.json
│   ├── schema.sql
│   └── server.js
└── flutter_app/
    ├── pubspec.yaml
    └── lib/
        ├── core/         (api_config.dart, app_theme.dart)
        ├── models/       (models.dart)
        ├── providers/    (auth, dashboard, students, attendance, fees, holidays, reports)
        ├── screens/      (login, shell, dashboard, attendance, fees, students, batches, holidays, reports)
        ├── services/     (api_service.dart, storage_service.dart)
        ├── widgets/      (common_widgets.dart)
        └── main.dart
```

---

## Step 1: Install & Set Up MySQL

1. Install **MySQL Server 8.0+** (on Windows, ensure `C:\Program Files\MySQL\MySQL Server 8.0\bin` is in your `PATH`, or use MySQL Workbench).
2. Ensure the MySQL service is running.
3. Import `backend/schema.sql` (this creates the `coaching_manager` database, all 6 tables, foreign keys, indexes, and sample seed data):

```powershell
cd backend
"C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p < schema.sql
```
*(Or open `backend/schema.sql` in MySQL Workbench and execute the entire script.)*

---

## Step 2: Install Node.js & Run the Backend API

1. Install **Node.js LTS (v20+)** from [nodejs.org](https://nodejs.org/) if not already installed.
2. Create `backend/.env` from `backend/.env.example`:

```powershell
cd backend
copy .env.example .env
```

3. Edit `backend/.env` with your MySQL password and a strong `JWT_SECRET`:

```env
PORT=5000
DB_HOST=localhost
DB_PORT=3306
DB_USER=root
DB_PASSWORD=your_mysql_password
DB_NAME=coaching_manager
JWT_SECRET=replace_with_a_long_random_secret_string
JWT_EXPIRES_IN=30d
```

4. Install dependencies, run API tests, and start the server:

```powershell
npm install
npm test
npm start
```

The API will listen on `http://localhost:5000` (health check: `GET http://localhost:5000/health`).

---

## Step 3: Install Flutter & Run the Mobile App

1. Install the **Flutter SDK** (stable) from [docs.flutter.dev](https://docs.flutter.dev/get-started/install) and verify with `flutter doctor`.
2. Fetch packages and run on your emulator or device:

```powershell
cd flutter_app
flutter pub get
flutter run
```

*(If creating platform runners in a fresh repo, run `flutter create .` inside `flutter_app/` without overwriting `lib/` or `pubspec.yaml`.)*

---

## Step 4: Configure Base URL for a Real Physical Phone

The API base URL is configured in a single file:
`flutter_app/lib/core/api_config.dart`

- **Android Emulator:** `http://10.0.2.2:5000` (default)
- **iOS Simulator / Desktop:** `http://localhost:5000`
- **Real Physical Phone (same Wi-Fi network as your PC):**
  1. Find your PC's local IPv4 address using `ipconfig` (e.g. `192.168.1.42`).
  2. Allow inbound TCP port `5000` in Windows Firewall if prompted.
  3. Update `ApiConfig.baseUrl` in `flutter_app/lib/core/api_config.dart`:
     ```dart
     static const String baseUrl = 'http://192.168.1.42:5000';
     ```
  4. Hot-restart or rebuild the Flutter app (`flutter run`).

---

## Changing the Default Admin Password

To generate a new bcrypt hash for a new password using Node.js inside `backend/`:

```powershell
node -e "const bcrypt=require('bcrypt'); bcrypt.hash('NEW_PASSWORD', 10).then(console.log);"
```

Then update MySQL:

```sql
USE coaching_manager;
UPDATE admins SET password_hash = '<PASTE_HASH_HERE>' WHERE username = 'admin';
```
