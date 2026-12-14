import 'dart:async';
import 'dart:io';

import 'package:brilliant_ble/brilliant_device.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/controllers/livekit_tools_controller.dart';
import 'package:noa/core/constants/aec_constants.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/constants/firmware_versions.dart';
import 'package:noa/core/constants/noa_env_constants.dart';
import 'package:noa/core/constants/standby_config.dart';
import 'package:noa/core/providers/standby_settings_provider.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/core/utils/app_icons.dart';
import 'package:noa/core/utils/app_log.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/on_device_ai_capability.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_capability.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/library/display_stress/display_interleave_stress.dart';
import 'package:noa/features/library/display_stress/display_stress_log.dart';
import 'package:noa/features/library/display_stress/display_stress_runner.dart';
import 'package:noa/features/library/widgets/captured_speech_nlp_switch.dart';
import 'package:noa/features/library/widgets/foreground_alert_test_panel.dart';
import 'package:noa/features/library/widgets/glinerel_latency_panel.dart';
import 'package:noa/features/library/widgets/halo_firmware_check_bypass_switch.dart';
import 'package:noa/features/library/widgets/halo_tts_boost_panel.dart';
import 'package:noa/features/library/widgets/mic_pipeline_monitor_panel.dart';
import 'package:noa/features/library/widgets/phone_voice_engine_switch.dart';
import 'package:noa/features/library/widgets/vision_frame_latency_panel.dart';
import 'package:noa/features/library/widgets/vision_models_kill_switch.dart';
import 'package:noa/widgets/collapsible_container.dart';
import 'package:noa/features/library/widgets/model_smoke_test_panel.dart';
import 'package:noa/features/library/widgets/speaker_lab_debug_panel.dart';
import 'package:noa/features/library/widgets/voice_pipeline_mode_selector.dart';
import 'package:noa/features/library/widgets/smart_turn_lab_panel.dart';
import 'package:noa/features/library/widgets/turn_patience_panel.dart';
import 'package:noa/features/library/widgets/voice_turn_latency_panel.dart';
import 'package:noa/features/library/widgets/wake_word_test_widget.dart';
import 'package:noa/features/library/widgets/whisper_silence_lab_panel.dart';
import 'package:noa/features/speaker_id/providers/speaker_enrollment_gate_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_id_provider.dart';
import 'package:noa/services/aec_bridge_service.dart';
import 'package:noa/services/mic_muting_service.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:noa/widgets/base_container.dart';
import 'package:noa/widgets/components/base_button.dart';
import 'package:noa/widgets/global/header_aware_content.dart';
import 'package:noa/features/library/widgets/posts_chat_test_panel.dart';

Widget _logTextBox(
  BuildContext context,
  String data,
  ScrollController controller,
) {
  return InkWell(
    onLongPress: () async {
      await Clipboard.setData(ClipboardData(text: data));
      if (context.mounted) {
        showToast("Copied", context);
      }
    },
    child: Container(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.primaryColor, width: 1),
        borderRadius: const BorderRadius.all(Radius.circular(8)),
        color: const Color(0xFFF5F5F5),
      ),
      padding: const EdgeInsets.all(8),
      margin: const EdgeInsets.only(bottom: 8),
      width: double.infinity,
      child: SingleChildScrollView(
        controller: controller,
        physics: const ClampingScrollPhysics(),
        scrollDirection: Axis.vertical,
        reverse: true,
        child: Text(
          data.isEmpty ? '(empty)' : data,
          style: const TextStyle(
            fontFamily: 'Courier',
            fontSize: 11,
            color: Color(0xFF4CAF50),
            height: 1.3,
          ),
        ),
      ),
    ),
  );
}

/// Snapshot of Halo display / LiveKit mode before a stress test mutates it.
class _DisplayStressBaseline {
  const _DisplayStressBaseline({
    required this.sessionPhase,
    required this.vasEnabled,
    required this.wasStreaming,
  });

  final SessionPhase sessionPhase;
  final bool vasEnabled;
  final bool wasStreaming;
}

class DeveloperToolsPage extends ConsumerStatefulWidget {
  const DeveloperToolsPage({super.key});

  @override
  ConsumerState<DeveloperToolsPage> createState() => _DeveloperToolsPageState();
}

class _DeveloperToolsPageState extends ConsumerState<DeveloperToolsPage> {
  final ScrollController _scrollController = ScrollController();
  late final ScrollController _onDeviceLogScrollController;
  late final ScrollController _bluetoothLogScrollController;
  late final ScrollController _appLogScrollController;
  final _log = Logger("DeveloperToolsPage");
  // ── Display Stress Test state ──────────────────────────────────
  bool _displayTestRunning = false;
  String _displayTestStatus = 'Idle';
  int _displayTestStep = 0;
  int _displayTestTotal = 0;
  Timer? _displayTestTimer;
  _DisplayStressBaseline? _displayTestBaseline;
  final DisplayStressLog _displayStressLog = DisplayStressLog();
  final DisplayStressRunner _displayStressRunner = DisplayStressRunner();

