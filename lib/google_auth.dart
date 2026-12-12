import 'package:google_sign_in/google_sign_in.dart';

import 'firebase_options.dart';

bool _initialized = false;

/// Google ile giriş kütüphanesini bir kez başlatır (bulut girişi ve Drive yedeği ortak kullanır).
Future<GoogleSignIn> googleSignIn() async {
  final gs = GoogleSignIn.instance;
  if (!_initialized) {
    await gs.initialize(serverClientId: googleWebClientId);
    _initialized = true;
  }
  return gs;
}
