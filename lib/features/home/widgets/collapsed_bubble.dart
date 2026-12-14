import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/app_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/chat/widgets/floating_chat_bubble.dart';
import 'package:noa/widgets/encounter_cinematic_text.dart';
import 'package:noa/features/home/widgets/home_notification_stack.dart';
import 'package:noa/features/onboarding/providers/first_run_guide_bubble_provider.dart';
import 'package:noa/features/onboarding/providers/first_run_guide_provider.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/onboarding/tutorial_bubble_handlers.dart';
import 'package:noa/features/onboarding/tutorial_choice_handlers.dart';
import 'package:noa/features/onboarding/widgets/tutorial_choice_stack.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:logging/logging.dart';

/// The collapsed speech bubble at the top of the home page.
///
/// During the tutorial:
/// - Shows the tutorial message with a cinematic typewriter effect.
/// - Choice tiles live inside the same bubble (not a separate card).
/// - Tap advances tap-only steps after typing completes.
///
/// After the tutorial:
/// - Chat-only preview; tap/swipe-down expands when there is a transcript.
class CollapsedBubble extends ConsumerWidget {
  const CollapsedBubble({super.key});

  static final _log = Logger('CollapsedBubble');

  static const double _baseFontSize = 12;
  static const int _collapsedMaxLines = 2;
  static const double _collapsedTitleBodyGap = 6;
  static const double _collapsedVerticalPadding = 14;
  static const double _collapsedHorizontalPadding = 24;

  static double collapsedFontSize(BuildContext context) {
    return AppConstants.getResponsiveFontSize(_baseFontSize, context);
  }

  static double collapsedBubbleMinHeight(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final fontSize = collapsedFontSize(context);
    final scaledFontSize = scaler.scale(fontSize);
    const lineHeight = AppConstants.lineHeightTight;
    final titleBlockHeight = scaledFontSize * lineHeight;
    final bodyBlockHeight = scaledFontSize * lineHeight * _collapsedMaxLines;
    return titleBlockHeight +
        _collapsedTitleBodyGap +
        bodyBlockHeight +
        (_collapsedVerticalPadding * 2);
  }

  static double collapsedStackMaxHeight(BuildContext context) {
    return collapsedBubbleMinHeight(context) + 28;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tutorialState = ref.watch(noaTutorialProvider);
    final isTutorialActive = tutorialState.isActive;

    if (isTutorialActive) {
      return _buildTutorialBubble(context, ref, tutorialState);
    }
    final guide = ref.watch(firstRunGuideBubbleProvider);
    if (guide != null) {
      return _buildFirstRunGuideBubble(context, ref, guide);
    }
    return _buildNormalBubble(context, ref);
  }

