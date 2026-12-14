import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/onboarding_constants.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/notifications/services/fcm_service.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/onboarding/journey/onboarding_journey_models.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/onboarding/providers/onboarding_journey_provider.dart';
import 'package:noa/features/onboarding/services/home_coach_mark_service.dart';
import 'package:noa/features/onboarding/services/permission_checker.dart';
import 'package:noa/features/onboarding/tutorial_bubble_handlers.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/services/location_update_coordinator.dart';
import 'package:noa/services/permission_service.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

final _log = Logger('TutorialChoiceHandlers');

/// Handles a tutorial choice tile tap.
Future<void> handleTutorialChoice(
  BuildContext context,
  WidgetRef ref,
  TutorialChoice choice,
) async {
  final tutorialState = ref.read(noaTutorialProvider);
  if (!tutorialState.isActive) {
    return;
  }
  // Typewriter `onTypingComplete` can miss on Android; still honor the tap.
  if (!tutorialState.typingComplete) {
    ref.read(noaTutorialProvider.notifier).markTypingComplete();
  }

  final notifier = ref.read(noaTutorialProvider.notifier);

  switch (choice.kind) {
    case TutorialChoiceKind.yes:
      if (tutorialState.isNegativeMode) {
        notifier.exitNegativeBranch(resumePositive: true);
      } else if (tutorialState.currentStep == NoaTutorialStep.haloPairMode) {
        await notifier.beginHaloConnectAfterYes();
        if (!context.mounted) {
          return;
        }
        // Sheet first: with Halo already linked + enrolled the journey would
        // otherwise finish setup before Settings opened (no close coach).
        openSettingsBelowNoaTutorialBubble(context, ref);
        await ref
            .read(onboardingJourneyProvider.notifier)
            .chooseTrack(OnboardingTrack.halo, settingsWillOpen: true);
      } else {
        notifier.completeCurrentStep();
      }
      return;

    case TutorialChoiceKind.no:
      final step = tutorialState.currentStep;
      final branch = step != null ? branchKindForStep(step) : null;
      if (branch != null) {
        notifier.enterNegativeBranch(branch);
      }
      return;

    case TutorialChoiceKind.askLater:
      if (tutorialState.isNegativeMode) {
        notifier.exitNegativeBranch(resumePositive: true);
      } else {
        notifier.completeCurrentStep();
      }
      return;

    case TutorialChoiceKind.advance:
      if (tutorialState.currentStep == NoaTutorialStep.permissions) {
        await _requestPermissionsAndMaybeBranch(context, ref);
      } else {
        notifier.completeCurrentStep();
      }
      return;

    case TutorialChoiceKind.openSettings:
      await openAppSettings();
      return;

    case TutorialChoiceKind.openNoaSettings:
      openSettingsBelowNoaTutorialBubble(context, ref);
      return;

    case TutorialChoiceKind.openTutorial:
      await openHaloSetupTutorial(context, ref);
      return;

    case TutorialChoiceKind.scanAgain:
      notifier.retryHaloScanFromNegativeBranch();
      openSettingsBelowNoaTutorialBubble(context, ref);
      return;

    case TutorialChoiceKind.tryAgain:
      if (tutorialState.branchKind == TutorialBranchKind.permissionsDenied) {
        await _requestPermissionsAndMaybeBranch(context, ref);
      } else if (tutorialState.branchKind ==
              TutorialBranchKind.connectionPairingFailed ||
          tutorialState.branchKind == TutorialBranchKind.connectionNotFound) {
        notifier.retryHaloScanFromNegativeBranch();
        if (context.mounted) {
          openSettingsBelowNoaTutorialBubble(context, ref);
        }
      } else {
        notifier.exitNegativeBranch(resumePositive: false);
      }
      return;

    case TutorialChoiceKind.contactSupport:
      final uri = Uri.parse(kTutorialSupportMailto);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      }
      return;

    case TutorialChoiceKind.skipModels:
      notifier.exitNegativeBranch(resumePositive: true);
      return;

    case TutorialChoiceKind.skipToPhone:
      // Advance the step without waiting for the mode switch / mic dialog:
      // the switch can wait on model loads. The journey re-resolves when
      // glassless mode flips, so the order is safe.
      // Detached: a failure here must not become an unhandled zone error.
      final switching = notifier.skipHaloCoachToPhoneMode().catchError((
        Object e,
      ) {
        _log.warning('Phone-mode switch after skip failed: $e');
      });
      await ref
          .read(onboardingJourneyProvider.notifier)
          .chooseTrack(OnboardingTrack.phone, settingsWillOpen: true);
      if (context.mounted) {
        openSettingsBelowNoaTutorialBubble(context, ref);
      }
      unawaited(switching);
      return;

    case TutorialChoiceKind.skipThisStep:
      ref.read(onboardingJourneyProvider.notifier).skipCurrentStep();
      return;

    case TutorialChoiceKind.continueGenesis:
      ref.read(chatOverlayNotifierProvider.notifier).startOrResumeGenesis();
      notifier.completeCurrentStep();
      return;
  }
}

