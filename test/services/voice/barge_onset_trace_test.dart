import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/barge_onset_trace.dart';

void main() {
  test('100 ms blocks in dBFS: silence -99, full scale 0, half -6', () {
    final samples = [
      ...List<double>.filled(1600, 0),
      ...List<double>.filled(1600, 1.0),
      ...List<double>.filled(1600, 0.5),
      ...List<double>.filled(100, 1.0), // partial block is ignored
    ];
    expect(BargeOnsetTrace.rmsDbBlocks(samples), [-99, 0, -6]);
  });
}
