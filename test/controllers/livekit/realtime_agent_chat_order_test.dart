import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/livekit/cloud_user_bubble_assembler.dart';
import 'package:noa/controllers/livekit/utterance_assembler.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/chat/models/chat_message.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';

/// Real list logic; only the surface work is left out.
class _ExpandedChatOverlay extends ChatOverlayNotifier {
  @override
  ChatOverlayData build() =>
      const ChatOverlayData(state: ChatOverlayState.expanded);

  @override
  void ensureSurfaceForLiveKitTurn() {}
}

void main() {
  late ProviderContainer container;
  late ChatOverlayNotifier overlay;
  late CloudUserBubbleAssembler assembler;

  setUp(() {
    VasCapability.setRealtimeAgentSession(true);
    container = ProviderContainer(
      overrides: [
        chatOverlayNotifierProvider.overrideWith(_ExpandedChatOverlay.new),
      ],
    );
    overlay = container.read(chatOverlayNotifierProvider.notifier);
    assembler = CloudUserBubbleAssembler(
      ref: container.read(Provider((ref) => ref)),
      getSessionId: () => 'session',
      onAppendUserChunk: (_) {},
    );
  });

  tearDown(() {
    assembler.dispose();
    container.dispose();
    VasCapability.setRealtimeAgentSession(false);
  });

  List<String> rows() => [
    for (final ChatMessage m
        in container.read(chatOverlayNotifierProvider).messages)
      '${m.isUser ? 'user' : 'noa'}: ${m.content}',
  ];

  void streamReply(List<String> updates) {
    overlay.prepareForInboundAgentVoiceReply();
    for (final text in updates) {
      overlay.replaceAgentReplyPlaceholder(text, finalize: false);
    }
  }

  void endReply(String text) {
    overlay.replaceAgentReplyPlaceholder(text);
    assembler.unsealBubble();
  }

  test('words that arrive once Noa took the turn go above the reply', () {
    assembler.closeBubble(reason: 'agent speaking');
    assembler.onStreamUpdate(
      cumulativeText: 'How are you doing?',
      newBubble: true,
    );
    assembler.onStreamUpdate(
      cumulativeText: 'How are you doing?',
      isFinal: true,
    );
    streamReply(["I'm", "I'm doing", "I'm doing great"]);
    expect(rows(), ['user: How are you doing?', "noa: I'm doing great"]);

    endReply("I'm doing great");
    expect(rows(), ['user: How are you doing?', "noa: I'm doing great"]);
  });

  test('two turns in a row keep both replies', () {
    for (final (user, reply) in [('Yoyo', 'Understood.'), ('More', 'Sure')]) {
      assembler.closeBubble(reason: 'agent speaking');
      assembler.onStreamUpdate(cumulativeText: user, newBubble: true);
      streamReply([reply]);
      endReply(reply);
    }
    expect(rows(), [
      'user: Yoyo',
      'noa: Understood.',
      'user: More',
      'noa: Sure',
    ]);
  });

  test('words that arrive after the reply started still go above it', () {
    assembler.closeBubble(reason: 'agent speaking');
    streamReply(['Under']);
    assembler.onStreamUpdate(cumulativeText: 'Yoyo', newBubble: true);
    overlay.replaceAgentReplyPlaceholder('Understood.', finalize: false);
    endReply('Understood.');
    expect(rows(), ['user: Yoyo', 'noa: Understood.']);
  });

  test('a reply with no user message before it stays one bubble', () {
    streamReply(['Hi', 'Hi there', 'Hi there!']);
    expect(rows(), ['noa: Hi there!']);
  });

  test('Hybrid still drops words first heard while Noa has the turn', () {
    VasCapability.setRealtimeAgentSession(false);
    assembler.closeBubble(reason: 'agent speaking');
    assembler.onStreamUpdate(cumulativeText: 'echo', newBubble: true);
    expect(rows(), isEmpty);
  });

  test('two people saying the same words in a note both show', () {
    container.read(isNoteTakingActiveProvider.notifier).state = true;
    overlay.addCapturedSpeechTurn(speakerName: 'Person 1', text: 'Yes.');
    overlay.addCapturedSpeechTurn(speakerName: 'Person 2', text: 'Yes.');
    expect(rows(), ['user: Yes.', 'user: Yes.']);
  });

  test('Hybrid: punctuation that lands after commit is not a second row', () {
    VasCapability.setRealtimeAgentSession(false);
    int? lastId;
    final utterances = UtteranceAssembler(
      onUpdate: (u) {
        assembler.onStreamUpdate(
          cumulativeText: u.text,
          isFinal: u.committed,
          newBubble: u.id != lastId,
        );
        lastId = u.id;
      },
    );
    utterances.onAgentStateChanged('listening');
    utterances.onUserSegment('s1', 'What are you doing');
    assembler.onHybridUserTurnCommitted();
    utterances.onUserTurnCommitted();
    utterances.onUserSegment('s1', 'What are you doing?');
    utterances.onAgentTurnStarted();
    streamReply(["I'm here"]);
    expect(rows(), ['user: What are you doing', "noa: I'm here"]);

    endReply("I'm here");
    expect(rows(), ['user: What are you doing?', "noa: I'm here"]);
  });
}
