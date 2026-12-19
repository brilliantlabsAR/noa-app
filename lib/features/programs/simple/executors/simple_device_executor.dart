import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:brilliant_msg/brilliant_msg.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/programs/utils/mini_app_log.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/constants/device_constants.dart';
import 'package:noa/core/constants/sound_asset_constants.dart';
import 'package:noa/core/constants/node_config_values.dart';
import 'package:noa/core/constants/node_enums.dart';
import 'package:noa/core/constants/node_field_keys.dart';
import 'package:noa/features/programs/services/mini_app_phone_mic.dart';
import 'package:noa/features/programs/simple/utils/slot_ownership.dart';
import 'package:noa/features/programs/simple/execution_cancel_provider.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/utils/node_result_media.dart';
import 'package:noa/services/halo_device_bus.dart';
import 'package:noa/services/route_aware_sound_service.dart';
import 'package:noa/services/standby_coordinator.dart';

final _log = Logger('SimpleDeviceExecutor');

final simpleDeviceExecutorProvider = Provider<SimpleDeviceExecutor>((ref) {
  return SimpleDeviceExecutor(ref);
});

/// Local executor for [device_control] nodes (`category` + action fields).
class SimpleDeviceExecutor {
  SimpleDeviceExecutor(this.ref);

  final Ref ref;

  /// [isCancelled] is the calling run's own Stop check. A stopped run that is
  /// still unwinding must not read a newer run's cleared flag.
  Future<Map<String, dynamic>> executeDeviceControl(
    SimpleNode node,
    Map<String, dynamic> context, {
    bool Function()? isCancelled,
  }) async {
    final cancelled = isCancelled ?? () => ref.read(executionCancelledProvider);
    final config = node.config;
    final category = DeviceCategory.fromString(
      config[NodeFieldKeys.category] as String?,
    );

    if (category == null) {
      throw Exception(
        'Device control requires "${NodeFieldKeys.category}" '
        '(display, camera, microphone, imu)',
      );
    }

    _log.info('Executing device category: ${category.value}');

    switch (category) {
      case DeviceCategory.display:
        return _display(config, context, cancelled);
      case DeviceCategory.camera:
        return _camera(config, context);
      case DeviceCategory.microphone:
        return _microphone(config, context, cancelled);
      case DeviceCategory.imu:
        return _imu(config, context);
      case DeviceCategory.battery:
      case DeviceCategory.connectivity:
      case DeviceCategory.location:
        throw Exception(
          'Device category "${category.value}" is not supported on-device yet',
        );
    }
  }

  /// Shows a run's final image on Halo when the app has no display step
  /// (the "Show result on Halo" switch). Same path as a display step: the
  /// hold starts once the image is really on the glass, then it clears.
  /// Returns false when it could not be shown.
  Future<bool> showResultImage(
    Uint8List bytes, {
    required bool Function() cancelled,
    Duration hold = const Duration(seconds: 5),
  }) async {
    final device = ref.read(deviceControllerProvider).device;
    if (device == null) {
      MiniAppLog.note('HALO RESULT skipped — no Halo connected');
      return false;
    }
    final display = ref.read(displayControllerProvider.notifier);
    // Best-effort extra after a run that already worked: a slow wake must
    // not turn it into a failed run.
    try {
      await _waitForHaloWake(device, step: 'display');
    } catch (e) {
      MiniAppLog.warn('HALO RESULT skipped — Halo did not wake: $e');
      return false;
    }
    if (cancelled()) {
      return false;
    }
    MiniAppLog.note('HALO RESULT showing image ${bytes.length}B');
    final shown = await display.showImageWhenGlassFree(
      bytes,
      stillWanted: () => !cancelled(),
      drawsOverConversation: true,
      overSpeech: true,
      inBackground: true,
      fullScreen: true,
    );
    if (!shown) {
      MiniAppLog.warn('HALO RESULT image did not reach the glass');
      return false;
    }
    await _delayCancellable(hold.inMilliseconds, cancelled);
    if (!cancelled()) {
      await display.clearImageDisplay();
    }
    return true;
  }

  /// Pages of text shown at most for a result; longer output is cut with "…".
  static const int _resultTextMaxPages = 4;
  static const int _resultTextWordsPerPage = 10;
  static const int _resultTextMsPerPage = 3000;

