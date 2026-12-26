import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

/// Centralized AdMob configuration.
///
/// Currently configured with Google's official Test Ad Unit IDs so testing is
/// 100% policy-safe. Before publishing to Play Store, replace [androidBannerUnitId]
/// with your real Banner Ad Unit ID from https://admob.google.com and update
/// `com.google.android.gms.ads.APPLICATION_ID` in `android/app/src/main/AndroidManifest.xml`.
class AdConfig {
  AdConfig._();

  static const bool adsEnabled = true;

  // Google's official Android Test Banner Ad Unit ID.
  static const String androidBannerUnitId = 'ca-app-pub-3940256099942544/6300978111';

  // Google's official iOS Test Banner Ad Unit ID.
  static const String iosBannerUnitId = 'ca-app-pub-3940256099942544/2934735716';

  static bool get isSupportedPlatform {
    if (kIsWeb || !adsEnabled) return false;
    return Platform.isAndroid || Platform.isIOS;
  }

  static String get bannerAdUnitId {
    if (Platform.isIOS) return iosBannerUnitId;
    return androidBannerUnitId;
  }
}
