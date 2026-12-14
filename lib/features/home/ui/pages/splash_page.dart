import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/state/app_state.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/widgets/global/app_background.dart';

final _log = Logger('SplashPage');

/// Splash screen — triggers [AppStateManager.restoreSession] once, then
/// [GoRouter] redirects when [AppServiceStatus.ready].
class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({super.key});

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage> {
  Timer? _stuckWatchdog;

  static const _stuckWatchdogDelay = Duration(seconds: 18);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(appStateManagerProvider.notifier).restoreSession();
      }
    });
    _stuckWatchdog = Timer(_stuckWatchdogDelay, _onStuckWatchdog);
  }

  void _onStuckWatchdog() {
    if (!mounted) {
      return;
    }
    final appState = ref.read(appStateManagerProvider);
    if (appState.serviceStatus == AppServiceStatus.ready) {
      return;
    }
    _log.warning(
      'Splash watchdog: services still ${appState.serviceStatus} after '
      '${_stuckWatchdogDelay.inSeconds}s — retrying restoreSession',
    );
    unawaited(ref.read(appStateManagerProvider.notifier).restoreSession());
  }

  @override
  void dispose() {
    _stuckWatchdog?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AppState>(appStateManagerProvider, (previous, next) {
      if (next.serviceStatus == AppServiceStatus.ready) {
        _stuckWatchdog?.cancel();
      }
    });

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          const AppBackground(),
          Center(
            child: RepaintBoundary(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    fit: BoxFit.contain,
                    'assets/images/brilliant_logo.png',
                    height: 46,
                    width: 250,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
