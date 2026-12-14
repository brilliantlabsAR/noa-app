/// Pause-then-resume lab models for Developer Tools.
///
/// Combined Whisper = production one-clip path (how it worked).
/// Per-pause slices = what we expected as separate thoughts.
library;

class SmartTurnLabRange {
  const SmartTurnLabRange(this.startSample, this.endSample);

  final int startSample;
  final int endSample;

  int get length => endSample - startSample;
}

abstract final class SmartTurnLabClip {
  /// Split [totalSamples] at pause marks. Marks outside (0, total) are dropped.
  static List<SmartTurnLabRange> ranges({
    required int totalSamples,
    required List<int> splitAtSamples,
  }) {
    if (totalSamples <= 0) {
      return const [];
    }
    final marks = <int>{};
    for (final sample in splitAtSamples) {
      if (sample > 0 && sample < totalSamples) {
        marks.add(sample);
      }
    }
    final starts = <int>[0, ...marks.toList()..sort()];
    final out = <SmartTurnLabRange>[];
    for (var i = 0; i < starts.length; i++) {
      final end = i + 1 < starts.length ? starts[i + 1] : totalSamples;
      if (end > starts[i]) {
        out.add(SmartTurnLabRange(starts[i], end));
      }
    }
    return out;
  }

  static bool transcriptsDiverge(String combined, List<String> parts) {
    if (parts.length < 2) {
      return false;
    }
    final a = _norm(combined);
    if (a.isEmpty) {
      return true;
    }
    for (final part in parts) {
      final n = _norm(part);
      if (n.isEmpty) {
        continue;
      }
      if (!a.contains(n)) {
        return true;
      }
    }
    return false;
  }

  static String _norm(String s) {
    return s
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}

/// True when Noah would have started answering this clip (jumpy).
bool smartTurnLabWouldJumpIn({
  required int commitSilenceMs,
  required bool keptTalkingAfterCommit,
}) {
  if (keptTalkingAfterCommit) {
    return true;
  }
  if (commitSilenceMs <= 0) {
    return false;
  }
  return commitSilenceMs < _labHitchMs;
}

/// A COMMIT on less silence than this reads as a mid-clause hitch in the lab.
const int _labHitchMs = 300;

class SmartTurnLabScript {
  const SmartTurnLabScript({
    required this.title,
    required this.lineA,
    required this.lineB,
  });

  final String title;
  final String lineA;
  final String lineB;

  String get clipboard {
    return '$title\n'
        '1) "$lineA"\n'
        '2) Small pause (breath) — do not wait 2s\n'
        '3) "$lineB" (keep going if Noah would have jumped in)';
  }
}

abstract final class SmartTurnLabScripts {
  static const examples = <SmartTurnLabScript>[
    SmartTurnLabScript(
      title: 'Unfinished clause',
      lineA: 'I mean, just tell me what\'s happening in',
      lineB: 'the news today.',
    ),
    SmartTurnLabScript(
      title: 'Short phrase',
      lineA: 'Energy costs.',
      lineB: 'What does that mean for all of us?',
    ),
    SmartTurnLabScript(
      title: 'Finished sentence',
      lineA: 'You might just get better at predicting the weather.',
      lineB: 'Especially around here this week.',
    ),
    SmartTurnLabScript(
      title: 'Unrelated thoughts',
      lineA: 'Remind me to call Mom at 6.',
      lineB: 'Also add milk to the list.',
    ),
    SmartTurnLabScript(
      title: 'Correction',
      lineA: 'Set a timer for 20 minutes.',
      lineB: 'Wait, make that 10.',
    ),
  ];
}

class SmartTurnLabSlice {
  const SmartTurnLabSlice({
    required this.index,
    required this.pcm,
    required this.transcript,
    required this.durationMs,
    this.wavPath,
  });

  final int index;
  final List<double> pcm;
  final String transcript;
  final int durationMs;
  final String? wavPath;
}

class SmartTurnLabTrial {
  const SmartTurnLabTrial({
    required this.reason,
    required this.combinedTranscript,
    required this.segmentTranscripts,
    required this.pauseMsList,
    required this.durationMs,
    required this.policyHybrid,
    required this.wouldProductionSplit,
    this.combinedPcm = const [],
    this.combinedWavPath,
    this.slices = const [],
    this.notesPath,
    this.commitSilenceMs = 0,
    this.keptTalkingAfterCommit = false,
    this.postCommitTranscript = '',
  });

