import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/glinerel_voice_model.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/model_status.dart';
import 'package:noa/features/ai_models/models/vas_model_display_info.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';
import 'package:noa/features/library/widgets/glinerel_latency_panel.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp_mode.dart';
import 'package:noa/services/voice/notes/glinerel_latency_tracker.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';

void main() {
  tearDown(() => GlinerelVoiceModel.inBuildOverride = null);

  group('which builds carry GLiNEREL', () {
    test('every build, iOS and Android', () {
      expect(GlinerelVoiceModel.inBuild, isTrue);
    });
  });

  group('GLiNEREL in the voice set', () {
    test('builds with it: last voice model, right after Speaker Split', () {
      GlinerelVoiceModel.inBuildOverride = true;
      final order = kVasVoicePrefetchModelOrder;
      expect(order.last, ModelId.glinerel);
      expect(
        order.indexOf(ModelId.glinerel),
        order.indexOf(ModelId.nemotronDiarization) + 1,
      );
      expect(kVasPrefetchModelOrder, contains(ModelId.glinerel));
      expect(VasModelDisplayInfo.labelOf(ModelId.glinerel), 'Memory Tags');
    });

    test('builds without it: never listed, downloaded or loaded', () {
      GlinerelVoiceModel.inBuildOverride = false;
      expect(kVasVoicePrefetchModelOrder, isNot(contains(ModelId.glinerel)));
      expect(kVasPrefetchModelOrder, isNot(contains(ModelId.glinerel)));
    });

    test('hybrid listening never gets it', () {
      GlinerelVoiceModel.inBuildOverride = true;
      expect(
        VisionPipelineConfig.prefetchOrder(speechOnDevice: false),
        isNot(contains(ModelId.glinerel)),
      );
    });

    test('connect waits for Ready, but a failed start never blocks voice', () {
      final checkpoint = ModelPrefetchCheckpoint();
      ModelRegistryState with_(ModelPhase phase) => {
        for (final id in ModelId.values)
          id: ModelStatus(
            phase: id == ModelId.glinerel ? phase : ModelPhase.idle,
          ),
      };
      bool satisfied(ModelPhase phase) =>
          SessionConnectModelGate.isConnectModelSatisfied(
            ModelId.glinerel,
            with_(phase),
            checkpoint,
          );
      expect(satisfied(ModelPhase.ready), isTrue);
      expect(satisfied(ModelPhase.error), isTrue);
      expect(satisfied(ModelPhase.loading), isFalse);
      expect(satisfied(ModelPhase.idle), isFalse);
    });
  });

  group('what a run found', () {
    final block = <String, dynamic>{
      'entities': [
        {
          'label': 'person',
          'start': 11,
          'end': 15,
          'text': 'Sara',
          'score': 0.93,
        },
        {
          'label': 'organization or company',
          'start': 25,
          'end': 31,
          'text': 'Google',
          'score': 0.88,
        },
      ],
      'relations': [
        {
          'label': 'works at',
          'head': {'start': 11, 'end': 15, 'text': 'Sara'},
          'tail': {'start': 25, 'end': 31, 'text': 'Google'},
          'score': 0.812,
        },
      ],
    };

    test('entities with label and score, links head -> label -> tail', () {
      final found = glinerelFoundOf(block);
      expect(found.entities, [
        'Sara (person 0.93)',
        'Google (organization or company 0.88)',
      ]);
      expect(found.relations, ['Sara -> works at -> Google (0.81)']);
    });

    test('no block: nothing listed', () {
      final found = glinerelFoundOf(null);
      expect(found.entities, isEmpty);
      expect(found.relations, isEmpty);
    });

    test('panel text shows the line, then what was found', () {
      final found = glinerelFoundOf(block);
      final record = GlinerelRunRecord(
        at: DateTime(2026, 12, 2),
        source: GlinerelSource.note,
        mode: CapturedSpeechNlpMode.later,
        chars: 31,
        outcome: 'sent with tags',
        tagged: true,
        text: 'My sister Sara works at Google',
        foundEntities: found.entities,
        foundRelations: found.relations,
      );
      final text = glinerelFoundText(record);
      expect(text, startsWith('Line: "My sister Sara works at Google"'));
      expect(text, contains('Entities: Sara (person 0.93)'));
      expect(text, contains('Links: Sara -> works at -> Google (0.81)'));
      expect(
        glinerelLatencySummary(GlinerelLatencyState(records: [record])),
        contains('  Links: Sara -> works at -> Google (0.81)'),
      );
    });

    test('a tagged line with nothing in it says so', () {
      final record = GlinerelRunRecord(
        at: DateTime(2026, 12, 2),
        source: GlinerelSource.conversingUser,
        mode: CapturedSpeechNlpMode.immediate,
        chars: 24,
        outcome: 'sent with tags',
        tagged: true,
        text: "I'm feeling tired today.",
      );
      expect(glinerelFoundText(record), endsWith('Nothing found'));
    });
  });
}
