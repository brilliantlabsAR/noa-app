import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:noa/core/providers/developer_mode_provider.dart';
import 'package:noa/core/utils/glinerel_voice_model.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/models/voice_language.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/vas_model_load_sequence.dart';
import 'package:noa/features/ai_models/utils/qlip_call_trace.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp_mode.dart';
import 'package:noa/services/voice/notes/glinerel_latency_tracker.dart';
import 'package:noa/services/voice/notes/glinerel_v1.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

/// A GLiNEREL run: the `nlp` block (null when the text goes without one),
/// its record for the latency panel, and whether trying the same text again
/// later could give a block (model not ready yet, busy, voice on, too slow,
/// slot lost) — Later mode then keeps the line instead of sending it bare.
typedef CapturedSpeechNlpResult = ({
  Map<String, dynamic>? block,
  GlinerelRunRecord record,
  bool retryable,
});

/// On-device GLiNEREL runs on captured speech.
///
/// The model is a registry model ([ModelId.glinerel]) in the voice set of
/// builds that carry it ([GlinerelVoiceModel.inBuild]): the load sequence
/// starts it resident right after Speaker Split. This class never starts or stops it; a
/// text whose model is not Ready simply goes without a block, and a line
/// without a block takes the server's own extraction path.
class CapturedSpeechNlp {
  CapturedSpeechNlp._();

  static final CapturedSpeechNlp shared = CapturedSpeechNlp._();

  static final _log = Logger('CapturedSpeechNlp');

  /// Immediate mode: both calls must finish within this, or the line goes
  /// without a block (it is waiting to be sent).
  static const Duration timeLimit = Duration(milliseconds: 1500);

  /// Background runs (note tags after the line was sent, conversation
  /// turns): nothing waits on the run, so the limit only stops a stuck run
  /// from holding the queue. Above the slowest real runs seen on an iPhone 13
  /// (first run after load 11.2 s, first run on a much longer line ~5 s), so
  /// those finish in one go instead of being thrown away and run again (a
  /// native call cannot be cancelled; it runs to the end either way).
  static const Duration laterTimeLimit = Duration(seconds: 15);

  /// A run still on the native slot (it outlived its limit, or another
  /// path's text is being tagged). New texts skip the model instead of
  /// queueing behind it.
  bool _running = false;
  bool get isRunning => _running;

  /// Later-mode note lines waiting on disk. Conversation measurements yield
  /// to them, so a held note is never sent bare because a probe was busy.
  static int laterNotesWaiting = 0;

  /// Tagging mode. Builds that carry GLiNEREL ([GlinerelVoiceModel.inBuild])
  /// default to [CapturedSpeechNlpMode.later] until a tester picks another
  /// in Dev Tools; builds without it are always [CapturedSpeechNlpMode.off].
  static CapturedSpeechNlpMode get mode => GlinerelVoiceModel.inBuild
      ? CapturedSpeechNlpMode.fromToken(UserPrefs().capturedSpeechNlpModeToken)
      : CapturedSpeechNlpMode.off;

  /// GLiNEREL runs for English only; other languages stay on the server's
  /// own extraction.
  static bool get isEnglish =>
      VoiceLanguage.fromSaved(UserPrefs().onDeviceTtsLanguage) ==
      VoiceLanguage.english;

  /// The model should be resident: a mode is on, the language is English and
  /// speech runs on the phone (only full on-device capturing sends notes).
  static bool get isWanted =>
      mode != CapturedSpeechNlpMode.off &&
      isEnglish &&
      VasCapability.isOnDeviceSpeechSupported();

  /// Dev Tools picked a mode: start the model if it is not up yet (it
  /// normally is: it loads with the voice models).
  static void requestModel(ModelRegistry registry) {
    unawaited(
      VasModelLoadSequence.retryGlinerelInBackground(
        registry: registry,
        logTag: 'GLINEREL_DEVTOOLS',
      ),
    );
  }

  /// Why a text goes without a block, or null when it may run.
  static String? skipReason({
    required bool english,
    required bool modelReady,
    required bool running,
    bool voiceBusy = false,
  }) {
    if (!english) {
      return 'app language is not English';
    }
    if (!modelReady) {
      return 'model not ready yet';
    }
    if (voiceBusy) {
      return 'conversation or Halo audio on';
    }
    if (running) {
      return 'previous run still busy';
    }
    return null;
  }

  static String get _platform =>
      Platform.isIOS ? GlinerelV1.platformIos : GlinerelV1.platformAndroid;

