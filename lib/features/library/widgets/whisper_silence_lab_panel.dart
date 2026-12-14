import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/audio_rms.dart';
import 'package:noa/core/utils/qlip_infer_audio_input.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/features/library/theme/library_dev_panel_theme.dart';
import 'package:noa/features/library/widgets/speaker_lab_mic_session.dart';
import 'package:noa/services/voice/voice_session_mode.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:noa/widgets/base_container.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

final _log = Logger('WhisperSilenceLab');

enum _SilenceSource {
  digital('Silence'),
  hiss('Hiss'),
  roomClick('Room + click'),
  liveMic('Live mic');

  const _SilenceSource(this.label);
  final String label;
}

class _SilenceRun {
  const _SilenceRun({
    required this.source,
    required this.seconds,
    required this.rms,
    required this.inferMs,
    required this.text,
  });

  final _SilenceSource source;
  final int seconds;
  final double rms;
  final int inferMs;
  final String text;
}

/// Feeds Whisper audio with no speech in it and shows what it invents — the
/// clip a noise-armed capture holds when nobody talks after a reply.
class WhisperSilenceLabPanel extends ConsumerStatefulWidget {
  const WhisperSilenceLabPanel({super.key});

  @override
  ConsumerState<WhisperSilenceLabPanel> createState() =>
      _WhisperSilenceLabPanelState();
}

