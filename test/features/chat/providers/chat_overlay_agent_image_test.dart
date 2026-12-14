import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/features/chat/models/chat_message.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';

/// Real notifier, seeded list, expanded so no surface work runs.
class _SeededChatOverlay extends ChatOverlayNotifier {
  _SeededChatOverlay(this._seed);

  final List<ChatMessage> _seed;

  @override
  ChatOverlayData build() => ChatOverlayData(
    state: ChatOverlayState.expanded,
    messages: List.of(_seed),
  );
}

void main() {
  ProviderContainer containerWith(List<ChatMessage> seed) {
    final container = ProviderContainer(
      overrides: [
        chatOverlayNotifierProvider.overrideWith(
          () => _SeededChatOverlay(seed),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  List<ChatMessage> messages(ProviderContainer c) =>
      c.read(chatOverlayNotifierProvider).messages;

  test('a finished reply is no longer marked streaming', () {
    final c = containerWith([ChatMessage.user(content: 'Show me a line.')]);
    final notifier = c.read(chatOverlayNotifierProvider.notifier);
    notifier.replaceAgentReplyPlaceholder('A line', finalize: false);
    notifier.replaceAgentReplyPlaceholder('A line for you.', finalize: false);
    notifier.replaceAgentReplyPlaceholder('A line for you.');
    final reply = messages(c).last;
    expect(reply.content, 'A line for you.');
    // Its last line is held back while streaming: the flag must go.
    expect(reply.metadata?[ChatConstants.agentReplyStreamingKey], isNull);
  });

  test('image goes under the streaming reply of this turn', () {
    final user = ChatMessage.user(content: 'show me a squirrel');
    final reply = ChatMessage(
      content: 'Here is',
      isUser: false,
      metadata: {ChatConstants.agentReplyStreamingKey: true},
    );
    final c = containerWith([user, reply]);
    final added = c
        .read(chatOverlayNotifierProvider.notifier)
        .addAgentImage(url: 'https://a.com/s.jpg', caption: 'Squirrel');
    expect(added, isNotNull);
    final list = messages(c);
    expect(list.map((m) => m.id).toList()[0], user.id);
    expect(list[1].id, reply.id);
    expect(list[2].isImage, isTrue);
    expect(list[2].imageUrl, 'https://a.com/s.jpg');
    expect(list[2].content, 'Squirrel');
  });

  test('no reply row yet: appended after the user turn', () {
    final user = ChatMessage.user(content: 'map of India');
    final c = containerWith([user]);
    c
        .read(chatOverlayNotifierProvider.notifier)
        .addAgentImage(url: 'https://a.com/india.png');
    final list = messages(c);
    expect(list.length, 2);
    expect(list.last.isImage, isTrue);
    expect(list.last.content, isEmpty);
  });

  test('same url twice in one turn is added once', () {
    final c = containerWith([ChatMessage.user(content: 'hi')]);
    final notifier = c.read(chatOverlayNotifierProvider.notifier);
    expect(notifier.addAgentImage(url: 'https://a.com/x.jpg'), isNotNull);
    expect(notifier.addAgentImage(url: 'https://a.com/x.jpg'), isNull);
    expect(messages(c).where((m) => m.isImage).length, 1);
  });

  test('a reply row added after the image goes above it', () {
    final user = ChatMessage.user(content: 'show me a squirrel');
    final c = containerWith([user]);
    final notifier = c.read(chatOverlayNotifierProvider.notifier);
    notifier.addAgentImage(url: 'https://a.com/s.jpg', caption: 'Squirrel');
    notifier.replaceAgentReplyPlaceholder('A squirrel', finalize: false);
    notifier.replaceAgentReplyPlaceholder('A squirrel with a red tail.');
    final list = messages(c);
    expect(list.length, 3);
    expect(list[1].isImage, isFalse);
    expect(list[1].content, 'A squirrel with a red tail.');
    expect(list[2].isImage, isTrue);
    expect(list[2].content, 'Squirrel');
  });

  test('a pending picture shows once marked ready', () {
    final c = containerWith([ChatMessage.user(content: 'hi')]);
    final notifier = c.read(chatOverlayNotifierProvider.notifier);
    final id = notifier.addAgentImage(
      url: 'https://a.com/s.jpg',
      pending: true,
    );
    expect(messages(c).last.isImagePending, isTrue);
    notifier.markAgentImageReady(id!);
    expect(messages(c).last.isImagePending, isFalse);
    expect(messages(c).last.imageUrl, 'https://a.com/s.jpg');
  });

  test('the picture size shapes the row, and is left out when unknown', () {
    final c = containerWith([ChatMessage.user(content: 'who is she')]);
    final notifier = c.read(chatOverlayNotifierProvider.notifier);
    notifier.addAgentImage(
      url: 'https://a.com/tall.png',
      width: 960,
      height: 1365,
    );
    expect(messages(c).last.imageAspectRatio, closeTo(1365 / 960, 1e-9));
    notifier.addAgentImage(url: 'https://a.com/other.png');
    expect(messages(c).last.imageAspectRatio, isNull);
  });

  test('voice-unavailable hint never marks the image row', () {
    final user = ChatMessage.user(content: 'hi');
    final c = containerWith([user]);
    final notifier = c.read(chatOverlayNotifierProvider.notifier);
    notifier.addAgentImage(url: 'https://a.com/s.jpg', caption: 'Squirrel');
    notifier.markLatestAgentReplyVoiceUnavailable();
    final image = messages(c).last;
    expect(
      image.metadata?[ChatConstants.agentReplyVoiceUnavailableKey],
      isNull,
    );
  });
}
