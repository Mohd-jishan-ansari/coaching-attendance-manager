# Google AdMob Setup Guide

**Coaching Attendance Manager** is already integrated with `google_mobile_ads` using **Google's official Test Ad IDs** so you can test safely without violating AdMob policies.

When you are ready to earn from real ads on Google Play Store, follow these 4 quick steps:

1. **Create AdMob Account & App:**
   - Go to [https://admob.google.com](https://admob.google.com) and sign in.
   - **Apps → Add App → Android** → create your app to get your **AdMob App ID** (`ca-app-pub-xxxxxxxxxxxxxxxx~yyyyyyyyyy`).
   - Create a **Banner** ad unit to get your **Banner Ad Unit ID** (`ca-app-pub-xxxxxxxxxxxxxxxx/zzzzzzzzzz`).

2. **Replace Test App ID in AndroidManifest:**
   Open `flutter_app/android/app/src/main/AndroidManifest.xml` and replace the value of `com.google.android.gms.ads.APPLICATION_ID`:
   ```xml
   <meta-data
       android:name="com.google.android.gms.ads.APPLICATION_ID"
       android:value="YOUR_REAL_ADMOB_APP_ID" />
   ```

3. **Replace Test Banner Unit ID in AdConfig:**
   Open `flutter_app/lib/core/ad_config.dart` and replace `androidBannerUnitId` with your real Banner Ad Unit ID.

4. **Play Store Declarations:**
   - In Google Play Console → **App content → Ads**, select **"Yes, my app contains ads"**.
   - Update your **Data safety** form & **Privacy Policy** to disclose AdMob advertising/device IDs.
   - Rebuild the release bundle (`flutter build appbundle --release`) and upload.

> **Warning:** Never click your own live ads! Keep Test IDs during development and only swap to Real IDs right before building your Play Store release.
