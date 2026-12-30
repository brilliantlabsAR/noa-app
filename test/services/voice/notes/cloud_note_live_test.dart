import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/features/chat/models/chat_message.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/services/agent_rpc_client.dart';
import 'package:noa/services/voice/notes/cloud_note_lines.dart';
import 'package:noa/services/voice/notes/cloud_note_live.dart';
import 'package:noa/services/voice/notes/cloud_note_owner_voice.dart';

/// Real note rows; adding and clearing the list skip the map and voice work
/// around it.
class _NoteOverlay extends ChatOverlayNotifier {
  @override
  ChatOverlayData build() =>
      ChatOverlayData(state: ChatOverlayState.expanded, messages: const []);

  @override
  void addMessage(ChatMessage message, {bool suppressNotification = false}) {
    state = state.copyWith(messages: [...state.messages, message]);
  }

  @override
  void clearForNoteTakingTransition() => clearMessages();
}

Map<String, Object?> _line(
  String text, {
  int? speaker,
  int start = 0,
  int end = 1000,
}) => {
  'speaker': speaker == null ? null : 'spk_$speaker',
  'text': text,
  'start_ms': start,
  'end_ms': end,
};

CloudNoteMessage _lines({
  List<Map<String, Object?>> finals = const [],
  List<Map<String, Object?>> interim = const [],
}) => CloudNoteMessage.parse(
  jsonEncode({
    'note_id': 'n',
    'type': 'lines',
    'final': finals,
    'interim': interim,
  }),
)!;

