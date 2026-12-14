import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/services/messaging/app_message.dart';

/// Parsed `evolution_*` app message (WS / FCM data / FCM tap).
///
/// The only place that reads `data.evolution_*` fields off the wire.
class EvolutionEvent {
  const EvolutionEvent({
    required this.type,
    required this.flat,
    this.title,
    this.body,
  });

  final String type;
  final Map<String, dynamic> flat;
  final String? title;
  final String? body;

  bool get isQuestionsReady => type == EvolutionFcmTypes.questionsReady;
  bool get isComplete => type == EvolutionFcmTypes.complete;
  bool get isFailed => type == EvolutionFcmTypes.failed;

  int? get questionId => _asInt(flat['question_id']);
  int? get evolutionLevel => _asInt(flat['evolution_level']);
}

/// Returns null when [message] is not an evolution message.
EvolutionEvent? evolutionEventFromMessage(AppMessage message) {
  final type = message.type.trim();
  if (!EvolutionFcmTypes.matches(type)) {
    return null;
  }
  final flat = <String, dynamic>{...message.flat};
  final nested = message.raw['data'];
  if (nested is Map) {
    for (final entry in nested.entries) {
      flat.putIfAbsent(entry.key.toString(), () => entry.value);
    }
  }
  return EvolutionEvent(
    type: type,
    flat: flat,
    title: message.title,
    body: message.body,
  );
}

int? _asInt(Object? v) {
  if (v is int) {
    return v;
  }
  if (v is num) {
    return v.toInt();
  }
  if (v is String) {
    return int.tryParse(v.trim());
  }
  return null;
}