  /// Runs GLiNEREL on [text] exactly as it will be sent.
  ///
  /// [voiceBusy]: a conversation or Halo audio is on — Immediate note lines
  /// skip the model then, so it never competes with the voice.
  /// [onModelGone]: the native slot is gone (hot restart, SDK reset); the
  /// caller marks the model failed so the quiet start brings it back.
  Future<CapturedSpeechNlpResult> tag(
    String text, {
    required GlinerelSource source,
    required CapturedSpeechNlpMode mode,
    required bool modelReady,
    bool voiceBusy = false,
    Duration limit = timeLimit,
    int? queuedMs,
    String taggedOutcome = 'sent with tags',
    void Function(Object error)? onModelGone,
  }) async {
    GlinerelRunRecord record(
      String outcome, {
      bool tagged = false,
      List<int>? callMs,
      int? totalMs,
      int? entities,
      int? relations,
      Map<String, dynamic>? block,
    }) {
      // The found text is for Dev Tools only.
      final found = developerModeAllowed
          ? glinerelFoundOf(block)
          : (entities: const <String>[], relations: const <String>[]);
      return GlinerelRunRecord(
        at: DateTime.now(),
        source: source,
        mode: mode,
        chars: text.length,
        outcome: outcome,
        tagged: tagged,
        queuedMs: queuedMs,
        callAMs: callMs != null && callMs.isNotEmpty ? callMs[0] : null,
        callBMs: callMs != null && callMs.length > 1 ? callMs[1] : null,
        totalMs: totalMs,
        entities: entities,
        relations: relations,
        text: text,
        foundEntities: found.entities,
        foundRelations: found.relations,
      );
    }

    final skip = skipReason(
      english: isEnglish,
      modelReady: modelReady,
      running: _running,
      voiceBusy: voiceBusy,
    );
    if (skip != null) {
      return (block: null, record: record(skip), retryable: isEnglish);
    }

    _running = true;
    final watch = Stopwatch()..start();
    final run = _inferBothCalls(text);
    // Cleared when the native run really ends, not at the time limit.
    unawaited(
      run
          .then<void>((_) {}, onError: (Object _) {})
          .whenComplete(() => _running = false),
    );
    try {
      final (:outputs, :callMs) = await run.timeout(limit);
      final block = GlinerelV1.buildBlock(
        text: text,
        platform: _platform,
        callOutputs: outputs,
      );
      final ms = watch.elapsedMilliseconds;
      if (block == null) {
        _log.warning('[NLP] block over the contract limits — no block');
        return (
          block: null,
          record: record(
            'over the contract limits',
            callMs: callMs,
            totalMs: ms,
          ),
          retryable: false,
        );
      }
      final entities = (block['entities'] as List).length;
      final relations = (block['relations'] as List).length;
      _log.info(
        '[NLP] ${source.name}: $entities entities, $relations relations in '
        '$ms ms (calls ${callMs.join('+')} ms, ${text.length} chars)',
      );
      return (
        block: block,
        record: record(
          taggedOutcome,
          tagged: true,
          callMs: callMs,
          totalMs: ms,
          entities: entities,
          relations: relations,
          block: block,
        ),
        retryable: false,
      );
    } on TimeoutException {
      _log.info('[NLP] ${source.name}: over ${limit.inMilliseconds} ms');
      return (
        block: null,
        record: record('over ${limit.inMilliseconds} ms', totalMs: null),
        retryable: true,
      );
    } catch (e) {
      if (isUnknownNativeModelError(e)) {
        _log.warning('[NLP] model slot gone — restarts when quiet: $e');
        onModelGone?.call(e);
        return (
          block: null,
          record: record('model slot gone — restarts when quiet'),
          retryable: true,
        );
      }
      _log.warning('[NLP] ${source.name}: run failed: $e');
      return (block: null, record: record('run failed'), retryable: false);
    }
  }

  Future<({List<Map<String, dynamic>> outputs, List<int> callMs})>
  _inferBothCalls(String text) async {
    final outputs = <Map<String, dynamic>>[];
    final callMs = <int>[];
    for (final relations in GlinerelV1.relationCalls) {
      final watch = Stopwatch()..start();
      final rows = await traceQlipCall(
        'infer',
        GlinerelV1.modelName,
        () => QlipSdk.infer(
          modelName: GlinerelV1.modelName,
          inputJson: GlinerelV1.inferInput(text, relations),
        ),
      );
      callMs.add(watch.elapsedMilliseconds);
      if (rows.isEmpty) {
        throw StateError('GLiNEREL returned no result');
      }
      outputs.add(rows.first);
    }
    return (outputs: outputs, callMs: callMs);
  }
}
