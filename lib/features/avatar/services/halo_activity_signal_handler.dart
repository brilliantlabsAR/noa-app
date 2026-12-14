import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/avatar/services/halo_display_avatar_bytes.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/services/listening_cue_sound_service.dart';
import 'package:noa/services/messaging/app_message.dart';

final _log = Logger('HaloActivitySignal');

/// Silent Halo realtime activity — glasses flash only (no inbox / phone HUD).
///
/// Daily growth flash: `type: activity_signal`, `category: halo`,
/// `subtype: growth_daily` (aliases: `daily_growth`, `growth_points_daily`).
abstract final class HaloActivitySignalHandler {
  static const _displayHold = Duration(seconds: 6);

  static Timer? _clearTimer;

  /// Returns true when [message] is a Halo activity signal and was consumed.
  static bool tryHandle(Ref ref, AppMessage message) {
    final flat = flattenNotificationFcmData(
      message.flat.isNotEmpty ? message.flat : message.raw,
    );
    final nested = _asStringKeyedMap(flat['data'] ?? message.raw['data']);
    final target = (nested['target'] ?? flat['target'] ?? message.raw['target'])
        ?.toString();
    if (!HaloActivityTypes.matches(
      type: message.type,
      category: message.category,
      target: target,
    )) {
      return false;
    }

    final subtype =
        (nested['subtype'] ?? flat['subtype'] ?? message.raw['subtype'])
            ?.toString();
    final hasGrowthFields =
        nested.containsKey('total_points') ||
        flat.containsKey('total_points') ||
        nested.containsKey('points') ||
        flat.containsKey('points');
    if (HaloActivityTypes.isGrowthDailySubtype(subtype) || hasGrowthFields) {
      unawaited(_renderGrowthDaily(ref, message, flat, nested));
      return true;
    }

    _log.info('Halo activity_signal subtype=$subtype — no UI yet');
    return true;
  }

  static Future<void> _renderGrowthDaily(
    Ref ref,
    AppMessage message,
    Map<String, dynamic> flat,
    Map<String, dynamic> nested,
  ) async {
    final totalPoints =
        _readInt(nested['total_points']) ?? _readInt(flat['total_points']);
    final earned =
        _readInt(
          nested['points'] ?? nested['growth_points'] ?? flat['points'],
        ) ??
        _earnedFromBody(message.body) ??
        _earnedFromBody(
          nested['signal']?.toString() ?? flat['signal']?.toString(),
        );

    final display = ref.read(displayControllerProvider.notifier);
    if (display.isEncounterCinematicHold) {
      _log.info('Skip growth Halo flash — encounter cinematic hold');
      return;
    }
    final encounterId = ref.read(encounterControllerProvider).encounterId;
    if (encounterId != null && encounterId.isNotEmpty) {
      _log.info('Skip growth Halo flash — encounter active id=$encounterId');
      return;
    }

    final avatarBytes = await resolveHaloDisplayAvatarBytes(ref);
    if (avatarBytes == null || avatarBytes.isEmpty) {
      _log.info('Skip growth Halo flash — no avatar bytes');
      return;
    }

    final text = _haloText(earned: earned, totalPoints: totalPoints);
    _log.info(
      'Halo activity growth flash earned=$earned total=$totalPoints '
      'date=${nested['date'] ?? flat['date'] ?? '-'}',
    );

    ref.read(listeningCueSoundServiceProvider).play();

    try {
      await display.sendRasterizedEncounter(avatarBytes, text);
    } catch (e, st) {
      _log.warning('Growth Halo flash failed: $e', e, st);
      return;
    }

    _clearTimer?.cancel();
    _clearTimer = Timer(_displayHold, () {
      unawaited(display.clearEncounterDisplay());
    });
  }

  static String _haloText({int? earned, int? totalPoints}) {
    final lines = <String>[];
    if (earned != null) {
      lines.add('+$earned growth');
    } else {
      lines.add('Daily growth');
    }
    if (totalPoints != null) {
      lines.add('$totalPoints total');
    }
    return lines.join('\n');
  }

  static int? _earnedFromBody(String? body) {
    if (body == null || body.isEmpty) {
      return null;
    }
    final match = RegExp(
      r'earned\s+(\d+)',
      caseSensitive: false,
    ).firstMatch(body);
    if (match == null) {
      return null;
    }
    return int.tryParse(match.group(1)!);
  }

  static int? _readInt(dynamic value) {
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

  static Map<String, dynamic> _asStringKeyedMap(dynamic raw) {
    if (raw is! Map) {
      return const {};
    }
    return {for (final e in raw.entries) e.key.toString(): e.value};
  }
}
