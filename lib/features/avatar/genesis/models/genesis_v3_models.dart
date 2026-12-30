// Genesis V3 — interact/status from `GET /api/users/me/` (camelCase).
// Avatar generation is automatic on the backend after genesis completes.

import 'dart:convert';

import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/models/api/user_profile_detail.dart';

/// Genesis V3: steps 1–4 story in-app; step 5 (name) after hatch notification.
///
/// Embryo sprites: asking step N uses `stage_(N-1)` (Q1=`stage_0` … Q4=`stage_3`).
/// Reveal / hatch / naming use [finalEmbryoStage] (`stage_4`).
abstract final class GenesisV3Steps {
  static const int lastStoryStep = 4;
  static const int nameStep = 5;

  /// Highest embryo sprite index (`stage_0` … `stage_4`).
  static const int maxEmbryoDisplayStage =
      AvatarConstants.maxEmbryoStageAssetIndex;

  /// Final embryo before hatch blast (THE REVEAL).
  static const int finalEmbryoStage = maxEmbryoDisplayStage;

  /// Sprite while presenting story/name step [v3CurrentStep].
  static int embryoStageWhileAsking(int v3CurrentStep) {
    if (v3CurrentStep >= nameStep) {
      return finalEmbryoStage;
    }
    return (v3CurrentStep - 1).clamp(0, maxEmbryoDisplayStage);
  }

  /// Sprite for post-story phases (forge, meet, reveal pending, naming).
  static int embryoStageForPostStory() => finalEmbryoStage;
}

/// V3 backend onboarding state.
enum GenesisV3State {
  notStarted,
  answering,
  readyToHatch,
  hatched;

  static GenesisV3State fromString(String? value) {
    switch (value) {
      case 'not_started':
        return GenesisV3State.notStarted;
      case 'answering':
        return GenesisV3State.answering;
      case 'ready_to_hatch':
        return GenesisV3State.readyToHatch;
      case 'hatched':
        return GenesisV3State.hatched;
      default:
        return GenesisV3State.notStarted;
    }
  }

  bool get isComplete =>
      this == GenesisV3State.readyToHatch || this == GenesisV3State.hatched;
}

/// One story answer the player gave (step 1–4), as step 0 lists them while
/// `ready_to_hatch`: what was asked and what they said.
class GenesisAnswer {
  const GenesisAnswer({
    required this.step,
    required this.stepName,
    required this.question,
    required this.answer,
  });

  final int step;

  /// "The Form", "The Look", …
  final String stepName;

  /// The `scenario_text` the step asked.
  final String question;
  final String answer;

  static GenesisAnswer? fromJson(Object? json) {
    if (json is! Map) {
      return null;
    }
    final step = _fcmInt(json['onboarding_step']);
    if (step == null || step < 1 || step > GenesisV3Steps.lastStoryStep) {
      return null;
    }
    return GenesisAnswer(
      step: step,
      stepName: json['onboarding_step_name']?.toString().trim() ?? '',
      question: json['scenario_text']?.toString().trim() ?? '',
      answer: json['user_response']?.toString().trim() ?? '',
    );
  }

  /// `answers` from a push (a JSON string) or the socket (a list); steps in
  /// order, unreadable rows dropped, empty when absent.
  static List<GenesisAnswer> listFrom(Object? raw) {
    var value = raw;
    if (value is String) {
      final text = value.trim();
      if (text.isEmpty) {
        return const [];
      }
      try {
        value = jsonDecode(text);
      } catch (_) {
        return const [];
      }
    }
    if (value is! List) {
      return const [];
    }
    final out = [for (final item in value) ?GenesisAnswer.fromJson(item)]
      ..sort((a, b) => a.step.compareTo(b.step));
    return List.unmodifiable(out);
  }
}

/// `genesis_hatch_failed` with `reason: character_refused`: the drawing was
/// blocked as too like a known character, so the same answers would be
/// blocked again. [message] is the push body for the player; [editSteps]
/// the answers to offer for change (`edit_onboarding_steps`, form and look).
class GenesisHatchRefusal {
  const GenesisHatchRefusal({required this.message, required this.editSteps});

  static const String reason = 'character_refused';

  /// Form and look, when the push names none.
  static const List<int> defaultEditSteps = [1, 2];

  final String message;
  final List<int> editSteps;

  /// For storage: kept until the answers change and the hatch restarts.
  String toStorage() => jsonEncode({'message': message, 'steps': editSteps});

  /// Back from [toStorage]; null for missing or unreadable.
  static GenesisHatchRefusal? fromStorage(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final map = jsonDecode(raw);
      if (map is! Map) {
        return null;
      }
      final message = map['message']?.toString().trim() ?? '';
      final steps = _stepsFrom(map['steps']);
      if (message.isEmpty) {
        return null;
      }
      return GenesisHatchRefusal(
        message: message,
        editSteps: steps.isEmpty ? defaultEditSteps : steps,
      );
    } catch (_) {
      return null;
    }
  }

  /// Null unless [flat] is a refusal. [body] is the notification body.
  static GenesisHatchRefusal? fromPush(
    Map<String, dynamic> flat, {
    String? body,
  }) {
    if (flat['reason']?.toString().trim() != reason) {
      return null;
    }
    final steps = _stepsFrom(flat['edit_onboarding_steps']);
    final text = (body ?? flat['body'] ?? flat['message'])?.toString().trim();
    return GenesisHatchRefusal(
      message: text == null || text.isEmpty
          ? 'Your character looks too much like a known character. Try '
                'describing it differently.'
          : text,
      editSteps: steps.isEmpty ? defaultEditSteps : steps,
    );
  }

  static List<int> _stepsFrom(Object? raw) {
    var value = raw;
    if (value is String) {
      try {
        value = jsonDecode(value);
      } catch (_) {
        return const [];
      }
    }
    if (value is! List) {
      return const [];
    }
    final steps = <int>{
      for (final v in value)
        if (_fcmInt(v) case final s?
            when s >= 1 && s <= GenesisV3Steps.lastStoryStep)
          s,
    }.toList()..sort();
    return List.unmodifiable(steps);
  }
}

