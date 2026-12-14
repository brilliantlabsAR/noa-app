import 'dart:async';
import 'dart:typed_data';

import 'package:noa/controllers/display_controller.dart';
import 'package:noa/features/library/display_stress/display_stress_log.dart';
import 'package:noa/features/library/display_stress/display_stress_runner.dart';

/// Mid-flight display commands scheduled relative to an in-progress render.
typedef _InterleaveStep = ({
  Duration afterStart,
  String label,
  Future<void> Function(DisplayController ctrl) action,
});

/// Strong interleaving scenarios: new layout/content fired before prior render
/// finishes (real-world miniapp / encounter / VAS overlap).
abstract final class DisplayInterleaveStress {
  DisplayInterleaveStress._();

  static List<DisplayIsolationTest> rowG = [
    DisplayIsolationTest(
      id: 'iso_midflight_layout_cascade',
      label: 'Layout cascade mid-ISB',
      run: (ctrl, log, loadPng) async {
        final png = await loadPng();
        await _startImageWithInterleave(
          ctrl,
          log,
          png,
          steps: [
            (
              afterStart: const Duration(milliseconds: 150),
              label: 'text',
              action: (c) => c.sendRasterizedText('mid-ISB text'),
            ),
            (
              afterStart: const Duration(milliseconds: 400),
              label: 'conversing',
              action: (c) => c.enterConversingState(),
            ),
            (
              afterStart: const Duration(milliseconds: 700),
              label: 'encounter',
              action: (c) => c.sendRasterizedEncounter(png, 'VS'),
            ),
            (
              afterStart: const Duration(milliseconds: 1100),
              label: 'capturing hint',
              action: (c) => c.enterCapturingState(
                showListeningHint: true,
                capturingDot: true,
              ),
            ),
          ],
          settle: const Duration(seconds: 10),
        );
        return DisplayStressCatalog.resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_img_text_speech_race',
      label: 'Img+text+speech race',
      run: (ctrl, log, loadPng) async {
        final png = await loadPng();
        await _startImageWithInterleave(
          ctrl,
          log,
          png,
          steps: [
            (
              afterStart: const Duration(milliseconds: 50),
              label: 'text',
              action: (c) => c.sendRasterizedText('race'),
            ),
            (
              afterStart: const Duration(milliseconds: 100),
              label: 'startSpeechWave',
              action: (c) => c.startSpeechWave(),
            ),
            (
              afterStart: const Duration(milliseconds: 200),
              label: 'activateSpeechLayout',
              action: (c) => c.activateSpeechLayout(),
            ),
            (
              afterStart: const Duration(milliseconds: 350),
              label: 'stopSpeechWave',
              action: (c) => c.stopSpeechWave(),
            ),
            (
              afterStart: const Duration(milliseconds: 500),
              label: 'listening',
              action: (c) => c.sendListeningIndicator(),
            ),
          ],
          settle: const Duration(seconds: 8),
        );
        return DisplayStressCatalog.resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_triple_image_queue',
      label: 'Triple image queue',
      requireIsbOk: true,
      run: (ctrl, log, loadPng) async {
        log.logStep('3× sendRasterizedImage @0/120/240ms');
        final png = await loadPng();
        unawaited(ctrl.sendRasterizedImage(png));
        unawaited(
          Future<void>.delayed(const Duration(milliseconds: 120), () {
            log.logStep('@120ms image #2');
            return ctrl.sendRasterizedImage(png);
          }),
        );
        unawaited(
          Future<void>.delayed(const Duration(milliseconds: 240), () {
            log.logStep('@240ms image #3');
            return ctrl.sendRasterizedImage(png);
          }),
        );
        await Future<void>.delayed(const Duration(seconds: 12));
        return DisplayStressCatalog.resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_img_clear_new_img',
      label: 'Clear + new img mid-ISB',
      requireIsbOk: true,
      run: (ctrl, log, loadPng) async {
        final png = await loadPng();
        await _startImageWithInterleave(
          ctrl,
          log,
          png,
          steps: [
            (
              afterStart: const Duration(milliseconds: 300),
              label: 'clearImageDisplay',
              action: (c) => c.clearImageDisplay(),
            ),
            (
              afterStart: const Duration(milliseconds: 500),
              label: 'new image',
              action: (c) => c.sendRasterizedImage(png),
            ),
            (
              afterStart: const Duration(milliseconds: 900),
              label: 'conversing',
              action: (c) => c.enterConversingState(),
            ),
          ],
          settle: const Duration(seconds: 12),
        );
        return DisplayStressCatalog.resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_encounter_during_img',
      label: 'Encounter during img ISB',
      run: (ctrl, log, loadPng) async {
        final png = await loadPng();
        await _startImageWithInterleave(
          ctrl,
          log,
          png,
          steps: [
            (
              afterStart: const Duration(milliseconds: 250),
              label: 'encounter',
              action: (c) => c.sendRasterizedEncounter(png, 'VS'),
            ),
            (
              afterStart: const Duration(milliseconds: 500),
              label: 'startSpeechWave',
              action: (c) => c.startSpeechWave(),
            ),
            (
              afterStart: const Duration(milliseconds: 750),
              label: 'text overlay',
              action: (c) => c.sendPersistentText('encounter overlay'),
            ),
            (
              afterStart: const Duration(milliseconds: 1000),
              label: 'stopSpeechWave',
              action: (c) => c.stopSpeechWave(),
            ),
          ],
          settle: const Duration(seconds: 10),
        );
        return DisplayStressCatalog.resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_layout_pingpong_mid_isb',
      label: 'Layout ping-pong mid-ISB',
      run: (ctrl, log, loadPng) async {
        final png = await loadPng();
        log.logStep('image + 8× setBaseLayout ping-pong @150ms');
        unawaited(ctrl.sendRasterizedImage(png));
        const layouts = [
          HaloLayout.textLayout,
          HaloLayout.speechLayout,
          HaloLayout.imageLayout,
          HaloLayout.encounterLayout,
        ];
        for (var i = 0; i < 8; i++) {
          final layout = layouts[i % layouts.length];
          final delayMs = 150 * (i + 1);
          unawaited(
            Future<void>.delayed(Duration(milliseconds: delayMs), () {
              log.logStep('@${delayMs}ms setBaseLayout ${layout.name}');
              return ctrl.setBaseLayout(layout);
            }),
          );
        }
        await Future<void>.delayed(const Duration(seconds: 10));
        return DisplayStressCatalog.resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_program_interrupt_img',
      label: 'Program + listen mid-ISB',
      run: (ctrl, log, loadPng) async {
        final png = await loadPng();
        await _startImageWithInterleave(
          ctrl,
          log,
          png,
          steps: [
            (
              afterStart: const Duration(milliseconds: 400),
              label: 'program banner',
              action: (c) => c.showProgramRunningStatus('LAB interleave'),
            ),
            (
              afterStart: const Duration(milliseconds: 800),
              label: 'listening',
              action: (c) => c.sendListeningIndicator(),
            ),
            (
              afterStart: const Duration(milliseconds: 1200),
              label: 'killSpeechWaveForOverlay',
              action: (c) async => c.killSpeechWaveForOverlay(),
            ),
            (
              afterStart: const Duration(milliseconds: 1500),
              label: 'persistent text',
              action: (c) => c.sendPersistentText('still running'),
            ),
          ],
          settle: const Duration(seconds: 10),
        );
        return DisplayStressCatalog.resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_chaos_stagger',
      label: 'Chaos stagger mix',
      run: (ctrl, log, loadPng) async {
        final png = await loadPng();
        final png2 = await loadPng();
        log.logStep('chaos: image + 10 staggered layout/content commands');
        unawaited(ctrl.sendRasterizedImage(png));
        final chaos = <_InterleaveStep>[
          (
            afterStart: const Duration(milliseconds: 80),
            label: 'text A',
            action: (c) => c.sendRasterizedText('A'),
          ),
          (
            afterStart: const Duration(milliseconds: 180),
            label: 'conversing',
            action: (c) => c.enterConversingState(),
          ),
          (
            afterStart: const Duration(milliseconds: 320),
            label: 'image B',
            action: (c) => c.sendRasterizedImage(png2),
          ),
          (
            afterStart: const Duration(milliseconds: 480),
            label: 'encounter',
            action: (c) => c.sendRasterizedEncounter(png, 'VS'),
          ),
          (
            afterStart: const Duration(milliseconds: 650),
            label: 'clearImage',
            action: (c) => c.clearImageDisplay(),
          ),
          (
            afterStart: const Duration(milliseconds: 820),
            label: 'capturing',
            action: (c) => c.enterCapturingState(
              showListeningHint: true,
              capturingDot: true,
            ),
          ),
          (
            afterStart: const Duration(milliseconds: 1000),
            label: 'program',
            action: (c) => c.showProgramRunningStatus('chaos'),
          ),
          (
            afterStart: const Duration(milliseconds: 1200),
            label: 'wave on',
            action: (c) => c.startSpeechWave(),
          ),
          (
            afterStart: const Duration(milliseconds: 1400),
            label: 'wave off',
            action: (c) => c.stopSpeechWave(),
          ),
          (
            afterStart: const Duration(milliseconds: 1600),
            label: 'image C',
            action: (c) => c.sendRasterizedImage(png),
          ),
        ];
        for (final step in chaos) {
          unawaited(_scheduleStep(ctrl, log, step));
        }
        await Future<void>.delayed(const Duration(seconds: 14));
        return DisplayStressCatalog.resultFromLog(log);
      },
    ),
    DisplayIsolationTest(
      id: 'iso_reset_during_cascade',
      label: 'Reset during cascade',
      run: (ctrl, log, loadPng) async {
        final png = await loadPng();
        await _startImageWithInterleave(
          ctrl,
          log,
          png,
          steps: [
            (
              afterStart: const Duration(milliseconds: 200),
              label: 'text',
              action: (c) => c.sendRasterizedText('before reset'),
            ),
            (
              afterStart: const Duration(milliseconds: 450),
              label: 'resetForNewSession',
              action: (c) async => c.resetForNewSession(),
            ),
            (
              afterStart: const Duration(milliseconds: 700),
              label: 'conversing',
              action: (c) => c.enterConversingState(),
            ),
            (
              afterStart: const Duration(milliseconds: 900),
              label: 'new image',
              action: (c) => c.sendRasterizedImage(png),
            ),
          ],
          settle: const Duration(seconds: 10),
        );
        return DisplayStressCatalog.resultFromLog(log);
      },
    ),
  ];

  /// One full chaos round for the sequential RUN ALL suite.
  static Future<void> runChaosRound(
    DisplayController ctrl,
    DisplayStressLog log,
    Future<Uint8List> Function() loadPng,
  ) async {
    log.logStep('sequential interleave chaos round');
    final png = await loadPng();
    unawaited(ctrl.sendRasterizedImage(png));
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 100), () {
        return ctrl.sendRasterizedText('chaos-1');
      }),
    );
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        return ctrl.enterConversingState();
      }),
    );
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 400), () {
        return ctrl.sendRasterizedEncounter(png, 'VS');
      }),
    );
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 600), () {
        return ctrl.startSpeechWave();
      }),
    );
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 800), () {
        return ctrl.clearImageDisplay();
      }),
    );
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 1000), () {
        return ctrl.enterCapturingState(
          showListeningHint: true,
          capturingDot: true,
        );
      }),
    );
    await Future<void>.delayed(const Duration(seconds: 12));
  }

  static Future<void> _startImageWithInterleave(
    DisplayController ctrl,
    DisplayStressLog log,
    Uint8List png, {
    required List<_InterleaveStep> steps,
    required Duration settle,
  }) async {
    log.logStep('image + ${steps.length} interleaved @offsets');
    unawaited(ctrl.sendRasterizedImage(png));
    for (final step in steps) {
      unawaited(_scheduleStep(ctrl, log, step));
    }
    await Future<void>.delayed(settle);
  }

  static Future<void> _scheduleStep(
    DisplayController ctrl,
    DisplayStressLog log,
    _InterleaveStep step,
  ) {
    return Future<void>.delayed(step.afterStart, () async {
      log.logStep('@${step.afterStart.inMilliseconds}ms ${step.label}');
      await step.action(ctrl);
    });
  }
}
