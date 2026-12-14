/// One raw turn from `speaker-segmentation` (local speaker index only).
class SpeakerInterval {
  const SpeakerInterval({
    required this.startSec,
    required this.endSec,
    required this.speakerIndex,
  });

  final double startSec;
  final double endSec;
  final int speakerIndex;

  double get durationSec => (endSec - startSec).clamp(0.0, double.infinity);

  @override
  String toString() =>
      'SpeakerInterval(speaker=$speakerIndex, '
      '${startSec.toStringAsFixed(2)}–${endSec.toStringAsFixed(2)}s)';
}
