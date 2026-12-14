import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/app_update/providers/app_update_provider.dart';
import 'package:noa/features/app_update/widgets/force_update_overlay.dart';

/// Mounts the app-update overlay above all routes (splash, login, home).
class AppUpdateOverlayHost extends ConsumerStatefulWidget {
  const AppUpdateOverlayHost({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppUpdateOverlayHost> createState() =>
      _AppUpdateOverlayHostState();
}

class _AppUpdateOverlayHostState extends ConsumerState<AppUpdateOverlayHost>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.read(appUpdateNotifierProvider);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(appUpdateNotifierProvider.notifier).checkForUpdate();
    }
  }

  @override
  Widget build(BuildContext context) {
    final updateState = ref.watch(appUpdateNotifierProvider);
    final showForce = updateState.showForceUpdate;
    final showSoft = updateState.showSoftUpdate;

    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (showForce) const ForceUpdateOverlay(isForceUpdate: true),
        if (!showForce && showSoft)
          const ForceUpdateOverlay(isForceUpdate: false),
      ],
    );
  }
}
