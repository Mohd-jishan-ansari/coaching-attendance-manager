import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../core/ad_config.dart';

class AdService {
  AdService._();

  static bool _initialized = false;
  static bool get isInitialized => _initialized;

  static Future<void> initialize() async {
    if (_initialized || !AdConfig.isSupportedPlatform) return;
    try {
      await MobileAds.instance.initialize();
      _initialized = true;
    } catch (_) {
      _initialized = false;
    }
  }
}
