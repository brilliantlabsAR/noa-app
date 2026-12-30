import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

final _log = Logger('HaloAudioTxBridge');

/// Native 10ms LC3 Audio-TX pacer (Android HandlerThread / iOS DispatchQueue).
///
/// Flutter still encodes PCM → LC3; native owns cadence + GATT write so UI load
/// cannot stretch Halo playback. Phone speaker / earphones stay on
/// [TtsAudioBridge] / AVAudioEngine (already hardware-paced).
///
/// Frames are coalesced into [enqueueBatch] IPC calls (fire-and-forget) so the
/// LC3 encoder loop is not blocked on MethodChannel round-trips. Coalesce uses
/// a microtask (not a UI [Timer]) so VAD/WW load cannot delay the flush window.
class HaloAudioTxBridge {
  HaloAudioTxBridge._();

  static const _channelName = 'xyz.brilliant.noa/halo_audio_tx';
  static const _eventsName = 'xyz.brilliant.noa/halo_audio_tx_events';

  /// Max frames per native IPC (10ms each → up to ~100ms audio per call).
  static const int batchMaxFrames = 10;

  /// Soft yield when native TX queue is healthy.
  static const Duration bleYieldStep = Duration(milliseconds: 10);
  static const Duration bleYieldMax = Duration(milliseconds: 60);

  /// Deeper soft-yield while queue is shallow (GATT contention → stretch).
  static const Duration bleYieldStepShallow = Duration(milliseconds: 12);
  static const Duration bleYieldMaxShallow = Duration(milliseconds: 120);

  /// Longest soft-yield while underrunning / under phone pressure.
  static const Duration bleYieldStepPressure = Duration(milliseconds: 16);
  static const Duration bleYieldMaxPressure = Duration(milliseconds: 200);

  /// Local TTS encode can outrun realtime BLE (~10ms/frame). Pause producers
  /// above [backpressureHighFrames] until depth falls to [backpressureLowFrames]
  /// so the native queue never has to drop frames mid-utterance.
  /// Keep well below native maxFrames (500) so start bursts never hit drop-oldest.
  /// Prefer a fuller native buffer (~1s+) so GATT/display stalls do not
  /// drain to underrun comfort (heard as dropouts). Still below maxFrames.
  static const int backpressureHighFrames = 180; // ~1.8s
  static const int backpressureLowFrames = 100; // ~1.0s
  static const Duration backpressureStep = Duration(milliseconds: 15);
  static const Duration backpressureMax = Duration(milliseconds: 4000);

  static const Duration _unboundEnqueueWarnInterval = Duration(seconds: 2);

  /// Log cadence while TX is active (BG chop diagnosis under phone pressure).
  static const Duration _metricsInterval = Duration(seconds: 5);
  static const int _pressureUnderrunSkips = 20;
  static const int _pressureDrops = 5;
  static const int _pressureHighWater = 400;
  static Timer? _metricsTimer;
  static int _lastLoggedUnderrunSkips = 0;
  static int _lastLoggedDrops = 0;

  /// LC3 frames handed to the pacer since launch — per reply, compare the
  /// delta with Halo's frame.speaker.stats (SPKSTATS) to find lost audio.
  static int _framesEnqueued = 0;
  static int _lastLoggedEnqueued = 0;

  static const MethodChannel _channel = MethodChannel(_channelName);
  static const EventChannel _events = EventChannel(_eventsName);

  static bool get isSupportedPlatform =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static StreamSubscription<dynamic>? _eventSub;
  static Completer<void>? _emptyCompleter;
  static bool _bound = false;

  static final List<Uint8List> _pending = <Uint8List>[];
  static bool _flushScheduled = false;

  /// True while local coalesce buffer may still hold frames.
  static bool _localTransmitting = false;

  /// Last known native transmitting (depth > 0, underrun grace, or pacing).
  static bool _nativeTransmitting = false;

  static DateTime? _lastUnboundEnqueueWarnAt;

  /// Optional: DeviceController clears armed/TX state when native reports link loss.
  static void Function()? onNativeLinkLost;

