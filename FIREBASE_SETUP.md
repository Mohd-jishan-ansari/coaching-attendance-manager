# Firebase Live Setup Guide (Free Spark Plan)

Follow these simple steps (~5–10 minutes) to connect **Coaching Attendance Manager** to Firebase so that:
- Admin can sign in from **any phone/device** and see **all** existing data.
- **Students** can log in with **Institute Code + Login ID + PIN/Password** and send daily attendance **requests**.
- Admin gets **real-time notification bell + red badge + popup alert** as soon as a student requests attendance.
- Attendance is **ONLY** confirmed and saved when Admin taps **Approve**.
- **Zero demo data** — fresh accounts start completely empty.

---

## Step 1: Create Free Firebase Project
1. Open [https://console.firebase.google.com](https://console.firebase.google.com) and sign in with Google.
2. Click **Add project** (e.g. `coaching-attendance-manager`).
3. Leave it on the **Free Spark Plan** (no credit card required).

## Step 2: Register Android App
1. In Firebase Project Overview, click the **Android** icon.
2. Enter **Android package name** EXACTLY:
   ```text
   in.brightpath.coachingattendance
   ```
3. App nickname: `Coaching Attendance Manager`.
4. *(Optional but recommended for future features)* Add your release keystore SHA-1/SHA-256 later if you enable Google Sign-In/Phone Auth.
5. Click **Register app**, then download **`google-services.json`**.
6. Place the downloaded file at:
   ```text
   flutter_app/android/app/google-services.json
   ```
   *(Do NOT commit `google-services.json` to public GitHub repos if you want it private, though Firebase client keys are designed to be secured by Firestore Rules below.)*

## Step 3: Enable Authentication (Email / Password)
1. Left menu → **Build → Authentication → Get started**.
2. Open **Sign-in method** tab → click **Email/Password**.
3. Turn **Enable** ON → **Save**.

## Step 4: Create Cloud Firestore Database
1. Left menu → **Build → Firestore Database → Create database**.
2. Choose **Start in production mode** → pick nearest region (e.g. `asia-south1 (Mumbai)`) → **Enable**.
3. Go to the **Rules** tab, **replace everything** with the contents of [`firestore.rules`](firestore.rules) in this repository, and click **Publish**.

> **Why these rules matter:** Students can read only their own profile, attendance, fees, holidays, and can write ONLY a `pending` attendance request for themselves. Only the Admin UID can confirm/write `attendance/`, `fees/`, `students/`, `batches/`, and `holidays/`.

## Step 5: Rebuild & Run App
Once `flutter_app/android/app/google-services.json` is in place, `android/app/build.gradle.kts` **automatically activates** the Google Services plugin.

```powershell
cd c:\Users\Admin\Documents\Coaching_App\flutter_app
flutter clean
flutter pub get
flutter build apk --release
# Or for Play Store:
flutter build appbundle --release
```

Install `build/app/outputs/flutter-apk/app-release.apk` on your phone (using `adb install -r` so old local SQLite data stays untouched!).

---

## Step 6: First-Time Use & Migrating Old Offline Phone Data
1. Open the app → **Admin / Teacher** tab → tap **"New coaching? Create Institute Account"**.
2. Enter your **Coaching Name**, **Admin Name**, **Email**, and **Password (min 6 chars)**.
3. You automatically get a unique **6-character Institute Code** (shown on your Dashboard & menu).
4. **If your phone already had old offline data:** Open the top-right `⋮` menu → tap **"Import Old Phone Data"**. It safely copies all your old batches, students, attendance, fees, and holidays into Firebase Cloud **without deleting** your local phone copy!

## Step 7: Enable Student Logins
1. Go to **Students** tab → tap **Set Login** on any student card.
2. Enter a simple **Login ID / Phone** (e.g. `9876543210` or `rohan10`) and **Password/PIN** (min 6 chars).
3. Tap **Create Login** (you stay signed in as Admin automatically!).
4. Tap **Login → Share on WhatsApp** to send the **Institute Code + Login ID** to the student.
5. On the student's phone, they open the app → switch to **Student** tab → enter **Institute Code**, **Login ID**, and **Password/PIN**.
6. Student taps **Request Present** (or **Late**).
7. Admin's phone instantly shows a **notification badge + popup alert** → Admin taps **Approve** to confirm and save!

---

## Notes on Free Spark Plan vs Blaze Plan
- **Real-time alerts when app is open** (bell badge + live popup SnackBar) work **100% FREE on Spark plan** with Firestore live streams.
- **Background push notification when the app is completely closed** requires Firebase Cloud Functions + FCM triggers (which require upgrading Firebase to the Blaze pay-as-you-go plan later). You can upgrade seamlessly anytime without changing your database.
- **Remember:** Before uploading to Google Play Store, change any weak test passwords and keep `flutter_app/android/app/upload-keystore.jks` + `key.properties` safely backed up.
