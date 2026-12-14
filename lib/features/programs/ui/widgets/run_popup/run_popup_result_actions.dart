import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/features/programs/simple/nodes/play_media_node.dart';
import 'package:noa/features/programs/simple/utils/share_bytes_to_phone.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

/// Copy / Save / Full view icons for a run result — the same actions as the
/// View Media dialog (same ⤓ icon and share sheet), in the popup's size.
class RunPopupResultActions extends StatelessWidget {
  const RunPopupResultActions({
    super.key,
    this.image,
    this.audio,
    this.text,
    this.showFullView = true,
  });

  final Uint8List? image;
  final Uint8List? audio;
  final String? text;

  /// Off for the final output, which is already shown in full.
  final bool showFullView;

  bool get _hasText => text != null && text!.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_hasText)
          RunPopupIconAction(
            icon: Icons.content_copy_rounded,
            tooltip: 'Copy',
            onTap: () => _copy(context),
          ),
        RunPopupSaveAction(image: image, audio: audio, text: text),
        if (showFullView)
          RunPopupIconAction(
            icon: Icons.open_in_full_rounded,
            tooltip: 'Open',
            onTap: () => PlayMediaNode.showMediaDialog(
              context: context,
              imageBytes: image,
              audioBytes: audio,
              textContent: text,
            ),
          ),
      ],
    );
  }

  Future<void> _copy(BuildContext context) async {
    HapticFeedback.selectionClick();
    await Clipboard.setData(ClipboardData(text: text!.trim()));
    if (context.mounted) {
      showToast('Copied', context, kind: AppToastKind.success);
    }
  }
}

/// Small square icon button used across the popup's result rows.
class RunPopupIconAction extends StatelessWidget {
  const RunPopupIconAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool busy;

  static const double size = 32;

  @override
  Widget build(BuildContext context) {
    final color = ProgramTheme.textSecondary(context);
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: busy ? null : onTap,
        radius: size / 2 + 2,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: busy
                ? SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: color,
                    ),
                  )
                : Icon(icon, size: 17, color: color),
          ),
        ),
      ),
    );
  }
}

/// ⤓ Save to phone — the View Media dialog's share sheet, with its spinner.
class RunPopupSaveAction extends StatefulWidget {
  const RunPopupSaveAction({super.key, this.image, this.audio, this.text});

  final Uint8List? image;
  final Uint8List? audio;
  final String? text;

  @override
  State<RunPopupSaveAction> createState() => _RunPopupSaveActionState();
}

class _RunPopupSaveActionState extends State<RunPopupSaveAction> {
  bool _saving = false;

  Future<void> _save() async {
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    setState(() => _saving = true);
    try {
      final saved = await ShareBytesToPhone.shareMedia(
        imageBytes: widget.image,
        audioBytes: widget.audio,
        text: widget.text,
        sharePositionOrigin: origin,
      );
      if (!saved && mounted) {
        showToast('Nothing to save yet', context, kind: AppToastKind.warning);
      }
    } catch (e) {
      if (mounted) {
        showToast('Could not save: $e', context, kind: AppToastKind.error);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return RunPopupIconAction(
      icon: Icons.save_alt_rounded,
      tooltip: 'Save to phone',
      busy: _saving,
      onTap: _save,
    );
  }
}
