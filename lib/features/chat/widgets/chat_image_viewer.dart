import 'package:material_ui/material_ui.dart';
import 'package:noa/core/router/router_config.dart' as app_router;
import 'package:noa/features/chat/theme/chat_theme.dart';
import 'package:noa/widgets/remote_network_image.dart';
import 'package:noa/widgets/theme/shared_widget_theme.dart';

/// Full-screen view of a picture Noa sent: pinch to zoom, X to close.
/// Same fade + scale as the mini-app media dialog; no motion with reduce
/// motion on.
Future<void> showChatImageViewer(
  BuildContext context, {
  required String url,
  String? caption,
}) {
  final dialogContext =
      app_router.RouterConfig.rootNavigatorKey.currentContext ?? context;
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  return showGeneralDialog<void>(
    context: dialogContext,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'Close picture',
    barrierColor: Colors.black,
    transitionDuration: reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 220),
    pageBuilder: (ctx, animation, secondaryAnimation) =>
        _ChatImageViewerBody(url: url, caption: caption),
    transitionBuilder: (ctx, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _ChatImageViewerBody extends StatelessWidget {
  const _ChatImageViewerBody({required this.url, this.caption});

  final String url;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final text = caption?.trim() ?? '';
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: Center(
                  child: RemoteNetworkImage(
                    url: url,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.medium,
                    placeholder: const Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    ),
                    fallback: const Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white54,
                      size: 48,
                    ),
                  ),
                ),
              ),
            ),
            if (text.isNotEmpty)
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: ChatTheme.messageBody(context)
                      .copyWith(color: Colors.white),
                ),
              ),
            // Same 48 tap / 34 circle X as the page header.
            Positioned(
              right: 16,
              top: 0,
              child: Semantics(
                button: true,
                label: 'Close picture',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(context).maybePop(),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.88),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.close,
                          color: SharedWidgetTheme.pageHeaderCloseIcon(
                            encounterActive: false,
                          ),
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
