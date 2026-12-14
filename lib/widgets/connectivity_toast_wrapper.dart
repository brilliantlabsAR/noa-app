import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/utils/on_device_ai_capability.dart';
import 'package:noa/features/programs/providers/programs_catalog_loader.dart';
import 'package:noa/services/connectivity_monitoring_service.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// A wrapper widget that listens to connectivity changes globally
/// and shows toasts only when the user is logged in.
class ConnectivityToastWrapper extends ConsumerStatefulWidget {
  final Widget child;

  const ConnectivityToastWrapper({super.key, required this.child});

  @override
  ConsumerState<ConnectivityToastWrapper> createState() =>
      _ConnectivityToastWrapperState();
}

class _ConnectivityToastWrapperState
    extends ConsumerState<ConnectivityToastWrapper> {
  // Flag to ensure we only show "Back online" if we previously showed an offline error
  // This prevents the "Back online" toast from appearing on app launch when already connected
  bool _hasShownOfflineError = false;
  // Flag to prevent double-checks
  bool _initialCheckDone = false;

  @override
  void initState() {
    super.initState();

    // Check initial state after first frame to ensure context is valid for SnackBar
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _checkInitialConnectivity();
      if (Platform.isAndroid) {
        OnDeviceAiCapability.showNetworkProbeToastIfNeeded();
      }
    });
  }

  void _checkInitialConnectivity() {
    if (_initialCheckDone) {
      return;
    }
    _initialCheckDone = true;

    // Check raw async state to avoid triggering on "loading" state (which defaults to false)
    final connectivityState = ref.read(connectivityStateProvider);
    if (connectivityState.isLoading) {
      return;
    }

    final isConnected = ref.read(isConnectedProvider);
    final isLoggedIn = ref.read(appStateManagerProvider).isLoggedIn;

    // Global requirement: Show Red toast on launch if offline AND logged in
    if (!isConnected && isLoggedIn) {
      _hasShownOfflineError = true;
      LocalNotification.showError(
        "No internet connection",
        duration: const Duration(seconds: 2),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Listen to connectivity changes
    ref.listen<bool>(isConnectedProvider, (previous, next) {
      if (!ref.read(appStateManagerProvider).isLoggedIn) {
        return;
      }

      if (previous == true && next == false) {
        // Lost connection
        _hasShownOfflineError = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          LocalNotification.showError(
            "No internet connection",
            duration: const Duration(seconds: 2),
          );
        });
      } else if (previous == false && next == true) {
        // Regained connection
        // Only show "Back online" if we previously showed an offline error
        if (_hasShownOfflineError) {
          _hasShownOfflineError = false;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            LocalNotification.showSuccess(
              "Back online",
              duration: const Duration(seconds: 2),
            );
          });

          ref.read(appStateManagerProvider.notifier).refreshUser();

          // Force refresh of key data providers to satisfy "page reload" requirement
          ref.invalidate(programsCatalogLoaderProvider);
          ref.invalidate(profileProvider);

          if (Platform.isAndroid) {
            unawaited(OnDeviceAiCapability.probeAndroidHardware());
          }
        }
      }
    });

    return widget.child;
  }
}
