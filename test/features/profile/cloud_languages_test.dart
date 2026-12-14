import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/profile/providers/cloud_languages_provider.dart';
import 'package:noa/services/agent_rpc_client.dart';

String _list(Map<String, String> languages) => jsonEncode({
  'provider': 'X',
  'model': 'y',
  'languages': [
    for (final e in languages.entries) {'code': e.key, 'name': e.value},
  ],
});

void main() {
  group('cloudLanguagesFromReplies', () {
    test('keeps only languages both lists have, sorted by name', () {
      final stt = _list({'zh': 'Chinese', 'he': 'Hebrew', 'en': 'English'});
      final tts = _list({'en': 'English', 'zh': 'Chinese', 'mt': 'Maltese'});
      expect(cloudLanguagesFromReplies(stt, tts), const [
        CloudLanguage(code: 'zh', name: 'Chinese'),
        CloudLanguage(code: 'en', name: 'English'),
      ]);
    });

    test('a failed or unexpected reply gives no languages', () {
      final good = _list({'en': 'English'});
      expect(cloudLanguagesFromReplies('[RPC] Not connected', good), isEmpty);
      expect(cloudLanguagesFromReplies(good, 'RPC Error: code=1400'), isEmpty);
      expect(cloudLanguagesFromReplies(good, 'not json'), isEmpty);
      expect(cloudLanguagesFromReplies(good, '{"languages": 3}'), isEmpty);
    });
  });

  group('AgentRpcClient.isSetLanguageOk', () {
    test('ok only for status ok', () {
      expect(
        AgentRpcClient.isSetLanguageOk('{"status": "ok", "language": "zh"}'),
        isTrue,
      );
      expect(
        AgentRpcClient.isSetLanguageOk(
          '{"status": "rejected", "reason": "unsupported_language", '
          '"language": "en"}',
        ),
        isFalse,
      );
      expect(AgentRpcClient.isSetLanguageOk('RPC Error: code=1400'), isFalse);
      expect(AgentRpcClient.isSetLanguageOk('[RPC] Not connected'), isFalse);
    });
  });
}
