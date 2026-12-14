import 'package:flutter/foundation.dart';

/// Recordings a Speech to Text step already turned into text during one run.
///
/// Noa AI gets that transcript through the run context, so sending the same
/// recording again as an attachment only adds upload size.
class TranscribedAudio {
  final List<Uint8List> _recordings = [];

  void add(Uint8List audio) {
    if (audio.isEmpty || contains(audio)) {
      return;
    }
    _recordings.add(audio);
  }

  /// True for the same bytes, whether or not they are the same object.
  bool contains(Uint8List audio) {
    return _recordings.any(
      (seen) => identical(seen, audio) || listEquals(seen, audio),
    );
  }

  void clear() => _recordings.clear();
}
