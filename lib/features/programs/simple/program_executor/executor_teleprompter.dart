part of 'package:noa/features/programs/simple/simple_program_executor.dart';

/// Teleprompter: text on Halo (or the run popup) that follows the user's
/// voice, a steady pace or the Halo button, until it ends or is stopped.
extension on SimpleProgramExecutor {
  Future<Map<String, dynamic>> _executeTeleprompter(
    SimpleNode node,
    Map<String, dynamic> context,
    _CancelToken? cancelToken,
  ) async {
    // Text Source (textInputPath) wins over typed text, as for Speak Text.
    var text = _resolveSpeechText(
      node.config[NodeFieldKeys.textInputPath],
      context,
    );
    if (text == null || text.isEmpty) {
      text = _resolveSpeechText(
        node.config[NodeFieldKeys.text],
        context,
        allowLiteral: true,
      );
    }
    if ((text == null || text.isEmpty) &&
        SlotOwnership.runtimeMayFill(
          node.config,
          NodeFieldKeys.textInputPath,
        )) {
      text = _latestUpstreamDisplayText();
    }

    final script = TeleprompterScript.parse(text ?? '');
    if (script.isEmpty) {
      MiniAppLog.warn('teleprompter id=${node.id} no text resolved');
      throw Exception(GuidedUiStrings.teleprompterNoText);
    }
    if (script.length >= TeleprompterScript.defaultMaxWords) {
      MiniAppLog.note(
        'teleprompter id=${node.id} text cut to '
        '${TeleprompterScript.defaultMaxWords} words',
      );
    }

    final config = node.config;
    final fontPx = TeleprompterGeometry.normalizeFont(
      _configInt(config[NodeFieldKeys.fontSize]),
    );
    final settings = (
      mode: TeleprompterMode.fromValue(config[NodeFieldKeys.follow]),
      wpm: (_configInt(config[NodeFieldKeys.wpm]) ?? 140).clamp(60, 240),
      fontPx: fontPx,
      rows: TeleprompterGeometry.clampRows(
        fontPx,
        _configInt(config[NodeFieldKeys.rows]),
      ),
      end: config[NodeFieldKeys.endAction] == TeleprompterEnd.keep.value
          ? TeleprompterEnd.keep
          : TeleprompterEnd.clear,
    );
    MiniAppLog.note(
      'teleprompter id=${node.id} words=${script.length} '
      'mode=${settings.mode.value} size=${settings.fontPx} '
      'rows=${settings.rows}',
    );

    return ref
        .read(teleprompterSessionProvider)
        .run(
          script: script,
          settings: settings,
          cancelled: () =>
              (cancelToken?.isCancelled ?? false) ||
              ref.read(executionCancelledProvider),
        );
  }

  /// Ints arrive as int, double or text from older or hand-edited configs.
  static int? _configInt(Object? value) {
    if (value is num) {
      return value.round();
    }
    return int.tryParse(value?.toString() ?? '');
  }
}
