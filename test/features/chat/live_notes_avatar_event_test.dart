import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/avatar/models/avatar_event.dart';
import 'package:noa/features/chat/models/chat_message.dart';
import 'package:noa/features/chat/models/live_notes_avatar_event.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';

void main() {
  ChatMessage captureRow() => ChatMessage(
    content: 'We should ship on Friday.',
    isUser: true,
    metadata: const {ChatConstants.captureSpeakerKey: 'You'},
  );

  ChatMessage noaRow() => ChatMessage(content: 'Hi Noa', isUser: true);

  test('nothing live → no callout', () {
    final chat = ChatOverlayData(messages: [noaRow()]);
    expect(
      liveTranscriptAvatarEvent(
        chat,
        capturing: false,
        conversationActive: false,
      ),
      isNull,
    );
  });

  test('no callout while the transcript window is open', () {
    final chat = ChatOverlayData(
      state: ChatOverlayState.expanded,
      messages: [captureRow()],
    );
    expect(
      liveTranscriptAvatarEvent(
        chat,
        capturing: true,
        conversationActive: false,
      ),
      isNull,
    );
  });

  test('closed note transcript while capturing → "Live transcripts"', () {
    final chat = ChatOverlayData(messages: [captureRow()]);
    final live = liveTranscriptAvatarEvent(
      chat,
      capturing: true,
      conversationActive: false,
    )!;
    expect(live.kind, AvatarEventKind.liveNotes);
    expect(live.calloutLabel, InteractionConstants.liveTranscriptCallout);
    expect(live.subtitle, InteractionConstants.liveTranscriptSubtitleNote);
  });

  test('an unnamed capture line still counts while capturing', () {
    final chat = ChatOverlayData(
      messages: [
        ChatMessage(
          content: "Yeah, I don't know.",
          isUser: true,
          metadata: const {ChatConstants.captureSpeakerKey: null},
        ),
      ],
    );
    expect(
      liveTranscriptAvatarEvent(
        chat,
        capturing: true,
        conversationActive: false,
      ),
      isNotNull,
    );
  });

  test('a clip still streaming (first clip, nothing committed) counts', () {
    final chat = ChatOverlayData(
      messages: [
        ChatMessage(
          content: 'We should',
          isUser: true,
          metadata: const {ChatConstants.userTranscriptStreamingKey: true},
        ),
      ],
    );
    expect(
      liveTranscriptAvatarEvent(
        chat,
        capturing: true,
        conversationActive: false,
      ),
      isNotNull,
    );
  });

  test('a finished note is not offered again', () {
    final chat = ChatOverlayData(messages: [captureRow()]);
    expect(
      liveTranscriptAvatarEvent(
        chat,
        capturing: false,
        conversationActive: false,
      ),
      isNull,
    );
  });

  test(
    'closed Noa transcript while the session is up → "Live transcripts"',
    () {
      final chat = ChatOverlayData(messages: [noaRow()]);
      final live = liveTranscriptAvatarEvent(
        chat,
        capturing: false,
        conversationActive: true,
      )!;
      expect(live.calloutLabel, InteractionConstants.liveTranscriptCallout);
      expect(
        live.subtitle,
        InteractionConstants.liveTranscriptSubtitleConversation,
      );
    },
  );

  test('a live session with nothing said yet has nothing to reopen', () {
    expect(
      liveTranscriptAvatarEvent(
        const ChatOverlayData(),
        capturing: false,
        conversationActive: true,
      ),
      isNull,
    );
  });

  test('a note being captured wins over the session flag', () {
    final chat = ChatOverlayData(messages: [captureRow()]);
    final live = liveTranscriptAvatarEvent(
      chat,
      capturing: true,
      conversationActive: true,
    )!;
    expect(live.subtitle, InteractionConstants.liveTranscriptSubtitleNote);
  });
}
