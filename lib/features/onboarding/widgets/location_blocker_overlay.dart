import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/onboarding/constants/location_permission_copy.dart';
import 'package:noa/features/onboarding/providers/location_gate_provider.dart';
import 'package:noa/features/onboarding/widgets/location_gate_card.dart';

/// Full-screen location card shown when location is denied or services are
/// off. "Not now" hides it; the app keeps running without location.
///
/// First visit: show the in-app card immediately, then fire the OS
/// When-In-Use dialog once the Activity is [AppLifecycleState.resumed].
/// Hiding the card during the auto-prompt left a blank (blue) map when
/// Android dropped the dialog on first login.
/// Re-checks automatically when the app resumes from Settings.
class LocationBlockerOverlay extends ConsumerStatefulWidget {
  const LocationBlockerOverlay({super.key});

  @override
  ConsumerState<LocationBlockerOverlay> createState() =>
      _LocationBlockerOverlayState();
}

class _LocationBlockerOverlayState extends ConsumerState<LocationBlockerOverlay>
    with WidgetsBindingObserver {
  bool _autoOsPromptScheduled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(locationGateProvider.notifier).refresh();
      _tryAutoRequest();
    }
  }

  void _tryAutoRequest() {
    if (!mounted) {
      return;
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return;
    }
    final gate = ref.read(locationGateProvider);
    if (gate.dismissed ||
        gate.status != LocationGateStatus.softAsk ||
        gate.osPromptAttempted ||
        gate.requesting) {
      return;
    }
    ref.read(locationGateProvider.notifier).requestPermission();
  }

  @override
  Widget build(BuildContext context) {
    final gate = ref.watch(locationGateProvider);

    final waitingForFirstOsPrompt =
        gate.status == LocationGateStatus.softAsk && !gate.osPromptAttempted;

    if (waitingForFirstOsPrompt && !gate.requesting) {
      if (!_autoOsPromptScheduled) {
        _autoOsPromptScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _tryAutoRequest();
        });
      }
    } else if (gate.isGranted || gate.osPromptAttempted) {
      _autoOsPromptScheduled = false;
    }

    if (!gate.showsGateUi) {
      return const SizedBox.shrink();
    }

    final isSoft = gate.status == LocationGateStatus.softAsk;
    final serviceOff = !gate.serviceEnabled;

    final title = serviceOff
        ? LocationPermissionCopy.gateServicesOffTitle
        : LocationPermissionCopy.gateTitle;
    final message = serviceOff
        ? LocationPermissionCopy.gateServicesOffMessage
        : (isSoft
              ? LocationPermissionCopy.gateSoftMessage
              : LocationPermissionCopy.gateHardMessage);
    final buttonLabel = isSoft && !serviceOff
        ? LocationPermissionCopy.allowLocation
        : LocationPermissionCopy.openSettings;

    return LocationGateCard(
      title: title,
      message: message,
      buttonLabel: buttonLabel,
      requesting: gate.requesting,
      onPrimaryPressed: () => _onPrimaryPressed(isSoft, serviceOff),
      onCheckAgain: () => ref.read(locationGateProvider.notifier).refresh(),
      onNotNow: () => ref.read(locationGateProvider.notifier).dismiss(),
    );
  }

  void _onPrimaryPressed(bool isSoft, bool serviceOff) {
    final notifier = ref.read(locationGateProvider.notifier);
    if (isSoft && !serviceOff) {
      notifier.requestPermission();
      return;
    }
    notifier.openSystemSettings();
  }
}
