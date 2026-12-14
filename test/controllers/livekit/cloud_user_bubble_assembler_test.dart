import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/livekit/cloud_user_bubble_assembler.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/features/chat/models/chat_message.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';

class FakeChatOverlayNotifier extends ChatOverlayNotifier {
  List<ChatMessage> _messages = [];

  @override
  ChatOverlayData build() => ChatOverlayData(messages: _messages);

  @override
  void updateMessages(List<ChatMessage> messages) {
    _messages = List.from(messages);
    state = state.copyWith(messages: _messages);
  }

  @override
  void addMessage(ChatMessage message, {bool suppressNotification = false}) {
    _messages.add(message);
    state = state.copyWith(messages: List.from(_messages));
  }

  @override
  void ensureSurfaceForLiveKitTurn() {}

  @override
  void onUserTurnStarted() {}

  @override
  void setTyping(bool typing) {}
}

void main() {
  late ProviderContainer container;
  late FakeChatOverlayNotifier fakeOverlay;
  late CloudUserBubbleAssembler assembler;
  final appendedChunks = <String>[];
  var resetAdapterTurnCount = 0;
  var scheduledTypingTimeoutCount = 0;

  setUp(() {
    appendedChunks.clear();
    resetAdapterTurnCount = 0;
    scheduledTypingTimeoutCount = 0;
    fakeOverlay = FakeChatOverlayNotifier();
    container = ProviderContainer(
      overrides: [chatOverlayNotifierProvider.overrideWith(() => fakeOverlay)],
    );

    assembler = CloudUserBubbleAssembler(
      ref: container.read(Provider((ref) => ref)),
      getSessionId: () => 'test-session-123',
      onAppendUserChunk: (text) => appendedChunks.add(text),
      onResetAdapterTurn: () => resetAdapterTurnCount++,
      onScheduleChatTypingTimeout: () => scheduledTypingTimeoutCount++,
    );
  });

  tearDown(() {
    assembler.dispose();
    container.dispose();
  });

  group('buildUserTranscriptMeta', () {
    test('adds streaming key when true', () {
      final meta = buildUserTranscriptMeta(streaming: true);
      expect(meta?[ChatConstants.userTranscriptStreamingKey], isTrue);
    });

    test('removes streaming key when false and preserves existing map', () {
      final base = <String, dynamic>{
        ChatConstants.userTranscriptStreamingKey: true,
        'customKey': 'value',
      };
      final meta = buildUserTranscriptMeta(streaming: false, base: base);
      expect(meta?[ChatConstants.userTranscriptStreamingKey], isNull);
      expect(meta?['customKey'], 'value');
    });
  });

  group('CloudUserBubbleAssembler stream updates and commits', () {
    test('interim stream update sets pending and hybrid transcript', () {
      assembler.onStreamUpdate(cumulativeText: 'Hello');

      expect(assembler.pendingTranscript, 'Hello');
      expect(assembler.hybridCloudUserTranscript, 'Hello');
      expect(assembler.openMessageId, isNull);
    });

    test(
      'flushPending commits pending transcript to overlay and appends chunk',
      () {
        assembler.onStreamUpdate(cumulativeText: 'Hello world');
        assembler.flushPending(reason: 'manual-test');

        expect(assembler.lastCommittedText, 'Hello world');
        expect(assembler.pendingTranscript, '');
        expect(assembler.openMessageId, isNotNull);
        expect(appendedChunks, ['Hello world']);

        final messages = container.read(chatOverlayNotifierProvider).messages;
        expect(messages.length, 1);
        expect(messages.first.content, 'Hello world');
        expect(messages.first.isUser, isTrue);
        expect(messages.first.sessionId, 'test-session-123');
      },
    );

    test('subsequent interim updates grow existing open message bubble', () {
      assembler.onStreamUpdate(cumulativeText: 'Hello');
      assembler.flushPending(reason: 'first');

      final firstId = assembler.openMessageId;

      assembler.onStreamUpdate(cumulativeText: 'Hello world!');
      assembler.flushPending(reason: 'second');

      expect(assembler.openMessageId, firstId);
      final messages = container.read(chatOverlayNotifierProvider).messages;
      expect(messages.length, 1);
      expect(messages.first.content, 'Hello world!');
    });

    test(
      'final stream update flushes immediately without waiting for debounce',
      () {
        assembler.onStreamUpdate(
          cumulativeText: 'Final utterance',
          isFinal: true,
        );

        expect(assembler.lastCommittedText, 'Final utterance');
        expect(appendedChunks, ['Final utterance']);
        final messages = container.read(chatOverlayNotifierProvider).messages;
        expect(messages.length, 1);
        expect(messages.first.content, 'Final utterance');
      },
    );

    test('newBubble = true flushes previous pending chunk as join-gap and starts fresh bubble', () {
      assembler.onStreamUpdate(cumulativeText: 'First sentence');
      // newBubble incoming
      assembler.onStreamUpdate(
        cumulativeText: 'Second sentence',
        newBubble: true,
      );

      expect(appendedChunks, ['First sentence']);
      expect(assembler.pendingTranscript, 'Second sentence');

      assembler.flushPending(reason: 'test');
      expect(appendedChunks, ['First sentence', 'Second sentence']);
      final messages = container.read(chatOverlayNotifierProvider).messages;
      expect(messages.length, 2);
      expect(messages[0].content, 'First sentence');
      expect(messages[1].content, 'Second sentence');
    });
  });

  group('Sealing, unsealing, barge-in, and reset', () {
    test('closeBubble seals bubble and clears streaming flags', () {
      assembler.onStreamUpdate(cumulativeText: 'User query');
      assembler.flushPending(reason: 'test');

      assembler.closeBubble(reason: 'agent speaking');
      expect(assembler.isSealed, isTrue);

      final messages = container.read(chatOverlayNotifierProvider).messages;
      expect(
        messages.first.metadata?[ChatConstants.userTranscriptStreamingKey],
        isNull,
      );
    });

    test('unsealBubble clears sealed flag and resets adapter turn', () {
      assembler.closeBubble(reason: 'agent speaking');
      expect(assembler.isSealed, isTrue);

      assembler.unsealBubble();
      expect(assembler.isSealed, isFalse);
      expect(resetAdapterTurnCount, 1);
      expect(assembler.openMessageId, isNull);
    });

    test('resetForBargeIn resets state and invokes onResetAdapterTurn', () {
      assembler.onStreamUpdate(cumulativeText: 'Interrupted');
      assembler.closeBubble(reason: 'agent speaking');

      assembler.resetForBargeIn();

      expect(assembler.isSealed, isFalse);
      expect(assembler.openMessageId, isNull);
      expect(assembler.pendingTranscript, '');
      expect(assembler.lastCommittedText, '');
      expect(resetAdapterTurnCount, 1);
    });

    test('onHybridUserTurnCommitted seals bubble and flushes pending', () {
      assembler.onStreamUpdate(cumulativeText: 'Committed query');
      assembler.onHybridUserTurnCommitted();

      expect(assembler.isSealed, isTrue);
      expect(assembler.openMessageId, isNull);
      expect(appendedChunks, ['Committed query']);
    });
  });
}
