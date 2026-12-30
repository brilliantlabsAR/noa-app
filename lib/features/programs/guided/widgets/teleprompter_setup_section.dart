import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/services/teleprompter/teleprompter_session.dart';
import 'package:noa/features/programs/ui/widgets/teleprompter/teleprompter_halo_preview.dart';
import 'package:noa/services/teleprompter/teleprompter_layout.dart';
import 'package:noa/services/teleprompter/teleprompter_script.dart';
import 'package:noa/widgets/sliding_pill_segmented_control.dart';

/// Teleprompter settings: how it moves, speed, text size and lines with a
/// live round Halo preview, "Try on glasses", and what stays at the end.
/// The text itself is the standard Text / Text Source field below.
class TeleprompterSetupSection extends ConsumerStatefulWidget {
  const TeleprompterSetupSection({
    super.key,
    required this.initialConfig,
    required this.typedText,
    required this.onFieldChanged,
  });

  final Map<String, dynamic> initialConfig;

  /// The typed Text field, for the preview (a Text Source shows a sample).
  final ValueListenable<String> typedText;
  final void Function(String field, dynamic value) onFieldChanged;

  @override
  ConsumerState<TeleprompterSetupSection> createState() =>
      _TeleprompterSetupSectionState();
}

class _TeleprompterSetupSectionState
    extends ConsumerState<TeleprompterSetupSection> {
  static const int _previewWord = 3;
  static const List<String> _sizeLabels = ['S', 'M', 'L', 'XL'];

  late TeleprompterMode _mode;
  late int _wpm;
  late int _fontPx;
  late int _rows;
  late bool _keepAtEnd;
  bool _trying = false;

  @override
  void initState() {
    super.initState();
    final config = widget.initialConfig;
    _mode = TeleprompterMode.fromValue(config[NodeFieldKeys.follow]);
    _wpm = (_asInt(config[NodeFieldKeys.wpm]) ?? 140).clamp(60, 240);
    _fontPx = TeleprompterGeometry.normalizeFont(
      _asInt(config[NodeFieldKeys.fontSize]),
    );
    _rows = TeleprompterGeometry.clampRows(
      _fontPx,
      _asInt(config[NodeFieldKeys.rows]),
    );
    _keepAtEnd = config[NodeFieldKeys.endAction] == TeleprompterEnd.keep.value;
  }

  static int? _asInt(Object? value) {
    if (value is num) {
      return value.round();
    }
    return int.tryParse(value?.toString() ?? '');
  }

  void _setMode(TeleprompterMode mode) {
    setState(() => _mode = mode);
    widget.onFieldChanged(NodeFieldKeys.follow, mode.value);
  }

  void _setWpm(int wpm) {
    setState(() => _wpm = wpm);
    widget.onFieldChanged(NodeFieldKeys.wpm, wpm);
  }

  void _setFont(int fontPx) {
    final rows = TeleprompterGeometry.clampRows(fontPx, _rows);
    setState(() {
      _fontPx = fontPx;
      _rows = rows;
    });
    widget.onFieldChanged(NodeFieldKeys.fontSize, fontPx);
    widget.onFieldChanged(NodeFieldKeys.rows, rows);
  }

  void _setRows(int rows) {
    setState(() => _rows = rows);
    widget.onFieldChanged(NodeFieldKeys.rows, rows);
  }

  void _setKeep(bool keep) {
    setState(() => _keepAtEnd = keep);
    widget.onFieldChanged(
      NodeFieldKeys.endAction,
      keep ? TeleprompterEnd.keep.value : TeleprompterEnd.clear.value,
    );
  }

  /// Typed text, or the sample when the text comes from an earlier step.
  TeleprompterScript _previewScript(String typed) {
    final literal = typed.contains('{{') ? '' : typed;
    final script = TeleprompterScript.parse(literal);
    return script.isEmpty
        ? TeleprompterScript.parse(GuidedUiStrings.teleprompterSample)
        : script;
  }

  Future<void> _tryOnGlasses() async {
    setState(() => _trying = true);
    try {
      await ref
          .read(teleprompterSessionProvider)
          .previewOnGlasses(
            script: _previewScript(widget.typedText.value),
            fontPx: _fontPx,
            rows: _rows,
          );
    } finally {
      if (mounted) {
        setState(() => _trying = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final haloReady =
        ref.watch(connectedBluetoothDeviceProvider.select((d) => d != null)) &&
        !ref.watch(glasslessModeNotifierProvider);
    final muted = AppTypography.body(
      context,
      fontSize: 12,
    ).copyWith(color: AppColors.textSecondary(context));
    final label = AppTextStyles.emphasis(context, fontSize: 12);
    final geometry = TeleprompterGeometry.of(fontPx: _fontPx, rows: _rows);
    final maxRows = TeleprompterGeometry.maxRows(_fontPx);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(GuidedUiStrings.teleprompterMovesWith, style: label),
          const SizedBox(height: 8),
          SlidingPillSegmentedControl<TeleprompterMode>(
            segments: const [
              PillSegment(
                value: TeleprompterMode.voice,
                label: GuidedUiStrings.teleprompterVoice,
              ),
              PillSegment(
                value: TeleprompterMode.pace,
                label: GuidedUiStrings.teleprompterPace,
              ),
              PillSegment(
                value: TeleprompterMode.tap,
                label: GuidedUiStrings.teleprompterButton,
              ),
            ],
            selected: _mode,
            onSelected: _setMode,
          ),
          const SizedBox(height: 8),
          Text(_modeHint(), style: muted),
          const SizedBox(height: 4),
          Text(GuidedUiStrings.teleprompterAutoClose, style: muted),
          if (_mode == TeleprompterMode.voice &&
              !TeleprompterSession.voiceAvailable) ...[
            const SizedBox(height: 4),
            Text(
              GuidedUiStrings.teleprompterNoVoice,
              style: muted.copyWith(color: AppColors.accent),
            ),
          ],
          if (_mode != TeleprompterMode.tap) ...[
            const SizedBox(height: 12),
            Text(
              _mode == TeleprompterMode.voice
                  ? GuidedUiStrings.teleprompterStartSpeed(_wpm)
                  : GuidedUiStrings.teleprompterSpeed(_wpm),
              style: label,
            ),
            Slider(
              value: _wpm.toDouble(),
              min: 60,
              max: 240,
              divisions: 18,
              label: '$_wpm',
              semanticFormatterCallback: (v) =>
                  GuidedUiStrings.teleprompterSpeed(v.round()),
              onChanged: (v) => _setWpm(v.round()),
            ),
          ],
          const SizedBox(height: 4),
          Text(GuidedUiStrings.teleprompterTextSize, style: label),
          Slider(
            value: TeleprompterGeometry.fontSizes.indexOf(_fontPx).toDouble(),
            max: TeleprompterGeometry.fontSizes.length - 1.0,
            divisions: TeleprompterGeometry.fontSizes.length - 1,
            label: _sizeLabels[TeleprompterGeometry.fontSizes.indexOf(_fontPx)],
            semanticFormatterCallback: (v) =>
                '${GuidedUiStrings.teleprompterTextSize} ${_sizeLabels[v.round()]}',
            onChanged: (v) =>
                _setFont(TeleprompterGeometry.fontSizes[v.round()]),
          ),
          Text(GuidedUiStrings.teleprompterLines(_rows), style: label),
          Slider(
            value: _rows.toDouble(),
            min: TeleprompterGeometry.minRows.toDouble(),
            max: maxRows.toDouble(),
            divisions: maxRows - TeleprompterGeometry.minRows,
            label: '$_rows',
            semanticFormatterCallback: (v) =>
                GuidedUiStrings.teleprompterLines(v.round()),
            onChanged: (v) => _setRows(v.round()),
          ),
          const SizedBox(height: 4),
          Center(
            child: ValueListenableBuilder<String>(
              valueListenable: widget.typedText,
              builder: (context, typed, _) => TeleprompterHaloPreview(
                words: _previewScript(typed).words,
                fontPx: _fontPx,
                rows: _rows,
                currentWord: _previewWord,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              GuidedUiStrings.teleprompterPerLine(geometry.cols),
              style: muted,
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: OutlinedButton.icon(
              onPressed: haloReady && !_trying
                  ? () => unawaited(_tryOnGlasses())
                  : null,
              icon: const Icon(Icons.visibility_rounded, size: 18),
              label: Text(
                _trying
                    ? GuidedUiStrings.teleprompterTrying
                    : haloReady
                    ? GuidedUiStrings.teleprompterTry
                    : GuidedUiStrings.teleprompterConnectToTry,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(GuidedUiStrings.teleprompterKeep, style: label),
              ),
              Switch.adaptive(value: _keepAtEnd, onChanged: _setKeep),
            ],
          ),
        ],
      ),
    );
  }

  String _modeHint() {
    return switch (_mode) {
      TeleprompterMode.voice => GuidedUiStrings.teleprompterVoiceHint,
      TeleprompterMode.pace => GuidedUiStrings.teleprompterPaceHint,
      TeleprompterMode.tap => GuidedUiStrings.teleprompterButtonHint,
    };
  }
}
