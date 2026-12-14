import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_fonts.dart';

/// Asks the user to force-quit and relaunch after changing vision tier prefs.
Future<void> showVlmPipelineRelaunchDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      return AlertDialog(
        title: const Text(
          'Relaunch required',
          style: TextStyle(fontFamily: AppFonts.pixel, fontSize: 14),
        ),
        content: const Text(
          'Vision pipeline settings changed. Please fully quit the app '
          '(swipe it away from the app switcher) and reopen NOA so the '
          'correct on-device models can download before voice starts.',
          style: TextStyle(fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      );
    },
  );
}