  /// True after a successful [bind] on this process.
  static bool get isBound => _bound;

  /// True while Halo Audio TX is (or may be) writing LC3 over BLE.
  ///
  /// Includes native underrun-grace window so [HaloDeviceBus] keeps yielding
  /// during brief encode/IPC stalls mid-utterance.
  static bool get isTransmitting =>
      _bound &&
      (_localTransmitting || _nativeTransmitting || _pending.isNotEmpty);

  /// True when real speech/TTS frames are queued (not comfort/underrun-only).
  ///
  /// Use this for [BleTrafficClass.displayHeavy] / photo deferral so keep-alive
  /// comfort pads and empty-queue grace do not stall sprite/text writes.
  static bool get isSpeechTransmitting =>
      _bound && (_pending.isNotEmpty || _nativeSpeechDepth > 0);

  static bool _ttsPlaybackHold = false;

  /// TTS thinking-arm through drain — display/photo must not touch GATT.
  static bool get playbackOwnsGatt => _ttsPlaybackHold || isTransmitting;

  static void beginTtsPlaybackHold() {
    _ttsPlaybackHold = true;
  }

  static void endTtsPlaybackHold() {
    _ttsPlaybackHold = false;
  }

  /// Last known native queue depth (speech frames only).
  static int _nativeSpeechDepth = 0;

  /// Speech frames still queued (Dart pending + last native depth), for logs.
  static int get speechFramesQueued => _pending.length + _nativeSpeechDepth;

  /// Consecutive iOS link losses that look like a stuck write path: the
  /// native manager stayed busy after at most [_stuckMaxFramesSent] frames
  /// while the stream had queued audio. Reset by a stream that drains
  /// normally, by any other kind of link loss and by [resetStuckStrikes].
  static int get stuckStrikes => _stuckStrikes;
  static int _stuckStrikes = 0;

  /// One GATT write carries up to 12 frames; a congested but working link
  /// gets well past that before 600 ms of busy, a stuck one does not.
  static const int _stuckMaxFramesSent = 12;

  static void resetStuckStrikes() {
    _stuckStrikes = 0;
  }

  /// [fresh] asks iOS for a new CoreBluetooth manager instead of reusing the
  /// one that got stuck (ignored on Android).
  static Future<bool> bind({
    required String remoteId,
    bool fresh = false,
  }) async {
    if (!isSupportedPlatform) {
      return false;
    }
    // Clear stale coalesce state from a previous bind/link_lost cycle.
    _flushScheduled = false;
    _pending.clear();
    _localTransmitting = false;
    _nativeTransmitting = false;
    _nativeSpeechDepth = 0;
    try {
      _ensureEventListen();
      final ok = await _channel.invokeMethod<bool>('bind', {
        'remoteId': remoteId,
        'fresh': fresh,
      });
      _bound = ok == true;
      if (!_bound) {
        _log.warning('[HALO_TX] Native bind failed for $remoteId — Dart pacer');
      } else {
        _log.info(
          '[HALO_TX] Native pacer bound remoteId=$remoteId'
          '${fresh ? ' (fresh manager)' : ''}',
        );
      }
      return _bound;
    } catch (e) {
      _bound = false;
      _log.warning('[HALO_TX] Native bind error: $e — Dart pacer');
      return false;
    }
  }

  /// Fire-and-forget single-frame enqueue (coalesced into batches).
  static void enqueue(Uint8List frame) {
    if (!_bound) {
      _warnUnboundEnqueue();
      return;
    }
    _pending.add(frame);
    _framesEnqueued++;
    _localTransmitting = true;
    _nativeTransmitting = true;
    if (_pending.length >= batchMaxFrames) {
      _flushPending();
    } else {
      _scheduleFlushMicrotask();
    }
  }

