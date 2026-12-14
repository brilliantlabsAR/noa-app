import 'package:noa/features/speaker_segmentation/models/speaker_interval.dart';

/// Whether a clustered turn matched the enrolled user via speaker-id.
enum SpeakerTurnLabel { user, other, unknown }

/// Segmented + clustered turn after speaker-id matching against enrollment.
class LabeledSpeakerTurn {
  const LabeledSpeakerTurn({
    required this.interval,
    required this.label,
    required this.score,
    required this.accepted,
    required this.globalSpeakerId,
    this.byFallback = false,
    this.clusterScore,
    this.displayName,
  });

  /// The turn's span in the clip (slot index in [interval.speakerIndex]).
  final SpeakerInterval interval;

  final SpeakerTurnLabel label;
  final double score;
  final bool accepted;

  /// Stable ID within this clip after centroid clustering.
  final int globalSpeakerId;

  /// True when labeled via slot-continuity (no reliable embedding).
  final bool byFallback;

  /// Cosine to cluster centroid (null when fallback).
  final double? clusterScore;

  /// UI name: `User`, `Person 1`, `Person 2`, or `Unknown`.
  final String? displayName;

  String get speakerDisplayName {
    if (displayName != null && displayName!.isNotEmpty) {
      return displayName!;
    }
    return switch (label) {
      SpeakerTurnLabel.user => 'User',
      SpeakerTurnLabel.unknown => 'Unknown',
      SpeakerTurnLabel.other => 'Person ${globalSpeakerId + 1}',
    };
  }

  @override
  String toString() =>
      'LabeledSpeakerTurn(global=$globalSpeakerId→$speakerDisplayName, '
      'slot=${interval.speakerIndex}, '
      'score=${score.toStringAsFixed(3)}, '
      '${interval.startSec.toStringAsFixed(2)}–'
      '${interval.endSec.toStringAsFixed(2)}s'
      '${byFallback ? ', fallback' : ''})';
}
