part of 'package:noa/features/programs/simple/simple_program_executor.dart';

/// Live Captions and Live Translator: what people around the user say, as
/// text (or its translation) on Halo, until the step is finished or stopped.
extension on SimpleProgramExecutor {
  Future<Map<String, dynamic>> _executeLiveCaptions(
    SimpleNode node,
    _CancelToken? cancelToken,
  ) async {
    final config = node.config;
    final translate = node.type == NodeTypeIds.liveTranslator;
    final fontPx = TeleprompterGeometry.normalizeFont(
      _liveInt(config[NodeFieldKeys.fontSize]),
    );
    final languageKey = translate
        ? NodeFieldKeys.sourceLanguage
        : NodeFieldKeys.language;
    // A language speech-to-text does not offer (a builder-written "ar") is
    // not set: Live Translator then asks for it.
    final language = VoiceLanguage.fromCode(config[languageKey]?.toString())
        ?.whisperCode;
    final settings = (
      translate: translate,
      language: language ?? 'auto',
      targetLanguage: _targetLanguage(config),
      showOriginal: config[NodeFieldKeys.showOriginal] == true,
      // Phone first, cloud when the phone cannot. Not a user choice any
      // more: an older stored "device" / "cloud" is ignored.
      engine: TranslationEngine.auto,
      fontPx: fontPx,
      rows: TeleprompterGeometry.clampRows(
        fontPx,
        _liveInt(config[NodeFieldKeys.rows]) ?? 3,
      ),
      idleSeconds: (_liveInt(config[NodeFieldKeys.idleSeconds]) ?? 120).clamp(
        30,
        600,
      ),
      end: config[NodeFieldKeys.endAction] == TeleprompterEnd.keep.value
          ? TeleprompterEnd.keep
          : TeleprompterEnd.clear,
      programId: ref.read(simpleExecutionStateNotifierProvider).programId ?? '',
      nodeId: node.id,
    );
    MiniAppLog.note(
      '${node.type} id=${node.id} language=${settings.language} '
      'size=${settings.fontPx} rows=${settings.rows} '
      'idle=${settings.idleSeconds}s',
    );
    return ref
        .read(liveCaptionsSessionProvider)
        .run(
          settings: settings,
          cancelled: () =>
              (cancelToken?.isCancelled ?? false) ||
              ref.read(executionCancelledProvider),
        );
  }

  /// The stored target, else the user's voice language (what the editor
  /// fills in and the server falls back to).
  String _targetLanguage(Map<String, dynamic> config) {
    final stored = config[NodeFieldKeys.targetLanguage]?.toString().trim();
    if (stored != null && stored.isNotEmpty) {
      return stored;
    }
    return ref.read(currentVoiceLanguageProvider).whisperCode;
  }

  /// Ints arrive as int, double or text from older or hand-edited configs.
  static int? _liveInt(Object? value) {
    if (value is num) {
      return value.round();
    }
    return int.tryParse(value?.toString() ?? '');
  }
}
