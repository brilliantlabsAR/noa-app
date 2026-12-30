import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/router/router_config.dart' as app_router;
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/billing/models/noa_entitlement.dart';
import 'package:noa/features/billing/providers/app_store_billing_provider.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/services/agent_rpc_client.dart';
import 'package:noa/services/vision_language_service.dart';
import 'package:noa/services/voice/captured_speech_publisher.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';
import 'package:noa/services/voice/notes/cloud_note_live.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noa/widgets/subscription_limit_dialog.dart';
import 'package:overlay_support/overlay_support.dart';

class _Overlay extends ChatOverlayNotifier {
  @override
  ChatOverlayData build() =>
      const ChatOverlayData(state: ChatOverlayState.expanded, messages: []);

  @override
  void clearForNoteTakingTransition() {}
}

/// Grants every live note at once.
class _Rpc extends AgentRpcClient {
  String? noteId;
  bool cleared = false;

  @override
  Future<void> startLiveNote(
    String noteId, {
    required void Function(String noteId, {required bool granted}) onReply,
  }) async {
    this.noteId = noteId;
    onReply(noteId, granted: true);
  }

  @override
  void clearLiveNote() => cleared = true;

  @override
  Future<void> resendCapturing() async {}
}

class _Display extends DisplayController {
  int idleShown = 0;

  @override
  Future<void> showNoteTakingCapturing() async {}

  @override
  Future<void> showUntriggeredListening() async {
    idleShown++;
  }
}

class _Vision extends VisionLanguageService {
  @override
  VisionLanguageSnapshot build() => const VisionLanguageSnapshot();

  @override
  void preemptForVoice(String reason) {}
}

class _LiveKit extends LiveKitController {
  @override
  LiveKitState build() =>
      const LiveKitState(sessionPhase: SessionPhase.capturing);

  @override
  Future<void> flushUserAudioReliable({String reason = 'attention'}) async {}
}

class _Publisher extends Fake implements CapturedSpeechPublisher {
  @override
  bool get isLiveNoteActive => false;

  @override
  void retryNotesModelIfFailed() {}
}

