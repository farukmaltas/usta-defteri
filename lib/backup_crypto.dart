import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Parolalı yedek: zip içeriği AES-256-GCM ile şifrelenir, anahtar paroladan PBKDF2 ile türetilir.
/// Dosya düzeni: "USTADEFTERI-ENC1" (16 bayt) + tuz (16) + nonce (12) + şifreli veri + MAC (16).
class BackupCrypto {
  static final _magic = ascii.encode('USTADEFTERI-ENC1');
  static const iterations = 120000;

  static bool isEncrypted(List<int> bytes) {
    if (bytes.length < _magic.length + 44) return false;
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) return false;
    }
    return true;
  }

  static Future<SecretKey> _key(String password, List<int> salt) =>
      Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: iterations, bits: 256)
          .deriveKeyFromPassword(password: password, nonce: salt);

  static Future<Uint8List> encrypt(List<int> plain, String password) async {
    final rnd = Random.secure();
    final salt = List<int>.generate(16, (_) => rnd.nextInt(256));
    final algo = AesGcm.with256bits();
    final nonce = algo.newNonce();
    final box = await algo.encrypt(plain, secretKey: await _key(password, salt), nonce: nonce);
    final out = BytesBuilder(copy: false)
      ..add(_magic)
      ..add(salt)
      ..add(nonce)
      ..add(box.cipherText)
      ..add(box.mac.bytes);
    return out.toBytes();
  }

  /// Parola yanlışsa [WrongPasswordException] fırlatır.
  static Future<Uint8List> decrypt(List<int> data, String password) async {
    var p = _magic.length;
    final salt = data.sublist(p, p + 16);
    p += 16;
    final nonce = data.sublist(p, p + 12);
    p += 12;
    final cipher = data.sublist(p, data.length - 16);
    final mac = Mac(data.sublist(data.length - 16));
    try {
      final plain = await AesGcm.with256bits()
          .decrypt(SecretBox(cipher, nonce: nonce, mac: mac), secretKey: await _key(password, salt));
      return Uint8List.fromList(plain);
    } on SecretBoxAuthenticationError {
      throw const WrongPasswordException();
    }
  }
}

class WrongPasswordException implements Exception {
  const WrongPasswordException();
  @override
  String toString() => 'Parola yanlış';
}

/// Geri yüklenecek yedek parolalı; parola istenmeli.
class PasswordRequiredException implements Exception {
  const PasswordRequiredException();
  @override
  String toString() => 'Bu yedek parolalı';
}
