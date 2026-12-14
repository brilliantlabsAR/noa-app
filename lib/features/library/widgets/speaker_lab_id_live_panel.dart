import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/constants/speaker_id_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/audio_rms.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/library/widgets/speaker_lab_mic_session.dart';
import 'package:noa/features/speaker_id/providers/speaker_id_provider.dart';
import 'package:noa/widgets/components/base_button.dart';

/// Live 2 s cosine vs the enrolled profile (Apple lab Speaker ID screen).
class SpeakerLabIdLivePanel extends ConsumerStatefulWidget {
  const SpeakerLabIdLivePanel({super.key});

  @override
  ConsumerState<SpeakerLabIdLivePanel> createState() =>
      _SpeakerLabIdLivePanelState();
}

class _SpeakerLabIdLivePanelState extends ConsumerState<SpeakerLabIdLivePanel> {
  static final _log = Logger('SpeakerLabId');
  static const _windowSamples = SpeakerIdConstants.enrollEmbedWindowSamples;

  final _mic = SpeakerLabMicSession();
  final _ring = <double>[];
  final _history = <double>[];
  SpeakerLabMicSource _source = SpeakerLabMicSource.halo;
  Timer? _tick;
  bool _running = false;
  bool _busy = false;
  bool _silence = false;
  double? _score;
  String _status = 'Enroll a voice, then start live test.';

  @override
  void dispose() {
    _tick?.cancel();
    unawaited(_mic.stop(ref));
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_running) {
      _tick?.cancel();
      _tick = null;
      await _mic.stop(ref);
      if (mounted) {
        setState(() {
          _running = false;
          _status = 'Live test stopped.';
        });
      }
      return;
    }

    final speaker = ref.read(speakerIdNotifierProvider.notifier);
    if (!speaker.isEnrolled) {
      setState(
        () => _status = 'No enrolled profile — calibrate on Halo connect.',
      );
      return;
    }
    if (_source == SpeakerLabMicSource.halo &&
        !SpeakerLabMicSession.haloLive(ref)) {
      setState(() => _status = 'Connect Halo (or switch to Phone).');
      return;
    }
    if (_source == SpeakerLabMicSource.phone &&
        !SpeakerLabMicSession.phoneLive(ref)) {
      setState(() => _status = 'Switch to Phone mode to use the phone mic.');
      return;
    }

    setState(() => _status = 'Loading speaker-id…');
    try {
      await ref
          .read(modelRegistryProvider.notifier)
          .ensureReady(ModelId.speakerId);
      _ring.clear();
      _history.clear();
      _score = null;
      await _mic.start(
        ref: ref,
        source: _source,
        onPcm: (pcm) {
          _ring.addAll(pcm);
          if (_ring.length > _windowSamples) {
            _ring.removeRange(0, _ring.length - _windowSamples);
          }
        },
      );
      _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
        unawaited(_onTick());
      });
      setState(() {
        _running = true;
        _status = 'Listening — last 2 s vs enrolled profile.';
      });
    } catch (e) {
      _log.warning('live SID start failed: $e');
      await _mic.stop(ref);
      if (mounted) {
        setState(() => _status = 'Error: $e');
      }
    }
  }

  Future<void> _onTick() async {
    if (_busy || !_running || _ring.length < _windowSamples) {
      return;
    }
    final window = List<double>.of(_ring);
    final rms = audioRmsEnergy(window);
    if (rms < SpeakerIdConstants.minRms) {
      if (mounted) {
        setState(() => _silence = true);
      }
      return;
    }

    _busy = true;
    final glassless = ref.read(glasslessModeNotifierProvider);
    final threshold = SpeakerIdConstants.verifyThresholdForSession(
      glasslessPhone: glassless,
    );
    try {
      final (accepted, score) = await ref
          .read(speakerIdNotifierProvider.notifier)
          .verify(window, threshold: threshold);
      if (!mounted || !_running) {
        return;
      }
      setState(() {
        _silence = false;
        _score = score;
        _history.add(score);
        if (_history.length > 40) {
          _history.removeAt(0);
        }
        _status =
            '${accepted ? 'MATCH' : 'no match'}  '
            'p=${score.toStringAsFixed(2)}  '
            'thr=${threshold.toStringAsFixed(2)}  '
            'rms=${rms.toStringAsFixed(3)}  '
            'n=${window.length}';
      });
    } catch (e) {
      _log.fine('live SID tick: $e');
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(speakerIdEnrollmentEpochProvider);
    final enrolled = ref.read(speakerIdNotifierProvider.notifier).isEnrolled;
    final sim = _score;
    final glassless = ref.watch(glasslessModeNotifierProvider);
    final threshold = SpeakerIdConstants.verifyThresholdForSession(
      glasslessPhone: glassless,
    );
    final matched = sim != null && sim >= threshold;
    final color = sim == null
        ? AppColors.textColorGrey
        : matched
        ? const Color(0xFF81C784)
        : const Color(0xFFE57373);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _status,
          style: const TextStyle(
            fontFamily: 'Courier',
            fontSize: 11,
            color: AppColors.textColorBlack,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            ChoiceChip(
              label: const Text('Halo'),
              selected: _source == SpeakerLabMicSource.halo,
              onSelected: _running
                  ? null
                  : (_) => setState(() => _source = SpeakerLabMicSource.halo),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('Phone'),
              selected: _source == SpeakerLabMicSource.phone,
              onSelected: _running
                  ? null
                  : (_) => setState(() => _source = SpeakerLabMicSource.phone),
            ),
          ],
        ),
        const SizedBox(height: 8),
        BaseButton(
          height: 36,
          text: _running ? 'STOP LIVE' : 'START LIVE',
          primaryColor: _running
              ? const Color(0xFFB71C1C)
              : const Color(0xFF00897B),
          onPressed: enrolled ? _toggle : null,
        ),
        const SizedBox(height: 12),
        Text(
          _silence || sim == null ? '—' : sim.toStringAsFixed(2),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppFonts.pixel,
            fontSize: 28,
            color: _silence ? AppColors.textColorGrey : color,
          ),
        ),
        Text(
          _silence
              ? 'silence'
              : sim == null
              ? (enrolled ? 'waiting for 2 s of audio…' : 'not enrolled')
              : matched
              ? 'MATCH (≥ ${threshold.toStringAsFixed(2)})'
              : 'no match (< ${threshold.toStringAsFixed(2)})',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11, color: AppColors.textColorGrey),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 48,
          child: CustomPaint(
            size: Size.infinite,
            painter: _SparklinePainter(
              values: List<double>.of(_history),
              threshold: threshold,
            ),
          ),
        ),
      ],
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({required this.values, required this.threshold});

  final List<double> values;
  final double threshold;

  @override
  void paint(Canvas canvas, Size size) {
    final thrY = size.height * (1 - threshold.clamp(0.0, 1.0));
    canvas.drawLine(
      Offset(0, thrY),
      Offset(size.width, thrY),
      Paint()
        ..color = Colors.black26
        ..strokeWidth = 1,
    );
    if (values.isEmpty) {
      return;
    }
    const barW = 6.0;
    const gap = 2.0;
    var x = size.width - values.length * (barW + gap);
    for (final v in values) {
      final h = size.height * v.clamp(0.0, 1.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, size.height - h, barW, h),
          const Radius.circular(2),
        ),
        Paint()
          ..color = v >= threshold
              ? const Color(0xFF81C784)
              : const Color(0xFFE57373),
      );
      x += barW + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter old) =>
      old.values != values || old.threshold != threshold;
}
