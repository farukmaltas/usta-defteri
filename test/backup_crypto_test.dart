import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:usta_defteri/backup_crypto.dart';

void main() {
  test('parolalı yedek: doğru parola açar, yanlış parola açamaz', () async {
    final plain = utf8.encode('müşteri verisi — Şükrü Işık 0532');
    final enc = await BackupCrypto.encrypt(plain, 'gizli123');
    expect(BackupCrypto.isEncrypted(enc), isTrue);
    expect(BackupCrypto.isEncrypted(plain), isFalse);
    expect(utf8.decode(await BackupCrypto.decrypt(enc, 'gizli123')), 'müşteri verisi — Şükrü Işık 0532');
    expect(() => BackupCrypto.decrypt(enc, 'yanlis'), throwsA(isA<WrongPasswordException>()));
  });
}
