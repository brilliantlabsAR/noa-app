import 'dart:math' as math;

/// RMS of normalized samples (−1…1). Prefer [audioRmsEnergyAc] for barge-in.
double audioRmsEnergy(Iterable<double> samples) {
  var count = 0;
  var sumSq = 0.0;
  for (final sample in samples) {
    sumSq += sample * sample;
    count++;
  }
  if (count == 0) {
    return 0.0;
  }
  return math.sqrt(sumSq / count);
}

/// Mean (DC) of normalized samples.
double audioMean(Iterable<double> samples) {
  var count = 0;
  var sum = 0.0;
  for (final sample in samples) {
    sum += sample;
    count++;
  }
  if (count == 0) {
    return 0.0;
  }
  return sum / count;
}

/// RMS after removing the chunk mean (AC energy).
double audioRmsEnergyAc(Iterable<double> samples) {
  final list = samples is List<double>
      ? samples
      : samples.toList(growable: false);
  if (list.isEmpty) {
    return 0.0;
  }
  final mean = audioMean(list);
  var sumSq = 0.0;
  for (final sample in list) {
    final d = sample - mean;
    sumSq += d * d;
  }
  return math.sqrt(sumSq / list.length);
}