CloudNoteMessage _ended(String reason) => CloudNoteMessage.parse(
  jsonEncode({'note_id': 'n', 'type': 'ended', 'reason': reason}),
)!;

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [chatOverlayNotifierProvider.overrideWith(_NoteOverlay.new)],
    );
    container.listen(chatOverlayNotifierProvider, (_, _) {});
  });
  tearDown(() => container.dispose());

  /// Samples hold their speaker's score, so a clip's mean is its match.
  CloudNote newNote({double threshold = 0.25}) => CloudNote(
    id: 'n',
    overlay: () => container.read(chatOverlayNotifierProvider.notifier),
    voice: CloudNoteOwnerVoice(
      score: (clip) async => clip.reduce((a, b) => a + b) / clip.length,
      threshold: threshold,
    ),
  );

  void speak(CloudNote note, double score, int ms) =>
      note.voice.addSamples(List.filled(ms * 16, score));

  List<ChatMessage> messages() =>
      container.read(chatOverlayNotifierProvider).messages;
  List<String> rows() => [
    for (final m in messages())
      '${m.metadata?[ChatConstants.captureSpeakerKey]}: ${m.content}',
  ];

  group('messages', () {
    test('lines carry speaker number, text and times', () {
      final message = _lines(
        finals: [_line(' Hi. ', speaker: 2, start: 100, end: 900)],
        interim: [_line('Yes'), _line('  ')],
      );
      expect(message.finals.single.speaker, 2);
      expect(message.finals.single.text, 'Hi.');
      expect(message.finals.single.startMs, 100);
      expect(message.finals.single.endMs, 900);
      expect(message.interim.single.speaker, isNull);
      expect(_ended('failed').endedReason, 'failed');
    });

    test('an unknown message is ignored', () {
      expect(CloudNoteMessage.parse('{"note_id":"n","type":"new"}'), isNull);
      expect(CloudNoteMessage.parse('{"type":"lines"}'), isNull);
      expect(CloudNoteMessage.parse('[]'), isNull);
    });
  });

  group('set_attention', () {
    test('asks for live words only while a note is open', () {
      expect(AgentRpcClient.attentionPayload(AgentAttentionState.capturing), {
        'state': 'capturing',
      });
      expect(
        AgentRpcClient.attentionPayload(
          AgentAttentionState.capturing,
          liveNoteId: 'n',
        ),
        {'state': 'capturing', 'live_transcript': true, 'note_id': 'n'},
      );
    });

    test('an older agent that leaves the answer out means no', () {
      const parse = AgentRpcClient.parseLiveTranscript;
      expect(parse('{"state":"capturing","live_transcript":true}'), isTrue);
      expect(parse('{"state":"capturing","live_transcript":false}'), isFalse);
      expect(parse('{"state":"capturing"}'), isFalse);
      expect(parse('ok'), isFalse);
    });
  });

  group('rows', () {
    test('a live row grows, then becomes the final line in place', () {
      final note = newNote()..onGranted('agent-1');
      note.onMessage(_lines(interim: [_line('Shall')]));
      note.onMessage(_lines(interim: [_line('Shall we', speaker: 1)]));
      expect(rows(), ['Person 1: Shall we']);
      expect(
        messages().single.metadata?[ChatConstants.userTranscriptStreamingKey],
        isTrue,
      );

      note.onMessage(
        _lines(
          finals: [_line('Shall we start?', speaker: 1)],
          interim: [_line('Yes', speaker: 2)],
        ),
      );
      expect(rows(), ['Person 1: Shall we start?', 'Person 2: Yes']);
      expect(
        messages().first.metadata?[ChatConstants.userTranscriptStreamingKey],
        isNull,
      );
    });

    test('a live line the agent takes back leaves no row', () {
      final note = newNote()..onGranted('agent-1');
      note.onMessage(
        _lines(interim: [_line('One', speaker: 1), _line('two', speaker: 2)]),
      );
      note.onMessage(_lines(interim: [_line('One two', speaker: 1)]));
      expect(rows(), ['Person 1: One two']);
      note.onMessage(_lines());
      expect(rows(), isEmpty);
    });

    test('the conversation before the note leaves the list', () {
      container
          .read(chatOverlayNotifierProvider.notifier)
          .addMessage(ChatMessage.user(content: 'What time is it?'));
      final note = newNote();
      expect(rows(), hasLength(1));
      note.onGranted('agent-1');
      expect(rows(), isEmpty);
    });

    test('nothing is drawn after the note closed, but words still count', () {
      final note = newNote()..onGranted('agent-1');
      note.close();
      note.onMessage(_lines(finals: [_line('Bye.', speaker: 1)]));
      expect(rows(), isEmpty);
      expect(note.heardWords, completion(isTrue));
    });

    test('a note nobody spoke in is empty', () {
      final note = newNote()..onGranted('agent-1');
      note.close();
      note.onMessage(_ended('completed'));
      expect(note.heardWords, completion(isFalse));
    });

    test('a new agent continues the numbers, the same agent does not', () {
      final note = newNote()..onGranted('agent-1');
      note.onMessage(_lines(finals: [_line('One.', speaker: 1)]));
      note.onGranted('agent-1');
      note.onMessage(_lines(finals: [_line('Two.', speaker: 1)]));
      note.onGranted('agent-2');
      note.onMessage(_lines(finals: [_line('Three.', speaker: 1)]));
      expect(rows(), ['Person 1: One.', 'Person 1: Two.', 'Person 2: Three.']);
    });
  });

  group('You', () {
    test('earlier rows are renamed once the voice matches', () async {
      final note = newNote()..onGranted('agent-1');
      speak(note, 0.1, 3000);
      speak(note, 0.6, 3000);
      note.onMessage(_lines(finals: [_line('Hello.', speaker: 1, end: 3000)]));
      note.onMessage(
        _lines(finals: [_line('Hi.', speaker: 2, start: 3000, end: 4000)]),
      );
      await pumpEventQueue();
      expect(rows(), ['Person 1: Hello.', 'Person 2: Hi.']);

      note.onMessage(
        _lines(
          finals: [_line('All good?', speaker: 2, start: 4000, end: 6000)],
          interim: [_line('And')],
        ),
      );
      await pumpEventQueue();
      expect(rows().take(3), [
        'Person 1: Hello.',
        'You: Hi.',
        'You: All good?',
      ]);
      note.onMessage(_lines(interim: [_line('And you', speaker: 2)]));
      expect(rows().last, 'You: And you');
    });

    test('only the closest voice is You', () async {
      final note = newNote()..onGranted('agent-1');
      speak(note, 0.3, 2000);
      speak(note, 0.7, 2000);
      note.onMessage(_lines(finals: [_line('A', speaker: 1, end: 2000)]));
      await pumpEventQueue();
      expect(rows(), ['You: A']);
      note.onMessage(
        _lines(finals: [_line('B', speaker: 2, start: 2000, end: 4000)]),
      );
      await pumpEventQueue();
      expect(rows(), ['Person 1: A', 'You: B']);
    });

    test('nobody is You without a match or a voiceprint', () async {
      final low = newNote()..onGranted('agent-1');
      speak(low, 0.2, 2000);
      low.onMessage(_lines(finals: [_line('A', speaker: 1, end: 2000)]));
      await pumpEventQueue();
      expect(rows(), ['Person 1: A']);

      final none = CloudNoteOwnerVoice(score: (_) async => null, threshold: 0)
        ..startClock();
      none.addSamples(List.filled(40000, 1));
      expect(await none.addLine(1, 0, 2500), isNull);
    });

    test('the user is found again after the agent restarts', () async {
      final note = newNote()..onGranted('agent-1');
      speak(note, 0.8, 2000);
      note.onMessage(_lines(finals: [_line('A', speaker: 1, end: 2000)]));
      await pumpEventQueue();
      note.onGranted('agent-2');
      speak(note, 0.5, 2000);
      note.onMessage(_lines(finals: [_line('B', speaker: 1, end: 2000)]));
      await pumpEventQueue();
      expect(rows(), ['You: A', 'You: B']);
    });
  });
}
