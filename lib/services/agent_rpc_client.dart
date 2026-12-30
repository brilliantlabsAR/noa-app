import 'dart:async';
import 'dart:convert';

import 'package:livekit_client/livekit_client.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/chat/models/chat_message.dart' as chat;
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:noa/services/voice/agent_attention_driver.dart';
import 'package:noa/services/voice/agent_attention_sync.dart';
import 'package:noa/services/voice/image_captioning_rpc_policy.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

export 'package:noa/services/voice/agent_attention_driver.dart'
    show AttentionEnsureResult;
export 'package:noa/services/voice/agent_attention_sync.dart'
    show AgentAttentionState, AgentAttentionSync;

part 'agent_rpc_client.g.dart';

final _log = Logger('AgentRpcClient');

// ─── Agent protocol enums ────────────────────────────────────────────────────
// All magic strings sent to the agent over RPC are defined here.
// Use these enums everywhere — never pass raw string literals.

/// The audio output mode sent to the agent via `set_output_mode`.
enum AgentOutputMode {
  /// Text-only response (VAS path — TTS handled on-device).
  text('text'),

  /// Agent streams audio PCM over the LiveKit data channel.
  audioPcm('audio_pcm'),

  /// Agent streams audio via WebRTC track (canonical wire: `audio`).
  audioWebRtc('audio');

  /// The wire value sent over RPC.
  final String value;
  const AgentOutputMode(this.value);
}

/// How conversational input arrives (`set_input_mode`). Classic only.
enum AgentInputMode {
  /// Client sends `user_audio` data packets (cloud STT).
  audio('audio'),

  /// Client sends text (`lk.chat` or on-device transcripts).
  text('text');

  /// The wire value sent over RPC.
  final String value;
  const AgentInputMode(this.value);
}

/// Client-driven turn detection mode for classic assistants (`configure_turns`).
///
/// Realtime assistants reject these RPCs — treat that as "keep automatic".
enum AgentTurnDetection {
  /// Server STT owns endpointing (default when not configured).
  automatic('automatic'),

  /// Client owns end-of-turn via [AgentRpcClient.commitTurn] / [AgentRpcClient.cancelTurn].
  manual('manual');

  /// The wire value sent over RPC.
  final String value;
  const AgentTurnDetection(this.value);
}

// ─── AgentRpcClient ───────────────────────────────────────────────────────────
/// Single source of truth for all LiveKit `performRpc()` calls.
///
/// **Rules:**
/// - Only this file may call `room.localParticipant.performRpc()`.
/// - Coalesces concurrent identical calls (same method + payload) to prevent
///   the LiveKit "Bad state: Future already completed" crash.
/// - Connection-safe: returns a descriptive error string when not connected;
///   never throws to callers.
/// - The agent startup retry loop ([configureVasListeningAgent]) lives here.
@Riverpod(keepAlive: true)
class AgentRpcClient extends _$AgentRpcClient {
  // Key: 'method:jsonPayload'. Value: in-flight Future.
  // Combining method + payload ensures different payloads for the same method
  // are NOT coalesced (e.g. set_attention(capturing) vs set_attention(conversing)).
  final Map<String, Future<String>> _inFlight = {};

  /// Serializes all RPCs so the LiveKit SDK never gets overlapping
  /// [performRpc] calls (avoids "Future already completed" on late responses).
  Future<void>? _rpcChain;

  /// True while [configureVasListeningAgent] is running.
  bool _configuringVasListening = false;

  /// Identity of the agent that confirmed `set_image_captioning(true)`.
  /// A new or restarted agent forwards raw images again until it confirms.
  String? _imageCaptioningConfirmedBy;

  /// One RPC per real attention change; latest response is source of truth.
  /// Retry/backoff, coalescing and stale-ack handling live in the driver so
  /// they are unit-tested without a room.
  late final AgentAttentionDriver _attention = AgentAttentionDriver(
    send: _sendAttention,
    isTransportReady: _isAgentTransportReady,
    log: (message) => _log.info('[RPC] $message'),
  );

  /// Open note whose live words the agent should send. Part of every
  /// `set_attention(capturing)`, so the resend after a reconnect asks again.
  String? _liveNoteId;
  void Function(String noteId, {required bool granted})? _onLiveNoteReply;

