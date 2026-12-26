# Google Play Store Submission & Automation Guide

## Ready-to-Upload Build Details
- **App Name:** Coaching Attendance Manager
- **Package ID:** `in.brightpath.coachingattendance`
- **Signed Bundle:** `flutter_app/build/app/outputs/bundle/release/app-release.aab`
- **App Icon (512×512):** `flutter_app/web/icons/Icon-512.png`

---

## Store Listing Copy (Ready to Paste)

- **App Name:** `Coaching Attendance Manager`
- **Short Description (max 80 chars):**
  `Simple offline attendance, fee tracking, and holiday manager for coaching teachers.`
- **Full Description:**
  ```text
  Coaching Attendance Manager helps private coaching teachers and small institutes manage batches, daily attendance, monthly fees, and holidays directly from their phone — with zero paperwork and 100% offline SQLite storage.

  Key Features:
  • Dashboard Overview: View today's attendance counts, unpaid fees, and active holidays at a glance.
  • Quick Attendance Marking: Mark Present, Absent, or Late for any batch with one-tap "Mark All Present" and monthly calendar history per student.
  • Monthly Fee Tracking: Track Paid vs Unpaid fees by month, record Cash/UPI/Bank payments, and call or WhatsApp parents directly for pending fees.
  • Holiday Calendar: Schedule holidays, exams, and events with automatic attendance warnings.
  • Monthly Reports: View monthly attendance percentages and fee collection summaries, with 1-tap CSV copy.
  ```

---

## Privacy Policy Template (Host on GitHub Pages / Google Sites)
Google Play requires a public URL for all apps:

> **Privacy Policy for Coaching Attendance Manager**
> Coaching Attendance Manager (`in.brightpath.coachingattendance`) operates offline and stores all coaching data (batches, student names, parent contact numbers, attendance logs, fee statuses, and holidays) locally on your device using an on-device SQLite database. We do not collect, transmit, sell, or share any personal data with third-party servers or analytics services. Direct phone call and WhatsApp buttons open your device's dialer or WhatsApp app only when you tap them.

- **Data Safety Form Answers:**
  - Does your app collect or share any required user data types? **No** (all data stays locally on the user's device).
- **Ads:** **No, my app does not contain ads.**

---

## Why the Very First Upload Must Be Done Once in Play Console
Google Play Console requires you to **create the app entry and upload the very first `app-release.aab` manually once** in the web dashboard (`play.google.com/console`) before the Google Play Developer API allows automated uploads for `in.brightpath.coachingattendance`.

---

## Automated Uploads for All Future Releases

### Option A: Local 1-Command Upload Script (`scripts/upload_to_playstore.py`)
1. In **Google Play Console** (linked to a Google Cloud project), create a **Service Account** with **Release manager** access and download its JSON key file (e.g., `play-service-account.json`).
2. Run from `flutter_app/`:
   ```powershell
   python scripts/upload_to_playstore.py --service-account C:\path\to\play-service-account.json --track alpha
   ```
   *(Use `--track internal` for Internal Testing, `--track alpha` for Closed Testing, or `--track production` for Production.)*

### Option B: Automatic GitHub Actions Pipeline (`.github/workflows/playstore-release.yml`)
1. Add these 3 repository secrets in GitHub:
   - `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` (contents of the Play Service Account JSON)
   - `ANDROID_KEYSTORE_BASE64` (base64 of `flutter_app/android/app/upload-keystore.jks`)
   - `ANDROID_KEY_PROPERTIES` (contents of `flutter_app/android/key.properties`)
2. Push a version tag like `git tag v1.0.1; git push origin v1.0.1` (or trigger manually in GitHub Actions) to build, test, sign, and upload `.aab` automatically.