  @override
  void initState() {
    super.initState();
    _bluetoothLogScrollController = ScrollController();
    _appLogScrollController = ScrollController();
    _onDeviceLogScrollController = ScrollController();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _bluetoothLogScrollController.dispose();
    _appLogScrollController.dispose();
    _displayTestTimer?.cancel();
    _displayStressLog.stopDeviceListener();
    _onDeviceLogScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // Lightweight solid backdrop — avoid animated scanline / grid paints.
          const Positioned.fill(child: ColoredBox(color: Color(0xFFF0F0F0))),
          HeaderAwareContent(
            scrollable: true,
            padding: const EdgeInsets.only(left: 24, right: 24, bottom: 16),
            suppressHeaderPadding: true,
            useBottomSafeArea: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 60),
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 32),
                  decoration: BoxDecoration(
                    color: Colors.grey[100]!.withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.primaryColor, width: 2),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF6B35),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.3),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Transform.rotate(
                                angle: 3.14159,
                                child: AppIcons.icon(
                                  AppIcons.chevronRight,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Text(
                                'BACK',
                                style: TextStyle(
                                  fontFamily: AppFonts.pixel,
                                  fontSize: 10,
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          AppIcons.icon(
                            AppIcons.hack,
                            color: AppColors.primaryColor,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'Developer Tools',
                            style: TextStyle(
                              fontFamily: AppFonts.pixel,
                              fontSize: 14,
                              color: AppColors.primaryColor,
                              letterSpacing: 1,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // ── Latency: always visible ─────────────────────────────
                if (VasCapability.isPlatformSupported()) ...[
                  const VoiceTurnLatencyPanel(),
                  const TurnPatiencePanel(),
                  if (VlmCapability.isPlatformVlmCapable)
                    const VisionFrameLatencyPanel(),
                  const GlinerelLatencyPanel(),
                ],
                // ── Device + config ────────────────────────────────────
                _buildBuildSection(),
                _buildFrameControlsSection(context, ref),
                _buildDeviceStateSection(context, ref),
                _buildFirmwareSection(context, ref),
                if (VasCapability.isPlatformSupported())
                  _buildAiConfigSection(context, ref),
                // ── Heavy tools: collapsed, not built until opened ────
                if (VasCapability.isPlatformSupported())
                  const CollapsibleContainer(
                    title: 'VOICE LABS',
                    subtitleWhenCollapsed: Text(
                      'Wake word, Smart Turn, Whisper silence, Halo AEC test, smoke tests, speaker lab',
                    ),
                    body: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        WakeWordTestWidget(),
                        SmartTurnLabPanel(),
                        WhisperSilenceLabPanel(),
                        MicPipelineMonitorPanel(),
                        ModelSmokeTestPanel(),
                        SpeakerLabDebugPanel(),
                      ],
                    ),
                  ),
                CollapsibleContainer(
                  title: 'DISPLAY STRESS TESTS',
                  subtitleWhenCollapsed: Text(
                    _displayTestRunning
                        ? 'Running $_displayTestStep/$_displayTestTotal'
                        : 'Halo display marathon + interleave',
                  ),
                  body: _buildDisplayStressTestSection(context, ref),
                ),
                const CollapsibleContainer(
                  title: 'POSTS & CHAT',
                  subtitleWhenCollapsed: Text(
                    'Post, chats, DMs, map bubbles; simulate replies and DMs',
                  ),
                  body: PostsChatTestPanel(),
                ),
                const CollapsibleContainer(
                  title: 'NOTIFICATIONS',
                  subtitleWhenCollapsed: Text('Foreground toast preview'),
                  body: ForegroundAlertTestPanel(),
                ),
                CollapsibleContainer(
                  title: 'LOGS',
                  subtitleWhenCollapsed: const Text(
                    'Bluetooth, app, on-device models',
                  ),
                  body: Column(
                    children: [
                      const _ReleaseLogCaptureSwitch(),
                      // Isolated log panels — avoid rebuilding the page per line.
                      _DevToolsLogPanel(
                        title: 'BLUETOOTH LOG',
                        bucket: _DevToolsLogBucket.bluetooth,
                        controller: _bluetoothLogScrollController,
                      ),
                      _DevToolsLogPanel(
                        title: 'APP LOG',
                        bucket: _DevToolsLogBucket.app,
                        controller: _appLogScrollController,
                      ),
                      _DevToolsLogPanel(
                        title: 'ON-DEVICE MODELS LOG',
                        bucket: _DevToolsLogBucket.onDevice,
                        controller: _onDeviceLogScrollController,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Display Stress Test Section ──────────────────────────────────────────

  Widget _buildDisplayStressTestSection(BuildContext context, WidgetRef ref) {
    return BaseContainerWithHeader(
      title: 'Display Stress Tests (Halo)',
      margin: const EdgeInsets.only(bottom: 16),
      children: [
        // Status bar
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFEEF2F7),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: _displayTestRunning
                  ? Colors.orange
                  : AppColors.primaryColor,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Text(
                _displayTestRunning
                    ? 'RUNNING [$_displayTestStep/$_displayTestTotal]'
                    : 'STATUS',
                style: TextStyle(
                  fontFamily: AppFonts.pixel,
                  fontSize: 9,
                  color: _displayTestRunning
                      ? Colors.orange
                      : AppColors.primaryColor,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _displayTestStatus,
                  style: const TextStyle(
                    fontFamily: 'Courier',
                    fontSize: 10,
                    color: AppColors.textColorBlack,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            return BaseButton(
              width: constraints.maxWidth,
              height: 44,
              text: 'RUN ALL STRESS TESTS',
              primaryColor: const Color(0xFF6A1B9A),
              onPressed: _displayTestRunning
                  ? null
                  : () => _runAllDisplayStressTests(ref),
            ).retro(RetroAnimationStyle.pixelPop, duration: 200.ms);
          },
        ),
        const SizedBox(height: 8),
        const Text(
          'HUD chrome (Dogica 9px cell / 0x71) + ISB isolation, then sequential '
          'suites. Share APP LOG filtered by [DisplayTest] when done.',
          style: TextStyle(
            fontFamily: 'Courier',
            fontSize: 9,
            color: AppColors.textColorBlack,
          ),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            return BaseButton(
              width: constraints.maxWidth,
              height: 40,
              text: 'STOP',
              primaryColor: const Color(0xFFB71C1C),
              onPressed: () => _stopDisplayTest(ref),
            ).retro(RetroAnimationStyle.pixelPop, duration: 200.ms);
          },
        ),
      ],
    );
  }

  Future<void> _runAllDisplayStressTests(WidgetRef ref) async {
    await _withDisplayStressTest(
      ref,
      name: 'ALL',
      body: (ctrl) async {
        final isolationTests = DisplayStressCatalog.allTests;
        final sequentialSuites =
            <(String, Future<void> Function(DisplayController))>[
              ('Marathon', _marathonStressBody),
              ('Image×9', _stressImageBody),
              ('Text×10', _stressTextBody),
              ('Encounter×10', _stressEncounterBody),
              ('Transition×5', _transitionStressBody),
              ('Interleave×3', _interleaveChaosBody),
            ];
        final total = isolationTests.length + sequentialSuites.length;
        var step = 0;
        var passCount = 0;
        var failCount = 0;

        _log.info('[DisplayTest] ALL START suites=$total');

        for (final test in isolationTests) {
          if (!_displayTestRunning) {
            break;
          }
          step++;
          _setTestStatus(
            'Isolation ${test.id} ($step/$total)',
            step: step,
            total: total,
          );
          final baseline = _displayTestBaseline;
          final result = await _displayStressRunner.runIsolationTest(
            test: test,
            ctrl: ctrl,
            stressLog: _displayStressLog,
            loadPng: () => _loadStagePng(0),
            baselineLabel: baseline?.sessionPhase.name ?? 'unknown',
          );
          if (result.pass) {
            passCount++;
          } else {
            failCount++;
          }
          _log.info(
            '[DisplayTest] ALL ${test.id} ${result.pass ? "PASS" : "FAIL"}'
            '${result.detail != null ? " — ${result.detail}" : ""}',
          );
          await ctrl.waitForQueueIdle(timeout: const Duration(seconds: 120));
        }

        for (final (name, body) in sequentialSuites) {
          if (!_displayTestRunning) {
            break;
          }
          step++;
          _setTestStatus('$name ($step/$total)', step: step, total: total);
          _log.info('[DisplayTest] ALL sequential START $name');
          try {
            await body(ctrl);
            passCount++;
            _log.info('[DisplayTest] ALL sequential PASS $name');
          } catch (e, st) {
            failCount++;
            _log.warning('[DisplayTest] ALL sequential FAIL $name: $e', e, st);
          }
          await ctrl.waitForQueueIdle(timeout: const Duration(seconds: 120));
        }

        _log.info(
          '[DisplayTest] ALL SUMMARY pass=$passCount fail=$failCount total=$total',
        );
        _log.info('[DisplayTest] ALL FINAL ${ctrl.dumpDisplayDiagnostics()}');
        _setTestStatus(
          'ALL DONE pass=$passCount fail=$failCount — share APP LOG [DisplayTest]',
          step: total,
          total: total,
        );
        if (mounted) {
          showToast(
            'All tests done — filter APP LOG by [DisplayTest]',
            context,
          );
        }
      },
    );
  }

  // ── State helpers ─────────────────────────────────────────────────────────

  void _setTestStatus(String msg, {int step = 0, int total = 0}) {
    _log.info('[DisplayTest] $msg');
    if (!mounted) return;
    setState(() {
      _displayTestStatus = msg;
      _displayTestStep = step;
      _displayTestTotal = total;
    });
  }

  void _stopDisplayTest(WidgetRef ref) {
    if (!_displayTestRunning) {
      _log.info('[DisplayTest] STOP — no test running');
      if (mounted) {
        showToast('No display test running', context);
      }
      return;
    }
    _displayTestRunning = false;
    _displayTestTimer?.cancel();
    _log.info('[DisplayTest] STOP — restoring baseline display');
    unawaited(
      _finishDisplayStressTest(ref, statusMsg: 'Stopped — display restored'),
    );
  }

  _DisplayStressBaseline _captureDisplayStressBaseline(WidgetRef ref) {
    final lk = ref.read(liveKitControllerProvider);
    return _DisplayStressBaseline(
      sessionPhase: lk.sessionPhase,
      vasEnabled: VasCapability.isSupported(),
      wasStreaming: lk.isCaptureSessionActive,
    );
  }

  /// Returns the Halo to the mode it was in before the stress test.
  Future<void> _restoreDisplayStressBaseline(
    WidgetRef ref,
    _DisplayStressBaseline baseline,
  ) async {
    final device = ref.read(connectedBluetoothDeviceProvider);
    if (device == null) {
      return;
    }
    final display = ref.read(displayControllerProvider.notifier);

    // Drain stale stress-test commands before touching display again.
    final drained = await display.waitForQueueIdle(
      timeout: const Duration(seconds: 120),
    );
    final preRestore = display.dumpDisplayDiagnostics();
    _log.info(
      '[DisplayTest] restore: queue idle=$drained depth=${preRestore.queueDepth}',
    );
    if (!drained || preRestore.queueDepth > 0) {
      try {
        await display.recoverFromFailedImage();
        await display.waitForQueueIdle(timeout: const Duration(seconds: 60));
      } catch (e) {
        _log.warning('[DisplayTest] restore hard recover failed: $e');
      }
    }

    try {
      await display.clearEncounterDisplay();
    } catch (e) {
      _log.fine('[DisplayTest] restore clearEncounter: $e');
    }
    try {
      await display.clearImageDisplay();
    } catch (e) {
      _log.fine('[DisplayTest] restore clearImage: $e');
    }

    if (!baseline.wasStreaming) {
      display.resetForNewSession();
      _log.info('[DisplayTest] restore: not streaming — display cache cleared');
      return;
    }

    switch (baseline.sessionPhase) {
      case SessionPhase.conversing:
        await display.enterConversingState(capturingDot: !baseline.vasEnabled);
        _log.info('[DisplayTest] restore: conversing idle chrome');
      case SessionPhase.capturing:
        if (baseline.vasEnabled) {
          await display.enterCapturingState(
            showListeningHint: true,
            capturingDot: true,
          );
          _log.info('[DisplayTest] restore: capturing idle chrome (VAS)');
        } else {
          await display.enterConversingState(capturingDot: true);
          _log.info('[DisplayTest] restore: cloud idle chrome');
        }
      default:
        if (baseline.vasEnabled) {
          await display.enterCapturingState(
            showListeningHint: true,
            capturingDot: true,
          );
        } else {
          await display.enterConversingState(capturingDot: true);
        }
        _log.info(
          '[DisplayTest] restore: ${baseline.sessionPhase.name} → default for VAS=${baseline.vasEnabled}',
        );
    }
  }

  Future<void> _finishDisplayStressTest(
    WidgetRef ref, {
    required String statusMsg,
  }) async {
    _stopDisplayTestIsbLogListener();
    ref.read(standbyCoordinatorProvider.notifier).endDisplayStressTestHold();
    final baseline = _displayTestBaseline;
    _displayTestBaseline = null;
    if (baseline != null) {
      try {
        await _restoreDisplayStressBaseline(ref, baseline);
      } catch (e, st) {
        _log.warning('[DisplayTest] restore failed: $e', e, st);
      }
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _displayTestRunning = false;
      _displayTestStatus = statusMsg;
    });
  }

  Future<void> _withDisplayStressTest(
    WidgetRef ref, {
    required String name,
    required Future<void> Function(DisplayController ctrl) body,
  }) async {
    final device = ref.read(connectedBluetoothDeviceProvider);
    if (device == null) {
      showToast('No device connected', context);
      return;
    }
    if (_displayTestRunning) {
      showToast('A display test is already running', context);
      return;
    }

    final display = ref.read(displayControllerProvider.notifier);
    final preQueue = display.dumpDisplayDiagnostics();
    if (preQueue.queueDepth > 0) {
      showToast(
        'Display queue busy (${preQueue.queueDepth}) — wait or tap STOP',
        context,
      );
      return;
    }

    _displayTestBaseline = _captureDisplayStressBaseline(ref);
    _log.info(
      '[DisplayTest] $name START — baseline=${_displayTestBaseline!.sessionPhase.name} '
      'vas=${_displayTestBaseline!.vasEnabled}',
    );
    setState(() => _displayTestRunning = true);
    ref.read(standbyCoordinatorProvider.notifier).beginDisplayStressTestHold();
    _startDisplayTestIsbLogListener(device);

    var doneMsg = '$name DONE';
    try {
      final ctrl = ref.read(displayControllerProvider.notifier);
      await body(ctrl);
      if (_displayTestRunning) {
        doneMsg = '$name DONE ✓';
      } else {
        doneMsg = '$name STOPPED';
      }
    } catch (e, st) {
      _log.warning('[DisplayTest] $name ERROR: $e', e, st);
      doneMsg = '$name ERROR: $e';
    } finally {
      if (_displayTestBaseline != null) {
        await _finishDisplayStressTest(ref, statusMsg: doneMsg);
      }
      _log.info('[DisplayTest] $name END');
    }
  }

  Future<Uint8List> _loadStagePng(int index) async {
    final path = _stagePaths[index % _stagePaths.length];
    return (await rootBundle.load(path)).buffer.asUint8List();
  }

  // ── Stage PNGs (embryo genesis) ───────────────────────────────────────────

  static const _stagePaths = [
    'assets/images/embryo/stage_0.png',
    'assets/images/embryo/stage_1.png',
    'assets/images/embryo/stage_2.png',
    'assets/images/embryo/stage_3.png',
    'assets/images/embryo/stage_4.png',
  ];

  static const _stressRoundsDefault = 10;
  static const _transitionCycles = 5;

  // ── Test runners ───────────────────────────────────────────────────────────

  void _startDisplayTestIsbLogListener(BrilliantDevice device) {
    _displayStressLog.startDeviceListener(device);
  }

  void _stopDisplayTestIsbLogListener() {
    _displayStressLog.stopDeviceListener();
  }

  // ── Sequential stress test bodies (used by RUN ALL) ───────────────────────

  Future<void> _marathonStressBody(DisplayController ctrl) async {
    const total = _stressRoundsDefault;
    for (var round = 1; round <= total; round++) {
      if (!_displayTestRunning) {
        break;
      }
      final stageIdx = (round - 1) % _stagePaths.length;
      final stageName = _stagePaths[stageIdx].split('/').last;

      _setTestStatus(
        'Marathon $round/$total — image ($stageName)',
        step: round,
        total: total,
      );
      if (round > 1) {
        await ctrl.clearImageDisplay();
        await Future.delayed(const Duration(milliseconds: 400));
      }
      final pngBytes = await _loadStagePng(stageIdx);
      try {
        await ctrl.sendRasterizedImage(pngBytes);
      } catch (e, st) {
        _log.warning(
          '[DisplayTest] Marathon r$round image failed: $e — continuing',
          e,
          st,
        );
      }
      await Future.delayed(const Duration(seconds: 2));

      if (!_displayTestRunning) {
        break;
      }
      _setTestStatus(
        'Marathon $round/$total — text',
        step: round,
        total: total,
      );
      await ctrl.clearImageDisplay();
      await Future.delayed(const Duration(milliseconds: 400));
      await ctrl.sendRasterizedText('Marathon $round/$total ($stageName)');
      await Future.delayed(const Duration(milliseconds: 1500));
    }
  }

  Future<void> _stressImageBody(DisplayController ctrl) async {
    final total = _stagePaths.length;
    for (var i = 0; i < total; i++) {
      if (!_displayTestRunning) {
        break;
      }
      final stageName = _stagePaths[i].split('/').last;
      _setTestStatus(
        'Image ${i + 1}/$total — $stageName',
        step: i + 1,
        total: total,
      );
      final pngBytes = await _loadStagePng(i);
      try {
        await ctrl.sendRasterizedImage(pngBytes);
      } catch (e, st) {
        _log.warning('[DisplayTest] Image ${i + 1} FAIL: $e', e, st);
        await ctrl.recoverFromFailedImage();
      }
      await Future.delayed(const Duration(seconds: 2));
      await ctrl.clearImageDisplay();
      await Future.delayed(const Duration(milliseconds: 400));
    }
  }

  Future<void> _stressTextBody(DisplayController ctrl) async {
    const total = _stressRoundsDefault;
    for (var i = 0; i < total; i++) {
      if (!_displayTestRunning) {
        break;
      }
      final stageName = _stagePaths[i % _stagePaths.length].split('/').last;
      _setTestStatus('Text ${i + 1}/$total', step: i + 1, total: total);
      await ctrl.sendRasterizedText('Text ${i + 1}/$total — $stageName');
      await Future.delayed(const Duration(milliseconds: 1500));
    }
  }

  Future<void> _stressEncounterBody(DisplayController ctrl) async {
    const total = _stressRoundsDefault;
    for (var i = 0; i < total; i++) {
      if (!_displayTestRunning) {
        break;
      }
      final stageName = _stagePaths[i % _stagePaths.length].split('/').last;
      final label = 'Encounter ${i + 1}/$total';
      _setTestStatus(
        'Encounter ${i + 1}/$total — $stageName',
        step: i + 1,
        total: total,
      );
      final pngBytes = await _loadStagePng(i);
      await ctrl.sendRasterizedEncounter(pngBytes, label);
      await Future.delayed(const Duration(seconds: 2));
      await ctrl.clearEncounterDisplay();
      await Future.delayed(const Duration(milliseconds: 400));
    }
  }

  Future<void> _transitionStressBody(DisplayController ctrl) async {
    const cycles = _transitionCycles;
    for (var c = 1; c <= cycles; c++) {
      if (!_displayTestRunning) {
        break;
      }
      final stageIdx = (c - 1) % _stagePaths.length;
      final stageName = _stagePaths[stageIdx].split('/').last;

      _setTestStatus(
        'Cycle $c/$cycles — image ($stageName)',
        step: c,
        total: cycles,
      );
      await ctrl.sendRasterizedImage(await _loadStagePng(stageIdx));
      await Future.delayed(const Duration(seconds: 2));

      if (!_displayTestRunning) {
        break;
      }
      _setTestStatus('Cycle $c/$cycles — text', step: c, total: cycles);
      await ctrl.clearImageDisplay();
      await Future.delayed(const Duration(milliseconds: 400));
      await ctrl.sendRasterizedText('Transition $c/$cycles — text');
      await Future.delayed(const Duration(seconds: 2));

      if (!_displayTestRunning) {
        break;
      }
      _setTestStatus('Cycle $c/$cycles — speech', step: c, total: cycles);
      await ctrl.activateSpeechLayout();
      await ctrl.startSpeechWave(forceArm: true);
      await Future.delayed(const Duration(seconds: 2));
      await ctrl.stopSpeechWave();

      if (!_displayTestRunning) {
        break;
      }
      _setTestStatus('Cycle $c/$cycles — idle', step: c, total: cycles);
      await ctrl.enterIdleState();
      await Future.delayed(const Duration(seconds: 1));

      if (!_displayTestRunning) {
        break;
      }
      _setTestStatus('Cycle $c/$cycles — encounter', step: c, total: cycles);
      await ctrl.sendRasterizedEncounter(
        await _loadStagePng(stageIdx),
        'Encounter $c/$cycles',
      );
      await Future.delayed(const Duration(seconds: 2));
      await ctrl.clearEncounterDisplay();
      await Future.delayed(const Duration(milliseconds: 400));
    }
  }

  Future<void> _interleaveChaosBody(DisplayController ctrl) async {
    const rounds = 3;
    for (var r = 1; r <= rounds; r++) {
      if (!_displayTestRunning) {
        break;
      }
      _setTestStatus('Interleave chaos $r/$rounds', step: r, total: rounds);
      await DisplayInterleaveStress.runChaosRound(
        ctrl,
        _displayStressLog,
        () => _loadStagePng((r - 1) % _stagePaths.length),
      );
      await ctrl.waitForQueueIdle(timeout: const Duration(seconds: 90));
    }
  }

  Widget _buildFrameControlsSection(BuildContext context, WidgetRef ref) {
    return BaseContainerWithHeader(
      title: 'Device Controls',
      margin: const EdgeInsets.only(bottom: 16),
      children: [
        Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: BaseButton(
                    height: 32,
                    text: "Force Upload",
                    primaryColor: const Color(0xFFE55100),
                    onPressed: () async {
                      try {
                        // OPTIMIZATION: Use computed provider instead of full state
                        final device = ref.read(
                          connectedBluetoothDeviceProvider,
                        );

                        if (device != null) {
                          if (context.mounted) {
                            showToast("Forcing Lua script upload...", context);
                          }
                          await ref
                              .read(deviceControllerProvider.notifier)
                              .uploadLuaScripts();
                          if (context.mounted) {
                            showToast("Script upload completed", context);
                          }
                        } else {
                          if (context.mounted) {
                            showToast("No device connected", context);
                          }
                        }
                      } catch (e) {
                        if (context.mounted) {
                          showToast("Error: $e", context);
                        }
                      }
                    },
                  ).retro(RetroAnimationStyle.pixelPop, duration: 200.ms),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: BaseButton(
                    height: 32,
                    text: "Test Display",
                    primaryColor: const Color(0xFF7B1FA2),
                    onPressed: () {
                      _sendTestMessage(ref, "Test message from app!");
                      showToast("Test message sent to Frame", context);
                    },
                  ).retro(RetroAnimationStyle.pixelPop, duration: 200.ms),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: BaseButton(
                    height: 32,
                    text: "Device Info",
                    primaryColor: const Color(0xFF0097A7),
                    onPressed: () {
                      _showDeviceInfo(context, ref);
                    },
                  ).retro(RetroAnimationStyle.pixelPop, duration: 200.ms),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: BaseButton(
                    height: 32,
                    text: "Reset Conn",
                    primaryColor: const Color(0xFFB71C1C),
                    onPressed: () {
                      _resetConnection(ref);
                      showToast("Connection reset triggered", context);
                    },
                  ).retro(RetroAnimationStyle.pixelPop, duration: 200.ms),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _buildStandbyControls(context, ref),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: BaseButton(
                    height: 32,
                    text: "Vibe Code",
                    primaryColor: const Color(0xFF9C27B0),
                    onPressed: () => _showVibeCodeDialog(context, ref),
                  ).retro(RetroAnimationStyle.pixelPop, duration: 200.ms),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: BaseButton(
                    height: 32,
                    text: "Standby",
                    primaryColor: const Color(0xFF37474F),
                    onPressed: () async {
                      final device = ref.read(connectedBluetoothDeviceProvider);
                      if (device != null) {
                        await ref
                            .read(standbyCoordinatorProvider.notifier)
                            .enterStandbyManual(device);
                        if (context.mounted) {
                          showToast("Standby command sent", context);
                        }
                      } else {
                        if (context.mounted) {
                          showToast("No device connected", context);
                        }
                      }
                    },
                  ).retro(RetroAnimationStyle.pixelPop, duration: 200.ms),
                ),
              ],
            ),
          ],
        ),

        const SizedBox(height: 24),
        const Text(
          "IMAGE STREAMING",
          style: TextStyle(
            fontFamily: AppFonts.pixel,
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryColor,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 12),
        _buildImageStreamingControls(context, ref),
      ],
    );
  }

  Widget _buildStandbyControls(BuildContext context, WidgetRef ref) {
    if (!VasCapability.isPlatformSupported()) {
      return const SizedBox.shrink();
    }

    final settings = ref.watch(standbySettingsNotifierProvider);
    final standbyState = ref.watch(standbyCoordinatorProvider);
    const labelColor = AppColors.textColorBlack;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'VAS voice-idle standby',
          style: TextStyle(
            fontFamily: 'Courier',
            fontSize: 11,
            color: labelColor,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'State: ${standbyState.phase.name}',
          style: const TextStyle(
            fontFamily: 'Courier',
            fontSize: 10,
            color: labelColor,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                'Silence → standby: ${settings.silenceTimeout.inSeconds}s',
                style: const TextStyle(
                  fontFamily: 'Courier',
                  fontSize: 11,
                  color: labelColor,
                ),
              ),
            ),
            Text(
              '${settings.silenceTimeout.inSeconds}s',
              style: const TextStyle(
                fontFamily: 'Courier',
                fontSize: 11,
                color: labelColor,
              ),
            ),
          ],
        ),
        Slider(
          value: settings.silenceTimeout.inSeconds.toDouble(),
          min: StandbyConfig.devMinSilenceTimeoutSec.toDouble(),
          max: StandbyConfig.devMaxSilenceTimeoutSec.toDouble(),
          divisions:
              (StandbyConfig.devMaxSilenceTimeoutSec -
                  StandbyConfig.devMinSilenceTimeoutSec) ~/
              5,
          label: '${settings.silenceTimeout.inSeconds}s',
          onChanged: (value) {
            ref
                .read(standbySettingsNotifierProvider.notifier)
                .setSilenceTimeoutSec(value.round());
          },
        ),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Start mic on wake (Hey Noa)',
                style: TextStyle(
                  fontFamily: 'Courier',
                  fontSize: 11,
                  color: labelColor,
                ),
              ),
            ),
            Switch(
              value: settings.listenOnWake,
              activeThumbColor: AppColors.primaryColor,
              onChanged: (value) {
                ref
                    .read(standbySettingsNotifierProvider.notifier)
                    .setListenOnWake(value);
              },
            ),
          ],
        ),
      ],
    );
  }

  /// Photo capture on/off. The cadence is fixed per session phase; live status,
  /// the last capture and its caption live in the Vision Frame Latency panel.
  Widget _buildImageStreamingControls(BuildContext context, WidgetRef ref) {
    final photosEnabled = ref.watch(
      liveKitControllerProvider.select((s) => s.photosEnabled),
    );
    return Row(
      children: [
        Expanded(
          child: Text(
            photosEnabled
                ? 'Photo capture · every '
                      '${LiveKitConfig.photoCapturingIntervalSeconds}s capturing / '
                      '${LiveKitConfig.photoConversingIntervalSeconds}s conversing'
                : 'Photo capture · off',
            style: const TextStyle(
              fontFamily: 'Courier',
              fontSize: 12,
              color: AppColors.textColorBlack,
            ),
          ),
        ),
        Switch(
          value: photosEnabled,
          activeThumbColor: AppColors.primaryColor,
          onChanged: (v) {
            ref
                .read(liveKitControllerProvider.notifier)
                .updatePhotoSettings(enabled: v);
          },
        ),
      ],
    );
  }

  Widget _buildDeviceStateSection(BuildContext context, WidgetRef ref) {
    // OPTIMIZATION: Use computed providers and selective watching
    final connectionState = ref.watch(bluetoothConnectionStateProvider);
    final deviceName = ref.watch(bluetoothDeviceNameProvider);
    final uploadProgress = ref.watch(
      bluetoothControllerProvider.select((s) => s.uploadProgress),
    );
    // final hasBluetoothError = ref.watch(hasBluetoothErrorProvider); // Unused for now
    final connectedDevice = ref.watch(connectedBluetoothDeviceProvider);

    final deviceState = ref.watch(deviceControllerProvider);
    final lastError = deviceState.lastError;

    return BaseContainerWithHeader(
      title: 'Device State',
      margin: const EdgeInsets.only(bottom: 16),
      children: [
        const SizedBox(height: 8),
        _buildStatusRow(
          "Frame Status",
          deviceState.scriptStatus.toString().split('.').last,
          _getStateColor(deviceState.scriptStatus.toString()),
        ),
        _buildStatusRow(
          "Connection State",
          connectionState.toString().split('.').last,
          _getStateColor(connectionState.toString()),
        ),
        _buildStatusRow(
          "Device Name",
          deviceName.isEmpty ? "Not connected" : deviceName,
          Colors.white,
        ),
        if (uploadProgress > 0.0)
          _buildProgressRow(context, "Upload Progress", uploadProgress),
        if (lastError != null)
          _buildStatusRow("Last Error", lastError, Colors.red),
        _buildStatusRow(
          "Connected",
          connectedDevice != null ? "Yes" : "No",
          connectedDevice != null ? Colors.green : Colors.red,
        ),
        const SizedBox(height: 8),
        const HaloTtsBoostPanel(),
      ],
    );
  }

  /// Which flavour this build is and which server it talks to (dev and prod
  /// share one bundle ID, so the install itself does not tell).
  Widget _buildBuildSection() {
    final serverHost = Uri.tryParse(NoaEnvConstants.apiBaseUrl)?.host ?? '?';
    return BaseContainerWithHeader(
      title: 'Build',
      margin: const EdgeInsets.only(bottom: 16),
      children: [
        const SizedBox(height: 8),
        _buildStatusRow("Flavor", NoaEnvConstants.flavor, Colors.white),
        _buildStatusRow(
          "Server",
          '${NoaEnvConstants.apiTarget.name} ($serverHost)',
          Colors.white,
        ),
      ],
    );
  }

  Widget _buildFirmwareSection(BuildContext context, WidgetRef ref) {
    final deviceFirmware = ref.watch(
      deviceControllerProvider.select((s) => s.currentFirmwareVersion),
    );

    return BaseContainerWithHeader(
      title: 'Firmware',
      margin: const EdgeInsets.only(bottom: 16),
      children: [
        const SizedBox(height: 8),
        _buildStatusRow(
          "Bundled FW",
          DeviceFirmwareVersions.haloFirmwareVersion,
          Colors.white,
        ),
        if (deviceFirmware.isNotEmpty)
          _buildStatusRow("Device FW", deviceFirmware, Colors.white),
        const HaloFirmwareCheckBypassSwitch(),
      ],
    );
  }

  Widget _buildStatusRow(String label, String value, Color valueColor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'Courier',
                fontSize: 11,
                color: AppColors.primaryColor,
              ),
            ),
          ),
          const Text(
            ": ",
            style: TextStyle(
              fontFamily: 'Courier',
              fontSize: 11,
              color: Colors.white,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontFamily: 'Courier',
                fontSize: 11,
                color: valueColor,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressRow(
    BuildContext context,
    String label,
    double progress,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "$label: ${(progress * 100).toInt()}%",
            style: const TextStyle(
              fontFamily: 'Courier',
              fontSize: 11,
              color: AppColors.primaryColor,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            height: 4,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              color: Colors.grey[300],
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: progress,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  color: AppColors.primaryColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<String> _androidVasHardwareLines() {
    final listeningOk = OnDeviceAiCapability.isListeningHardwareSupportedSync();
    final speechOk = OnDeviceAiCapability.isSpeechHardwareSupportedSync();
    final variant = OnDeviceAiCapability.lastProbeVariant;
    final socLabel = OnDeviceAiCapability.supportedSocLabel;
    final npuRuntime = OnDeviceAiCapability.lastNpuRuntimeReady;
    final probes = OnDeviceAiCapability.lastProbeResults;
    final wwDevice = OnDeviceAiCapability.resolvedWakeWordDevice;

    final lines = <String>[];

    if (listeningOk) {
      if (speechOk) {
        if (socLabel != null && variant != null) {
          lines.add('$socLabel ($variant): full on-device VAS');
        } else {
          lines.add('Android VAS: full on-device (listening + speech)');
        }
      } else {
        lines.add(
          'Android VAS: hybrid — local VAD + Hey Noa (ww=$wwDevice), cloud STT/TTS',
        );
      }
    } else if (OnDeviceAiCapability.lastProbeNetworkUnreachable) {
      lines.add('Android VAS: probe offline — connect to network');
    } else if (listeningOk == false) {
      if (variant != null && variant.isNotEmpty) {
        lines.add('Android VAS: not supported (variant=$variant)');
      } else {
        lines.add('Android VAS: not supported — cloud LiveKit only');
      }
    } else {
      lines.add('Android VAS: probing model availability…');
    }

    if (probes != null) {
      for (final snap in probes) {
        final r = snap.result;
        lines.add(
          '  ${snap.modelLabel}: ${r.availability.name} '
          '(reason=${r.reason})',
        );
      }
    }

    if (npuRuntime != null) {
      lines.add('  NPU runtime: ${npuRuntime ? 'ready' : 'missing'}');
    }

    return lines;
  }

  Widget _buildAiConfigSection(BuildContext context, WidgetRef ref) {
    final isConnected = ref.watch(
      bluetoothControllerProvider.select(
        (s) =>
            s.connectionState == BluetoothConnectionState.connected &&
            s.connectedDevice != null,
      ),
    );
    // The entire AI / Device Config section is only relevant on VAS-capable platforms.
    final isVasCapable = VasCapability.isPlatformSupported();
    // Read interruption value live from the notifier (instance field, persisted).
    final micMuting = ref.watch(micMutingServiceProvider.notifier);
    final aecMode = ref.watch(aecBridgeServiceProvider);
    final aecNotifier = ref.read(aecBridgeServiceProvider.notifier);
    final aecUiMode = aecNotifier.isHaloMicSession ? AecMode.off : aecMode;

    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF4eaef9), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "AI / DEVICE CONFIG",
            style: TextStyle(
              fontFamily: AppFonts.pixel,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Color(0xFF4eaef9),
              letterSpacing: 1,
            ),
          ),
          // Gate: only show controls if this platform supports VAS.
          if (!isVasCapable) ...[
            const SizedBox(height: 12),
            Text(
              Platform.isAndroid
                  ? 'On-device AI requires a Qualcomm Snapdragon 8 Gen 2 or newer. Non-supported Android devices use cloud LiveKit.'
                  : 'On-device AI is not available on this device. Connect a Halo on a supported phone to access these settings.',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textColorGrey,
                fontStyle: FontStyle.italic,
              ),
            ),
          ] else ...[
            if (Platform.isAndroid) ...[
              const SizedBox(height: 12),
              ..._androidVasHardwareLines().map(
                (line) => Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    line,
                    style: const TextStyle(
                      fontSize: 11,
                      fontFamily: 'Courier',
                      color: AppColors.textColorGrey,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            // ── Voice pipeline mode override (Auto/Hybrid/Full) ───────────
            VoicePipelineModeSelector(isConnected: isConnected),
            const SizedBox(height: 16),
            // ── Reset Speaker ID ───────────────────────────────────────────
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Reset Speaker ID',
                        style: TextStyle(
                          fontFamily: AppFonts.pixel,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textColorBlack,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Clears enrolled voice profile. Next Halo/phone connect (hybrid or full) will show calibration again.',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textColorGrey,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.tonal(
                  onPressed: () async {
                    await ref
                        .read(speakerIdNotifierProvider.notifier)
                        .clearEnrollment(allRoutes: true);
                    ref.invalidate(speakerEnrollmentSettledProvider);
                    if (!context.mounted) {
                      return;
                    }
                    final enrolled = ref
                        .read(speakerIdNotifierProvider.notifier)
                        .isEnrolled;
                    showToast(
                      enrolled
                          ? 'Speaker ID still enrolled'
                          : 'Speaker ID cleared',
                      context,
                    );
                  },
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                  ),
                  child: const Text('Reset'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // ── Real-time Interruption toggle ──────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Real-time Interruption",
                        style: TextStyle(
                          fontFamily: AppFonts.pixel,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textColorBlack,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isConnected ? "⚠ Disconnect to change setting" : "Let VAD detect interruptions during agent speech.",
                        style: TextStyle(
                          fontSize: 11,
                          color: isConnected
                              ? Colors.orange
                              : AppColors.textColorGrey,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: micMuting.realtimeInterruptionEnabled,
                  onChanged: isConnected
                      ? null // disabled when connected
                      : (val) async {
                          await micMuting.setRealtimeInterruption(val);
                          // Force a rebuild so the switch reflects the new value.
                          ref.invalidate(micMutingServiceProvider);
                        },
                  activeThumbColor: const Color(0xFF00E5FF),
                  activeTrackColor: const Color(0xFF00E5FF)
                      .withValues(alpha: 0.3),
                  inactiveThumbColor: Colors.grey,
                  inactiveTrackColor: Colors.grey.withValues(alpha: 0.3),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // ── Phone AEC (platform builtin) ───────────────────────────────
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Phone AEC',
                  style: TextStyle(
                    fontFamily: AppFonts.pixel,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textColorBlack,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  () {
                    final aec = ref.read(aecBridgeServiceProvider.notifier);
                    if (aec.isHaloMicSession) {
                      return 'Halo connected — firmware AEC on glasses mic. '
                          'Phone builtin AEC applies in glassless mode.';
                    }
                    if (isConnected) {
                      return 'Disconnect device to change setting';
                    }
                    return 'Glassless / phone mic: platform builtin AEC '
                        '(SDK voice_assistant: echoCancel + '
                        'voiceCommunication). Off = raw mic (debug).';
                  }(),
                  style: TextStyle(
                    fontSize: 11,
                    color: isConnected
                        ? Colors.orange
                        : AppColors.textColorGrey,
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<AecMode>(
                  segments: const [
                    ButtonSegment(value: AecMode.off, label: Text('Off')),
                    ButtonSegment(
                      value: AecMode.builtin,
                      label: Text('Built-in'),
                    ),
                  ],
                  selected: {aecUiMode},
                  onSelectionChanged: aecNotifier.isHaloMicSession
                      ? null
                      : (selection) async {
                          final mode = selection.first;
                          await ref
                              .read(aecBridgeServiceProvider.notifier)
                              .setMode(mode);
                          setState(() {});
                        },
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                const PhoneVoiceEngineSwitch(),
                const CapturedSpeechNlpSwitch(),
              ],
            ),
          ], // end isVasCapable (On-Device Models + Interruption)
          if (isVasCapable && VlmCapability.isPlatformVlmCapable) ...[
            const SizedBox(height: 20),
            const Text(
              'VISION PIPELINE',
              style: TextStyle(
                fontFamily: AppFonts.pixel,
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: Color(0xFF00E676),
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Default ON: caption + CLIP + Gemma. Turn off for raw JPEG only.',
              style: TextStyle(fontSize: 10, color: AppColors.textColorGrey),
            ),
            VisionModelsKillSwitch(
              isConnected: isConnected,
              onChanged: () => setState(() {}),
            ),
          ], // end VLM captioning (iOS 18+ / Android VAS)
        ],
      ),
    );
  }

  Color _getStateColor(String state) {
    final lowerState = state.toLowerCase();
    if (lowerState.contains('connected') ||
        lowerState.contains('capturing') ||
        lowerState.contains('conversing')) {
      return Colors.green;
    } else if (lowerState.contains('uploading') ||
        lowerState.contains('joining') ||
        lowerState.contains('initializing')) {
      return Colors.orange;
    } else if (lowerState.contains('error') ||
        lowerState.contains('disconnected') ||
        lowerState.contains('repair')) {
      return Colors.red;
    } else {
      return Colors.yellow;
    }
  }

  void _sendTestMessage(WidgetRef ref, String message) {
    try {
      // OPTIMIZATION: Use computed provider instead of full state
      final device = ref.read(connectedBluetoothDeviceProvider);

      if (device != null) {
        ref
            .read(displayControllerProvider.notifier)
            .showInfo(
              device,
              text: message,
              y: 24,
              emoji: "\u{F0003}",
              durationMs: 1500,
            );
      } else {
        throw Exception("No connected device");
      }
    } catch (e) {
      _log.severe("Error sending test message: $e");
    }
  }

  void _showDeviceInfo(BuildContext context, WidgetRef ref) {
    // OPTIMIZATION: Use computed providers instead of full states
    final connectionState = ref.read(bluetoothConnectionStateProvider);
    final deviceName = ref.read(bluetoothDeviceNameProvider);
    final device = ref.read(connectedBluetoothDeviceProvider);
    final deviceState = ref.read(deviceControllerProvider);

    String deviceInfo = "Device Information:\n\n";
    deviceInfo +=
        "Frame Status: ${deviceState.scriptStatus.toString().split('.').last}\n";
    deviceInfo +=
        "Firmware Status: ${deviceState.firmwareStatus.toString().split('.').last}\n";
    deviceInfo +=
        "Connection State: ${connectionState.toString().split('.').last}\n";
    deviceInfo += "Device Name: $deviceName\n";
    deviceInfo += "Connected: ${device != null ? 'Yes' : 'No'}\n";

    if (device != null) {
      deviceInfo += "Device ID: ${device.device.remoteId}\n";
      deviceInfo +=
          "Connection State: ${device.state.toString().split('.').last}\n";
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.grey[100],
        title: const Text(
          "Device Info",
          style: TextStyle(
            color: AppColors.primaryColor,
            fontFamily: AppFonts.pixel,
          ),
        ),
        content: SingleChildScrollView(
          child: Text(
            deviceInfo,
            style: const TextStyle(
              color: AppColors.textColorBlack,
              fontFamily: 'Courier',
              fontSize: 12,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(
              "OK",
              style: TextStyle(color: AppColors.primaryColor),
            ),
          ),
        ],
      ),
    );
  }

  void _resetConnection(WidgetRef ref) {
    try {
      // Disconnect the current device to reset the connection flow
      ref
          .read(bluetoothControllerProvider.notifier)
          .disconnect(clearPairing: false);
    } catch (e) {
      _log.severe("Error resetting connection: $e");
    }
  }

  void _showVibeCodeDialog(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.black,
        title: const Text(
          'VIBE CODE',
          style: TextStyle(
            fontFamily: AppFonts.pixel,
            color: Color(0xFF9C27B0),
            fontSize: 16,
          ),
        ),
        content: TextField(
          controller: controller,
          maxLines: 3,
          autofocus: true,
          style: const TextStyle(color: Colors.white, fontFamily: 'Courier'),
          decoration: const InputDecoration(
            hintText: 'Describe the program you want...',
            hintStyle: TextStyle(color: Colors.white54),
            enabledBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: Color(0xFF9C27B0)),
            ),
            focusedBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: Color(0xFF9C27B0), width: 2),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'CANCEL',
              style: TextStyle(color: Colors.white70),
            ),
          ),
          TextButton(
            onPressed: () async {
              final payload = controller.text.trim();
              if (payload.isNotEmpty) {
                Navigator.pop(context);
                final res = await ref
                    .read(livekitToolsControllerProvider.notifier)
                    .triggerVibeCode(payload);
                if (context.mounted) {
                  showToast("Vibe Code: $res", context);
                }
              }
            },
            child: const Text(
              'CONFIRM',
              style: TextStyle(
                color: Color(0xFF9C27B0),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Log sections live in [_DevToolsLogPanel] to keep this page light.
}

enum _DevToolsLogBucket { bluetooth, app, onDevice }

/// Keeps logs alive in a release / TestFlight build for a tester run.
///
/// Release is [Level.OFF], so without this a "it went choppy in the
/// background" report arrives with nothing to read. Debug always logs, so the
/// switch only matters — and only shows its warning — off debug builds.
class _ReleaseLogCaptureSwitch extends ConsumerStatefulWidget {
  const _ReleaseLogCaptureSwitch();

  @override
  ConsumerState<_ReleaseLogCaptureSwitch> createState() =>
      _ReleaseLogCaptureSwitchState();
}

class _ReleaseLogCaptureSwitchState
    extends ConsumerState<_ReleaseLogCaptureSwitch> {
  late bool _enabled = UserPrefs().releaseLogCaptureEnabled;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'RECORD LOGS IN RELEASE',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textColorWhite,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'TestFlight builds log nothing by default. Turn on before a '
                  'test run, off afterwards.',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textColorGrey,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: _enabled,
            onChanged: (value) async {
              setState(() => _enabled = value);
              AppLog.setReleaseCapture(value);
              await UserPrefs().saveReleaseLogCaptureEnabled(value);
            },
            activeThumbColor: const Color(0xFF00E5FF),
            activeTrackColor: const Color(0xFF00E5FF).withValues(alpha: 0.3),
            inactiveThumbColor: Colors.grey,
            inactiveTrackColor: Colors.grey.withValues(alpha: 0.3),
          ),
        ],
      ),
    );
  }
}

/// Isolated log panel — only this subtree rebuilds on AppLog notifies.
class _DevToolsLogPanel extends ConsumerWidget {
  const _DevToolsLogPanel({
    required this.title,
    required this.bucket,
    required this.controller,
  });

  final String title;
  final _DevToolsLogBucket bucket;
  final ScrollController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLog = ref.watch(appLogProvider);
    return ListenableBuilder(
      listenable: appLog,
      builder: (context, _) {
        final data = switch (bucket) {
          _DevToolsLogBucket.bluetooth => appLog.bluetooth,
          _DevToolsLogBucket.app => appLog.app,
          _DevToolsLogBucket.onDevice => appLog.onDeviceModelsLog,
        };
        return BaseContainerWithHeader(
          title: title,
          margin: const EdgeInsets.only(bottom: 16),
          children: [
            const SizedBox(height: 8),
            SizedBox(
              height: 160,
              child: _logTextBox(context, data, controller),
            ),
          ],
        );
      },
    );
  }
}