void main() {
  late ProviderContainer container;
  late _Rpc rpc;
  late _Display display;
  late NoaEntitlement? plan;

  setUp(() {
    rpc = _Rpc();
    display = _Display();
    plan = NoaEntitlement.fromJson(const {'plan': 'free'});
    debugNoaPaywallEnabledOverride = true;
    container = ProviderContainer(
      overrides: [
        chatOverlayNotifierProvider.overrideWith(_Overlay.new),
        agentRpcClientProvider.overrideWith(() => rpc),
        displayControllerProvider.overrideWith(() => display),
        visionLanguageServiceProvider.overrideWith(_Vision.new),
        liveKitControllerProvider.overrideWith(_LiveKit.new),
        glasslessModeNotifierProvider.overrideWithBuild((_, _) => true),
        voiceActivityServiceProvider.overrideWithBuild(
          (_, _) =>
              const VoiceActivityState(phase: VoiceActivityPhase.listening),
        ),
        noaEntitlementNotifierProvider.overrideWithBuild((_, _) => plan),
        capturedSpeechPublisherProvider.overrideWithValue(_Publisher()),
      ],
    );
  });
  tearDown(() {
    debugNoaPaywallEnabledOverride = null;
    VasCapability.setRealtimeAgentSession(false);
    container.dispose();
  });

  String ended(String reason) =>
      jsonEncode({'note_id': rpc.noteId, 'type': 'ended', 'reason': reason});

  void openNote() {
    container.read(isNoteTakingActiveProvider.notifier).state = true;
    container.read(cloudNoteLiveProvider).begin();
  }

  Future<void> pumpApp(WidgetTester tester) => tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: OverlaySupport.global(
        child: MaterialApp(
          navigatorKey: app_router.RouterConfig.rootNavigatorKey,
          home: const SizedBox(),
        ),
      ),
    ),
  );

  /// Lets the banner close and its timers end.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  }

  testWidgets('only a spent limit asks for the open note to end', (
    tester,
  ) async {
    await pumpApp(tester);
    final live = container.read(cloudNoteLiveProvider);
    openNote();
    expect(live.onMessage(ended('quota_exceeded')), isTrue);
    openNote();
    expect(live.onMessage(ended('completed')), isFalse);
    openNote();
    expect(live.onMessage(ended('failed')), isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('still being recorded'), findsOneWidget);
    await settle(tester);
  });

  testWidgets('a limit reported after the note closed ends nothing', (
    tester,
  ) async {
    await pumpApp(tester);
    openNote();
    final live = container.read(cloudNoteLiveProvider);
    unawaited(live.finish(tellAgent: true));
    expect(live.onMessage(ended('quota_exceeded')), isFalse);
    await settle(tester);
  });

  testWidgets('the limit ends the note once, though it is reported twice', (
    tester,
  ) async {
    await pumpApp(tester);
    openNote();
    final vas = container.read(voiceActivityServiceProvider.notifier);
    final first = vas.endNoteForDailyLimit();
    // Before any wait, so no more audio is sent as part of the note.
    expect(container.read(isNoteTakingActiveProvider), isFalse);
    expect(rpc.cleared, isTrue);
    await vas.endNoteForDailyLimit();
    await first;
    expect(display.idleShown, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Daily limit reached'), findsOneWidget);
    await settle(tester);
  });

  Future<void> startNote() async {
    await container.read(noaEntitlementNotifierProvider.future);
    await container
        .read(voiceActivityServiceProvider.notifier)
        .startNoteTakingFromButton(reason: 'test');
  }

  /// The limit dialog's words.
  Future<String> dialogText(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    final content = tester
        .widget<AlertDialog>(find.byType(AlertDialog))
        .content;
    expect(tester.takeException(), isNull);
    return (content! as Text).data!;
  }

  bool noteOpen() => container.read(isNoteTakingActiveProvider);

  testWidgets('a free note ends at 10 minutes and says why', (tester) async {
    await pumpApp(tester);
    await startNote();
    await tester.pump(kFreeNoteMaxLength - const Duration(seconds: 1));
    expect(noteOpen(), isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(noteOpen(), isFalse);
    expect(
      await dialogText(tester),
      endsWith('Subscribe for longer notes and more usage.'),
    );
    expect(find.text('See plans'), findsOneWidget);
    await settle(tester);
  });

  testWidgets('a new note gets its own 10 minutes', (tester) async {
    await pumpApp(tester);
    await startNote();
    await tester.pump(const Duration(minutes: 9));
    await container
        .read(voiceActivityServiceProvider.notifier)
        .finishNoteTakingFromButton();
    await startNote();
    await tester.pump(const Duration(minutes: 9));
    expect(noteOpen(), isTrue);
    await tester.pump(const Duration(minutes: 1));
    expect(noteOpen(), isFalse);
    await settle(tester);
  });

  for (final open in ['plus', 'max', 'unknown', 'own key']) {
    testWidgets('no length limit: $open', (tester) async {
      if (open == 'unknown') {
        plan = null;
      } else if (open == 'own key') {
        VasCapability.setRealtimeAgentSession(true);
      } else {
        plan = NoaEntitlement.fromJson({'plan': open});
      }
      await pumpApp(tester);
      await startNote();
      await tester.pump(const Duration(minutes: 30));
      expect(noteOpen(), isTrue);
      await container
          .read(voiceActivityServiceProvider.notifier)
          .finishNoteTakingFromButton();
      await settle(tester);
    });
  }

  testWidgets('the daily limit tells a free account what plans add', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    await container.read(noaEntitlementNotifierProvider.future);

    unawaited(showSubscriptionLimitDialog());
    expect(await dialogText(tester), endsWith('Subscribe for more usage.'));
    await tester.tap(find.text('Dismiss'));
    await settle(tester);

    // Android shows plans but sells none: no call to buy.
    debugNoaPaywallEnabledOverride = false;
    unawaited(showSubscriptionLimitDialog());
    expect(
      await dialogText(tester),
      endsWith('Noa Plus and Noa Pro include more usage.'),
    );
    await tester.tap(find.text('Dismiss'));
    await settle(tester);
  });

  testWidgets('a paid account is not told to subscribe', (tester) async {
    plan = NoaEntitlement.fromJson(const {'plan': 'plus'});
    await pumpApp(tester);
    await container.read(noaEntitlementNotifierProvider.future);
    unawaited(showSubscriptionLimitDialog());
    final text = await dialogText(tester);
    expect(text, isNot(contains('Subscribe')));
    expect(text, isNot(contains('Noa Plus')));
    await tester.tap(find.text('Dismiss'));
    await settle(tester);
  });

  testWidgets('without a note the limit changes nothing', (tester) async {
    await pumpApp(tester);
    await container
        .read(voiceActivityServiceProvider.notifier)
        .endNoteForDailyLimit();
    expect(display.idleShown, 0);
    await settle(tester);
  });
}