  /// Pause TTS / encode producers when the native LC3 queue is deep.
  ///
  /// Without this, encode fills the pacer faster than 10ms realtime drain and
  /// overflow drops audio (heard as TTS skipping / "eating" words).
  static Future<void> awaitSpaceIfNeeded() async {
    if (!_bound) {
      return;
    }
    _flushPending();
    // Include local coalesce so we do not race ahead of IPC flush.
    Future<int> totalDepth() async =>
        (await bufferedFrames()) + _pending.length;
    final depth = await totalDepth();
    if (depth < backpressureHighFrames) {
      return;
    }
    if (_log.isLoggable(Level.FINE)) {
      _log.fine(
        '[HALO_TX] backpressure — waiting for space (depth=$depth '
        'high=$backpressureHighFrames)',
      );
    }
    final start = DateTime.now();
    while (DateTime.now().difference(start) < backpressureMax) {
      await Future<void>.delayed(backpressureStep);
      _flushPending();
      final n = await totalDepth();
      if (n <= backpressureLowFrames) {
        return;
      }
    }
    if (_log.isLoggable(Level.FINE)) {
      _log.fine(
        '[HALO_TX] backpressure timeout — continuing '
        '(depth=${await totalDepth()})',
      );
    }
  }

  /// Soft-yield for [HaloDeviceBus] before a non-audio BLE write.
  ///
  /// Deepens wait while the native queue is shallow so display/control writes
  /// leave clear GATT slots for the 10ms Audio-TX pacer. Samples [txStats] once
  /// for yield depth, delays without mid-loop IPC, then syncs transmitting
  /// (covers underrun grace).
  static Future<void> yieldForAudioTxIfNeeded() async {
    if (!_bound) {
      return;
    }
    if (!isTransmitting) {
      // Cheap local check first; sync once if we might still be in grace.
      await _syncTransmittingFromNative();
      if (!isTransmitting) {
        return;
      }
    }
    final stats = await txStats();
    final pressure = isTxPressure(stats);
    final healthy = !pressure && stats?['healthy'] == true;
    final Duration max;
    final Duration step;
    if (pressure) {
      max = bleYieldMaxPressure;
      step = bleYieldStepPressure;
    } else if (healthy) {
      max = bleYieldMax;
      step = bleYieldStep;
    } else {
      max = bleYieldMaxShallow;
      step = bleYieldStepShallow;
    }
    final start = DateTime.now();
    while (isTransmitting && DateTime.now().difference(start) < max) {
      await Future<void>.delayed(step);
    }
    // Final sync so callers see drained/grace state without per-step IPC.
    await _syncTransmittingFromNative();
  }

  /// True when native TX stats show the queue is currently under stress.
  ///
  /// Used by [HaloDeviceBus] so display writes do not steal GATT slots while
  /// Halo is already comfort-padding (heard as chop under phone CPU load).
  /// Uses live depth/health only — cumulative underrun counters are for logs.
  static bool isTxPressure(Map<String, dynamic>? stats) {
    if (stats == null) {
      return false;
    }
    final depth = _asInt(stats['depth']);
    final transmitting = stats['transmitting'] == true;
    // depth==0 while transmitting ⇒ already in underrun comfort path.
    if (transmitting && depth == 0) {
      return true;
    }
    if (transmitting && stats['healthy'] != true) {
      return true;
    }
    return false;
  }

  /// Cumulative counters crossed diagnostic thresholds (log-only).
  static bool _isTxPressureForLog(Map<String, dynamic> stats) {
    if (isTxPressure(stats)) {
      return true;
    }
    final underrun = _asInt(stats['underrunSkips']);
    final drops = _asInt(stats['drops']);
    final highWater = _asInt(stats['highWater']);
    return underrun >= _pressureUnderrunSkips ||
        drops >= _pressureDrops ||
        highWater >= _pressureHighWater;
  }

  /// Native underrun/busy/drop counters (null if unbound / unsupported).
  static Future<Map<String, dynamic>?> txStats() async {
    if (!_bound) {
      return null;
    }
    try {
      final raw = await _channel.invokeMethod<dynamic>('txStats');
      if (raw is Map) {
        final map = Map<String, dynamic>.from(raw);
        _applyNativeTransmitting(map['transmitting'] == true);
        _applyNativeSpeechDepth(map['depth']);
        return map;
      }
      return null;
    } catch (e) {
      _log.fine('[HALO_TX] txStats error: $e');
      return null;
    }
  }

