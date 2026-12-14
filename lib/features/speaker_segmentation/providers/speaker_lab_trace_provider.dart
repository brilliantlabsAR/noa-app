import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/utils/user_prefs.dart';

/// One Dev Tools speaker-lab line (production SID verify).
class SpeakerLabTraceEvent {
  const SpeakerLabTraceEvent({
    required this.at,
    required this.kind,
    required this.summary,
    this.score,
    this.accepted,
    this.rms,
    this.samples,
  });

  final DateTime at;
  final String kind;
  final String summary;
  final double? score;
  final bool? accepted;
  final double? rms;
  final int? samples;
}

class SpeakerLabTraceNotifier extends Notifier<List<SpeakerLabTraceEvent>> {
  static const _maxEvents = 24;

  @override
  List<SpeakerLabTraceEvent> build() => const [];

  void add(SpeakerLabTraceEvent event) {
    if (!UserPrefs().speakerLabDebugEnabled) {
      return;
    }
    state = [event, ...state].take(_maxEvents).toList(growable: false);
  }

  void recordVerify({
    required double score,
    required bool accepted,
    required double threshold,
    required double rms,
    required int samples,
    required bool bargeIn,
  }) {
    add(
      SpeakerLabTraceEvent(
        at: DateTime.now(),
        kind: 'sid',
        score: score,
        accepted: accepted,
        rms: rms,
        samples: samples,
        summary:
            '${bargeIn ? 'barge-in' : 'wake'} '
            'score=${score.toStringAsFixed(3)} '
            '${accepted ? 'MATCH' : 'no'} '
            'thr=${threshold.toStringAsFixed(2)} '
            'rms=${rms.toStringAsFixed(3)} '
            'n=$samples',
      ),
    );
  }

  void clear() {
    state = const [];
  }
}

final speakerLabTraceProvider =
    NotifierProvider<SpeakerLabTraceNotifier, List<SpeakerLabTraceEvent>>(
      SpeakerLabTraceNotifier.new,
    );