  /// [showResultImage] for an app whose result is text: the same 10-word
  /// pages as a display step, then the glass clears.
  Future<bool> showResultText(
    String text, {
    required bool Function() cancelled,
  }) async {
    final device = ref.read(deviceControllerProvider).device;
    if (device == null) {
      MiniAppLog.note('HALO RESULT skipped — no Halo connected');
      return false;
    }
    final words = text.trim().split(RegExp(r'\s+'));
    const maxWords = _resultTextMaxPages * _resultTextWordsPerPage;
    final shownText = words.length > maxWords
        ? '${words.take(maxWords).join(' ')}…'
        : words.join(' ');
    if (shownText.isEmpty) {
      return false;
    }
    try {
      await _waitForHaloWake(device, step: 'display');
    } catch (e) {
      MiniAppLog.warn('HALO RESULT skipped — Halo did not wake: $e');
      return false;
    }
    if (cancelled()) {
      return false;
    }
    final pages = (words.length / _resultTextWordsPerPage).ceil().clamp(
      1,
      _resultTextMaxPages,
    );
    MiniAppLog.note('HALO RESULT showing text ${shownText.length}c');
    await _displayTextChunks(
      shownText,
      pages * _resultTextMsPerPage,
      cancelled,
    );
    if (!cancelled()) {
      await ref.read(displayControllerProvider.notifier).clearTextDisplay();
    }
    return true;
  }

  Future<Map<String, dynamic>> _display(
    Map<String, dynamic> config,
    Map<String, dynamic> context,
    bool Function() cancelled,
  ) async {
    final device = ref.read(deviceControllerProvider).device;

    // An image wired into this step shows first, then any text set on the
    // step. The nearest-upstream photo is only a fallback when the step has
    // no text — otherwise any app with a Camera step could never show text
    // on the glasses.
    final wiredImage = _resolveImageBytes(config, context);
    final text = _resolveDisplayText(
      config,
      context,
      preferImage: wiredImage != null,
    );
    // No stand-in photo when the user cleared the image slot.
    final rawImage =
        wiredImage ??
        (text.isEmpty &&
                !SlotOwnership.userCleared(config, NodeFieldKeys.imageInputPath)
            ? NodeResultMedia.findLatestWiredImageBytes(context)
            : null);
    MiniAppLog.note(
      'DISPLAY source imageSlot="${config[NodeFieldKeys.imageInputPath] ?? ''}" '
      'textSlot="${config[NodeFieldKeys.textInputPath] ?? ''}" '
      'image=${wiredImage != null ? 'wired ${wiredImage.length}B' : (rawImage != null ? 'upstream-fallback ${rawImage.length}B' : 'none')} '
      'text=${text.length}c → show ${rawImage == null ? 'TEXT' : (text.isEmpty ? 'IMAGE' : 'IMAGE then TEXT')}',
    );
    if (device == null) {
      return _displayOnPhone(rawImage, text);
    }

    final x = _resolveValue(config['x'], context) as int? ?? 50;
    final y = _resolveValue(config['y'], context) as int? ?? 100;
    final color =
        _resolveValue(config[NodeFieldKeys.color], context) as int? ?? 15;
    final durationMs = _durationMs(config, context);

    await _waitForHaloWake(device, step: 'display');
    if (cancelled()) {
      return {'success': false, 'action': 'display_cancelled'};
    }

    final displayText = text;
    if (rawImage != null) {
      _log.info('Display image (${rawImage.length} bytes)');
      final shown = await ref
          .read(displayControllerProvider.notifier)
          .showImageWhenGlassFree(
            rawImage,
            stillWanted: () => !cancelled(),
            drawsOverConversation: true,
            overSpeech: true,
            inBackground: true,
            fullScreen: true,
          );
      if (!shown && !cancelled()) {
        MiniAppLog.warn('DISPLAY image did not reach the glass');
      }
      await _delayCancellable(durationMs, cancelled);
      if (!cancelled()) {
        await ref.read(displayControllerProvider.notifier).clearImageDisplay();
      }
      // Text wired next to the picture (e.g. a caption or message) shows
      // after it; the picture fills the glass, so they can't share it.
      if (displayText.isEmpty || cancelled()) {
        return {'success': true, 'action': 'display_image'};
      }
      await _displayTextChunks(displayText, durationMs, cancelled);
      await ref.read(displayControllerProvider.notifier).clearTextDisplay();
      return {
        'success': true,
        'action': 'display_image_then_text',
        'text': displayText,
      };
    }

    if (displayText.isEmpty) {
      // Usually the step before it failed or made nothing.
      throw Exception(_nothingToShow);
    }

    await _displayTextChunks(displayText, durationMs, cancelled);
    await ref.read(displayControllerProvider.notifier).clearTextDisplay();

    return {
      'success': true,
      'action': 'display_text',
      'text': displayText,
      'position': {'x': x, 'y': y},
      'color': color,
    };
  }