  /// Drops every queued frame. [reason] names the caller: a clear that lands
  /// while a reply is queueing cuts its start, so each one is logged
  /// with what it discarded.
  static Future<void> clear({String reason = 'unknown'}) async {
    if (!_bound) {
      return;
    }
    final dartFrames = _pending.length;
    _flushScheduled = false;
    _pending.clear();
    _localTransmitting = false;
    _nativeTransmitting = false;
    _nativeSpeechDepth = 0;
    _stopMetricsTimer();
    // The queue is empty now. A waitUntilEmpty() already in flight (TTS drain
    // when a barge clears mid-sentence) would otherwise sit out its whole
    // timeout: native does not emit an empty event for a clear.
    final waiter = _emptyCompleter;
    if (waiter != null && !waiter.isCompleted) {
      waiter.complete();
    }
    try {
      final res = await _channel.invokeMethod<Object?>('clear');
      // A depth event sent before the clear can land after the reset above
      // and bring back the old count (false "speechInFlight" warnings).
      if (_pending.isEmpty) {
        _nativeSpeechDepth = 0;
      }
      final map = res is Map ? res : const {};
      final nativeFrames = (map['frames'] as num?)?.toInt() ?? -1;
      final started = map['started'] == true;
      _log.info(
        '[HALO_TX] clear reason=$reason discarded native=$nativeFrames '
        'dart=$dartFrames streamStarted=$started '
        'sentThisStream=${map['sentSpeech'] ?? -1} '
        'lastSendAgoMs=${map['sinceWriteMs'] ?? -1}',
      );
    } catch (e) {
      _log.fine('[HALO_TX] clear error: $e');
    }
  }

  /// Plays out what is queued, then stops without the underrun comfort pad.
  /// Use when a reply ended normally; [clear] is for cutting it off. A frame
  /// enqueued later cancels this and the stream goes on as usual.
  static Future<void> finish({required String reason}) async {
    if (!_bound) {
      return;
    }
    _flushPending();
    try {
      final frames = await _channel.invokeMethod<int>('finish');
      _log.info('[HALO_TX] finish reason=$reason playingOut=${frames ?? -1}');
    } catch (e) {
      _log.warning('[HALO_TX] finish error: $e');
    }
  }

  static Future<void> stop() async {
    if (!isSupportedPlatform) {
      return;
    }
    _flushScheduled = false;
    _pending.clear();
    _localTransmitting = false;
    _nativeTransmitting = false;
    _nativeSpeechDepth = 0;
    _stopMetricsTimer();
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (e) {
      _log.fine('[HALO_TX] stop error: $e');
    } finally {
      _bound = false;
    }
  }

  static Future<int> bufferedFrames() async {
    if (!_bound) {
      return 0;
    }
    _flushPending();
    try {
      final raw = await _channel.invokeMethod<dynamic>('bufferedFrames');
      if (raw is Map) {
        final map = Map<String, dynamic>.from(raw);
        _applyNativeTransmitting(map['transmitting'] == true);
        final depth = map['depth'];
        final depthInt = depth is int
            ? depth
            : (depth is num ? depth.toInt() : 0);
        _nativeSpeechDepth = depthInt;
        return depthInt;
      }
      // Legacy int response (older native builds).
      if (raw is int) {
        _nativeSpeechDepth = raw;
        return raw;
      }
      return 0;
    } catch (_) {
      return 0;
    }
  }

