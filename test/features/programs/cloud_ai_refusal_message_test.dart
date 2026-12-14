import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/simple_program_executor.dart';
import 'package:noa/features/programs/simple/utils/node_result_media.dart';

void main() {
  const node = SimpleNode(id: 'n1', type: 'aiImageEdit', label: 'Make Me');

  group('NodeResultMedia.failureCode', () {
    test('reads top-level errorCode first', () {
      expect(
        NodeResultMedia.failureCode({
          'errorCode': 'avatar_unavailable',
          'metadata': {'code': 'other'},
        }),
        'avatar_unavailable',
      );
    });

    test('falls back to metadata.code', () {
      expect(
        NodeResultMedia.failureCode({
          'metadata': {'code': 'quota_exceeded'},
        }),
        'quota_exceeded',
      );
    });

    test('null when no code or not a map', () {
      expect(NodeResultMedia.failureCode({'error': 'boom'}), isNull);
      expect(NodeResultMedia.failureCode('boom'), isNull);
    });
  });

  group('cloudAiRefusalMessage', () {
    test('avatar_unavailable asks the user to create an avatar', () {
      expect(
        SimpleProgramExecutor.cloudAiRefusalMessage(node, {
          'errorCode': 'avatar_unavailable',
          'error': 'No avatar for user',
        }),
        'Make Me — Create your avatar first.',
      );
    });

    test('other failures keep the server detail', () {
      expect(
        SimpleProgramExecutor.cloudAiRefusalMessage(node, {'error': 'Bad'}),
        'Make Me — Bad',
      );
    });

    test('no detail uses the generic line', () {
      expect(
        SimpleProgramExecutor.cloudAiRefusalMessage(node, {}),
        'Make Me failed. Open the step and try again.',
      );
    });
    test('server internals are not shown, only a short line', () {
      expect(
        SimpleProgramExecutor.cloudAiRefusalMessage(node, {
          'error':
              '15 validation errors for _GenerateContentParameters contents',
        }),
        "Make Me couldn't run this time. Try again in a moment.",
      );
      expect(
        SimpleProgramExecutor.cloudAiRefusalMessage(node, {'error': 'x' * 200}),
        "Make Me couldn't run this time. Try again in a moment.",
      );
    });
  });

  group('stripUnresolvedTemplates', () {
    test('drops the placeholders the resolver left unfilled', () {
      expect(
        SimpleProgramExecutor.stripUnresolvedTemplates(
          'Make it a cartoon {{displayResult}} ',
          {'{{displayResult}}'},
        ),
        'Make it a cartoon',
      );
      expect(
        SimpleProgramExecutor.stripUnresolvedTemplates('a {{x}} b {{y.z}} c', {
          '{{x}}',
          '{{y.z}}',
        }),
        'a b c',
      );
    });

    test('keeps braces that came from a resolved value', () {
      expect(
        SimpleProgramExecutor.stripUnresolvedTemplates(
          'Reply was: Hello {{name}}, welcome {{missing}}',
          {'{{missing}}'},
        ),
        'Reply was: Hello {{name}}, welcome',
      );
    });

    test('keeps indentation and spacing', () {
      const prompt = 'List:\n    - one\n    - two  {{gone}}';
      expect(
        SimpleProgramExecutor.stripUnresolvedTemplates(prompt, {'{{gone}}'}),
        'List:\n    - one\n    - two',
      );
      expect(
        SimpleProgramExecutor.stripUnresolvedTemplates('  keep  me ', {}),
        '  keep  me ',
      );
    });
  });

  group('Noa AI context drops <binary:N> stand-ins', () {
    const strip = SimpleProgramExecutor.withoutBinaryPlaceholdersForTest;

    test('a bytes-only value is dropped', () {
      expect(strip('<binary:48000>'), isNull);
    });

    test('nested bytes go, text stays', () {
      expect(
        strip({
          'audio': '<binary:48000>',
          'text': 'hello',
          'clips': ['<binary:10>', 'note'],
        }),
        {
          'text': 'hello',
          'clips': ['note'],
        },
      );
      expect(strip({'audio': '<binary:1>'}), isNull);
    });

    test('ordinary text that starts with < is kept', () {
      expect(strip('<b>bold</b>'), '<b>bold</b>');
      expect(strip(42), 42);
    });
  });

  group('Noa AI context drops media-named leftovers', () {
    const slim = SimpleProgramExecutor.slimContextForNoaAiForTest;

    test('the Mic result without its recording is not sent as audioBytes', () {
      // Mic → Speech to Text → Noa AI after the recording was skipped: the
      // backend read this map as broken audio ("Invalid audio input").
      final out = slim({
        'audioBytes': {
          'success': true,
          'action': 'start_recording',
          'recordDuration': 8,
          'audioBytes': '<binary:256000>',
        },
        'transcript': {
          'status': 'success',
          'text': 'what is this',
          'provider': 'local',
        },
      });
      expect(out.containsKey('audioBytes'), isFalse);
      expect(out.containsKey('transcript'), isTrue);
    });

    test('every name the backend reads as media is dropped', () {
      final out = slim({
        'image': {'width': 10},
        'imageBytes': {'success': true},
        'imageData': 'x',
        'audio': {'success': true},
        'audioData': 'y',
        'note': 'kept',
      });
      expect(out.keys, ['note']);
    });
  });
}
