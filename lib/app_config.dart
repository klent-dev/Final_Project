import 'package:flutter/foundation.dart' show kIsWeb;

import 'platform/platform.dart';

class AppConfig {
  static String get phpAppBaseUrl {
    if (kIsWeb) return 'http://localhost/Proj_IntelliPlan';
    if (isAndroid) return 'http://10.0.2.2/Proj_IntelliPlan';
    return 'http://localhost/Proj_IntelliPlan';
  }
}
