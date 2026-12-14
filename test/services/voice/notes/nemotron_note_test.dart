import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/speaker_segmentation/models/labeled_speaker_turn.dart';
import 'package:noa/features/speaker_segmentation/services/session_other_voices.dart';
import 'package:noa/features/speaker_segmentation/services/session_speaker_labels.dart';
import 'package:noa/services/voice/notes/nemotron_note_clip.dart';
import 'package:noa/services/voice/notes/nemotron_note_pipeline.dart';
import 'package:noa/services/voice/user_captured_speech_payload.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

SpeakerTurn _turn(
  String speaker,
  double start,
  double end, {
  String text = '',
  String? identity,
}) {
  return SpeakerTurn(
    speaker: speaker,
    identity: identity,
    start: start,
    end: end,
    segments: [SpeakerSegment(start: start, end: end, speaker: speaker)],
    text: text,
    transcribed: text.isNotEmpty,
    audioSeconds: end - start,
  );
}

NemotronMultiSpeakerResult _result(List<SpeakerTurn> turns) =>
    NemotronMultiSpeakerResult(turns: turns, voices: const [], profile: {});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('qlip_sdk');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('nemotronMultiSpeakerRun sends settings and parses rows', () async {
    Map<Object?, Object?>? sent;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'infer');
          final args = call.arguments as Map<Object?, Object?>;
          expect(args['model_name'], NemotronNotePipeline.pipelineModelName);
          sent = args['input_json'] as Map<Object?, Object?>;
          return <Object?>[
            {
              'turn': {
                'speaker': 'SPEAKER_00',
                'identity': 'user',
                'start': 0.4,
                'end': 2.0,
                'text': ' my part ',
                'transcribed': true,
                'audio_seconds': 1.6,
                'segments': [
                  {'start': 0.4, 'end': 2.0},
                ],
              },
            },
            {
              'speaker': {
                'speaker': 'SPEAKER_01',
                'embedding': [0.6, 0.8],
                'embedding_seconds': 1.5,
                'speech_seconds': 1.8,
                'provisional': false,
              },
            },
            {
              'profile': {'diarization_ms': 40, 'asr_ms': 300},
            },
          ];
        });

    final result = await QlipSdk.nemotronMultiSpeakerRun(
      modelName: NemotronNotePipeline.pipelineModelName,
      audio: Float32List(16000),
      settings: const NemotronMultiSpeakerSettings(
        enrolled: [
          EnrolledSpeaker(
            id: 'user',
            vectors: [
              [0.1, 0.2],
            ],
          ),
        ],
        identityThreshold: 0.3,
        language: 'en',
        transcribe: false,
      ),
    );

    expect(sent!['language'], 'en');
    expect(sent!['transcribe'], false);
    expect(sent!['identity_threshold'], 0.3);
    expect(((sent!['enrolled'] as List).first as Map)['id'], 'user');
    // Unset knobs keep the SDK defaults (not sent).
    expect(sent!.containsKey('commit_pause'), isFalse);

    expect(result.turns.single.identity, 'user');
    expect(result.turns.single.text, ' my part ');
    expect(result.voices.single.speaker, 'SPEAKER_01');
    expect(result.voices.single.identity, isNull);
    expect(result.voices.single.embedding, [0.6, 0.8]);
    expect(result.voices.single.embeddingSeconds, 1.5);
    expect(result.profile['asr_ms'], 300);
  });

  test('mapResult: one speaker → one line over the clip; empty → none', () {
    final lines = NemotronNoteClip.mapResult(
      _result([
        _turn('SPEAKER_00', 3.0, 4.0, text: 'second'),
        _turn('SPEAKER_00', 0.5, 1.0, text: 'first'),
      ]),
    );
    expect(lines, hasLength(1));
    expect(lines.single.turn.interval.startSec, 0.5);
    expect(lines.single.turn.interval.endSec, 4.0);
    expect(lines.single.text, 'first second');
    expect(lines.single.turn.label, SpeakerTurnLabel.other);

    expect(NemotronNoteClip.mapResult(_result(const [])), isEmpty);
  });

  test('mapResult: several speakers → one line per turn, in time order', () {
    final lines = NemotronNoteClip.mapResult(
      _result([
        _turn('SPEAKER_01', 2.0, 3.0, text: ' reply '),
        _turn('SPEAKER_00', 0.0, 1.5, text: 'hello', identity: 'user'),
        _turn('SPEAKER_00', 3.5, 4.0, text: 'again', identity: 'user'),
      ]),
    );
    expect(lines.map((l) => l.text), ['hello', 'reply', 'again']);
    expect(lines.map((l) => l.turn.label), [
      SpeakerTurnLabel.user,
      SpeakerTurnLabel.other,
      SpeakerTurnLabel.user,
    ]);
    expect(lines[1].turn.globalSpeakerId, 1);
    expect(lines[1].turn.interval.startSec, 2.0);

    final labels = SessionSpeakerLabels();
    expect(labels.wireSpeaker(lines[1].turn), 'spk_1');
    expect(
      labels.wireSpeaker(lines.first.turn),
      UserCapturedSpeechPayload.speakerUser,
    );
  });

  test('mapResult: session names — SDK identity, app naming, user guard', () {
    final lines = NemotronNoteClip.mapResult(
      _result([
        _turn('SPEAKER_00', 0, 1, text: 'known', identity: 'spk_3'),
        _turn('SPEAKER_01', 2, 3, text: 'new'),
        _turn('SPEAKER_02', 4, 5, text: 'short me'),
        _turn('SPEAKER_03', 6, 7, text: 'nobody'),
      ]),
      names: const ClipVoiceNames(
        named: {'SPEAKER_01': 'spk_4'},
        asUser: {'SPEAKER_02'},
      ),
    );
    expect(lines.map((l) => l.sessionSpeaker), ['spk_3', 'spk_4', null, null]);
    expect(lines[2].turn.label, SpeakerTurnLabel.user);
    expect(lines[3].turn.label, SpeakerTurnLabel.other);
  });

  test('userOnlyLine: speaker-id fallback is one user line over the clip', () {
    final line = NemotronNoteClip.userOnlyLine(endSec: 3.5);
    expect(line.turn.label, SpeakerTurnLabel.user);
    expect(line.turn.accepted, isTrue);
    expect(line.turn.interval.startSec, 0);
    expect(line.turn.interval.endSec, 3.5);
    expect(line.sessionSpeaker, isNull);
    expect(line.text, isEmpty);
    expect(
      SessionSpeakerLabels().wireSpeaker(line.turn),
      UserCapturedSpeechPayload.speakerUser,
    );
  });

  test('speakerCount counts distinct labels', () {
    expect(
      NemotronNoteClip.speakerCount(
        _result([
          _turn('SPEAKER_00', 0, 1),
          _turn('SPEAKER_01', 1, 2),
          _turn('SPEAKER_00', 2, 3),
        ]),
      ),
      2,
    );
  });

  test('SessionSpeakerLabels.nextOther shares the spk_N counter', () {
    final labels = SessionSpeakerLabels();
    expect(labels.nextOther(), 'spk_1');
    expect(labels.nextOther(), 'spk_2');
    labels.reset();
    expect(labels.nextOther(), 'spk_1');
  });

  test('SessionOtherVoices: add, bestMatch, touch, LRU cap, reset', () {
    final voices = SessionOtherVoices();
    expect(voices.add('spk_1', const [0, 0]), isFalse);
    expect(voices.add('spk_1', const [3, 4]), isTrue);
    expect(voices.voices.single.vectors.single, [0.6, 0.8]);

    voices.add('spk_2', const [1, 0]);
    final match = voices.bestMatch(const [0.9, 0.1])!;
    expect(match.id, 'spk_2');
    expect(match.score, greaterThan(0.99));

    // Fill to the cap; spk_1 was heard longest ago unless touched.
    voices.touch('spk_1');
    for (var i = 3; i <= SessionOtherVoices.maxVoices; i++) {
      voices.add('spk_$i', const [0, 1]);
    }
    expect(voices.voices, hasLength(SessionOtherVoices.maxVoices));
    voices.add('spk_99', const [0, 1]);
    expect(voices.voices, hasLength(SessionOtherVoices.maxVoices));
    final ids = voices.voices.map((v) => v.id).toList();
    expect(ids, isNot(contains('spk_2')));
    expect(ids, contains('spk_1'));
    expect(ids.last, 'spk_99');

    voices.reset();
    expect(voices.voices, isEmpty);
    expect(voices.bestMatch(const [1, 0]), isNull);

    expect(SessionOtherVoices.cosine(const [1, 0], const [1, 0]), 1);
    expect(SessionOtherVoices.cosine(const [1, 0], const [0, 1]), 0);
  });

  test('wireSpeakerOf: user identity, user guard, session names, unknown', () {
    const names = ClipVoiceNames(
      named: {'SPEAKER_01': 'spk_2'},
      asUser: {'SPEAKER_03'},
    );
    expect(
      NemotronNotePipeline.wireSpeakerOf(
        _turn('SPEAKER_00', 0, 1, identity: 'user'),
        names,
      ),
      UserCapturedSpeechPayload.speakerUser,
    );
    expect(
      NemotronNotePipeline.wireSpeakerOf(_turn('SPEAKER_03', 0, 1), names),
      UserCapturedSpeechPayload.speakerUser,
    );
    expect(
      NemotronNotePipeline.wireSpeakerOf(
        _turn('SPEAKER_02', 0, 1, identity: 'spk_5'),
        names,
      ),
      'spk_5',
    );
    expect(
      NemotronNotePipeline.wireSpeakerOf(_turn('SPEAKER_01', 0, 1), names),
      'spk_2',
    );
    expect(
      NemotronNotePipeline.wireSpeakerOf(_turn('SPEAKER_04', 0, 1), names),
      isNull,
    );
  });

  test('live stream events: utterance, identity_update merges, reset', () {
    final utterance = NemotronStreamEvent.fromChunk({
      'kind': 'utterance',
      'turns': [
        {
          'speaker': 'SPEAKER_01',
          'start': 1.2,
          'end': 2.0,
          'text': 'hi there',
          'transcribed': true,
        },
      ],
      'voices': [
        {
          'speaker': 'SPEAKER_01',
          'embedding': [1.0, 0.0],
          'embedding_seconds': 0.8,
          'provisional': true,
        },
      ],
      'stage_profile': {'diarization_ms': 30, 'asr_ms': 120},
    });
    expect(utterance.kind, 'utterance');
    expect(utterance.turns.single.text, 'hi there');
    expect(utterance.voices.single.provisional, isTrue);
    expect(utterance.profile['asr_ms'], 120);
    expect(utterance.isFinal, isFalse);

    final update = NemotronStreamEvent.fromChunk({
      'kind': 'identity_update',
      'delta': 'SPEAKER_02->SPEAKER_00,SPEAKER_03->SPEAKER_01',
    });
    expect(update.merges, {
      'SPEAKER_02': 'SPEAKER_00',
      'SPEAKER_03': 'SPEAKER_01',
    });

    final reset = NemotronStreamEvent.fromChunk({
      'kind': 'reset',
      'delta': 'silence',
    });
    expect(reset.reason, 'silence');
    expect(NemotronStreamEvent.fromChunk({'kind': 'final'}).isFinal, isTrue);
  });

  test('live stream partial: open turn text, active speaker, settings', () {
    final partial = NemotronStreamEvent.fromChunk({
      'kind': 'partial',
      'delta': 'SPEAKER_00',
      'turns': [
        {
          'speaker': 'SPEAKER_00',
          'start': 0.4,
          'end': 3.1,
          'text': 'let us meet on',
        },
      ],
      'segments': [
        {'speaker': 'SPEAKER_00', 'start': 0.4, 'end': 3.1},
      ],
    });
    expect(partial.isPartial, isTrue);
    expect(partial.isFinal, isFalse);
    expect(partial.activeSpeaker, 'SPEAKER_00');
    expect(partial.turns.single.text, 'let us meet on');
    expect(partial.segments.single.end, 3.1);

    expect(
      const NemotronMultiSpeakerSettings().toInputs().containsKey('partials'),
      isFalse,
    );
    final on = const NemotronMultiSpeakerSettings(
      partials: true,
      partialInterval: 0.5,
      partialAsrInterval: 1.0,
      partialMinTurn: 1.0,
    ).toInputs();
    expect(on['partials'], isTrue);
    expect(on['partial_interval'], 0.5);
    expect(on['partial_asr_interval'], 1.0);
    expect(on['partial_min_turn'], 1.0);
  });

  group('speaker-id fallback windows', () {
    List<double> tone(int samples, double amp) =>
        List<double>.generate(samples, (i) => i.isEven ? amp : -amp);

    test('short clip is one window', () {
      expect(NemotronNoteClip.voicedWindowStarts(tone(16000, 0.2)), [0]);
    });

    test('checks every loud 2 s window, skips near-silence', () {
      final pcm = [
        ...tone(32000, 0.2), // 0–2 s speech
        ...tone(32000, 0.001), // 2–4 s hush
        ...tone(32000, 0.2), // 4–6 s speech (maybe someone else)
      ];
      expect(NemotronNoteClip.voicedWindowStarts(pcm), [0, 64000]);
    });

    test('caps long clips at six windows spread over the clip', () {
      final starts = NemotronNoteClip.voicedWindowStarts(tone(32000 * 20, 0.2));
      expect(starts, hasLength(6));
      expect(starts.first, 0);
      expect(starts.last, greaterThan(32000 * 10));
    });
  });
}
