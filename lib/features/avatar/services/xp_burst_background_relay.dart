import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/constants/sound_asset_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/utils/halo_ble_keep_alive.dart';
import 'package:noa/features/avatar/providers/xp_burst_provider.dart';
import 'package:noa/features/avatar/services/xp_burst_halo_display.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/halo_charging_sleep.dart';
import 'package:noa/services/route_aware_sound_service.dart';
import 'package:noa/services/standby_coordinator.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';

final _log = Logger('XpBurstBackgroundRelay');

/// Plays "+XP" bursts on Halo while the phone is locked or the app is in the
/// background. XpBurstOverlay only reacts after a drawn frame, and a locked
/// phone draws none, so without this a conversation or note ended from the
/// Halo button got no coin and no glass flash.
///
/// A conversation fires its burst while the reply is still leaving the Halo
/// speaker, and the end sequence clears the speaker queue and repaints the
/// capturing HUD a moment later. Sending right away lost the glass packet
/// (speech owns GATT) and cut the coin, so the relay waits until Halo has
/// been free for [_settle] before it shows the burst and plays the coin.
///
/// Standby is no reason to skip: Halo is woken briefly for the burst and put
/// back after the coin. Only a conversation, a note, speech, an encounter or
/// the charging sleep holds it back.
///
/// Phone mode is left to the overlay: the burst waits and shows when the app
/// comes back.
class XpBurstBackgroundRelay {
  XpBurstBackgroundRelay(this._ref) {
    _sub = _ref.listen<XpBurstSignal>(xpBurstProvider, (_, next) {
      _onBurst(next);
    });
  }

  static const _poll = Duration(milliseconds: 500);
  static const _settle = Duration(milliseconds: 1500);
  static const _maxWait = Duration(seconds: 20);

  /// Keep the app awake for the coin clip plus the pacer's start wait and
  /// drain, so a locked phone does not stall it halfway.
  static const _coinKeepAliveTail = Duration(milliseconds: 1500);

  final Ref _ref;
  ProviderSubscription<XpBurstSignal>? _sub;
  int _generation = 0;

  void _onBurst(XpBurstSignal burst) {
    if (!burst.isPending) {
      return;
    }
    if (_ref.read(appStateManagerProvider).isForeground) {
      return;
    }
    if (_ref.read(glasslessModeNotifierProvider)) {
      return;
    }
    final generation = ++_generation;
    unawaited(_deliverWhenHaloFree(burst, generation));
  }

  /// Why Halo cannot take the burst yet, or null when it is free.
  String? _busyReason() {
    if (_ref.read(conversationCoordinatorProvider) != ConversationPhase.idle) {
      return 'conversation';
    }
    if (_ref.read(agentSpeakingProvider)) {
      return 'agent speaking';
    }
    if (_ref.read(isNoteTakingActiveProvider)) {
      return 'note taking';
    }
    if (HaloAudioTxBridge.playbackOwnsGatt) {
      return 'speaker audio';
    }
    if (_ref.read(haloChargingSleepProvider).isAsleep) {
      return 'charging sleep';
    }
    final standby = _ref.read(standbyCoordinatorProvider).phase;
    if (standby == StandbyCoordinatorPhase.entering ||
        standby == StandbyCoordinatorPhase.waking) {
      return 'standby changing';
    }
    final encounterId = _ref.read(encounterControllerProvider).encounterId;
    if (encounterId != null && encounterId.isNotEmpty) {
      return 'encounter';
    }
    return null;
  }

  Future<void> _deliverWhenHaloFree(XpBurstSignal burst, int generation) async {
    final started = DateTime.now();
    DateTime? freeSince;
    String? lastBusy;
    while (true) {
      await Future<void>.delayed(_poll);
      if (generation != _generation) {
        return;
      }
      if (_ref.read(xpBurstProvider).token != burst.token) {
        return;
      }
      if (_ref.read(appStateManagerProvider).isForeground) {
        // The overlay shows it now that frames are drawn.
        return;
      }
      if (DateTime.now().difference(started) >= _maxWait) {
        _log.info(
          '[XP] ${burst.source.name} "${burst.text}" not shown on Halo — '
          'busy for ${_maxWait.inSeconds}s (${lastBusy ?? 'unknown'})',
        );
        return;
      }
      final busy = _busyReason();
      if (busy != null) {
        lastBusy = busy;
        freeSince = null;
        continue;
      }
      freeSince ??= DateTime.now();
      if (DateTime.now().difference(freeSince) < _settle) {
        continue;
      }
      final standby = _ref.read(standbyCoordinatorProvider.notifier);
      final wake = await XpBurstHaloDisplay.wakeForBurst(standby);
      if (!wake.awake) {
        lastBusy = 'standby wake refused';
        freeSince = null;
        continue;
      }
      final shown = await XpBurstHaloDisplay.show(
        _ref.read(displayControllerProvider.notifier),
        burst.text,
        encounterActive: false,
      );
      if (!shown) {
        if (wake.wokeFromStandby) {
          await standby.reenterStandbyAfterGlance();
        }
        lastBusy = 'display skipped';
        freeSince = null;
        continue;
      }
      // Consumed only once it reached Halo, so a skipped burst is retried.
      if (_ref.read(xpBurstProvider).token == burst.token) {
        _ref.read(xpBurstProvider.notifier).clear();
      }
      _log.info(
        '[XP] ${burst.source.name} "${burst.text}" on Halo (app off screen, '
        'waited ${DateTime.now().difference(started).inMilliseconds} ms'
        '${wake.wokeFromStandby ? ', woke from standby' : ''})',
      );
      await _playCoinKeptAwake();
      if (wake.wokeFromStandby) {
        await standby.reenterStandbyAfterGlance();
      }
      return;
    }
  }

  Future<void> _playCoinKeptAwake() async {
    await HaloBleKeepAlive.acquire(
      reason: 'xp_coin',
      sampleRateHz: DeviceController.haloSpeakerLc3SampleRateHz,
    );
    try {
      // Only on the Halo speaker; never start the phone speaker from the
      // background.
      final clip = await _ref
          .read(routeAwareSoundServiceProvider)
          .playOnHaloIfRouted(SoundAssetConstants.xpCoin);
      if (clip != null) {
        await Future<void>.delayed(clip + _coinKeepAliveTail);
      }
    } catch (e) {
      _log.fine('[XP] coin on Halo failed: $e');
    } finally {
      await HaloBleKeepAlive.release(reason: 'xp_coin');
    }
  }

  void dispose() {
    _generation++;
    _sub?.close();
    _sub = null;
  }
}

final xpBurstBackgroundRelayProvider = Provider<XpBurstBackgroundRelay>((ref) {
  final relay = XpBurstBackgroundRelay(ref);
  ref.onDispose(relay.dispose);
  return relay;
});
