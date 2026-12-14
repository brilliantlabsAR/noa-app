import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/overlay/providers/overlay_prompt_input_provider.dart';
import 'package:noa/services/voice/voice_interaction_coordinator.dart';

final _log = Logger('OverlayVoice');

/// Runs [action] after the current frame — never during build/deactivate.
void _runOverlayTeardownAfterFrame(
  ProviderContainer container,
  void Function(ProviderContainer container) action,
) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    action(container);
  });
}

/// Clears overlay form-fill STT/UI state (grep: `[OverlayVoice]`).
void resetOverlayPromptInput(
  ProviderContainer container, {
  required String reason,
}) {
  _runOverlayTeardownAfterFrame(container, (c) {
    _log.info('[OverlayVoice] reset overlay prompt reason=$reason');
    c.read(overlayPromptInputProvider.notifier).reset();
    clearLegacyGenesisInputChrome(c);
  });
}

/// Stops voice/STT and clears overlay prompt state when the master overlay
/// unmounts or Genesis questionnaire ends.
void teardownUniversalOverlaySession(ProviderContainer container) {
  _runOverlayTeardownAfterFrame(container, _teardownUniversalOverlaySessionNow);
}

void _teardownUniversalOverlaySessionNow(ProviderContainer container) {
  _log.info('[OverlayVoice] teardown universal overlay session');
  container.read(voiceInteractionCoordinatorProvider.notifier).releaseAll();
  container.read(overlayPromptInputProvider.notifier).reset();
  final notifier = container.read(chatOverlayNotifierProvider.notifier);
  notifier.setGenesisVasFormFillActive(false);
  notifier.setGenesisAnswerInputReady(false);
}

/// Legacy flags on [ChatOverlayData]; prefer [overlayPromptInputProvider].
void clearLegacyGenesisInputChrome(ProviderContainer container) {
  final notifier = container.read(chatOverlayNotifierProvider.notifier);
  notifier.setGenesisVasFormFillActive(false);
  notifier.setGenesisAnswerInputReady(false);
}
