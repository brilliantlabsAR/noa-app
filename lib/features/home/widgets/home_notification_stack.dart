import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/home/widgets/attention_pulse_wrapper.dart';
import 'package:noa/features/home/widgets/collapsed_bubble.dart';
import 'package:noa/features/onboarding/providers/first_run_guide_bubble_provider.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/records/notification.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_notification_stack.g.dart';

// ---------------------------------------------------------------------------
// Data types
// ---------------------------------------------------------------------------

enum StackItemType { tutorial, genesis }

class StackItem {
  final StackItemType type;
  final String text;
  final String title;
  final DateTime timestamp;
  final NotificationCategory category;
  final int originalIndex;

  const StackItem({
    required this.type,
    required this.text,
    required this.title,
    required this.timestamp,
    required this.category,
    this.originalIndex = -1,
  });
}

// ---------------------------------------------------------------------------
// Providers
// ---------------------------------------------------------------------------

/// Collapse helper for callers that still invoke [collapse] before opening
/// overlays (Genesis / PvP). The home bubble is chat-only — it does not expand
/// into an inbox list ([ChatOverlayNotifier.expandOverlay] owns chat expand).
@riverpod
class NotificationStackExpanded extends _$NotificationStackExpanded {
  @override
  bool build() => false;

  void expand() {}

  void collapse() => state = false;

  void toggle() {}
}

/// One-shot "attention" pulse token for the chat bubble.
class NotificationStackAttentionController extends Notifier<int> {
  @override
  int build() => 0;

  void trigger() => state = state + 1;
}

final notificationStackAttentionProvider =
    NotifierProvider<NotificationStackAttentionController, int>(
      NotificationStackAttentionController.new,
    );

/// Item shown in the collapsed home bubble (tutorial or genesis).
@riverpod
StackItem? collapsedBubbleDisplayItem(Ref ref) {
  final items = ref.watch(notificationStackItemsProvider);
  if (items.isEmpty) {
    return null;
  }

  final tutorial = items
      .where((i) => i.type == StackItemType.tutorial)
      .firstOrNull;
  if (tutorial != null) {
    return tutorial;
  }

  final genesis = items
      .where((i) => i.type == StackItemType.genesis)
      .firstOrNull;
  return genesis;
}

/// Pre-computed stack items for the collapsed chat / onboarding bubble.
@riverpod
List<StackItem> notificationStackItems(Ref ref) {
  final now = DateTime.now();

  final tutorialState = ref.watch(noaTutorialProvider);
  final profileOnboarded = ref.watch(
    profileProvider.select((p) => p.value?.isUserOnboarded ?? false),
  );
  final isTutorialActive = tutorialState.isActive && !profileOnboarded;

  final v3State = ref.watch(
    chatOverlayNotifierProvider.select((d) => d.v3State),
  );
  final profile = ref.watch(profileProvider).value;
  final genesisState = profile != null
      ? GenesisV3State.fromString(profile.resolvedGenesisStateString)
      : v3State;
  final genesisOnboardingStep = profile?.resolvedGenesisOnboardingStep ?? 0;

  final List<StackItem> items = [];

  if (isTutorialActive && tutorialState.currentMessage != null) {
    items.add(
      StackItem(
        type: StackItemType.tutorial,
        text: tutorialState.currentMessage!,
        title: 'Noa',
        timestamp: now.add(const Duration(seconds: 2)),
        category: NotificationCategory.assistant,
        originalIndex: -3,
      ),
    );
  }

  final walkthroughFlow = ref.watch(
    postTabWalkthroughProvider.select((s) => s.flow),
  );
  String genesisCardText(GenesisV3State s) {
    if (s == GenesisV3State.notStarted) {
      return 'A spark waits within you. Tap to awaken your origin.';
    }
    return 'Your story is unfolding… each choice shapes what you become. Continue.';
  }

  // Suppress while any tour is up (Genesis opens with its own intro after
  // the tours) and while an older-order account is still in setup. After step 4,
  // backend moves to ready_to_hatch / hatched — user continues via hatch
  // inbox only.
  final setupDone = profileOnboarded || tutorialState.isFullyDone;
  // Genesis runs before setup once the tours are done; an account already in
  // setup (older order) finishes setup first.
  final toursDone = ref.watch(
    postTabWalkthroughProvider.select((s) => s.isPreHatchTourComplete),
  );
  final genesisTurn =
      setupDone || (!tutorialState.hasStartedSetup && toursDone);
  final showGenesis =
      genesisTurn &&
      !isTutorialActive &&
      walkthroughFlow == PostTabInviteFlow.idle &&
      !(profile?.isGenesisCompleted ?? false) &&
      genesisOnboardingStep < GenesisV3Steps.nameStep &&
      (genesisState == GenesisV3State.notStarted ||
          genesisState == GenesisV3State.answering);

  if (showGenesis) {
    items.add(
      StackItem(
        type: StackItemType.genesis,
        text: genesisCardText(genesisState),
        title: 'Onboarding',
        timestamp: now.add(const Duration(seconds: 1)),
        category: NotificationCategory.assistant,
        originalIndex: -2,
      ),
    );
  }

  items.sort((a, b) {
    if (a.type == StackItemType.tutorial) {
      return -1;
    }
    if (b.type == StackItemType.tutorial) {
      return 1;
    }

    if (a.type == StackItemType.genesis) {
      return -1;
    }
    if (b.type == StackItemType.genesis) {
      return 1;
    }

    return b.timestamp.compareTo(a.timestamp);
  });

  return items;
}

// ---------------------------------------------------------------------------
// Main widget (thin orchestrator)
// ---------------------------------------------------------------------------

/// Collapsed chat / onboarding bubble on the home map.
class HomeNotificationStack extends ConsumerStatefulWidget {
  const HomeNotificationStack({super.key});

  @override
  ConsumerState<HomeNotificationStack> createState() =>
      _HomeNotificationStackState();
}

class _HomeNotificationStackState extends ConsumerState<HomeNotificationStack> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final chatState = ref.read(chatOverlayNotifierProvider);
      if (!chatState.pendingGenesisCheck &&
          chatState.v3State == GenesisV3State.notStarted) {
        ref.read(chatOverlayNotifierProvider.notifier).prefetchGenesisStatus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasItems = ref.watch(
      collapsedBubbleDisplayItemProvider.select((v) => v != null),
    );
    // The first-run guide is not a stack item: after setup and naming the
    // stack is empty, so without this the guide's bubble never built (10-05).
    final hasGuide = ref.watch(
      firstRunGuideBubbleProvider.select((g) => g != null),
    );

    if (!hasItems && !hasGuide) {
      return const SizedBox.shrink();
    }

    // Local: keep the Noa bubble visible even while Attributes is open.
    return const AttentionPulseWrapper(
      key: ValueKey('collapsed_chat_bubble'),
      child: CollapsedBubble(),
    );
  }
}