  /// First-run guide (talk to Noa, voice note, hatch wait, meet an NPC).
  /// Same look as the tutorial bubble; "Next" only after the dwell timeout.
  Widget _buildFirstRunGuideBubble(
    BuildContext context,
    WidgetRef ref,
    FirstRunGuideBubble guide,
  ) {
    final screenWidth = MediaQuery.of(context).size.width;
    // "Open Settings" is only a way back in — hide it while the sheet is up.
    final showOpenSettings =
        guide.openSettings && !ref.watch(settingsOverlayOpenProvider);
    final hasChoices = guide.offerNext || showOpenSettings;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: screenWidth * 0.85,
            minWidth: 100,
          ),
          child: IntrinsicWidth(
            child: FloatingChatBubble(
              message: guide.message,
              messageCount: 0,
              height: null,
              minHeight: 0,
              wrapIntrinsicHeight: false,
              onTap: () {},
              isOpen: true,
              maxLines: null,
              fontSize: AppConstants.getResponsiveFontSize(12, context),
              showBadge: false,
              showTail: false,
              absorbPointerHits: !hasChoices,
              customMessageBuilder: (style) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  EncounterCinematicText(
                    key: ValueKey('first_run_guide_${guide.message}'),
                    text: guide.message,
                    style: style,
                    holdAfterTyping: const Duration(milliseconds: 500),
                  ),
                  if (hasChoices) ...[
                    const SizedBox(height: 12),
                    TutorialChoiceStack(
                      choices: [
                        if (showOpenSettings) kOpenNoaSettingsChoice,
                        if (guide.offerNext)
                          TutorialChoice(
                            label: guide.nextLabel,
                            kind: TutorialChoiceKind.advance,
                            primary: true,
                          ),
                      ],
                      enabled: true,
                      onChoice: (choice) {
                        if (choice.kind == TutorialChoiceKind.openNoaSettings) {
                          openSettingsBelowNoaTutorialBubble(context, ref);
                          return;
                        }
                        ref.read(firstRunGuideProvider.notifier).next();
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTutorialBubble(
    BuildContext context,
    WidgetRef ref,
    NoaTutorialState tutorialState,
  ) {
    final message = tutorialState.currentMessage ?? '';
    final screenWidth = MediaQuery.of(context).size.width;
    // "Open Settings" is only a way back in — hide it while the sheet is up.
    final settingsOpen = ref.watch(settingsOverlayOpenProvider);
    final choices = tutorialState.currentChoices
        .where(
          (c) =>
              !(settingsOpen && c.kind == TutorialChoiceKind.openNoaSettings),
        )
        .toList(growable: false);
    final hasChoices = choices.isNotEmpty;
    // Always paint Yes / Phone tiles on choice steps. Waiting on
    // `typingComplete` stranded Android (hybrid) when the typewriter
    // callback never fired — full text, no buttons.
    final showChoices = hasChoices;
    final canTapBubble =
        tutorialState.typingComplete &&
        tutorialState.currentAction != StepAction.auto &&
        tutorialState.currentAction != StepAction.bleWait &&
        tutorialState.currentAction != StepAction.modelWait &&
        (!hasChoices ||
            tutorialState.currentStep == NoaTutorialStep.permissions);

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: screenWidth * 0.85,
            minWidth: 100,
          ),
          child: IntrinsicWidth(
            child: FloatingChatBubble(
              message: message,
              messageCount: 0,
              height: null,
              minHeight: 0,
              wrapIntrinsicHeight: false,
              onTap: canTapBubble
                  ? () => unawaited(handleNoaTutorialBubbleTap(context, ref))
                  : () {},
              isOpen: true,
              maxLines: null,
              fontSize: AppConstants.getResponsiveFontSize(12, context),
              showBadge: false,
              showTail: false,
              absorbPointerHits: !hasChoices,
              customMessageBuilder: (style) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  EncounterCinematicText(
                    key: ValueKey(
                      '${tutorialState.currentStep}_'
                      '${tutorialState.uiMode}_'
                      '${tutorialState.negativeBranchEpochValue}_'
                      '$message',
                    ),
                    text: message,
                    style: style,
                    holdAfterTyping: const Duration(milliseconds: 500),
                    onTypingComplete: () {
                      ref
                          .read(noaTutorialProvider.notifier)
                          .markTypingComplete();
                    },
                  ),
                  if (showChoices) ...[
                    const SizedBox(height: 12),
                    TutorialChoiceStack(
                      choices: choices,
                      enabled: true,
                      onChoice: (choice) {
                        unawaited(handleTutorialChoice(context, ref, choice));
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNormalBubble(BuildContext context, WidgetRef ref) {
    final item = ref.watch(collapsedBubbleDisplayItemProvider);

    if (item == null) {
      return const SizedBox.shrink();
    }

    final displayText = item.text.isNotEmpty
        ? '${item.title}\n${item.text}'
        : item.title;

    final screenWidth = MediaQuery.of(context).size.width;
    final collapsedFontSize = CollapsedBubble.collapsedFontSize(context);
    final chatExpanded = ref.watch(
      chatOverlayNotifierProvider.select(
        (s) =>
            s.state == ChatOverlayState.expanded ||
            s.state == ChatOverlayState.transitioning,
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: screenWidth * 0.80,
            minWidth: 100,
          ),
          child: IntrinsicWidth(
            child: FloatingChatBubble(
              message: displayText,
              messageCount: 0,
              minHeight: CollapsedBubble.collapsedBubbleMinHeight(context),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: CollapsedBubble._collapsedHorizontalPadding,
                vertical: CollapsedBubble._collapsedVerticalPadding,
              ),
              onTap: () =>
                  unawaited(_onBubbleTap(context, ref, item, chatExpanded)),
              isOpen: chatExpanded,
              maxLines: CollapsedBubble._collapsedMaxLines,
              fontSize: collapsedFontSize,
              showBadge: false,
              showTail: false,
              customMessageBuilder: (style) => _CollapsedNotificationContent(
                title: item.title,
                body: item.text,
                textColor: style.color ?? AppColors.textPrimary(context),
                fontSize: collapsedFontSize,
                maxBodyLines: CollapsedBubble._collapsedMaxLines,
                titleBodyGap: CollapsedBubble._collapsedTitleBodyGap,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _onBubbleTap(
    BuildContext context,
    WidgetRef ref,
    StackItem item,
    bool chatExpanded,
  ) async {
    switch (item.type) {
      case StackItemType.genesis:
        try {
          await ref
              .read(chatOverlayNotifierProvider.notifier)
              .startOrResumeGenesis();
        } catch (e) {
          _log.warning('[CollapsedBubble] Error resuming genesis: $e');
        }
        return;
      case StackItemType.tutorial:
        await handleNoaTutorialBubbleTap(context, ref);
        return;
    }
  }
}

class _CollapsedNotificationContent extends StatelessWidget {
  const _CollapsedNotificationContent({
    required this.title,
    required this.body,
    required this.textColor,
    required this.fontSize,
    required this.maxBodyLines,
    required this.titleBodyGap,
  });

  final String title;
  final String body;
  final Color textColor;
  final double fontSize;
  final int maxBodyLines;
  final double titleBodyGap;

  @override
  Widget build(BuildContext context) {
    final hasBody = body.trim().isNotEmpty;
    final bodyStyle = AppTypography.body(
      context,
      fontSize: fontSize,
      fontWeight: FontWeight.w400,
      color: textColor,
    ).copyWith(height: AppConstants.lineHeightTight);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.statLabel(
            context,
            fontSize: fontSize,
            color: textColor,
          ),
        ),
        if (hasBody) ...[
          SizedBox(height: titleBodyGap),
          Text(
            body,
            maxLines: maxBodyLines,
            overflow: TextOverflow.ellipsis,
            style: bodyStyle,
            strutStyle: StrutStyle(
              fontSize: fontSize,
              height: AppConstants.lineHeightTight,
              forceStrutHeight: true,
            ),
          ),
        ],
      ],
    );
  }
}