  Future<String> _sendAttention(
    AgentAttentionState state, {
    required bool speakOnFailure,
  }) async {
    final noteId = state == AgentAttentionState.capturing ? _liveNoteId : null;
    final result = await _call(
      'set_attention',
      attentionPayload(state, liveNoteId: noteId),
      speakOnFailure: speakOnFailure,
    );
    if (noteId != null && !isFailure(result)) {
      _onLiveNoteReply?.call(noteId, granted: parseLiveTranscript(result));
    }
    return result;
  }

  static Map<String, dynamic> attentionPayload(
    AgentAttentionState state, {
    String? liveNoteId,
  }) => {
    'state': state.value,
    if (liveNoteId != null) ...{'live_transcript': true, 'note_id': liveNoteId},
  };

  /// Whether the agent will send the note's words. An older agent answers
  /// without the field, which means no.
  static bool parseLiveTranscript(String result) {
    try {
      final decoded = jsonDecode(result);
      return decoded is Map && decoded['live_transcript'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Asks for the words of the note that just opened. [onReply] runs for
  /// every answer, also after a reconnect in the middle of the note.
  Future<void> startLiveNote(
    String noteId, {
    required void Function(String noteId, {required bool granted}) onReply,
  }) async {
    _liveNoteId = noteId;
    _onLiveNoteReply = onReply;
    await resendCapturing();
  }

  /// The note closed: the next `set_attention` ends it on the agent.
  void clearLiveNote() {
    _liveNoteId = null;
  }

  Future<void> resendCapturing() async {
    await _attention.resend(AgentAttentionState.capturing);
  }

  /// Whether [configureVasListeningAgent] is currently running.
  bool get isConfiguringVasListening => _configuringVasListening;

  /// Last `set_attention` state the agent confirmed, or null after a flap.
  AgentAttentionState? get ackedAttention => _attention.acked;

  DateTime? _lastSpokenFailureAt;
  String? _lastSpokenFailureKey;

  static const _failureSpeakCooldown = Duration(seconds: 10);

  /// True when [result] is a transport-layer failure from [_callUnlocked].
  static bool isFailure(String result) {
    return result.startsWith('[RPC]') || result.startsWith('RPC Error');
  }

  /// LiveKit clamps below 8s; we still request 2s per TURN_HANDLING.md.
  static const Duration commitTurnResponseTimeout = Duration(seconds: 2);

  /// How long [commitTurnWithRetry] keeps retrying a lost `commit_turn`.
  static const Duration commitTurnRetryWindow = Duration(seconds: 10);

  static bool isCommitTurnCommitted(String result) {
    return result.contains('"status":"committed"') ||
        result.contains('"status": "committed"');
  }

  static bool isCommitTurnRejected(String result) {
    return result.contains('turn_detection_not_manual') ||
        result.contains('"status":"rejected"') ||
        result.contains('"status": "rejected"');
  }

  /// Parses `{"state":"capturing"|"conversing"}` from a `set_attention` body.
  static AgentAttentionState? parseAttentionState(String result) {
    return AgentAttentionSync.parseState(result);
  }

  /// Failures that can leave the user waiting for an agent reply with no response.
  static bool isUserImpactingFailure(
    String method,
    Map<String, dynamic> payload,
    String result,
  ) {
    if (!isFailure(result)) {
      return false;
    }
    if (method == 'set_attention') {
      return payload['state'] == AgentAttentionState.conversing.value;
    }
    return false;
  }

  @override
  void build() {}

  // ─── Public API ─────────────────────────────────────────────────────────────

  /// Tells the agent which attention state to enter.
  ///
  /// Skips the RPC when [ackedAttention] already matches [state] (one message
  /// per change). Concurrent calls coalesce to the latest desired state so a
  /// reconnect cannot land conversing then capturing 0.4 s later as two
  /// independent sends while the first is still in flight.
  ///
  /// Set [speakOnFailure] to false for best-effort background refreshes so a
  /// late/duplicate `set_attention` does not speak over an in-flight reply.
  Future<String> setAttention(
    AgentAttentionState state, {
    bool speakOnFailure = true,
  }) => _attention.request(state, speakOnFailure: speakOnFailure);

  /// Drop the last ack so the next [setAttention] is sent after a flap.
  void invalidateAttention({String reason = 'disconnect'}) {
    _log.info('[RPC] set_attention ack invalidated ($reason)');
    _attention.invalidate();
    _ackedOutputMode = null;
  }

  /// Ensures the agent has confirmed [state] before the caller sends text.
  ///
  /// Waits briefly for the room if it is mid-reconnect, retries transient
  /// failures with backoff, and treats a newer conflicting request as
  /// "superseded" (returns false so the caller does not send into the wrong
  /// agent state).
  Future<bool> ensureAttention(
    AgentAttentionState state, {
    bool speakOnFailure = true,
  }) async {
    final result = await _attention.ensure(
      state,
      speakOnFailure: speakOnFailure,
    );
    if (result != AttentionEnsureResult.acked) {
      _log.warning(
        '[RPC] ensureAttention(${state.value}) → ${result.name} '
        '(acked=${_attention.acked?.value})',
      );
    }
    return result == AttentionEnsureResult.acked;
  }

  bool _isAgentTransportReady() {
    final room = ref.read(liveKitControllerProvider.notifier).room;
    if (room == null || room.localParticipant == null) {
      return false;
    }
    if (room.connectionState != ConnectionState.connected) {
      return false;
    }
    return ref.read(liveKitControllerProvider).agent?.participant != null;
  }

  /// Explicit user barge-in: cancel in-flight LLM/TTS and mark the turn
  /// interrupted. Backend must handle method `interrupt`.
  ///
  /// Failures are silent — older agents may not implement this yet. Callers
  /// restore [AgentAttentionState.conversing] so STT stays armed.
  Future<String> interruptAgent() =>
      _call('interrupt', {}, speakOnFailure: false);

  /// Declares on-device image captioning so Narrative skips cloud captioning
  /// of raw `user_image` JPEGs. Client still sends `user_image_caption`.
  Future<String> setImageCaptioning(bool enabled) => _call(
    'set_image_captioning',
    {'enabled': enabled},
    speakOnFailure: false,
  );

  /// Opt into client-driven endpointing (`configure_turns`). Classic only.
  ///
  /// Call once after join / rejoin when hybrid Smart Turn owns EOT. Realtime
  /// assistants return unsupported — leave automatic mode in that case.
  Future<String> configureTurns(AgentTurnDetection mode) => _call(
    'configure_turns',
    {'turn_detection': mode.value},
    speakOnFailure: false,
  );

  /// Hybrid Smart Turn end-of-utterance: flush reliable `user_audio` first,
  /// then commit with a client [turnSeq] (idempotent on retry).
  Future<String> commitTurn(int turnSeq) => _call(
    'commit_turn',
    {'turn_seq': turnSeq},
    speakOnFailure: false,
    responseTimeout: commitTurnResponseTimeout,
  );

  /// Retries [commitTurn] with the same [turnSeq] on transport failure until
  /// [maxDuration] has passed (a network blip or a room rejoin can outlast a
  /// few quick tries). Safe to repeat: the server treats a duplicate seq as
  /// an idempotent no-op (TURN_HANDLING.md).
  Future<String> commitTurnWithRetry(
    int turnSeq, {
    Duration maxDuration = commitTurnRetryWindow,
  }) async {
    final watch = Stopwatch()..start();
    var backoff = const Duration(milliseconds: 150);
    var attempt = 0;
    String result = '';
    while (true) {
      attempt++;
      result = await commitTurn(turnSeq);
      if (!isFailure(result)) {
        return result;
      }
      _log.warning(
        '[RPC] commit_turn($turnSeq) attempt $attempt failed '
        '(${watch.elapsedMilliseconds} ms): $result',
      );
      if (watch.elapsed + backoff >= maxDuration) {
        return result;
      }
      await Future<void>.delayed(backoff);
      if (backoff < const Duration(seconds: 1)) {
        backoff *= 2;
      }
    }
  }

  /// Discard a pending (uncommitted) manual turn — wake-word dismiss / abort.
  Future<String> cancelTurn() =>
      _call('cancel_turn', {}, speakOnFailure: false);

  /// Last output mode the agent confirmed this connection. Cleared with the
  /// attention ack on every flap, so a reconnect always resends.
  AgentOutputMode? _ackedOutputMode;

  /// Sets the agent's audio output mode. Skipped when the agent already
  /// confirmed [mode]: the RPC took 300–400 ms in the field and the agent
  /// did not start the turn until it had answered — on a fullOnDevice session
  /// it was `text` on every single turn.
  Future<String> setOutputMode(AgentOutputMode mode) async {
    if (_ackedOutputMode == mode) {
      _log.info('[RPC] set_output_mode(${mode.value}) skipped — already acked');
      return 'skipped — already acked';
    }
    final result = await _call('set_output_mode', {'output': mode.value});
    if (!isFailure(result)) {
      _ackedOutputMode = mode;
    }
    return result;
  }

  /// Declares whether conversational input is `user_audio` or text.
  ///
  /// Classic only; realtime assistants return unsupported — treat as no-op.
  Future<String> setInputMode(AgentInputMode mode) =>
      _call('set_input_mode', {'input': mode.value}, speakOnFailure: false);

  /// Switches the live session's cloud STT/TTS language (`set_language`).
  /// In-session only: the profile's `languageCode` seeds the next session.
  /// Classic only; realtime assistants and older agents return unsupported.
  Future<String> setLanguage(String code) =>
      _call('set_language', {'language': code}, speakOnFailure: false);

  /// Languages the cloud STT can transcribe (`get_stt_languages`).
  Future<String> getSttLanguages() =>
      _call('get_stt_languages', {}, speakOnFailure: false);

  /// Languages the cloud TTS can speak (`get_tts_languages`).
  Future<String> getTtsLanguages() =>
      _call('get_tts_languages', {}, speakOnFailure: false);

  /// True when a `set_language` reply says the session now uses it.
  static bool isSetLanguageOk(String result) {
    if (isFailure(result)) {
      return false;
    }
    try {
      final decoded = jsonDecode(result);
      return decoded is Map && decoded['status'] == 'ok';
    } catch (_) {
      return false;
    }
  }

  /// Syncs [set_image_captioning] — true only when captions run on the phone
  /// (full on-device, or an own-key session on a phone that captions).
  Future<void> syncImageCaptioningFromPipeline() async {
    final mode = ref.read(liveKitControllerProvider).voiceSessionMode;
    final enabled = ImageCaptioningRpcPolicy.enabled(
      mode: mode,
      phoneCanCaption: VlmCapability.isPlatformVlmCapable,
      captionEnabled: VisionPipelineConfig.captionEnabled,
      ownKeyVision: VlmCapability.runsWithOwnKey,
    );
    final agentIdentity = ref.read(liveKitControllerProvider).agent?.identity;
    final result = await setImageCaptioning(enabled);
    _imageCaptioningConfirmedBy =
        enabled && ImageCaptioningRpcPolicy.confirmsEnabled(result)
        ? agentIdentity
        : null;
    _log.info('[RPC] set_image_captioning($enabled): $result');
  }

  /// The agent in the room confirmed `set_image_captioning(true)`: it drops
  /// raw `user_image` for Narrative and uses the on-device captions instead.
  bool get isImageCaptioningConfirmed {
    final confirmedBy = _imageCaptioningConfirmedBy;
    return confirmedBy != null &&
        confirmedBy == ref.read(liveKitControllerProvider).agent?.identity;
  }

  /// Shows [message] in the active chat and speaks it when on-device TTS is ready.
  ///
  /// Used for quota exceeded, agent unavailable, and similar user-facing hints.
  Future<void> deliverUserFacingMessage(
    String message, {
    String? dedupeKey,
    bool speakOnVas = true,
    String? sessionId,
    bool suppressNotification = true,
  }) async {
    if (!ref.mounted) {
      return;
    }

    final key = dedupeKey ?? message;
    final now = DateTime.now();
    if (_lastSpokenFailureKey == key &&
        _lastSpokenFailureAt != null &&
        now.difference(_lastSpokenFailureAt!) < _failureSpeakCooldown) {
      return;
    }

    _lastSpokenFailureKey = key;
    _lastSpokenFailureAt = now;

    final overlay = ref.read(chatOverlayNotifierProvider.notifier);
    overlay.setTyping(false);
    overlay.addMessage(
      chat.ChatMessage.ai(content: message, sessionId: sessionId),
      suppressNotification: suppressNotification,
    );

    if (!speakOnVas || !_vasCanSpeakFailureHint()) {
      return;
    }

    final spokenText = _truncateSpokenUserMessage(message);
    _log.info(
      '[RPC] Speaking user-facing message (${spokenText.length} chars)',
    );
    try {
      await ref.read(ttsAudioServiceProvider.notifier).speak(spokenText);
    } catch (e, st) {
      _log.warning('[RPC] User-facing message TTS failed: $e', e, st);
    }
  }

  /// VAS / hybrid: retry [attention] then `set_output_mode`.
  /// Returns applied [AgentTurnDetection], or null if skipped/failed.
  Future<AgentTurnDetection?> configureVasListeningAgent({
    required AgentOutputMode outputMode,
    required bool Function() isCancelled,
    AgentAttentionState attention = AgentAttentionState.capturing,
    Duration initialDelay = const Duration(milliseconds: 500),
    AgentTurnDetection? turnDetection,
  }) async {
    if (_configuringVasListening) {
      _log.info('[RPC] VAS listening config already in flight — skipping');
      return null;
    }
    _configuringVasListening = true;
    try {
      return await _configureAgentAttentionAndOutput(
        label: 'VAS',
        attention: attention,
        outputMode: outputMode,
        isCancelled: isCancelled,
        initialDelay: initialDelay,
        turnDetection: turnDetection,
      );
    } finally {
      _configuringVasListening = false;
    }
  }

  Future<AgentTurnDetection?> _configureAgentAttentionAndOutput({
    required String label,
    required AgentAttentionState attention,
    required AgentOutputMode outputMode,
    required bool Function() isCancelled,
    required Duration initialDelay,
    AgentTurnDetection? turnDetection,
  }) async {
    const maxAttempts = 3;
    const retryDelay = Duration(seconds: 2);

    if (initialDelay > Duration.zero) {
      await Future<void>.delayed(initialDelay);
    }

    String attResult = '';
    for (int attempt = 1; attempt <= maxAttempts; attempt++) {
      if (isCancelled()) {
        _log.info('[RPC] $label config aborted: session no longer active');
        return null;
      }
      attResult = await setAttention(
        attention,
        speakOnFailure: attempt == maxAttempts,
      );
      final ok = !isFailure(attResult);
      if (ok) {
        _log.info(
          '[RPC] $label set_attention(${attention.value}) OK '
          '(attempt $attempt): $attResult',
        );
        break;
      }
      _log.warning(
        '[RPC] $label set_attention attempt $attempt/$maxAttempts '
        'failed: $attResult',
      );
      if (attempt < maxAttempts) {
        await Future<void>.delayed(retryDelay);
      }
    }

    if (isFailure(attResult)) {
      _log.warning(
        '[RPC] $label set_attention failed after $maxAttempts attempts',
      );
      return null;
    }

    if (isCancelled()) {
      return null;
    }
    final modeResult = await setOutputMode(outputMode);
    _log.info('[RPC] $label set_output_mode(${outputMode.value}): $modeResult');
    if (isFailure(modeResult) && !isCancelled()) {
      await Future<void>.delayed(retryDelay);
      if (isCancelled()) {
        return null;
      }
      final retryMode = await setOutputMode(outputMode);
      _log.info(
        '[RPC] $label set_output_mode(${outputMode.value}) retry: $retryMode',
      );
    }

    if (isCancelled()) {
      return null;
    }
    await syncImageCaptioningFromPipeline();

    if (isCancelled()) {
      return null;
    }
    final inputMode = outputMode == AgentOutputMode.text
        ? AgentInputMode.text
        : AgentInputMode.audio;
    final inputResult = await setInputMode(inputMode);
    _log.info('[RPC] $label set_input_mode(${inputMode.value}): $inputResult');

    if (turnDetection == null || isCancelled()) {
      return null;
    }
    final turnResult = await configureTurns(turnDetection);
    _log.info(
      '[RPC] $label configure_turns(${turnDetection.value}): $turnResult',
    );
    if (isFailure(turnResult)) {
      return null;
    }
    return turnDetection;
  }

  // ─── Private transport ───────────────────────────────────────────────────────

  Future<String> _call(
    String method,
    Map<String, dynamic> payload, {
    bool speakOnFailure = true,
    Duration? responseTimeout,
  }) async {
    final previous = _rpcChain;
    final gate = Completer<void>();
    _rpcChain = gate.future;
    if (previous != null) {
      await previous;
    }

    try {
      return await _callUnlocked(
        method,
        payload,
        speakOnFailure: speakOnFailure,
        responseTimeout: responseTimeout,
      );
    } finally {
      if (!gate.isCompleted) {
        gate.complete();
      }
      if (identical(_rpcChain, gate.future)) {
        _rpcChain = null;
      }
    }
  }

  Future<String> _callUnlocked(
    String method,
    Map<String, dynamic> payload, {
    bool speakOnFailure = true,
    Duration? responseTimeout,
  }) async {
    final room = ref.read(liveKitControllerProvider.notifier).room;
    final agent = ref.read(liveKitControllerProvider).agent;

    // Connection guards — return descriptive strings, never throw.
    if (room == null || room.localParticipant == null) {
      const msg = '[RPC] Not connected to room';
      _log.warning(msg);
      if (speakOnFailure) {
        _maybeSpeakUserImpactingFailure(method, payload, msg);
      }
      return msg;
    }
    if (room.connectionState != ConnectionState.connected) {
      final msg = '[RPC] Room not ready: ${room.connectionState.name}';
      _log.warning(msg);
      return msg;
    }
    if (agent == null || agent.participant == null) {
      const msg = '[RPC] Agent participant not available';
      _log.warning(msg);
      if (speakOnFailure) {
        _maybeSpeakUserImpactingFailure(method, payload, msg);
      }
      return msg;
    }

    final encodedPayload = jsonEncode(payload);
    // Key combines method + payload so different arg values are NOT coalesced.
    final key = '$method:$encodedPayload';

    if (_inFlight.containsKey(key)) {
      _log.fine('[RPC] $method — coalescing with in-flight request');
      return _inFlight[key]!;
    }

    _log.info('[RPC] → $method');

    final completer = Completer<String>();
    _inFlight[key] = completer.future;

    try {
      final result = await room.localParticipant!.performRpc(
        PerformRpcParams(
          destinationIdentity: agent.identity,
          method: method,
          payload: encodedPayload,
          responseTimeoutMs:
              responseTimeout ?? const Duration(milliseconds: 15000),
        ),
      );
      _log.info('[RPC] done $method');
      completer.complete(result);
    } catch (e) {
      final detail = e is RpcError
          ? 'code=${e.code} message=${e.message}'
          : e.toString();
      _log.warning('[RPC] failed $method: $detail');
      final err = 'RPC Error: $detail';
      completer.complete(err);
      if (speakOnFailure) {
        _maybeSpeakUserImpactingFailure(method, payload, err);
      }
    } finally {
      _inFlight.remove(key);
    }

    return completer.future;
  }

  void _maybeSpeakUserImpactingFailure(
    String method,
    Map<String, dynamic> payload,
    String result,
  ) {
    if (!isUserImpactingFailure(method, payload, result)) {
      return;
    }
    unawaited(_notifyUserImpactingFailure(result));
  }

  bool _vasCanSpeakFailureHint() {
    if (!ref.mounted) {
      return false;
    }
    if (!VasCapability.isOnDeviceSpeechSupported()) {
      return false;
    }
    final device = ref.read(liveKitControllerProvider).device;
    if (!VasCapability.isSupported(device)) {
      return false;
    }
    // A note is open: show the hint in chat only. Speaking it would put
    // TTS on Android's NPU and take Whisper from the note's Nemotron ASR.
    if (ref.read(isNoteTakingActiveProvider)) {
      return false;
    }
    final registry = ref.read(modelRegistryProvider);
    final vadReady = registry[ModelId.vad]?.isReady ?? false;
    final ttsReady = registry[ModelId.tts]?.isReady ?? false;
    return vadReady && ttsReady;
  }

  /// Non-VAS LiveKit path (e.g. Android cloud agent) — top overlay alert.
  bool _shouldShowTopAlertFailureHint() {
    if (!ref.mounted) {
      return false;
    }
    final device = ref.read(liveKitControllerProvider).device;
    return !VasCapability.isSupported(device);
  }

  String _userMessageForFailure(String result) {
    if (result.contains('Agent participant not available')) {
      return InteractionConstants.agentParticipantUnavailableTts;
    }
    if (result.contains('Not connected to room')) {
      return InteractionConstants.agentConnectionUnavailableTts;
    }
    return InteractionConstants.agentRpcUnavailableTts;
  }

  Future<void> _notifyUserImpactingFailure(String result) async {
    if (!ref.mounted) {
      return;
    }

    final useTts = _vasCanSpeakFailureHint();
    final useChat = useTts || _shouldShowTopAlertFailureHint();
    if (!useChat) {
      return;
    }

    final message = _userMessageForFailure(result);
    await deliverUserFacingMessage(
      message,
      dedupeKey: result,
      speakOnVas: useTts,
    );
  }

  String _truncateSpokenUserMessage(String message) {
    if (message.contains('status_code=') ||
        message.contains('PlatformException')) {
      return 'Something went wrong with the assistant. Please try again.';
    }
    if (message.length <= 120) {
      return message;
    }
    return '${message.substring(0, 117)}…';
  }
}
