import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/providers/program_run_status_provider.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/mini_app_run_popup.dart';

/// Shared by the Library card artwork and the popup header so the artwork
/// flies between them.
Object miniAppArtworkHeroTag(String programId) => 'miniapp-artwork-$programId';

/// Route name, so callers can tell the popup is on top.
const String miniAppRunPopupRouteName = 'miniapp-run-popup';

const Duration _openDuration = Duration(milliseconds: 380);
const Duration _closeDuration = Duration(milliseconds: 280);
const Duration _reducedDuration = Duration(milliseconds: 150);

/// Opens the run popup for [programId] above everything (root navigator, so
/// the scrim also covers the header and the chat bar).
///
/// Tapping outside, the X, Close and the back gesture all just close it — a
/// running mini-app keeps running.
Future<void> showMiniAppRunPopup(
  BuildContext context, {
  required String programId,
  required VoidCallback onStop,
  required VoidCallback onRunAgain,
}) {
  final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  return Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      settings: RouteSettings(
        name: miniAppRunPopupRouteName,
        arguments: programId,
      ),
      opaque: false,
      barrierDismissible: true,
      barrierColor: ProgramTheme.modalScrim(context),
      barrierLabel: 'Close',
      transitionDuration: reduceMotion ? _reducedDuration : _openDuration,
      reverseTransitionDuration: reduceMotion
          ? _reducedDuration
          : _closeDuration,
      pageBuilder: (_, _, _) => _RunPopupPage(
        programId: programId,
        onStop: onStop,
        onRunAgain: onRunAgain,
      ),
      transitionsBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        if (reduceMotion) {
          return FadeTransition(opacity: curved, child: child);
        }
        // The artwork flies as a Hero; the card grows in around it.
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

class _RunPopupPage extends ConsumerWidget {
  const _RunPopupPage({
    required this.programId,
    required this.onStop,
    required this.onRunAgain,
  });

  final String programId;
  final VoidCallback onStop;
  final VoidCallback onRunAgain;

  void _close(BuildContext context) {
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // App deleted, or logout cleared the library: nothing left to show.
    ref.listen(programByIdProvider(programId), (previous, next) {
      if (previous != null && next == null) {
        _close(context);
      }
    });
    ref.listen(
      programRunStatusProvider.select(
        (s) => s?.programId == programId ? s : null,
      ),
      (previous, next) {
        if (next == null ||
            next.phase != ProgramRunPhase.finished ||
            previous?.phase == ProgramRunPhase.finished) {
          return;
        }
        if (next.result?.isFailure ?? false) {
          HapticFeedback.mediumImpact();
        } else if (next.result?.ok ?? false) {
          HapticFeedback.lightImpact();
        }
      },
    );

    // Empty space around the card does not hit-test, so taps there reach the
    // route barrier and close the popup.
    return SafeArea(
      child: Center(
        child: MiniAppRunPopup(
          programId: programId,
          heroTag: miniAppArtworkHeroTag(programId),
          onClose: () => _close(context),
          onStop: onStop,
          onRunAgain: onRunAgain,
        ),
      ),
    );
  }
}