/// Response after interact completes (from profile GET).
class GenesisV3InteractResponse {
  final int onboardingStep;
  final int? nextOnboardingStep;
  final String? scenario;
  final String? systemResponse;
  final bool isComplete;
  final String state;
  final int level;
  final String? quote;

  /// Inbox row id from FCM — stage for the next [genesis/interact] POST.
  final String? inboxNotificationId;

  /// Step 0 while `ready_to_hatch`: every story answer, to pre-fill an edit
  /// after a refused hatch. Empty otherwise.
  final List<GenesisAnswer> answers;

  const GenesisV3InteractResponse({
    required this.onboardingStep,
    this.nextOnboardingStep,
    this.scenario,
    this.systemResponse,
    required this.isComplete,
    required this.state,
    this.level = 1,
    this.quote,
    this.inboxNotificationId,
    this.answers = const [],
  });

  /// After a name answer: the server did not save the name (refused, or the
  /// name check could not run) and still asks for one, in [systemResponse].
  /// [state] reads `hatched` whether or not the name was saved, so only the
  /// next step tells the two apart.
  bool get nameNotSaved => nextOnboardingStep == GenesisV3Steps.nameStep;

  /// Full interact payload from silent genesis FCM (`data` nested or flat).
  factory GenesisV3InteractResponse.fromFcmMap(
    Map<String, dynamic> map, {
    int? submittedStep,
  }) {
    final state = _fcmString(map['state']) ?? 'not_started';
    final parsedState = GenesisV3State.fromString(state);
    return GenesisV3InteractResponse(
      onboardingStep: submittedStep ?? _fcmInt(map['onboarding_step']) ?? 0,
      nextOnboardingStep: _fcmInt(map['next_onboarding_step']),
      scenario: _fcmString(map['scenario']),
      systemResponse: _fcmString(map['system_response']),
      isComplete: _fcmBool(map['is_complete']) || parsedState.isComplete,
      state: state,
      level: _fcmInt(map['level']) ?? 1,
      quote: _fcmString(map['quote']),
      inboxNotificationId: inboxNotificationIdFromPayload(map),
      answers: GenesisAnswer.listFrom(map['answers']),
    );
  }

  factory GenesisV3InteractResponse.fromProfile(
    UserProfileDetail profile, {
    int? submittedStep,
    String? inboxNotificationId,
  }) {
    final quote = profile.quote.trim();
    return GenesisV3InteractResponse(
      onboardingStep: submittedStep ?? profile.resolvedGenesisOnboardingStep,
      nextOnboardingStep: profile.genesisNextOnboardingStep,
      scenario: _emptyToNull(profile.genesisScenario),
      systemResponse: _emptyToNull(profile.genesisSystemResponse),
      isComplete: GenesisV3State.fromString(profile.resolvedGenesisStateString)
          .isComplete,
      state: profile.resolvedGenesisStateString,
      level: profile.level,
      quote: quote.isEmpty ? null : quote,
      inboxNotificationId: inboxNotificationId,
    );
  }
}

/// Status from `GET /api/users/me/`.
class GenesisV3StatusResponse {
  final String state;
  final bool isComplete;
  final int onboardingStep;
  final int level;
  final String? quote;

  const GenesisV3StatusResponse({
    required this.state,
    required this.isComplete,
    required this.onboardingStep,
    this.level = 1,
    this.quote,
  });

  factory GenesisV3StatusResponse.fromProfile(UserProfileDetail profile) {
    final state = profile.resolvedGenesisStateString;
    final genesisState = GenesisV3State.fromString(state);
    final quote = profile.quote.trim();
    return GenesisV3StatusResponse(
      state: state,
      isComplete: profile.isGenesisCompleted || genesisState.isComplete,
      onboardingStep: profile.resolvedGenesisOnboardingStep.clamp(
        0,
        GenesisV3Steps.maxEmbryoDisplayStage,
      ),
      level: profile.level,
      quote: quote.isEmpty ? null : quote,
    );
  }

  GenesisV3State get genesisState => GenesisV3State.fromString(state);
}

String? _emptyToNull(String? value) {
  if (value == null || value.trim().isEmpty) {
    return null;
  }
  return value.trim();
}

String? _fcmString(Object? value) {
  if (value is! String) {
    return null;
  }
  return _emptyToNull(value);
}

int? _fcmInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value.trim());
  }
  return null;
}

bool _fcmBool(Object? value) {
  if (value == true) {
    return true;
  }
  if (value is String) {
    return value.trim().toLowerCase() == 'true';
  }
  return false;
}
