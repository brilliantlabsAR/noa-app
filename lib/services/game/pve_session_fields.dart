import 'dart:convert';

/// Snake_case field readers for NPC (non-combat) game payloads.
///
/// No camelCase fallbacks — Django contract is snake_case only.
String? pveString(Map<String, dynamic> map, String key) {
  final value = map[key];
  if (value is! String) {
    return null;
  }
  final trimmed = value.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  return trimmed;
}

/// An id the server may send as a number (`npc_id` is
/// `pvc_characters_data.id`) or a string. Null when absent or blank.
String? pveIdString(Map<String, dynamic> map, String key) {
  final value = map[key];
  if (value is num) {
    return value.toString();
  }
  if (value is String) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
  return null;
}

int? pveInt(Map<String, dynamic> map, String key) {
  final value = map[key];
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

bool pveBool(Map<String, dynamic> map, String key) {
  final value = map[key];
  if (value == true) {
    return true;
  }
  if (value is String) {
    return value.trim().toLowerCase() == 'true';
  }
  return false;
}

/// Tri-state bool: FCM stringifies values, realtime keeps them native. Null
/// when absent (e.g. `is_correct` on a question with no right answer).
bool? pveNullableBool(Map<String, dynamic> map, String key) {
  final value = map[key];
  if (value is bool) {
    return value;
  }
  if (value is String) {
    final lowered = value.trim().toLowerCase();
    if (lowered == 'true') {
      return true;
    }
    if (lowered == 'false') {
      return false;
    }
  }
  return null;
}

/// String list that arrives native (REST / realtime) or JSON-encoded (FCM).
/// Null when absent, malformed, or empty after trimming.
List<String>? pveStringList(Map<String, dynamic> map, String key) {
  var value = map[key];
  if (value is String && value.trim().startsWith('[')) {
    try {
      value = jsonDecode(value.trim());
    } catch (_) {
      return null;
    }
  }
  if (value is! List) {
    return null;
  }
  final items = <String>[
    for (final item in value)
      if (item is String && item.trim().isNotEmpty) item.trim(),
  ];
  return items.isEmpty ? null : items;
}

/// NPC / opponent bubble text. The server `prompt` is the input placeholder
/// only and is never appended here — appending it made the bubble end on the
/// same line the box showed (backend contract, 2026-09-28).
String pveBubbleText({String? carryover}) {
  return carryover?.trim() ?? '';
}

/// Non-combat `carryover_text` is `scene_setup + "\n" + question`, and
/// `scene_setup` is a deliberate stage-direction fragment ("shuffling a deck
/// of worn playing cards"). Shown raw it read as the NPC's first words, so it
/// is set apart as a `*stage direction*` line above the spoken text.
String nonCombatSceneWithStageDirection({
  required String scene,
  String? sceneSetup,
}) {
  final setup = sceneSetup?.trim() ?? '';
  final text = scene.trim();
  if (setup.isEmpty || !text.startsWith(setup)) {
    return text;
  }
  final spoken = text.substring(setup.length).trim();
  final direction = '*${setup.replaceAll(RegExp(r'[.\s]+$'), '')}*';
  return spoken.isEmpty ? direction : '$direction\n\n$spoken';
}

String? pveProfileSlug(Map<String, dynamic> map) {
  return pveString(map, 'profile_slug');
}

/// Session map (GET `/non_combat_pve/session/{id}/` shape) rebuilt from the
/// flat `non_combat_pve_encounter_started` event, or null when the event
/// cannot rebuild the scene exactly — then the caller GETs the session.
///
/// The event carries every field the opening screen reads (checked field by
/// field against the GET on 9 live encounters, 2026-10-06). Only
/// `scene_setup` is absent: it is the start of `carryover_text`, which is
/// `scene_setup + "\n" + npc_question` (or just the question), so it is
/// recovered only when `carryover_text` provably ends with `npc_question`.
/// The event's `status` is the job's (`completed`), never the session's — it
/// is left out.
Map<String, dynamic>? nonCombatSessionFromStartedEvent(
  Map<String, dynamic> flat,
) {
  final sessionId = pveString(flat, 'session_id');
  final carryover = pveString(flat, 'carryover_text');
  final name = pveString(flat, 'profile_name');
  if (sessionId == null || carryover == null || name == null) {
    return null;
  }

  String? sceneSetup;
  if (flat.containsKey('scene_setup')) {
    sceneSetup = flat['scene_setup']?.toString().trim() ?? '';
  } else {
    final question = pveString(flat, 'npc_question');
    if (question == null || !carryover.endsWith(question)) {
      return null;
    }
    sceneSetup = carryover
        .substring(0, carryover.length - question.length)
        .trim();
  }

  // Native list on realtime, JSON-encoded on FCM: both are the quiz answers.
  final options = pveStringList(flat, 'options');
  return {
    'session_id': sessionId,
    'carryover_text': carryover,
    'prompt': flat['prompt'],
    // Keys the Halo / ending-screen poses: top level, as the GET sends it.
    'npc_id': pveIdString(flat, 'npc_id'),
    'profile': {
      'slug': pveString(flat, 'profile_slug'),
      'name': name,
      'image_url': pveString(flat, 'npc_avatar_url') ?? '',
      'image_id': pveString(flat, 'npc_avatar_id') ?? '',
    },
    'encounter': {
      'scene_setup': sceneSetup,
      'encounter_name': pveString(flat, 'encounter_name') ?? '',
      'npc_question': pveString(flat, 'npc_question') ?? '',
      'interaction_type': pveString(flat, 'interaction_type'),
      'grading_mode': pveString(flat, 'grading_mode'),
      'estimate_unit': pveString(flat, 'estimate_unit'),
      'options': options,
    },
  };
}
