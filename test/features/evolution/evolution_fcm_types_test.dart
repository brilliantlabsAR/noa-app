import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/evolution/services/evolution_fcm_payload.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/messaging/app_message_channel.dart';

void main() {
  group('EvolutionFcmTypes', () {
    test('matches both evolution types only', () {
      expect(EvolutionFcmTypes.matches('evolution_questions_ready'), isTrue);
      expect(EvolutionFcmTypes.matches(' evolution_complete '), isTrue);
      expect(EvolutionFcmTypes.matches('genesis_step_complete'), isFalse);
      expect(EvolutionFcmTypes.matches(null), isFalse);
      expect(EvolutionFcmTypes.category, 'evolution');
    });
  });

  group('evolutionEventFromMessage', () {
    test('returns null for non-evolution messages', () {
      const msg = AppMessage(
        channel: AppMessageChannel.fcmForeground,
        type: 'pvc_round_result',
        raw: {},
        flat: {},
      );
      expect(evolutionEventFromMessage(msg), isNull);
    });

    test('merges nested data into flat for FCM tap payloads', () {
      const msg = AppMessage(
        channel: AppMessageChannel.fcmTap,
        type: EvolutionFcmTypes.questionsReady,
        category: 'evolution',
        raw: {
          'type': EvolutionFcmTypes.questionsReady,
          'data': {'question_id': '5', 'evolution_level': 2},
        },
        flat: {'type': EvolutionFcmTypes.questionsReady},
        title: 'Evolve',
        body: 'Answer three questions',
      );
      final event = evolutionEventFromMessage(msg)!;
      expect(event.isQuestionsReady, isTrue);
      expect(event.questionId, 5);
      expect(event.evolutionLevel, 2);
      expect(event.title, 'Evolve');
    });
  });
}