  static const String _nothingToShow =
      'Nothing to show: the step before this one gave no text or image. '
      'Check that step, or type text here.';

  /// Show on Glasses with no Halo: the phone shows it (result dialog / run
  /// popup) and the text still goes on to the next step, as on Halo.
  Map<String, dynamic> _displayOnPhone(Uint8List? image, String text) {
    if (image == null && text.isEmpty) {
      throw Exception(_nothingToShow);
    }
    MiniAppLog.note(
      'DISPLAY on phone (no Halo connected) '
      'image=${image?.length ?? 0}B text=${text.length}c',
    );
    return {
      'success': true,
      'action': image == null
          ? 'display_text'
          : (text.isEmpty ? 'display_image' : 'display_image_then_text'),
      if (text.isNotEmpty) 'text': text,
      NodeOutputKeys.shownOn: NodeOutputKeys.shownOnPhone,
      NodeOutputKeys.shownImage: ?image,
    };
  }

  Future<Map<String, dynamic>> _camera(
    Map<String, dynamic> config,
    Map<String, dynamic> context,
  ) async {
    final device = ref.read(deviceControllerProvider).device;
    if (device == null) {
      throw Exception('No device connected for camera');
    }

    final action = CameraAction.fromString(
      config[NodeFieldKeys.cameraAction] as String?,
    );
    if (action != CameraAction.capture) {
      throw Exception('Unsupported camera action: ${action?.value}');
    }

    final qualityIndex = _cameraQualityIndex(config, context);
    final qualityName = DevicePhotoDefaults.nameForIndex(qualityIndex);
    final resolution = _cameraResolution(config, context);
    final isFrame = device.type == BrilliantDeviceType.frame;
    final res = isFrame
        ? (resolution ?? DevicePhotoDefaults.frameResolution)
        : (resolution ?? DevicePhotoDefaults.haloResolution);

    _log.info(
      'Capturing photo quality=$qualityName (index $qualityIndex) res=$res',
    );

    final completer = Completer<Uint8List>();
    final rxPhoto = RxPhoto(
      quality: qualityName,
      resolution: res,
      upright: isFrame,
      isRaw: false,
    );

    final sw = Stopwatch()..start();
    await _waitForHaloWake(device);
    MiniAppLog.note('CAPTURE wake ok ${sw.elapsedMilliseconds}ms');

    StreamSubscription? subscription;
    try {
      subscription = rxPhoto.attach(device.dataResponse).listen((jpegBytes) {
        if (!completer.isCompleted) {
          completer.complete(jpegBytes);
        }
      }, onError: completer.completeError);

      // On demand, like the agent's request_photo: waits for a gap in Noa's
      // speech instead of being dropped while TTS owns the link (a dropped
      // request used to wait out the full 30 s).
      final sent = await ref
          .read(haloDeviceBusProvider.notifier)
          .triggerCapture(
            device,
            resolution: res,
            qualityIndex: qualityIndex,
            force: true,
          );
      MiniAppLog.note(
        'CAPTURE request ${sent ? 'sent' : 'NOT sent'} '
        '${sw.elapsedMilliseconds}ms res=$res q=$qualityIndex',
      );
      if (!sent) {
        throw Exception("Halo couldn't take the photo. Try again.");
      }

      final imageBytes = await completer.future.timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          MiniAppLog.warn(
            'CAPTURE timeout ${sw.elapsedMilliseconds}ms — no photo back',
          );
          throw TimeoutException('Photo capture timed out');
        },
      );
      MiniAppLog.note(
        'CAPTURE photo ${imageBytes.length}B ${sw.elapsedMilliseconds}ms',
      );