  /// Resolves when the native queue drains (or [timeout] elapses).
  ///
  /// Returns true when the queue actually drained, false on timeout. A caller
  /// that expects a drained queue (e.g. straight after [clear]) should treat
  /// false as a stalled transport and call [reportTransportStalled]; callers
  /// timing out against an estimated playback duration should not.
  ///
  /// Does **not** treat depth==0 during underrun grace as drained — waits for
  /// the native `empty` event (or timeout) so bus yield stays active.
  static Future<bool> waitUntilEmpty({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    if (!_bound) {
      return true;
    }
    _flushPending();
    // Completer before arm/query so a drain event cannot be missed.
    final c = Completer<void>();
    _emptyCompleter = c;
    try {
      try {
        await _channel.invokeMethod<void>('armEmpty');
      } catch (_) {}
      await _syncTransmittingFromNative();
      final n = await bufferedFrames();
      if ((!isTransmitting && n <= 0) || c.isCompleted) {
        _localTransmitting = false;
        _nativeTransmitting = false;
        return true;
      }
      var drained = true;
      await c.future.timeout(
        timeout,
        onTimeout: () {
          drained = false;
        },
      );
      return drained;
    } finally {
      if (identical(_emptyCompleter, c)) {
        _emptyCompleter = null;
      }
      // Empty event means grace exhausted; clear both flags.
      _localTransmitting = false;
      _nativeTransmitting = false;
      unawaited(_logTxStatsIfAny());
    }
  }

  /// Forces a rebind after the transport accepted frames but stopped draining.
  ///
  /// Without this the speaker goes silent for the rest of the process: frames
  /// keep being enqueued, [enqueue] drops them once unbound, and nothing else
  /// notices. Reuses the link-lost path so DeviceController tears the TX down
  /// and the next utterance does a full restart.
  static void reportTransportStalled(String reason) {
    if (!_bound) {
      return;
    }
    _log.warning('[HALO_TX] Transport stalled ($reason) — forcing rebind');
    _handleNativeLinkLost();
  }

  /// Reports a stall only when frames are genuinely stuck.
  ///
  /// A drain timeout on its own is not proof. The native pacer can keep
  /// reporting `transmitting` through its underrun-comfort grace with an empty
  /// queue, so treating every timeout as a stall would tear down and rebind a
  /// healthy transport — adding a bind + warm-up to the next reply, possibly on
  /// every mic arm. Frames still queued after a [clear] are real evidence.
  ///
  /// Returns true when a stall was reported.
  static Future<bool> reportStallIfQueueStuck(String reason) async {
    if (!_bound) {
      return false;
    }
    // Bound the probe: a wedged native side may never answer the channel, and
    // this runs on the mic-arm path. A probe that never returns is itself
    // evidence the transport is gone, so time out into a stall rather than
    // hanging the caller.
    int depth;
    try {
      depth = await bufferedFrames().timeout(_stallProbeTimeout);
    } on TimeoutException {
      reportTransportStalled('$reason depth-probe-timeout');
      return true;
    }
    if (depth <= 0) {
      _log.info(
        '[HALO_TX] drain timeout ($reason) with an empty queue — not a stall',
      );
      return false;
    }
    reportTransportStalled('$reason depth=$depth');
    return true;
  }

  /// Upper bound on the post-timeout depth probe (mic-arm path).
  static const Duration _stallProbeTimeout = Duration(milliseconds: 400);

  static Future<void> _syncTransmittingFromNative() async {
    final stats = await txStats();
    if (stats == null) {
      return;
    }
    _applyNativeTransmitting(stats['transmitting'] == true);
  }

  static void _applyNativeTransmitting(bool transmitting) {
    _nativeTransmitting = transmitting;
    if (transmitting) {
      _localTransmitting = true;
      _ensureMetricsTimer();
    } else if (_pending.isEmpty) {
      _localTransmitting = false;
      _stopMetricsTimer();
    }
  }

  static void _applyNativeSpeechDepth(Object? depth) {
    if (depth is int) {
      _nativeSpeechDepth = depth;
    } else if (depth is num) {
      _nativeSpeechDepth = depth.toInt();
    }
  }

  static Future<void> _logTxStatsIfAny({String reason = 'drain'}) async {
    final stats = await txStats();
    if (stats == null) {
      return;
    }
    final underrun = _asInt(stats['underrunSkips']);
    final drops = _asInt(stats['drops']);
    final highWater = _asInt(stats['highWater']);
    final busy = _asInt(stats['busyRetries']);
    final comfort = _asInt(stats['comfortWrites']);
    final depth = stats['depth'];
    final transmitting = stats['transmitting'];
    final pressure = _isTxPressureForLog(stats);
    final deltaUnderrun = underrun - _lastLoggedUnderrunSkips;
    final deltaDrops = drops - _lastLoggedDrops;
    _lastLoggedUnderrunSkips = underrun;
    _lastLoggedDrops = drops;
    final deltaEnqueued = _framesEnqueued - _lastLoggedEnqueued;
    _lastLoggedEnqueued = _framesEnqueued;
    final line =
        '[HALO_TX][METRICS][$reason] depth=$depth '
        'enqueued=$_framesEnqueued(+$deltaEnqueued) '
        'transmitting=$transmitting '
        'highWater=$highWater '
        'underrunSkips=$underrun(+$deltaUnderrun) '
        'busyRetries=$busy '
        'drops=$drops(+$deltaDrops) '
        'catchUpWrites=${stats['catchUpWrites']} '
        'comfortWrites=$comfort '
        // Late start = firmware speaker sat empty before the reply's first
        // frames; correlate with clipped-first-word reports.
        'streamStarts=${_asInt(stats['streamStarts'])} '
        'lastStart=${_asInt(stats['lastStartDepth'])}f'
        '/${_asInt(stats['lastStartWaitedMs'])}ms';
    if (pressure) {
      _log.warning('$line pressure=true');
    } else {
      // The end-of-reply line is one per reply: keep it in release builds so
      // a clipped reply can be matched with Halo's SPKSTATS.
      if (kDebugMode || reason == 'drain') {
        _log.info(line);
      }
    }
  }

  static int _asInt(Object? v) {
    if (v is int) {
      return v;
    }
    if (v is num) {
      return v.toInt();
    }
    return 0;
  }

  static void _ensureMetricsTimer() {
    if (_metricsTimer != null) {
      return;
    }
    _metricsTimer = Timer.periodic(_metricsInterval, (_) {
      if (!isTransmitting) {
        _metricsTimer?.cancel();
        _metricsTimer = null;
        return;
      }
      unawaited(_logTxStatsIfAny(reason: 'periodic'));
    });
  }

  static void _stopMetricsTimer() {
    _metricsTimer?.cancel();
    _metricsTimer = null;
  }

  static void _warnUnboundEnqueue() {
    final now = DateTime.now();
    final last = _lastUnboundEnqueueWarnAt;
    if (last != null && now.difference(last) < _unboundEnqueueWarnInterval) {
      return;
    }
    _lastUnboundEnqueueWarnAt = now;
    _log.warning(
      '[HALO_TX] enqueue while unbound — LC3 frames dropped '
      '(speaker will stay silent until rebind)',
    );
  }

  static void _handleNativeLinkLost([Object? event]) {
    if (!_bound && _pending.isEmpty) {
      return;
    }
    String? reason;
    var sent = -1;
    if (event is Map) {
      reason = event['reason'] as String?;
      final speech = event['sentSpeech'];
      final comfort = event['sentComfort'];
      if (speech is num && comfort is num) {
        sent = speech.toInt() + comfort.toInt();
      }
    }
    // Busy timeout is the expected signature; the pacer's own manager seeing
    // a disconnect while the main link stays up is the same wedge (the
    // controller ignores both while the main link is really down).
    final stuck =
        Platform.isIOS &&
        (reason == 'gatt_busy_timeout' || reason == 'disconnected') &&
        sent >= 0 &&
        sent <= _stuckMaxFramesSent;
    _stuckStrikes = stuck ? _stuckStrikes + 1 : 0;
    _log.warning(
      '[HALO_TX] Native link_lost reason=${reason ?? '?'} '
      'sentThisStream=$sent${stuck ? ' stuckStrikes=$_stuckStrikes' : ''} '
      '— clearing Dart bind state',
    );
    _flushScheduled = false;
    _pending.clear();
    _localTransmitting = false;
    _nativeTransmitting = false;
    _bound = false;
    try {
      onNativeLinkLost?.call();
    } catch (e) {
      _log.fine('[HALO_TX] onNativeLinkLost error: $e');
    }
  }

  static bool _isLinkLostEvent(dynamic event) {
    if (event == 'link_lost') {
      return true;
    }
    if (event is Map) {
      final name = event['event'];
      return name == 'link_lost';
    }
    return false;
  }

  /// Send trace from the native pacer: when frames actually leave for
  /// Halo. A clipped reply looks like `clear … sentThisStream=N` then
  /// `start … pauseMs≈500` (one frame, a ~500 ms gap, then a batch).
  static void _logTxTrace(Map<dynamic, dynamic> e) {
    switch (e['kind']) {
      case 'start':
        _log.info(
          '[TX_TRACE] stream start depth=${e['depth']} '
          'waitedMs=${e['waitedMs']} pauseSinceLastSendMs=${e['pauseMs']} '
          'prevStreamSent=${e['prevSpeech']} speech+${e['prevComfort']} comfort',
        );
      case 'gap':
        _log.warning(
          '[TX_TRACE] send pause ${e['pauseMs']}ms mid-stream after '
          '${e['speechBefore']} speech frames (queued=${e['depth']})',
        );
      case 'end':
        _log.info(
          '[TX_TRACE] stream end sent=${e['speech']} speech+${e['comfort']} '
          'comfort in ${e['durMs']}ms',
        );
      default:
        break;
    }
  }

  static bool _isEmptyEvent(dynamic event) {
    if (event == 'empty') {
      return true;
    }
    if (event is Map) {
      return event['event'] == 'empty';
    }
    return false;
  }

  static void _scheduleFlushMicrotask() {
    if (_flushScheduled) {
      return;
    }
    _flushScheduled = true;
    scheduleMicrotask(() {
      _flushScheduled = false;
      _flushPending();
    });
  }

  static void _flushPending() {
    _flushScheduled = false;
    if (!_bound || _pending.isEmpty) {
      if (!_bound && _pending.isNotEmpty) {
        _pending.clear();
        _warnUnboundEnqueue();
      }
      return;
    }
    final batch = List<Uint8List>.from(_pending);
    _pending.clear();
    _localTransmitting = true;
    _nativeTransmitting = true;
    // Fire-and-forget: do not block the LC3 encoder / UI isolate on IPC ACK.
    unawaited(_invokeEnqueueBatch(batch));
  }

  static Future<void> _invokeEnqueueBatch(List<Uint8List> batch) async {
    try {
      await _channel.invokeMethod<void>('enqueueBatch', batch);
    } catch (e) {
      _log.fine('[HALO_TX] enqueueBatch error: $e');
    }
  }

  static void _ensureEventListen() {
    if (_eventSub != null) {
      return;
    }
    _eventSub = _events.receiveBroadcastStream().listen(
      (event) {
        if (_isLinkLostEvent(event)) {
          _handleNativeLinkLost(event);
          return;
        }
        if (event is Map && event['event'] == 'tx_trace') {
          _logTxTrace(event);
          final speech = event['speech'];
          if (event['kind'] == 'end' &&
              speech is num &&
              speech > _stuckMaxFramesSent) {
            _stuckStrikes = 0;
          }
          return;
        }
        if (_isEmptyEvent(event)) {
          if (_pending.isEmpty) {
            _localTransmitting = false;
            _nativeTransmitting = false;
            _nativeSpeechDepth = 0;
          }
          final c = _emptyCompleter;
          if (c != null && !c.isCompleted) {
            c.complete();
          }
        }
      },
      onError: (Object e) {
        _log.warning('[HALO_TX] event stream error: $e — will re-subscribe');
        _eventSub = null;
        _handleNativeLinkLost();
      },
      onDone: () {
        _log.warning('[HALO_TX] event stream closed — will re-subscribe');
        _eventSub = null;
        _handleNativeLinkLost();
      },
      cancelOnError: false,
    );
  }
}
