part of 'package:noa/widgets/global/navigation_shell.dart';

// Start-up work after sign-in: the Android foreground service, the
// permission consent sheet and the notification permission sync.
extension on _NavigationShellState {
  /// Android FGS — defer until tutorial + location gate are clear and Halo is
  /// linked so typed connectedDevice FGS passes Android 14 validation.
  void _maybeStartAndroidForegroundService() {
    if (!Platform.isAndroid || _foregroundServiceStarted || !mounted) {
      return;
    }
    final appState = ref.read(appStateManagerProvider);
    if (!appState.isLoggedIn) {
      return;
    }
    final btState = ref.read(bluetoothControllerProvider);
    if (btState.connectionState != BluetoothConnectionState.connected ||
        btState.connectedDevice == null) {
      return;
    }
    final deviceName = btState.deviceName.trim().isNotEmpty
        ? btState.deviceName
        : btState.connectedDevice?.device.advName;
    if (deviceName == null || deviceName.trim().isEmpty) {
      return;
    }
    final tutorial = ref.read(noaTutorialProvider);
    if (!tutorial.hydrated) {
      return;
    }
    if (tutorial.isActive) {
      return;
    }
    if (tutorial.completedSteps.isNotEmpty &&
        !tutorial.isFullyDone &&
        !tutorial.hasCompletedPermissionsStep) {
      return;
    }
    final locationGate = ref.read(locationGateProvider);
    if (locationGate.status == LocationGateStatus.unknown ||
        locationGate.blocksApp ||
        locationGate.requesting) {
      return;
    }

    _foregroundServiceStarted = true;
    unawaited(() async {
      await startForegroundService(deviceName: deviceName);
      // If notification was not granted yet, allow a later retry after
      // PermissionService grants it (startForegroundService returns early).
      if (!mounted) {
        return;
      }
      final running = await FlutterForegroundTask.isRunningService;
      if (!running) {
        _foregroundServiceStarted = false;
      }
    }());
  }

  /// Shows the in-app permission consent sheet once per login session when the
  /// user has not completed it and the OS has not already granted everything.
  void _schedulePermissionConsentSheetIfEligible() {
    if (!mounted) {
      return;
    }
    final appState = ref.read(appStateManagerProvider);
    if (!appState.isLoggedIn ||
        appState.userId == null ||
        appState.userId!.isEmpty) {
      return;
    }
    final tutorial = ref.read(noaTutorialProvider);
    if (!tutorial.hydrated) {
      return;
    }
    if (tutorial.isActive) {
      return;
    }
    if (ref.read(
      chatOverlayNotifierProvider.select((s) => s.showingQuestionnaire),
    )) {
      return;
    }
    final profile = ref.read(profileProvider).value;
    if (profile == null) {
      return;
    }
    final consent = ref.read(permissionConsentNotifierProvider);
    if (consent.sheetCompleted) {
      return;
    }
    final uid = appState.userId!;
    if (_permissionConsentEvaluatedForUid == uid) {
      return;
    }
    _permissionConsentEvaluatedForUid = uid;

    final container = ProviderScope.containerOf(context);
    Future.delayed(const Duration(milliseconds: 500), () async {
      if (!mounted) {
        return;
      }
      final a = container.read(appStateManagerProvider);
      if (!a.isLoggedIn || a.userId != uid) {
        _permissionConsentEvaluatedForUid = null;
        return;
      }
      if (container.read(
        chatOverlayNotifierProvider.select((s) => s.showingQuestionnaire),
      )) {
        _permissionConsentEvaluatedForUid = null;
        return;
      }
      await container
          .read(permissionConsentNotifierProvider.notifier)
          .evaluateAndMaybeShow();
    });
  }

  void _maybeSyncNotificationPermissionIfEligible() {
    if (!mounted) {
      return;
    }
    final appState = ref.read(appStateManagerProvider);
    if (!appState.isLoggedIn ||
        appState.userId == null ||
        appState.userId!.isEmpty) {
      return;
    }
    final consent = ref.read(permissionConsentNotifierProvider);
    if (!consent.sheetCompleted || consent.showSheet) {
      return;
    }
    // A new account is asked once the avatar questions are answered and the
    // hatch is under way — "tell me when it's ready" is the reason. Accounts
    // already through setup are asked (or re-synced) as before.
    final profile = ref.read(profileProvider).value;
    if (profile == null) {
      return;
    }
    if (!profile.isUserOnboarded &&
        !OnboardingFlowGates.genesisReadyForHaloAsk(
          profile,
          chat: ref.read(chatOverlayNotifierProvider),
        )) {
      return;
    }
    unawaited(
      ref
          .read(fcmServiceProvider.notifier)
          .synchronizeOsNotificationAuthAndToken(),
    );
  }
}
