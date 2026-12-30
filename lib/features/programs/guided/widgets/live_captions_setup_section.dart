import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/guided/widgets/live_captions_language_picker.dart';
import 'package:noa/features/programs/guided/widgets/live_translator_engine_picker.dart';
import 'package:noa/features/programs/guided/widgets/live_translator_phone_status.dart';
import 'package:noa/features/programs/ui/widgets/captions/captions_halo_preview.dart';
import 'package:noa/services/captions/captions_screen.dart';
import 'package:noa/services/teleprompter/teleprompter_layout.dart';

/// Live Captions / Live Translator settings: language(s), text size and
/// lines with a live round Halo preview, quiet time, and for the translator
/// the target language, original line and where it translates.
class LiveCaptionsSetupSection extends ConsumerStatefulWidget {
  const LiveCaptionsSetupSection({
    super.key,
    required this.translator,
    required this.initialConfig,
    required this.onFieldChanged,
  });

  final bool translator;
  final Map<String, dynamic> initialConfig;
  final void Function(String field, dynamic value) onFieldChanged;

  @override
  ConsumerState<LiveCaptionsSetupSection> createState() =>
      _LiveCaptionsSetupSectionState();
}

class _LiveCaptionsSetupSectionState
    extends ConsumerState<LiveCaptionsSetupSection> {
  static const List<String> _sizeLabels = ['S', 'M', 'L', 'XL'];

  /// Whisper codes Halo cannot draw (no Latin letters).
  static const Set<String> _nonLatin = {'ja', 'ko', 'zh', 'hi', 'el', 'ru'};

  late String _language;
  late String _target;
  late int _fontPx;
  late int _rows;
  late int _idleSeconds;
  late bool _keep;
  late bool _showOriginal;
  late TranslationEngine _engine;

  String get _languageKey =>
      widget.translator ? NodeFieldKeys.sourceLanguage : NodeFieldKeys.language;

  @override
  void initState() {
    super.initState();
    final config = widget.initialConfig;
    // A code speech-to-text does not offer reads as not set; the
    // translator then asks for their language (no guess).
    _language =
        VoiceLanguage.fromCode(config[_languageKey]?.toString())?.whisperCode ??
        (widget.translator ? '' : 'auto');
    final voice = ref.read(currentVoiceLanguageProvider).whisperCode;
    _target = config[NodeFieldKeys.targetLanguage]?.toString() ?? '';
    if (widget.translator && _target.isEmpty) {
      _target = voice;
      // The step needs a target; the user's voice language is the default.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.onFieldChanged(NodeFieldKeys.targetLanguage, _target);
        }
      });
    }
    _fontPx = TeleprompterGeometry.normalizeFont(
      _asInt(config[NodeFieldKeys.fontSize]),
    );
    _rows = TeleprompterGeometry.clampRows(
      _fontPx,
      _asInt(config[NodeFieldKeys.rows]) ?? 3,
    );
    _idleSeconds = (_asInt(config[NodeFieldKeys.idleSeconds]) ?? 120).clamp(
      30,
      600,
    );
    _keep = config[NodeFieldKeys.endAction] == TeleprompterEnd.keep.value;
    _showOriginal = config[NodeFieldKeys.showOriginal] == true;
    _engine = TranslationEngine.fromValue(config[NodeFieldKeys.engine]);
  }

  static int? _asInt(Object? value) {
    if (value is num) {
      return value.round();
    }
    return int.tryParse(value?.toString() ?? '');
  }

  void _set(String field, dynamic value, VoidCallback apply) {
    setState(apply);
    widget.onFieldChanged(field, value);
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

  /// The language Halo has to draw: the translation, or the speech.
  String get _shownLanguage {
    if (widget.translator) {
      return _target;
    }
    return _language == 'auto'
        ? ref.read(currentVoiceLanguageProvider).whisperCode
        : _language;
  }

  List<CaptionText> get _previewTexts {
    if (!widget.translator) {
      return const [
        CaptionText(CaptionLineKind.done, GuidedUiStrings.liveCaptionsSample),
      ];
    }
    return [
      if (_showOriginal)
        const CaptionText(
          CaptionLineKind.original,
          GuidedUiStrings.liveCaptionsSample,
        ),
      const CaptionText(
        CaptionLineKind.done,
        GuidedUiStrings.liveCaptionsSampleTranslation,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final muted = AppTypography.body(
      context,
      fontSize: 12,
    ).copyWith(color: AppColors.textSecondary(context));
    final label = AppTextStyles.emphasis(context, fontSize: 12);
    final maxRows = TeleprompterGeometry.maxRows(_fontPx);
    final sizeIndex = TeleprompterGeometry.fontSizes.indexOf(_fontPx);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(GuidedUiStrings.liveCaptionsHint, style: muted),
          const SizedBox(height: 12),
          Text(
            widget.translator
                ? GuidedUiStrings.liveCaptionsSourceLanguage
                : GuidedUiStrings.liveCaptionsLanguage,
            style: label,
          ),
          LiveCaptionsLanguagePicker(
            value: _language,
            withAuto: !widget.translator,
            hint: GuidedUiStrings.liveCaptionsPickTheirLanguage,
            onChanged: (v) => _set(_languageKey, v, () => _language = v),
          ),
          if (widget.translator) ...[
            const SizedBox(height: 8),
            Text(GuidedUiStrings.liveCaptionsTargetLanguage, style: label),
            LiveCaptionsLanguagePicker(
              value: _target,
              withAuto: false,
              onChanged: (v) =>
                  _set(NodeFieldKeys.targetLanguage, v, () => _target = v),
            ),
            if (_language.isEmpty || _language == _target) ...[
              const SizedBox(height: 4),
              Text(
                _language.isEmpty
                    ? GuidedUiStrings.liveTranslatorNeedsLanguage
                    : GuidedUiStrings.liveTranslatorSameLanguage,
                style: muted.copyWith(color: AppColors.accent),
              ),
            ],
          ],
          if (_nonLatin.contains(_shownLanguage)) ...[
            const SizedBox(height: 4),
            Text(
              GuidedUiStrings.liveCaptionsNonLatin,
              style: muted.copyWith(color: AppColors.accent),
            ),
          ],
          if (widget.translator) ...[
            const SizedBox(height: 12),
            LiveTranslatorEnginePicker(
              engine: _engine,
              onChanged: (v) =>
                  _set(NodeFieldKeys.engine, v.value, () => _engine = v),
            ),
            if (_engine != TranslationEngine.cloud &&
                _language.isNotEmpty &&
                _language != _target)
              LiveTranslatorPhoneStatus(source: _language, target: _target),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    GuidedUiStrings.liveCaptionsShowOriginal,
                    style: label,
                  ),
                ),
                Switch.adaptive(
                  value: _showOriginal,
                  onChanged: (v) => _set(
                    NodeFieldKeys.showOriginal,
                    v,
                    () => _showOriginal = v,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Text(GuidedUiStrings.teleprompterTextSize, style: label),
          Slider(
            value: sizeIndex.toDouble(),
            max: TeleprompterGeometry.fontSizes.length - 1.0,
            divisions: TeleprompterGeometry.fontSizes.length - 1,
            label: _sizeLabels[sizeIndex],
            semanticFormatterCallback: (v) =>
                '${GuidedUiStrings.teleprompterTextSize} '
                '${_sizeLabels[v.round()]}',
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
            onChanged: (v) =>
                _set(NodeFieldKeys.rows, v.round(), () => _rows = v.round()),
          ),
          Center(
            child: CaptionsHaloPreview(
              texts: _previewTexts,
              fontPx: _fontPx,
              rows: _rows,
            ),
          ),
          const SizedBox(height: 12),
          Text(GuidedUiStrings.liveCaptionsIdle(_idleSeconds), style: label),
          Slider(
            value: _idleSeconds.toDouble(),
            min: 30,
            max: 600,
            divisions: 19,
            label: GuidedUiStrings.liveCaptionsIdle(_idleSeconds),
            semanticFormatterCallback: (v) =>
                GuidedUiStrings.liveCaptionsIdle(v.round()),
            onChanged: (v) => _set(
              NodeFieldKeys.idleSeconds,
              v.round(),
              () => _idleSeconds = v.round(),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(GuidedUiStrings.liveCaptionsKeep, style: label),
              ),
              Switch.adaptive(
                value: _keep,
                onChanged: (v) => _set(
                  NodeFieldKeys.endAction,
                  v ? TeleprompterEnd.keep.value : TeleprompterEnd.clear.value,
                  () => _keep = v,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