      return {
        'success': true,
        'action': 'capture_photo',
        NodeFieldKeys.cameraAction: CameraAction.capture.value,
        NodeFieldKeys.quality: config[NodeFieldKeys.quality],
        NodeFieldKeys.resolution: resolution,
        'imageBytes': imageBytes,
      };
    } finally {
      await subscription?.cancel();
    }
  }

  Future<Map<String, dynamic>> _microphone(
    Map<String, dynamic> config,
    Map<String, dynamic> context,
    bool Function() cancelled,
  ) async {
    final device = ref.read(deviceControllerProvider).device;
    final action = AudioAction.fromString(
      config[NodeFieldKeys.audioAction] as String?,
    );
    if (device == null) {
      return _microphoneOnPhone(action, config, context, cancelled);
    }

    if (action == AudioAction.stop) {
      await ref
          .read(haloDeviceBusProvider.notifier)
          .send(
            device,
            DeviceProtocolFlags.singleDataFlag,
            TxCode(value: DeviceProtocolFlags.stopRecordingFlag).pack(),
          );
      ref
          .read(routeAwareSoundServiceProvider)
          .play(SoundAssetConstants.micMute);
      return {
        'success': true,
        'action': 'stop_recording',
        NodeFieldKeys.audioAction: AudioAction.stop.value,
      };
    }

    if (action != AudioAction.record) {
      throw Exception(
        'Unsupported microphone action: ${action?.value ?? "(missing)"}',
      );
    }

    final duration = _recordDurationSeconds(config, context);
    final returnBytes = config[NodeFieldKeys.returnAudioBytes] != false;
    final buffer = returnBytes ? BytesBuilder() : null;
    StreamSubscription? subscription;

    try {
      final rxAudio = RxAudio(streaming: true);
      subscription = rxAudio.attach(device.dataResponse).listen(buffer?.add);

      await ref
          .read(haloDeviceBusProvider.notifier)
          .send(
            device,
            DeviceProtocolFlags.singleDataFlag,
            TxCode(value: DeviceProtocolFlags.startRecordingFlag).pack(),
          );
      ref
          .read(routeAwareSoundServiceProvider)
          .play(SoundAssetConstants.micListenStart);

      // Stop ends the recording early; the stop flag below still goes out.
      await _delayCancellable(duration * 1000, cancelled);

      await ref
          .read(haloDeviceBusProvider.notifier)
          .send(
            device,
            DeviceProtocolFlags.singleDataFlag,
            TxCode(value: DeviceProtocolFlags.stopRecordingFlag).pack(),
          );
      ref
          .read(routeAwareSoundServiceProvider)
          .play(SoundAssetConstants.micMute);
    } finally {
      await subscription?.cancel();
    }

    Uint8List? audioData;
    if (buffer != null) {
      // Firmware (`feat/aec`) already snips the ~20 ms PDM pop at mic start.
      audioData = _pcmToWav(buffer.toBytes(), sampleRate: 16000, bitDepth: 16);
    }

    return {
      'success': true,
      'action': 'start_recording',
      NodeFieldKeys.recordDuration: duration,
      'audioBytes': ?audioData,
    };
  }

  /// Record Audio with no Halo: the phone mic, same length and format.
  Future<Map<String, dynamic>> _microphoneOnPhone(
    AudioAction? action,
    Map<String, dynamic> config,
    Map<String, dynamic> context,
    bool Function() cancelled,
  ) async {
    if (action == AudioAction.stop) {
      // Each phone recording already ends on its own.
      return {
        'success': true,
        'action': 'stop_recording',
        NodeFieldKeys.audioAction: AudioAction.stop.value,
      };
    }
    if (action != AudioAction.record) {
      throw Exception(
        'Unsupported microphone action: ${action?.value ?? "(missing)"}',
      );
    }

    final duration = _recordDurationSeconds(config, context);
    final returnBytes = config[NodeFieldKeys.returnAudioBytes] != false;
    MiniAppLog.note('MIC phone ${duration}s (no Halo connected)');
    final sounds = ref.read(routeAwareSoundServiceProvider);
    sounds.play(SoundAssetConstants.micListenStart);
    final Uint8List pcm;
    try {
      pcm = await ref
          .read(miniAppPhoneMicProvider)
          .record(
            duration: Duration(seconds: duration),
            cancelled: cancelled,
          );
    } finally {
      sounds.play(SoundAssetConstants.micMute);
    }

    return {
      'success': true,
      'action': 'start_recording',
      'source': 'phone',
      NodeFieldKeys.recordDuration: duration,
      if (returnBytes)
        'audioBytes': _pcmToWav(pcm, sampleRate: 16000, bitDepth: 16),
    };
  }

  Future<Map<String, dynamic>> _imu(
    Map<String, dynamic> config,
    Map<String, dynamic> context,
  ) async {
    final device = ref.read(deviceControllerProvider).device;
    if (device == null) {
      throw Exception('No device connected for IMU');
    }

    final action = config[NodeFieldKeys.imuAction] as String?;
    final luaCmd = imuReadLua(action);
    if (luaCmd == null) {
      throw Exception("Motion Sensor can't do \"$action\" yet");
    }

    await _waitForHaloWake(device, step: 'imu');
    final bus = ref.read(haloDeviceBusProvider.notifier);
    final String response;
    if (device.type == BrilliantDeviceType.halo) {
      // main.lua holds Halo's Lua VM, so a REPL string is never read while
      // the Noa app runs: the script takes the reading on this flag and
      // prints it as `IMU:{json}`.
      final String line;
      try {
        line = await bus.requestLine(
          device,
          DeviceProtocolFlags.imuReadFlag,
          TxCode(value: imuReadActionCode(action)).pack(),
          isReply: (line) => line.startsWith(_imuReplyPrefix),
          isComplete: (line) =>
              _jsonBracesBalanced(line) ||
              line.startsWith('$_imuReplyPrefix$_imuReplyError'),
        );
      } on TimeoutException {
        // A Halo still on a script without the 0x57 handler never answers.
        throw Exception(
          'Motion Sensor — no answer from Halo. Reconnect so the Halo '
          'scripts update, then try again.',
        );
      }
      response = line.substring(_imuReplyPrefix.length).trim();
      if (response.startsWith(_imuReplyError)) {
        throw Exception(
          'Motion Sensor — ${response.substring(_imuReplyError.length).trim()}',
        );
      }
    } else {
      // Through the bus queue: a direct write next to a display or photo
      // write fails as "Glasses were busy". The reading is the printed JSON.
      response = await bus.runLua(
        device,
        luaCmd,
        isReply: (line) => line.startsWith('{'),
      );
    }
    if (response.isEmpty) {
      throw Exception('Empty response from IMU read');
    }

    dynamic data;
    try {
      data = jsonDecode(response.trim());
    } catch (_) {
      data = {'raw': response.trim()};
    }

    return {
      'success': true,
      'action': 'imu_read',
      NodeFieldKeys.imuAction: action ?? 'getDirection',
      'data': data,
    };
  }

  /// Lua that prints one Motion Sensor reading as JSON, or null for an action
  /// the step does not run. `frame.imu.*` returns tables, so the values are
  /// formatted out (printing the table gives only its address). Unset and
  /// the pre-camelCase names from older apps read the direction / raw too.
  /// Lua prints the Halo reading as `IMU:{json}`, or `IMU:error <reason>`.
  static const String _imuReplyPrefix = 'IMU:';
  static const String _imuReplyError = 'error';

  /// A JSON reply is whole once its braces balance — an MTU split can land
  /// right after an inner `}`.
  static bool _jsonBracesBalanced(String line) {
    var depth = 0;
    var opened = false;
    for (final unit in line.codeUnits) {
      if (unit == 0x7B) {
        depth++;
        opened = true;
      } else if (unit == 0x7D) {
        depth--;
      }
    }
    return opened && depth == 0;
  }

  /// Action byte for [DeviceProtocolFlags.imuReadFlag]: 0 = direction,
  /// 1 = raw. Same names as [imuReadLua].
  @visibleForTesting
  static int imuReadActionCode(String? action) {
    switch (action) {
      case 'getRaw':
      case 'get_raw':
        return 1;
    }
    return 0;
  }

  @visibleForTesting
  static String? imuReadLua(String? action) {
    switch (action) {
      case null:
      case 'getDirection':
      case 'get_direction':
        return r'''local d=frame.imu.direction() print(string.format('{"pitch":%.2f,"roll":%.2f,"heading":%.2f}',d.pitch,d.roll,d.heading))''';
      case 'getRaw':
      case 'get_raw':
        return r'''local r=frame.imu.raw() local a,c=r.accelerometer,r.compass print(string.format('{"accelerometer":{"x":%.1f,"y":%.1f,"z":%.1f},"compass":{"x":%.1f,"y":%.1f,"z":%.1f}}',a.x,a.y,a.z,c.x,c.y,c.z))''';
    }
    return null;
  }

  // ── Display helpers ───────────────────────────────────────────────────────

  Future<void> _displayTextChunks(
    String text,
    int durationMs,
    bool Function() cancelled,
  ) async {
    const maxWordsPerChunk = 10;
    final words = text.split(RegExp(r'\s+'));
    final display = ref.read(displayControllerProvider.notifier);

    if (words.length <= maxWordsPerChunk) {
      await _showTextChunk(display, text, cancelled);
      await _delayCancellable(durationMs, cancelled);
      return;
    }

    final chunks = <String>[];
    for (var i = 0; i < words.length; i += maxWordsPerChunk) {
      final end = (i + maxWordsPerChunk).clamp(0, words.length);
      chunks.add(words.sublist(i, end).join(' '));
    }

    final perChunkMs = (durationMs / chunks.length).round().clamp(1500, 5000);
    for (final chunk in chunks) {
      if (cancelled()) {
        break;
      }
      await _showTextChunk(display, chunk, cancelled);
      await _delayCancellable(perChunkMs, cancelled);
    }
  }

  /// Each page's hold only counts once it is on the glass: speech holding
  /// the glass delays it instead of dropping it.
  Future<void> _showTextChunk(
    DisplayController display,
    String text,
    bool Function() cancelled,
  ) async {
    final shown = await display.showTextWhenGlassFree(
      text,
      stillWanted: () => !cancelled(),
    );
    if (!shown && !cancelled()) {
      MiniAppLog.warn('DISPLAY text did not reach the glass');
    }
  }

  Future<void> _delayCancellable(
    int durationMs,
    bool Function() cancelled,
  ) async {
    final end = DateTime.now().add(Duration(milliseconds: durationMs));
    while (DateTime.now().isBefore(end)) {
      if (cancelled()) {
        return;
      }
      await Future.delayed(const Duration(milliseconds: 100));
    }
  }

  String _resolveDisplayText(
    Map<String, dynamic> config,
    Map<String, dynamic> context, {
    bool preferImage = false,
  }) {
    if (preferImage && config['__display_suppress_text'] == true) {
      return '';
    }

    final slot = config[NodeFieldKeys.textInputPath];
    if (slot != null && slot.toString().isNotEmpty) {
      if (preferImage && _isAutoDisplayTextBinding(slot.toString(), config)) {
        return '';
      }
      final resolved = _resolveSlot(slot, context);
      final fromSlot = _stringFromWireValue(resolved, '');
      if (fromSlot.isNotEmpty) {
        return fromSlot;
      }
    }

    final textConfig = config[NodeFieldKeys.text];
    if (textConfig != null && textConfig.toString().isNotEmpty) {
      if (preferImage &&
          _isAutoDisplayTextBinding(textConfig.toString(), config)) {
        return '';
      }
      final resolved = _resolveSlot(textConfig, context);
      return _stringFromWireValue(resolved, '');
    }

    // Only use generic inputPath for text when no image is available.
    if (!preferImage) {
      final inputSlot = config[NodeFieldKeys.inputPath];
      if (inputSlot != null) {
        final resolved = _resolveSlot(inputSlot, context);
        return _stringFromWireValue(resolved, '');
      }
    }

    return '';
  }

  /// True when [value] is an executor auto-wire key or a template that targets
  /// the wired upstream blob (e.g. `{{Ghibli.output}}`), not user-authored text.
  bool _isAutoDisplayTextBinding(String value, Map<String, dynamic> config) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    final inputRaw = config[NodeFieldKeys.inputPath];
    if (inputRaw is String && trimmed == inputRaw) {
      return true;
    }
    if (trimmed.startsWith('__wired_') || trimmed.startsWith('__implicit_')) {
      return true;
    }
    if (trimmed.contains('{{') && trimmed.contains('.output')) {
      return true;
    }
    if (trimmed.contains('{{') &&
        RegExp(r'\{\{[^}]+\}\}').allMatches(trimmed).length == 1 &&
        trimmed.startsWith('{{') &&
        trimmed.endsWith('}}')) {
      final inner = trimmed.substring(2, trimmed.length - 2).trim();
      if (!inner.contains('.') || inner.endsWith('.output')) {
        return true;
      }
    }
    return false;
  }

  Uint8List? _resolveImageBytes(
    Map<String, dynamic> config,
    Map<String, dynamic> context,
  ) {
    final slot = config[NodeFieldKeys.imageInputPath];
    if (slot != null) {
      final bytes = _bytesFromWireValue(_resolveSlot(slot, context));
      if (bytes != null) {
        return bytes;
      }
    }

    final inputSlot = config[NodeFieldKeys.inputPath];
    if (inputSlot != null) {
      final bytes = _bytesFromWireValue(_resolveSlot(inputSlot, context));
      if (bytes != null) {
        return bytes;
      }
    }

    // No wired image. [_display] may still fall back to the nearest upstream
    // image (latest producer, e.g. AI Image over Camera) when there is no text.
    return null;
  }

  String _stringFromWireValue(dynamic value, String preferredKey) {
    if (value == null) {
      return '';
    }
    if (value is String) {
      return value;
    }
    if (value is Map) {
      if (preferredKey.isNotEmpty && value.containsKey(preferredKey)) {
        final fromPreferred = _stringFromWireValue(
          value[preferredKey],
          preferredKey,
        );
        if (fromPreferred.isNotEmpty) {
          return fromPreferred;
        }
      }
      return NodeResultMedia.extractDisplayText(value);
    }
    return '';
  }

  Uint8List? _bytesFromWireValue(dynamic value) {
    return NodeResultMedia.extractImageBytes(value);
  }

  int _durationMs(Map<String, dynamic> config, Map<String, dynamic> context) {
    final raw = _resolveValue(config[NodeFieldKeys.duration], context);
    if (raw is int) {
      return raw >= 1000 ? raw : raw * 1000;
    }
    if (raw is double) {
      final ms = raw.round();
      return ms >= 1000 ? ms : ms * 1000;
    }
    if (raw is String && raw.isNotEmpty) {
      final parsed = int.tryParse(raw) ?? double.tryParse(raw)?.round() ?? 3000;
      return parsed >= 1000 ? parsed : parsed * 1000;
    }
    return 3000;
  }

  int _recordDurationSeconds(
    Map<String, dynamic> config,
    Map<String, dynamic> context,
  ) {
    final raw = _resolveValue(config[NodeFieldKeys.recordDuration], context);
    final int seconds;
    if (raw is int) {
      seconds = raw;
    } else if (raw is double) {
      seconds = raw.round();
    } else if (raw != null) {
      seconds =
          int.tryParse(raw.toString()) ??
          NodeConfigValues.defaultRecordDurationSecondsInt;
    } else {
      seconds = NodeConfigValues.defaultRecordDurationSecondsInt;
    }
    // The editor shows the same cap, so a run never records longer than the
    // step says.
    return seconds.clamp(1, NodeConfigValues.maxRecordDurationSeconds);
  }

  /// Index into [DevicePhotoDefaults.qualityNamesByIndex] (0 = VERY_LOW ..
  /// 4 = VERY_HIGH) — the order the capture message and Lua expect.
  ///
  /// Accepts a quality name, or a legacy 0–100 number from the old editor
  /// field. Before this, LOW/MEDIUM/HIGH were sent as 0/1/2 — one level low
  /// (MEDIUM captured LOW).
  /// Same gate as the ambient photo path: a capture flag sent while Halo is
  /// in standby or still mid standby-wake reaches Lua before the camera is
  /// up — no JPEG ever comes back and Lua's photo_status stays busy for the
  /// rest of the session, so every later capture is ignored.
  /// Display steps use it too: text or images sent to a sleeping Halo never
  /// show, and a run started from the app does not wake it on its own.
  Future<void> _waitForHaloWake(
    BrilliantDevice device, {
    String step = 'capture',
  }) async {
    if (device.type != BrilliantDeviceType.halo) {
      return;
    }
    final standby = ref.read(standbyCoordinatorProvider.notifier);
    if (standby.isInStandby) {
      _log.info('$step: Halo in standby — waking before $step');
      MiniAppLog.note('${step.toUpperCase()} woke Halo from standby');
      await standby.exitStandbyForUserInteraction();
    }
    final deadline = DateTime.now().add(_haloWakeSettleTimeout);
    while (ref.read(standbyCoordinatorProvider).phase !=
        StandbyCoordinatorPhase.idle) {
      if (!DateTime.now().isBefore(deadline)) {
        throw Exception('Halo still waking from standby — $step skipped');
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  static const Duration _haloWakeSettleTimeout = Duration(seconds: 5);

  int _cameraQualityIndex(
    Map<String, dynamic> config,
    Map<String, dynamic> context,
  ) {
    final raw =
        _resolveValue(
          config[NodeFieldKeys.quality],
          context,
        )?.toString().trim() ??
        '';
    if (raw.isEmpty) {
      return DevicePhotoDefaults.indexForName(
        DevicePhotoDefaults.qualityMedium,
      );
    }
    final percent = int.tryParse(raw);
    if (percent != null) {
      if (percent >= 90) {
        return 4;
      }
      if (percent >= 70) {
        return 3;
      }
      if (percent >= 40) {
        return 2;
      }
      return percent >= 20 ? 1 : 0;
    }
    return DevicePhotoDefaults.indexForName(raw);
  }

  /// Square capture size: an even number of pixels, 100–720 (camera limit).
  int? _cameraResolution(
    Map<String, dynamic> config,
    Map<String, dynamic> context,
  ) {
    final raw = _resolveValue(config[NodeFieldKeys.resolution], context);
    final value = raw is int ? raw : int.tryParse(raw?.toString().trim() ?? '');
    if (value == null) {
      return null;
    }
    final clamped = value.clamp(100, 720);
    return clamped.isEven ? clamped : clamped - 1;
  }

  dynamic _resolveSlot(dynamic slot, Map<String, dynamic> context) {
    final resolved = NodeResultMedia.resolveConfigSlot(
      slot,
      context,
      lookupPath: _resolvePath,
    );
    if (resolved != null) {
      return resolved;
    }
    return _resolveValue(slot, context);
  }

  dynamic _resolveValue(dynamic input, Map<String, dynamic> context) {
    if (input is Uint8List) {
      return input;
    }
    if (input is List && input.isNotEmpty && input.first is int) {
      return Uint8List.fromList(input.whereType<int>().toList());
    }
    if (input is String) {
      if (NodeResultMedia.isSerializedByteListPath(input)) {
        return null;
      }
      if (input.startsWith('{{') && input.endsWith('}}')) {
        final path = input.substring(2, input.length - 2).trim();
        return _resolvePath(path, context);
      }
      if (input.contains('{{')) {
        return input.replaceAllMapped(RegExp(r'\{\{([^}]+)\}\}'), (match) {
          final path = match.group(1)!.trim();
          final value = _resolvePath(path, context);
          if (value is String) {
            return value;
          }
          if (value is Map) {
            return NodeResultMedia.extractDisplayText(value);
          }
          return value?.toString() ?? '';
        });
      }
      // Auto-wire keys (`__wired_*`, `__implicit_*`) and context aliases.
      if (context.containsKey(input)) {
        return context[input];
      }
      return input;
    }
    if (input is List) {
      return input.map((item) => _resolveValue(item, context)).toList();
    }
    if (input is Map) {
      return input.map(
        (key, value) => MapEntry(key, _resolveValue(value, context)),
      );
    }
    return input;
  }

  dynamic _resolvePath(String path, Map<String, dynamic> context) {
    if (path.isEmpty) {
      return null;
    }
    final parts = path.split('.');
    dynamic current = context;
    for (final part in parts) {
      if (current is Map) {
        current = current[part];
      } else if (current is List && int.tryParse(part) != null) {
        final index = int.parse(part);
        if (index >= 0 && index < current.length) {
          current = current[index];
        } else {
          return null;
        }
      } else {
        return null;
      }
    }
    return current;
  }

  Uint8List _pcmToWav(
    Uint8List pcm, {
    required int sampleRate,
    required int bitDepth,
  }) {
    const headerSize = 44;
    final fileSize = headerSize + pcm.length;
    final wav = BytesBuilder();
    wav.add('RIFF'.codeUnits);
    wav.add(_le32(fileSize - 8));
    wav.add('WAVE'.codeUnits);
    wav.add('fmt '.codeUnits);
    wav.add(_le32(16));
    wav.add(_le16(1));
    wav.add(_le16(1));
    wav.add(_le32(sampleRate));
    wav.add(_le32(sampleRate * (bitDepth ~/ 8)));
    wav.add(_le16(bitDepth ~/ 8));
    wav.add(_le16(bitDepth));
    wav.add('data'.codeUnits);
    wav.add(_le32(pcm.length));
    wav.add(pcm);
    return wav.toBytes();
  }

  Uint8List _le32(int v) {
    final b = Uint8List(4);
    b.buffer.asByteData().setInt32(0, v, Endian.little);
    return b;
  }

  Uint8List _le16(int v) {
    final b = Uint8List(2);
    b.buffer.asByteData().setInt16(0, v, Endian.little);
    return b;
  }
}
