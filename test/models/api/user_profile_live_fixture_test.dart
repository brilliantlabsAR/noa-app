import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/models/api/user_profile_detail.dart';

/// Optional integration fixture: run `dart run tool/api_probe.dart` with
/// `NOA_API_TOKEN` set to refresh `.api_probe/_api_users_me_.json`.
void main() {
  test('parses saved live GET /api/users/me/ fixture when present', () {
    final file = File('.api_probe/_api_users_me_.json');
    if (!file.existsSync()) {
      return;
    }

    final profile = UserProfileDetail.fromJson(
      jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
    );

    expect(profile.userId, isNotEmpty);
    expect(profile.email, contains('@'));
    expect(profile.resolvedVoice, isNotEmpty);
  });
}