class _WhisperSilenceLabPanelState
    extends ConsumerState<WhisperSilenceLabPanel> {
  static const int _sampleRate = 16000;
  static const int _maxRuns = 8;

  final SpeakerLabMicSession _mic = SpeakerLabMicSession();
  final List<_SilenceRun> _runs = [];
  _SilenceSource _source = _SilenceSource.roomClick;
  int _seconds = 8;
  bool _busy = false;
  String _status = '';

  @override
  void dispose() {
    unawaited(_mic.stop(ref));
    super.dispose();
  }

  String _blocked() {
    if (!VasCapability.isSupported() ||
        VoiceSessionMode.resolve() != VoiceSessionMode.fullOnDevice) {
      return 'Whisper only loads in full on-device mode.';
    }
    final phase = ref.read(voiceActivityServiceProvider).phase;
    if (phase == VoiceActivityPhase.conversing) {
      return 'End the conversation first — Whisper is in use.';
    }
    if (_source == _SilenceSource.liveMic &&
        !SpeakerLabMicSession.haloLive(ref) &&
        !SpeakerLabMicSession.phoneLive(ref)) {
      return 'Connect Halo or switch to Phone mode for the live mic.';
    }
    return '';
  }

  /// Gaussian noise at [rms]; [click] adds the 20 ms burst (door, cup) that
  /// trips one VAD frame and arms the capture in the field.
  List<double> _noise(int samples, double rms, {bool click = false}) {
    final random = math.Random();
    final out = List<double>.filled(samples, 0);
    for (var i = 0; i < samples; i++) {
      final u = 1 - random.nextDouble();
      final v = random.nextDouble();
      out[i] = rms * math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * v);
    }
    if (click) {
      final start = (_sampleRate * 0.2).round();
      final end = math.min(samples, start + (_sampleRate * 0.02).round());
      for (var i = start; i < end; i++) {
        out[i] = (random.nextDouble() * 2 - 1) * 0.3;
      }
    }
    return out;
  }

  Future<List<double>> _recordMic(int samples) async {
    final pcm = <double>[];
    final done = Completer<void>();
    final source = SpeakerLabMicSession.haloLive(ref)
        ? SpeakerLabMicSource.halo
        : SpeakerLabMicSource.phone;
    try {
      await _mic.start(
        ref: ref,
        source: source,
        onPcm: (chunk) {
          pcm.addAll(chunk);
          if (pcm.length >= samples && !done.isCompleted) {
            done.complete();
          }
        },
      );
      await done.future.timeout(Duration(seconds: _seconds + 5));
    } finally {
      await _mic.stop(ref);
    }
    return pcm.length > samples ? pcm.sublist(0, samples) : pcm;
  }

  Future<void> _run() async {
    final source = _source;
    final seconds = _seconds;
    final samples = seconds * _sampleRate;
    setState(() {
      _busy = true;
      _status = source == _SilenceSource.liveMic
          ? 'Recording $seconds s — stay silent…'
          : 'Running Whisper…';
    });
    try {
      final audio = switch (source) {
        _SilenceSource.digital => List<double>.filled(samples, 0),
        _SilenceSource.hiss => _noise(samples, 0.002),
        _SilenceSource.roomClick => _noise(samples, 0.01, click: true),
        _SilenceSource.liveMic => await _recordMic(samples),
      };
      if (!mounted) {
        return;
      }
      setState(() => _status = 'Running Whisper…');
      final registry = ref.read(modelRegistryProvider.notifier);
      if (!await registry.ensureWhisperReadyForInference()) {
        throw StateError('Whisper encoder not ready');
      }
      final watch = Stopwatch()..start();
      final result = await QlipSdk.infer(
        modelName: ModelConstants.whisperModelName,
        inputJson: <String, dynamic>{
          'audio': qlipInferAudioInput(audio),
          'language': ref.read(currentVoiceLanguageProvider).whisperCode,
          'max_new_tokens': PipelineConfig.whisperMaxTokens,
        },
      ).timeout(PipelineConfig.whisperInferTimeout);
      watch.stop();
      final text =
          (result.firstOrNull?['transcription'] as String?)?.trim() ?? '';
      final run = _SilenceRun(
        source: source,
        seconds: seconds,
        rms: audioRmsEnergyAc(audio),
        inferMs: watch.elapsedMilliseconds,
        text: text,
      );
      _log.info(
        '[SilenceLab] ${source.label} ${seconds}s '
        'rms=${run.rms.toStringAsFixed(4)} → "$text" '
        '(${run.inferMs}ms)',
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _runs.insert(0, run);
        if (_runs.length > _maxRuns) {
          _runs.removeLast();
        }
        _status = '';
      });
    } catch (e) {
      _log.warning('[SilenceLab] run failed: $e');
      if (mounted) {
        setState(() => _status = 'Failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final blocked = _blocked();
    return BaseContainerWithHeader(
      title: 'Whisper Silence Lab',
      margin: const EdgeInsets.only(bottom: 16),
      children: [
        Text(
          'Runs Whisper on audio with no speech — the clip a noise-armed '
          'capture holds when nobody talks after a reply.',
          style: LibraryDevPanelTheme.panelBody(context),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final source in _SilenceSource.values)
              ChoiceChip(
                label: Text(source.label),
                selected: _source == source,
                onSelected: _busy
                    ? null
                    : (_) => setState(() => _source = source),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final seconds in const [3, 8, 15])
              ChoiceChip(
                label: Text('$seconds s'),
                selected: _seconds == seconds,
                onSelected: _busy
                    ? null
                    : (_) => setState(() => _seconds = seconds),
              ),
            ElevatedButton(
              onPressed: _busy || blocked.isNotEmpty
                  ? null
                  : () => unawaited(_run()),
              child: Text(_busy ? '…' : 'Run'),
            ),
          ],
        ),
        if (blocked.isNotEmpty || _status.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            blocked.isNotEmpty ? blocked : _status,
            style: LibraryDevPanelTheme.panelBody(context)
                .copyWith(color: Colors.orange),
          ),
        ],
        for (final run in _runs) ...[
          const SizedBox(height: 8),
          _runTile(context, run),
        ],
      ],
    );
  }

  Widget _runTile(BuildContext context, _SilenceRun run) {
    final clean = run.text.isEmpty;
    // The generated clips hold no speech, so any text is invented. The live
    // mic cannot know whether someone talked — only the tester can.
    final live = run.source == _SilenceSource.liveMic;
    final verdict = clean
        ? 'No text — clean'
        : live
        ? 'Text — a hallucination only if nobody spoke'
        : 'Hallucinated — text on a clip with no speech';
    final color = clean
        ? Colors.green
        : live
        ? Colors.orange
        : Colors.red;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${run.source.label} · ${run.seconds} s · '
          'rms ${run.rms.toStringAsFixed(4)} · ${run.inferMs} ms',
          style: LibraryDevPanelTheme.panelLabel(context),
        ),
        Text(
          clean ? '(empty)' : '"${run.text}"',
          style: LibraryDevPanelTheme.panelValue(context),
        ),
        Text(
          verdict,
          style: LibraryDevPanelTheme.panelBody(context).copyWith(color: color),
        ),
      ],
    );
  }
}