  final String reason;
  final String combinedTranscript;
  final List<String> segmentTranscripts;
  final List<int> pauseMsList;
  final int durationMs;
  final bool policyHybrid;
  final bool wouldProductionSplit;
  final List<double> combinedPcm;
  final String? combinedWavPath;
  final List<SmartTurnLabSlice> slices;
  final String? notesPath;
  final int commitSilenceMs;
  final bool keptTalkingAfterCommit;
  final String postCommitTranscript;

  bool get wouldJumpIn => smartTurnLabWouldJumpIn(
    commitSilenceMs: commitSilenceMs,
    keptTalkingAfterCommit: keptTalkingAfterCommit,
  );

  bool get mergedOneClip => segmentTranscripts.length >= 2;

  bool get diverged => SmartTurnLabClip.transcriptsDiverge(
    combinedTranscript,
    segmentTranscripts,
  );

  String get verdictLabel {
    if (wouldJumpIn) {
      if (keptTalkingAfterCommit) {
        return 'JUMPY (COMMIT then you kept talking — Noah would answer clip A)';
      }
      return 'JUMPY (COMMIT at ${commitSilenceMs}ms — under hitch floor)';
    }
    if (diverged) {
      return 'WHISPER REWROTE (how it worked ≠ expected)';
    }
    if (mergedOneClip) {
      return 'ONE CLIP (Smart Turn HOLD — still one turn)';
    }
    return 'MATCHED';
  }

  bool get isMismatch => wouldJumpIn || diverged || mergedOneClip;

  String get expectedJoined {
    if (segmentTranscripts.isEmpty) {
      return '(empty)';
    }
    return segmentTranscripts.join('  |  ');
  }

  List<String> get wavPaths {
    final out = <String>[];
    final combined = combinedWavPath;
    if (combined != null && combined.isNotEmpty) {
      out.add(combined);
    }
    for (final slice in slices) {
      final path = slice.wavPath;
      if (path != null && path.isNotEmpty) {
        out.add(path);
      }
    }
    final notes = notesPath;
    if (notes != null && notes.isNotEmpty) {
      out.add(notes);
    }
    return out;
  }

  bool get hasAudio => combinedPcm.isNotEmpty || combinedWavPath != null;

  String get shareText {
    final pauses = pauseMsList.isEmpty
        ? 'none'
        : pauseMsList.map((ms) => '${ms}ms').join(', ');
    final audioLines = <String>[];
    if (combinedWavPath != null) {
      audioLines.add('combined: $combinedWavPath');
    }
    for (final slice in slices) {
      if (slice.wavPath != null) {
        audioLines.add('slice ${slice.index}: ${slice.wavPath}');
      }
    }
    return 'Smart Turn lab (${policyHybrid ? 'hybrid knobs' : 'full on-device'})\n'
        'Pauses: $pauses · ${durationMs}ms clip · commit=$reason\n'
        'COMMIT silence: ${commitSilenceMs}ms · jumpy: ${wouldJumpIn ? 'YES' : 'no'}\n'
        'Kept talking after COMMIT: ${keptTalkingAfterCommit ? 'YES' : 'no'}\n'
        '${postCommitTranscript.isEmpty ? '' : 'After COMMIT (clip B):\n  $postCommitTranscript\n'}'
        'Production pause-resume split: '
        '${wouldProductionSplit ? 'YES' : 'NO'}\n'
        'Clip A (Noah would answer this):\n'
        '  ${combinedTranscript.isEmpty ? '(empty)' : combinedTranscript}\n'
        'How I expected (each pause as its own clip):\n'
        '  $expectedJoined\n'
        '${wouldJumpIn ? 'Noah would jump in on clip A.' : (diverged ? 'Whisper merged/rewrote the two thoughts.' : (mergedOneClip ? 'Words survived, but Smart Turn still held one turn.' : 'Transcripts matched.'))}'
        '${audioLines.isEmpty ? '' : '\nAudio:\n  ${audioLines.join('\n  ')}'}';
  }
}
