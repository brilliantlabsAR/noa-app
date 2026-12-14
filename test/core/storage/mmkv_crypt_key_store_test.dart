import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/storage/mmkv_crypt_key_store.dart';

void main() {
  test('key is 32 ASCII characters (an AES-256 key for MMKV)', () {
    final key = MmkvCryptKeyStore.generate();
    expect(key.length, MmkvCryptKeyStore.keyLength);
    expect(utf8.encode(key).length, MmkvCryptKeyStore.keyLength);
    expect(key, matches(RegExp(r'^[A-Za-z0-9_-]+$')));
  });

  test('every key is different', () {
    final keys = {for (var i = 0; i < 200; i++) MmkvCryptKeyStore.generate()};
    expect(keys.length, 200);
  });
}
