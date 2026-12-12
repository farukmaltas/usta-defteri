import 'package:firebase_core/firebase_core.dart';

/// usta-defteri-10a1f Firebase projesinin Android ayarları (google-services.json'dan).
/// Bu değerler gizli değildir; APK içinde zaten bulunur. Güvenlik Firestore kuralları ve App Check ile sağlanır.
class DefaultFirebaseOptions {
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyD176us4hJgcihqDLZB4mbLXLt_g4vjr5g',
    appId: '1:386498579117:android:2808e1ab01adddbb821424',
    messagingSenderId: '386498579117',
    projectId: 'usta-defteri-10a1f',
    storageBucket: 'usta-defteri-10a1f.firebasestorage.app',
  );
}

/// Google ile giriş için web istemci kimliği (google-services.json, client_type 3).
const googleWebClientId = '386498579117-vvh1l1r57jeb6thaeq6crq91ch6c7niu.apps.googleusercontent.com';

/// Elle kurulan test APK'ları için App Check test anahtarı (derlemede --dart-define ile gelir).
/// Boşsa Play Integrity kullanılır (Play Store'dan kurulan sürüm).
const appCheckDebugToken = String.fromEnvironment('APPCHECK_DEBUG_TOKEN');