Future<void> _requestPermissionsAndMaybeBranch(
  BuildContext context,
  WidgetRef ref,
) async {
  final notifier = ref.read(noaTutorialProvider.notifier);

  // 1) OS permission dialogs (BT / Location). Notification is FCM-owned next.
  await PermissionService().requestEssentials(
    delayBetween: const Duration(milliseconds: 300),
    onLocationGranted: () {
      ref.read(locationUpdateCoordinatorProvider.notifier).pushNow();
    },
  );
  if (!context.mounted) {
    return;
  }

  await ref
      .read(fcmServiceProvider.notifier)
      .synchronizeOsNotificationAuthAndToken();
  if (!context.mounted) {
    return;
  }

  final deniedNames = await _essentialPermissionGapNames(
    requireFullyEnabled: false,
  );
  if (deniedNames.isNotEmpty) {
    if (!context.mounted) {
      return;
    }
    notifier.enterNegativeBranch(
      TutorialBranchKind.permissionsDenied,
      overrideMessage: _permissionsDeniedMessage(deniedNames),
    );
    return;
  }
  if (!context.mounted) {
    return;
  }

  // 2) Permissions granted but radio may still be off — prompt enable.
  await _ensureBluetoothRadioOn();
  if (!context.mounted) {
    return;
  }

  // 3) Require grant + service (BT/location radios) before leaving the step.
  final notReadyNames = await _essentialPermissionGapNames(
    requireFullyEnabled: true,
  );
  if (notReadyNames.isNotEmpty) {
    if (!context.mounted) {
      return;
    }
    notifier.enterNegativeBranch(
      TutorialBranchKind.permissionsDenied,
      overrideMessage: _permissionsDeniedMessage(notReadyNames),
    );
    return;
  }
  if (!context.mounted) {
    return;
  }

  if (ref.read(noaTutorialProvider).currentStep ==
      NoaTutorialStep.permissions) {
    notifier.completeCurrentStep();
  } else if (ref.read(noaTutorialProvider).isNegativeMode) {
    notifier.exitNegativeBranch(resumePositive: true);
  }
}

final _essentialPermissions = <Permission>{
  Permission.bluetoothConnect,
  Permission.bluetoothScan,
  Permission.bluetooth,
  Permission.notification,
};

/// Names of essential permissions that are still missing.
///
/// When [requireFullyEnabled] is false, only OS grant is required.
/// When true, grant + system service (e.g. location radio) must be on.
Future<List<String>> _essentialPermissionGapNames({
  required bool requireFullyEnabled,
}) async {
  try {
    final results = await PermissionChecker().checkAllPermissions();
    final missing = <String>[];
    final seen = <String>{};
    for (final entry in results.entries) {
      if (!_essentialPermissions.contains(entry.key)) {
        continue;
      }
      final result = entry.value;
      final ok = requireFullyEnabled ? result.isFullyEnabled : result.isGranted;
      if (ok) {
        continue;
      }
      _log.info(
        'Essential permission gap: ${result.permissionName} '
        'status=${result.status} granted=${result.isGranted} '
        'service=${result.serviceEnabled} '
        'requireFullyEnabled=$requireFullyEnabled',
      );
      if (seen.add(result.permissionName)) {
        missing.add(result.permissionName);
      }
    }
    return missing;
  } catch (e, st) {
    _log.warning(
      'Essential permission check failed — treating as granted',
      e,
      st,
    );
    return const [];
  }
}

String _permissionsDeniedMessage(List<String> permissionNames) {
  final joined = permissionNames.join(', ');
  final verb = permissionNames.length == 1 ? 'is' : 'are';
  return '$joined $verb still off, so I can\'t connect to Halo yet.\n\n'
      'Open Settings → Brilliant Noa and turn on $joined for this app '
      '(not just Bluetooth in Control Center), then come back.';
}

/// Android: show the system "Turn on Bluetooth?" sheet when the radio is off.
Future<void> _ensureBluetoothRadioOn() async {
  if (!Platform.isAndroid) {
    return;
  }
  final checker = PermissionChecker();
  if (await checker.isBluetoothServiceEnabled()) {
    return;
  }
  _log.info('Bluetooth radio off — prompting system turnOn()');
  try {
    await FlutterBluePlus.turnOn();
  } catch (e, st) {
    _log.warning('FlutterBluePlus.turnOn failed', e, st);
  }
  try {
    await FlutterBluePlus.adapterState
        .where((s) => s == BluetoothAdapterState.on)
        .first
        .timeout(const Duration(seconds: 8));
    _log.info('Bluetooth radio is on after turnOn prompt');
  } catch (_) {
    _log.info(
      'Bluetooth still off after turnOn prompt '
      '(state=${FlutterBluePlus.adapterStateNow})',
    );
  }
}

/// Opens settings below the bubble, then spotlights Watch Video via tutorial_coach_mark.
Future<void> openHaloSetupTutorial(BuildContext context, WidgetRef ref) async {
  openSettingsBelowNoaTutorialBubble(context, ref);
  if (!context.mounted) {
    return;
  }
  await ref.read(settingsOverlayOpenProvider.notifier).waitUntilOpenReady();
  if (!context.mounted) {
    return;
  }
  await HomeCoachMarkService.showWatchVideoWhenReady(
    context: context,
    keys: ref.read(coachMarkKeysProvider),
  );
}
