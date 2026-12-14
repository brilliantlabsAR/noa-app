import 'dart:async';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/features/library/display_stress/display_interleave_stress.dart';
import 'package:noa/features/library/display_stress/display_stress_log.dart';

final _log = Logger('DisplayStressRunner');

/// Definition of one isolation stress test.
class DisplayIsolationTest {
  const DisplayIsolationTest({
    required this.id,
    required this.label,
    required this.run,
    this.requireIsbOk = false,
  });

  final String id;
  final String label;
  final bool requireIsbOk;
  final Future<DisplayIsolationResult> Function(
    DisplayController ctrl,
    DisplayStressLog stressLog,
    Future<Uint8List> Function() loadPng,
  )
  run;
}

class DisplayIsolationResult {
  const DisplayIsolationResult({
    required this.pass,
    this.stuck = false,
    this.detail,
  });

  final bool pass;
  final bool stuck;
  final String? detail;
}

/// All isolation tests grouped by row (A–F).
class DisplayStressCatalog {
  DisplayStressCatalog._();

  static const embryoStagePaths = [
    'assets/images/embryo/stage_0.png',
    'assets/images/embryo/stage_1.png',
    'assets/images/embryo/stage_2.png',
  ];

  static List<DisplayIsolationTest> rowA = [
    DisplayIsolationTest(
      id: 'iso_layout_spam',
      label: 'Layout spam',
      run: (ctrl, log, loadPng) async {
        log.logStep('5× kind SET_LAYOUT cycle (text/speech/image/encounter)');
        for (var i = 0; i < 5; i++) {
          unawaited(ctrl.setBaseLayout(HaloLayout.textLayout));
          unawaited(ctrl.setBaseLayout(HaloLayout.speechLayout));
          unawaited(ctrl.setBaseLayout(HaloLayout.imageLayout));
          unawaited(ctrl.setBaseLayout(HaloLayout.encounterLayout));
        }
        await Future<void>.delayed(const Duration(seconds: 3));
        return _resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_layout_wave',
      label: 'Layout + wave',
      run: (ctrl, log, loadPng) async {
        log.logStep('activateSpeechLayout + wave toggles (TTS kind only)');
        unawaited(ctrl.activateSpeechLayout());
        for (var i = 0; i < 10; i++) {
          unawaited(ctrl.startSpeechWave(forceArm: true));
          unawaited(ctrl.stopSpeechWave());
        }
        await Future<void>.delayed(const Duration(seconds: 3));
        return _resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_layout_blast',
      label: 'All layouts at once',
      requireIsbOk: true,
      run: (ctrl, log, loadPng) async {
        log.logStep('sequential layout blast');
        final png = await loadPng();
        await ctrl.enterCapturingState(
          showListeningHint: true,
          capturingDot: true,
        );
        await ctrl.sendRasterizedText('A');
        await ctrl.sendRasterizedImage(png);
        await ctrl.enterIdleState();
        await Future<void>.delayed(const Duration(seconds: 2));
        return _resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_reset_midflight',
      label: 'Reset mid-send',
      run: (ctrl, log, loadPng) async {
        log.logStep('image + resetForNewSession @200ms');
        final png = await loadPng();
        final imageFuture = ctrl.sendRasterizedImage(png);
        await Future<void>.delayed(const Duration(milliseconds: 200));
        ctrl.resetForNewSession();
        try {
          await imageFuture;
        } catch (e) {
          _log.fine('imageFuture after reset: $e');
        }
        await Future<void>.delayed(const Duration(seconds: 2));
        return _resultFromLog(log);
      },
    ),
  ];

  static List<DisplayIsolationTest> rowB = [
    DisplayIsolationTest(
      id: 'iso_img_wave_0',
      label: 'Img+wave @0ms',
      requireIsbOk: true,
      run: (ctrl, log, loadPng) => _imageWaveTest(ctrl, log, loadPng, 0),
    ),
    DisplayIsolationTest(
      id: 'iso_img_wave_100',
      label: 'Img+wave @100ms',
      requireIsbOk: true,
      run: (ctrl, log, loadPng) => _imageWaveTest(ctrl, log, loadPng, 100),
    ),
    DisplayIsolationTest(
      id: 'iso_img_wave_400',
      label: 'Img+wave @400ms',
      requireIsbOk: true,
      run: (ctrl, log, loadPng) => _imageWaveTest(ctrl, log, loadPng, 400),
    ),
    DisplayIsolationTest(
      id: 'iso_wave_toggle_img',
      label: 'Wave toggle during img',
      requireIsbOk: true,
      run: (ctrl, log, loadPng) async {
        log.logStep('image + wave toggle loop');
        final png = await loadPng();
        unawaited(ctrl.sendRasterizedImage(png));
        for (var i = 0; i < 10; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          unawaited(ctrl.startSpeechWave());
          unawaited(ctrl.stopSpeechWave());
        }
        await Future<void>.delayed(const Duration(seconds: 3));
        return _resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_speech_during_img',
      label: 'Speech during img',
      requireIsbOk: true,
      run: (ctrl, log, loadPng) async {
        log.logStep('image + activateSpeechLayout concurrent');
        final png = await loadPng();
        unawaited(ctrl.sendRasterizedImage(png));
        unawaited(ctrl.activateSpeechLayout());
        await Future<void>.delayed(const Duration(seconds: 4));
        return _resultFromLog(log);
      },
    ),
  ];

  static List<DisplayIsolationTest> rowC = [
    DisplayIsolationTest(
      id: 'iso_clear_desync',
      label: 'Clear desync',
      requireIsbOk: true,
      run: (ctrl, log, loadPng) async {
        log.logStep('image → conversing → clearImage → image');
        final png = await loadPng();
        await ctrl.sendRasterizedImage(png);
        await ctrl.enterConversingState();
        await ctrl.clearImageDisplay();
        log.resetCounts();
        try {
          await ctrl.sendRasterizedImage(png);
        } catch (e) {
          return DisplayIsolationResult(
            pass: false,
            stuck: true,
            detail: 'second image failed: $e',
          );
        }
        await Future<void>.delayed(const Duration(seconds: 2));
        return _resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_persist_during_img',
      label: 'Persist during img',
      run: (ctrl, log, loadPng) async {
        log.logStep('image + sendPersistentText concurrent');
        final png = await loadPng();
        unawaited(ctrl.sendRasterizedImage(png));
        unawaited(ctrl.sendPersistentText('overlay'));
        await Future<void>.delayed(const Duration(seconds: 4));
        return _resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_kill_wave_img',
      label: 'Kill wave + img',
      run: (ctrl, log, loadPng) async {
        log.logStep('image + killSpeechWaveForOverlay');
        final png = await loadPng();
        unawaited(ctrl.sendRasterizedImage(png));
        ctrl.killSpeechWaveForOverlay();
        await Future<void>.delayed(const Duration(seconds: 3));
        return _resultFromLog(log);
      },
    ),
  ];

  static List<DisplayIsolationTest> rowD = [
    DisplayIsolationTest(
      id: 'iso_enc_wave',
      label: 'Encounter + wave',
      run: (ctrl, log, loadPng) async {
        log.logStep('encounter + startSpeechWave');
        final png = await loadPng();
        unawaited(ctrl.sendRasterizedEncounter(png, 'VS'));
        unawaited(ctrl.startSpeechWave());
        await Future<void>.delayed(const Duration(seconds: 3));
        return _resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_mic_image',
      label: 'Mic + image ×5',
      run: (ctrl, log, loadPng) async {
        log.logStep('setHaloMicStreaming + 5 images');
        ctrl.setHaloMicStreaming(true);
        for (var i = 0; i < 5; i++) {
          try {
            await ctrl.sendRasterizedImage(await loadPng());
          } catch (e) {
            _log.warning('mic image $i: $e');
          }
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
        ctrl.setHaloMicStreaming(false);
        return _resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_listen_during_img',
      label: 'Listen during img',
      run: (ctrl, log, loadPng) async {
        log.logStep('image + sendListeningIndicator');
        final png = await loadPng();
        unawaited(ctrl.sendRasterizedImage(png));
        unawaited(ctrl.sendListeningIndicator());
        await Future<void>.delayed(const Duration(seconds: 3));
        return _resultFromLog(log);
      },
    ),
  ];

  static List<DisplayIsolationTest> rowE = [
    DisplayIsolationTest(
      id: 'iso_stuck_recover',
      label: 'Stuck + recover',
      requireIsbOk: true,
      run: (ctrl, log, loadPng) async {
        log.logStep('iso_img_wave_0 then recover');
        await _imageWaveTest(ctrl, log, loadPng, 0);
        await Future<void>.delayed(const Duration(seconds: 2));
        log.logStep('recoverFromFailedImage');
        await ctrl.recoverFromFailedImage();
        log.resetCounts();
        try {
          await ctrl.sendRasterizedImage(await loadPng());
        } catch (e) {
          return DisplayIsolationResult(
            pass: false,
            stuck: true,
            detail: 'post-recover image failed: $e',
          );
        }
        await Future<void>.delayed(const Duration(seconds: 2));
        return _resultFromLog(log);
      },
    ),
  ];

  static List<DisplayIsolationTest> rowF = [
    DisplayIsolationTest(
      id: 'iso_program_banner_img',
      label: 'Program + img',
      run: (ctrl, log, loadPng) async {
        log.logStep('image + showProgramRunningStatus');
        final png = await loadPng();
        unawaited(ctrl.sendRasterizedImage(png));
        unawaited(ctrl.showProgramRunningStatus('LAB test'));
        await Future<void>.delayed(const Duration(seconds: 3));
        return _resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_program_restore',
      label: 'Program restore',
      requireIsbOk: true,
      run: (ctrl, log, loadPng) async {
        log.logStep('image → banner → restoreAfterProgramExit');
        final png = await loadPng();
        await ctrl.sendRasterizedImage(png);
        await ctrl.showProgramRunningStatus('LAB test');
        await ctrl.restoreAfterProgramExit(vasCapturingMode: false);
        log.resetCounts();
        try {
          await ctrl.sendRasterizedImage(png);
        } catch (e) {
          return DisplayIsolationResult(
            pass: false,
            stuck: true,
            detail: 'post-restore image failed: $e',
          );
        }
        await Future<void>.delayed(const Duration(seconds: 2));
        return _resultFromLog(log);
      },
    ),
  ];

  static List<DisplayIsolationTest> rowHud = [
    DisplayIsolationTest(
      id: 'iso_hud_coalesce',
      label: 'HUD coalesce',
      run: (ctrl, log, loadPng) async {
        log.logStep('12× HUD chrome unawaited (latest-wins 0x71)');
        unawaited(
          ctrl.enterCapturingState(showListeningHint: true, capturingDot: true),
        );
        for (var i = 0; i < 12; i++) {
          unawaited(ctrl.sendRasterizedText('hud $i'));
        }
        unawaited(ctrl.sendRasterizedText('Say Hey Noa'));
        await Future<void>.delayed(const Duration(seconds: 2));
        return _resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_hud_idle_modes',
      label: 'HUD idle modes',
      run: (ctrl, log, loadPng) async {
        log.logStep('hybrid idle → cloud idle → speech → idle chrome');
        await ctrl.enterCapturingState(
          showListeningHint: true,
          capturingDot: true,
        );
        await ctrl.enterCapturingState(
          showListeningHint: false,
          capturingDot: true,
        );
        await ctrl.activateSpeechLayout();
        await ctrl.startSpeechWave(forceArm: true);
        await ctrl.stopSpeechWave();
        await Future<void>.delayed(const Duration(seconds: 2));
        return _resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_hud_text_kinds',
      label: 'HUD text kinds',
      run: (ctrl, log, loadPng) async {
        log.logStep('status strings on TextLayout (no layout 5)');
        await ctrl.enterIdleState();
        await ctrl.sendRasterizedText('idle...');
        await ctrl.sendRasterizedText('joining...');
        await ctrl.sendRasterizedText('listening...');
        await ctrl.enterCapturingState(
          showListeningHint: true,
          capturingDot: true,
        );
        await Future<void>.delayed(const Duration(seconds: 2));
        return _resultFromLog(log);
      },
    ),
  ];

  static List<DisplayIsolationTest> allTests = [
    ...rowA,
    ...rowB,
    ...rowC,
    ...rowD,
    ...rowE,
    ...rowF,
    ...DisplayInterleaveStress.rowG,
    ...rowHud,
  ];

  static Future<DisplayIsolationResult> _imageWaveTest(
    DisplayController ctrl,
    DisplayStressLog log,
    Future<Uint8List> Function() loadPng,
    int delayMs,
  ) async {
    log.logStep('image + startSpeechWave @${delayMs}ms');
    final png = await loadPng();
    unawaited(ctrl.sendRasterizedImage(png));
    if (delayMs > 0) {
      await Future<void>.delayed(Duration(milliseconds: delayMs));
    }
    unawaited(ctrl.startSpeechWave());
    await Future<void>.delayed(const Duration(seconds: 4));
    return _resultFromLog(log);
  }

  static DisplayIsolationResult resultFromLog(
    DisplayStressLog log, {
    bool requireIsbOk = false,
    int queueDepth = 0,
    bool queueDrainTimedOut = false,
  }) {
    return _resultFromLog(
      log,
      requireIsbOk: requireIsbOk,
      queueDepth: queueDepth,
      queueDrainTimedOut: queueDrainTimedOut,
    );
  }

  static DisplayIsolationResult _resultFromLog(
    DisplayStressLog log, {
    bool requireIsbOk = false,
    int queueDepth = 0,
    bool queueDrainTimedOut = false,
  }) {
    final warnings = log.layoutWarnings;
    if (queueDrainTimedOut || queueDepth > 0) {
      return DisplayIsolationResult(
        pass: false,
        stuck: true,
        detail: queueDrainTimedOut
            ? 'queue drain timeout depth=$queueDepth'
            : 'queueDepth=$queueDepth',
      );
    }
    final pass = warnings == 0 && (!requireIsbOk || log.lastIsbOk);
    final stuck = requireIsbOk && !log.lastIsbOk;
    return DisplayIsolationResult(
      pass: pass,
      stuck: stuck,
      detail: warnings > 0
          ? 'layoutWarnings=$warnings'
          : (stuck ? 'no ISB:ok' : null),
    );
  }
}

/// Runs one isolation test with logging envelope.
class DisplayStressRunner {
  static const _queueDrainTimeout = Duration(seconds: 90);

  Future<DisplayIsolationResult> runIsolationTest({
    required DisplayIsolationTest test,
    required DisplayController ctrl,
    required DisplayStressLog stressLog,
    required Future<Uint8List> Function() loadPng,
    required String baselineLabel,
  }) async {
    final sw = Stopwatch()..start();
    stressLog.resetCounts();
    stressLog.logStart(test.id, baseline: baselineLabel);
    stressLog.logFlutter('pre', ctrl.dumpDisplayDiagnostics());

    DisplayIsolationResult result;
    try {
      result = await test.run(ctrl, stressLog, loadPng);
    } catch (e, st) {
      _log.warning('[DisplayTest] ${test.id} threw: $e', e, st);
      result = DisplayIsolationResult(pass: false, detail: e.toString());
    }

    final explicitFailure =
        !result.pass && result.detail != null && result.detail != 'no ISB:ok';

    stressLog.logStep('waiting for display queue drain');
    final drained = await ctrl.waitForQueueIdle(timeout: _queueDrainTimeout);
    final post = ctrl.dumpDisplayDiagnostics();
    stressLog.logFlutter('post', post);

    final drainResult = DisplayStressCatalog._resultFromLog(
      stressLog,
      requireIsbOk: test.requireIsbOk,
      queueDepth: post.queueDepth,
      queueDrainTimedOut: !drained,
    );

    if (explicitFailure) {
      if (!drained || post.queueDepth > 0) {
        result = DisplayIsolationResult(
          pass: false,
          stuck: true,
          detail: result.detail,
        );
      }
    } else {
      result = drainResult;
    }

    stressLog.logResult(test.id, pass: result.pass, detail: result.detail);
    stressLog.logEnd(test.id, sw.elapsed);
    return result;
  }
}
