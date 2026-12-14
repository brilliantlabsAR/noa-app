import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/utils/mini_app_http_guard.dart';

void main() {
  bool public(String ip) =>
      MiniAppHttpGuard.isPublicAddress(InternetAddress(ip));

  test('public addresses are allowed', () {
    expect(public('8.8.8.8'), isTrue);
    expect(public('1.1.1.1'), isTrue);
    expect(public('2606:4700:4700::1111'), isTrue);
  });

  test('this phone, local networks and reserved ranges are blocked', () {
    for (final ip in [
      '127.0.0.1',
      '10.0.0.5',
      '172.16.0.1',
      '172.31.255.255',
      '192.168.1.1',
      '169.254.169.254',
      '100.64.0.1',
      '100.127.255.254',
      '0.0.0.0',
      '224.0.0.1',
      '::1',
      '::',
      'fd00::1',
      'fe80::1',
      '::ffff:192.168.1.1',
    ]) {
      expect(public(ip), isFalse, reason: ip);
    }
  });

  test('neighbours of private ranges stay public', () {
    expect(public('172.15.0.1'), isTrue);
    expect(public('172.32.0.1'), isTrue);
    expect(public('100.63.0.1'), isTrue);
    expect(public('100.128.0.1'), isTrue);
  });
}
