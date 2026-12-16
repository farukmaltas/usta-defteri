import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import 'cloud_sync.dart';

/// Ayarlardan çökme raporlarını aç/kapat.
Future<void> setCrashReports(bool on) async {
  if (!CloudSync.instance.ready) return;
  try {
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(on && !kDebugMode);
  } catch (_) {}
}
