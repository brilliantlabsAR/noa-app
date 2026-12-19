import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/repositories/game_repository.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/constants/location_constants.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/core/utils/location.dart';
import 'package:noa/features/avatar/providers/my_player_npcs_provider.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/shadow/models/shadow_npc.dart';
import 'package:noa/features/shadow/services/shadow_repository.dart';
import 'package:noa/features/world/providers/home_settled_provider.dart';
import 'package:noa/features/world/providers/map_search_provider.dart';
import 'package:noa/services/game/game_async_coordinator.dart';
import 'package:noa/services/game/game_fcm_payload.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/realtime/realtime_connection_service.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:noa/widgets/subscription_limit_dialog.dart';
import 'package:noa/providers/quota_provider.dart';
import 'package:noa/core/utils/quota_api_error.dart';

final _log = Logger('ShadowNpcNotifier');

enum ShadowPhase {
  /// Nothing on screen.
  none,

  /// The question and its four answers are open.
  asked,

  /// An answer tapped; waiting for `shadow_answer_result`.
  answering,

  /// Answered wrong: it says the right answer and fades (its NPC is gone).
  vanished,

  /// Answered: its picture is still being drawn (the shadow shape shows).
  revealing,

  /// Picture shown; the name box is open.
  naming,

  /// Name sent; waiting for `shadow_name_result`.
  savingName,

  /// Named and freed: it says its first words.
  freed,
}

/// Codes from the shadow handoff, grouped by what the screen does.
const _goneCodes = {'vanished', 'shadow_not_found'};
// bad_option: the answers on screen are not this shadow's any more.
const _rereadCodes = {
  'already_answered',
  'already_freed',
  'wrong_step',
  'bad_option',
};
const _unavailableCodes = {
  'answer_unavailable',
  'moderation_unavailable',
  'job_failed',
};

/// Shadow NPC: a multiple-choice trivia question (four answers, shuffled),
/// told in the shared NPC talk overlay with no voice while it is a shadow.
/// The right answer frees it (growth points); its picture is revealed and
/// the player names it; then it stands on the map where they answered. A
/// wrong answer: it says the right one and fades, and its NPC is gone. One
/// shadow at a time; the server sends at most two a day.
class ShadowNpcNotifier extends Notifier<ShadowPhase> {
  ShadowNpc? _shadow;
  String? _error;
  bool _busy = false;

  /// The answer tapped, lit while the server checks it.
  int? _picked;

  /// Once judged: the right answer's index, green, with a wrong pick red
  /// (-1: wrong and the right one not known).
  int? _correct;

  /// How long the green / red verdict stays, as in the NPC challenge and
  /// PvP quiz.
  static const _verdictHold = Duration(seconds: 2);

  /// Shadows already shown this run, so a launch / resume check does not
  /// open the same one again after the player closed it.
  final Set<String> _shownIds = {};

  static const _talkPrefix = 'shadow:';
  static const _nameHint = 'Give it a name…';

  /// The server's limit (refused before the shadow sees it).
  static const _maxName = 24;

  @override
  ShadowPhase build() {
    // A missed `shadow_npc` push: look once the socket is up (launch) and on
    // every reconnect. `container.listen`, not `ref.listen`: the realtime
    // service reads the message router, which reads this notifier.
    final socketSub = ref.container.listen<bool>(
      realtimeConnectionServiceProvider.select((s) => s.isConnected),
      (previous, connected) {
        if (connected && previous != true) {
          unawaited(checkMissed());
        }
      },
    );
    ref.onDispose(socketSub.close);
    // One overlay at a time: a shadow held back by another one opens when
    // the screen is free again.
    final freeSub = ref.container.listen<ActiveOverlayKind>(
      activeOverlayKindProvider,
      (previous, kind) {
        if (kind == ActiveOverlayKind.none &&
            previous != ActiveOverlayKind.none) {
          unawaited(checkMissed());
        }
      },
    );
    ref.onDispose(freeSub.close);
    // A launch check held back while Home was still drawing runs once it
    // has settled.
    final settledSub = ref.container.listen<bool>(homeSettledProvider, (
      previous,
      settled,
    ) {
      if (settled && previous != true) {
        unawaited(checkMissed());
      }
    });
    ref.onDispose(settledSub.close);
    if (socketSub.read()) {
      unawaited(Future<void>.microtask(checkMissed));
    }
    return ShadowPhase.none;
  }

  ShadowRepository get _repo => ref.read(shadowRepositoryProvider);

  /// Launch / resume / reconnect: open a waiting shadow the player has not
  /// seen this run.
  Future<void> checkMissed() async {
    if (!AuthSessionStore.isLoggedIn) {
      return;
    }
    // Game features off: no shadows (and no read for one).
    if (!ref.container.read(appStateManagerProvider).gameMode) {
      return;
    }
    // A reveal on screen waiting for its picture: a `shadow_picture_ready`
    // missed while away is caught up here (resume / reconnect).
    final revealing = state == ShadowPhase.revealing ? _shadow : null;
    if (revealing == null && (!_screenFree() || !_homeSettled())) {
      return;
    }
    final shadow = await _read();
    if (!ref.mounted) {
      return;
    }
    if (revealing != null) {
      if (shadow != null &&
          shadow.shadowId == revealing.shadowId &&
          shadow.picture?.isSettled == true &&
          state == ShadowPhase.revealing &&
          _isOnScreen(revealing)) {
        _shadow = shadow;
        ref.invalidate(myPlayerNpcsProvider);
        _toNaming();
      }
      return;
    }
    // Re-checked after the read: an advice ask may have opened meanwhile.
    if (!_screenFree()) {
      return;
    }
    if (shadow != null && !_shownIds.contains(shadow.shadowId)) {
      _show(shadow);
    }
  }

  /// Nothing else on screen: an unasked-for open never covers another
  /// overlay (it waits for [activeOverlayKindProvider] to clear).
  bool _screenFree() =>
      ref.container.read(activeOverlayKindProvider) == ActiveOverlayKind.none;

  /// At launch an unasked-for open waits for Home to draw, so it does not
  /// take the avatar slot while the map is still coming in.
  bool _homeSettled() => ref.container.read(homeSettledProvider);

  /// Push tap on `shadow_npc`, or the "??" tile in My NPCs.
  Future<void> openFromTap() async {
    final shadow = await _read();
    if (!ref.mounted) {
      return;
    }
    if (shadow == null) {
      LocalNotification.showInfo('That shadow has already gone.');
      return;
    }
    _show(shadow, force: true);
  }

  /// Visible `shadow_npc` in the foreground: the toast does the telling.
  void handleVisibleMessage(String type) {
    if (type == ShadowNpcFcmTypes.appeared) {
      ref.invalidate(myPlayerNpcsProvider);
    }
  }

  /// Silent `shadow_picture_ready`: the reveal can show it. With
  /// `generation_status: failed` (no picture after the redraw and the
  /// fallback) it goes straight to the name step on the shadow shape.
  void onPictureReady(Map<String, dynamic> flat) {
    final shadow = _shadow;
    if (shadow == null || flat['shadow_id']?.toString() != shadow.shadowId) {
      return;
    }
    final url = flat['image_url']?.toString().trim() ?? '';
    final failed =
        flat['generation_status']?.toString() == ShadowPicture.statusFailed;
    if (!failed && url.isEmpty) {
      return;
    }
    _shadow = shadow.withPicture(
      failed
          ? const ShadowPicture(generationStatus: ShadowPicture.statusFailed)
          : ShadowPicture(
              generationStatus: ShadowPicture.statusReady,
              imageUrl: url,
            ),
      npcId: flat['npc_id']?.toString(),
    );
    ref.invalidate(myPlayerNpcsProvider);
    if (state == ShadowPhase.revealing) {
      _toNaming();
    }
  }

  /// Tap on `shadow_npc_appeared`: fly the map to the NPC and let it say
  /// its thank-you line.
  void openAppeared(Map<String, dynamic> flat) {
    final lat = _double(flat['lat']);
    final lng = _double(flat['long']);
    final npcId = flat['npc_id']?.toString().trim() ?? '';
    final name = flat['name']?.toString().trim() ?? '';
    if (lat == null || lng == null || npcId.isEmpty) {
      _log.warning('shadow_npc_appeared tap without npc_id / lat / long');
      return;
    }
    ref
        .read(mapNavigateProvider.notifier)
        .navigateTo(
          MapNavPoint(
            lat,
            lng,
            npcPin: MapNavNpcPin(
              npcId: npcId,
              name: name,
              imageUrl: flat['image_url']?.toString(),
            ),
          ),
        );
    final thanks = flat['thank_you']?.toString().trim() ?? '';
    if (thanks.isNotEmpty) {
      LocalNotification.showSuccess(
        name.isEmpty ? thanks : '$name: $thanks',
        duration: const Duration(seconds: 6),
      );
    }
  }

  // ── steps ────────────────────────────────────────────────────────────────

  /// The player tapped the answer at [index]: sent by its position ("0"–"3"),
  /// which the server accepts as well as the text.
  Future<bool> _answer(int index) async {
    final shadow = _shadow;
    if (shadow == null ||
        state != ShadowPhase.asked ||
        _busy ||
        index < 0 ||
        index >= shadow.options.length) {
      return false;
    }
    _busy = true;
    _error = null;
    _picked = index;
    state = ShadowPhase.answering;
    _render();
    // The pin goes where they answered: send a fresh fix.
    final fix = await Location.precisePosition(
      maxAge: LocationConstants.npcCreateFixMaxAge,
      maxAccuracyMeters: LocationConstants.npcCreateFixMaxAccuracyMeters,
    );
    final result = await _runJob(
      expected: ShadowNpcFcmTypes.answerResult,
      back: ShadowPhase.asked,
      post: () => _repo.answer(
        shadowId: shadow.shadowId,
        answer: '$index',
        lat: fix?.latitude,
        long: fix?.longitude,
      ),
    );
    if (!ref.mounted) {
      return false;
    }
    if (result == null) {
      _busy = false;
      _picked = null;
      _render();
      return false;
    }
    final answered = ShadowNpc.fromJson(result['shadow']);
    if (answered == null) {
      _busy = false;
      _picked = null;
      _failBack(ShadowPhase.asked, null);
      _render();
      return false;
    }
    ref.invalidate(myPlayerNpcsProvider);
    // The verdict on the question first (still busy: X can't skip it).
    _correct = _judged(shadow, answered, index);
    _render();
    await Future<void>.delayed(_verdictHold);
    _busy = false;
    if (!ref.mounted || _shadow?.shadowId != shadow.shadowId) {
      return false;
    }
    _shadow = answered;
    _picked = null;
    _correct = null;
    if (answered.isVanished) {
      _openVanished(answered);
    } else {
      _openAnswered(answered);
    }
    return true;
  }

  /// The right answer's place among [asked]'s options. Not found: the pick
  /// itself when it was right, else -1 (only the pick turns red).
  static int _judged(ShadowNpc asked, ShadowNpc answered, int picked) {
    final right = answered.correctOption?.trim() ?? '';
    if (right.isNotEmpty) {
      final i = asked.options.indexWhere((o) => o.trim() == right);
      if (i >= 0) {
        return i;
      }
    }
    return answered.isVanished ? -1 : picked;
  }

  /// Answered wrong: its last line (the right answer, with the fact in its
  /// own words), then it is gone — "Got it" closes.
  void _openVanished(ShadowNpc shadow) {
    _log.info('shadow ${shadow.shadowId} answered wrong — vanished');
    state = ShadowPhase.vanished;
    ref.read(npcTalkProvider.notifier).open(_talk(shadow));
  }

  Future<bool> _name(String name) async {
    final shadow = _shadow;
    if (shadow == null || state != ShadowPhase.naming || _busy) {
      return false;
    }
    if (name.trim().length > _maxName) {
      _error = 'Keep the name under $_maxName characters.';
      _render();
      return false;
    }
    _busy = true;
    _error = null;
    state = ShadowPhase.savingName;
    _render();
    // Same rule as the answer: a fresh fix, which the server uses when the
    // answer went without one (else `no_location` on every retry).
    final fix = await Location.precisePosition(
      maxAge: LocationConstants.npcCreateFixMaxAge,
      maxAccuracyMeters: LocationConstants.npcCreateFixMaxAccuracyMeters,
    );
    var result = await _runJob(
      expected: ShadowNpcFcmTypes.nameResult,
      back: ShadowPhase.naming,
      post: () => _repo.name(
        shadowId: shadow.shadowId,
        name: name,
        lat: fix?.latitude,
        long: fix?.longitude,
      ),
    );
    if (result == null && ref.mounted && state == ShadowPhase.savingName) {
      // Refused with `naming`: a name is already being saved — wait for
      // that result instead of spinning forever.
      result = await _runJob(
        expected: ShadowNpcFcmTypes.nameResult,
        back: ShadowPhase.naming,
      );
    }
    _busy = false;
    if (!ref.mounted) {
      return false;
    }
    final named = result == null ? null : ShadowNameResult.fromJson(result);
    if (named == null) {
      if (result != null) {
        _failBack(ShadowPhase.naming, null);
      }
      _render();
      return false;
    }
    _log.info('shadow ${shadow.shadowId} freed as ${named.npcId}');
    ref.invalidate(myPlayerNpcsProvider);
    state = ShadowPhase.freed;
    // Freed: no longer a shadow, so it speaks.
    ref
        .read(npcTalkProvider.notifier)
        .open(
          NpcTalk(
            id: _talkId(shadow),
            speaker: NpcTalkSpeaker(
              name: named.name ?? name,
              imageUrl: named.imageUrl ?? shadow.picture?.imageUrl,
              cacheKey: named.npcId,
              assetPath: _spriteFor(shadow),
            ),
            message:
                named.firstWords ??
                shadow.firstWords ??
                'Thank you for setting me free.',
            doneLabel: 'Got it',
          ),
        );
    return true;
  }

  Future<void> _skip() async {
    final shadow = _shadow;
    if (shadow == null || _busy) {
      return;
    }
    _busy = true;
    final result = await _runJob(
      expected: ShadowNpcFcmTypes.skipResult,
      back: state,
      post: () => _repo.skip(shadowId: shadow.shadowId),
    );
    _busy = false;
    if (!ref.mounted) {
      return;
    }
    if (result != null) {
      _closeGone();
    } else {
      _render();
    }
  }

  // ── screens ──────────────────────────────────────────────────────────────

  /// Opens [shadow] at its step: the question, or (already answered) the
  /// reveal / name step. [force] reopens one shown before this run.
  void _show(ShadowNpc shadow, {bool force = false}) {
    if (ref.read(encounterControllerProvider).status != EncounterStatus.idle) {
      _log.info('Shadow held — an encounter is open');
      return;
    }
    if (!force && _isOnScreen(shadow)) {
      return;
    }
    _shownIds.add(shadow.shadowId);
    _shadow = shadow;
    _error = null;
    _busy = false;
    _picked = null;
    _correct = null;
    if (shadow.isAwaitingName) {
      _openAnswered(shadow);
      return;
    }
    state = ShadowPhase.asked;
    ref.read(npcTalkProvider.notifier).open(_talk(shadow));
  }

  /// Answered: its line, then the picture (or the shadow shape until it is
  /// drawn), then the name box.
  void _openAnswered(ShadowNpc shadow) {
    state = shadow.picture?.isSettled == true
        ? ShadowPhase.naming
        : ShadowPhase.revealing;
    ref.read(npcTalkProvider.notifier).open(_talk(shadow));
  }

  void _toNaming() {
    state = ShadowPhase.naming;
    _render();
  }

  void _render() {
    final shadow = _shadow;
    if (shadow != null && _isOnScreen(shadow)) {
      ref.read(npcTalkProvider.notifier).update(_talk(shadow));
    }
  }

  NpcTalk _talk(ShadowNpc shadow) {
    final asking = state == ShadowPhase.asked || state == ShadowPhase.answering;
    final vanished = state == ShadowPhase.vanished;
    final picture = shadow.picture;
    final revealed = !asking && !vanished && (picture?.isReady ?? false);
    return NpcTalk(
      id: _talkId(shadow),
      // A shadow has no voice.
      speaks: false,
      speaker: NpcTalkSpeaker(
        // No title banner until it is drawn: encounter_name feeds the
        // backend's picture prompt, it is not a title for the player.
        name: revealed ? '??' : '',
        imageUrl: revealed ? picture!.imageUrl : null,
        cacheKey: revealed ? shadow.npcId : null,
        assetPath: _spriteFor(shadow),
      ),
      message: asking
          ? (shadow.question ?? '')
          : (shadow.npcText ??
                (vanished
                    ? (shadow.correctOption == null
                          ? 'Not quite. I fade back into the dark.'
                          : 'It was ${shadow.correctOption}. I fade back '
                                'into the dark.')
                    : 'I can feel my form taking shape.')),
      footer: switch (state) {
        ShadowPhase.revealing => 'Taking shape…',
        ShadowPhase.answering => _correct == null ? 'Checking…' : null,
        _ => asking ? _error : null,
      },
      // The four answers as the NPC challenge's quiz buttons: the tapped
      // one held while checked, then green / red.
      answers: asking
          ? NpcTalkAnswers(
              options: shadow.options,
              selectedIndex: _picked,
              correctIndex: _correct,
              onSelected: (i) => unawaited(_answer(i)),
            )
          : null,
      // Gone after a wrong answer: nothing to answer, it just ends.
      doneLabel: vanished ? 'Got it' : null,
      // No Skip button: on the question, the X is the
      // skip. Once answered, the X only closes and it waits as "??".
      onClose: asking ? () => unawaited(_skip()) : null,
      reply: switch (state) {
        ShadowPhase.naming || ShadowPhase.savingName => NpcTalkReply(
          hint: _nameHint,
          sending: state == ShadowPhase.savingName,
          error: _error,
          onSend: _name,
        ),
        _ => null,
      },
    );
  }

  bool _isOnScreen(ShadowNpc shadow) =>
      ref.read(npcTalkProvider).talk?.id == _talkId(shadow);

  void _closeGone() {
    final shadow = _shadow;
    if (shadow != null && _isOnScreen(shadow)) {
      ref.read(npcTalkProvider.notifier).dismiss();
    }
    _shadow = null;
    state = ShadowPhase.none;
    ref.invalidate(myPlayerNpcsProvider);
  }

  static String _talkId(ShadowNpc shadow) => '$_talkPrefix${shadow.shadowId}';

  static String _spriteFor(ShadowNpc shadow) =>
      waitingShadowAssetPath(shadow.shadowId);

  // ── jobs ─────────────────────────────────────────────────────────────────

  Future<ShadowNpc?> _read() async {
    try {
      return await _repo.fetchCurrent();
    } catch (e) {
      _log.fine('shadow/current failed: $e');
      return null;
    }
  }

  /// Posts a shadow job (when [post] is given) and waits for its result.
  /// Returns the flat result on `success: true`; on refusal applies the
  /// handoff's error table and returns null.
  Future<Map<String, dynamic>?> _runJob({
    required String expected,
    required ShadowPhase back,
    Future<GameEnqueueResponse> Function()? post,
  }) async {
    final coordinator = ref.read(gameAsyncCoordinatorProvider.notifier);
    final wait = coordinator.waitFor(expectedTypes: {expected});
    try {
      // No [post]: only wait for a result already on its way.
      final enqueue = post == null ? null : await post();
      if (enqueue != null && !enqueue.success) {
        coordinator.cancelPendingWait(wait);
        _applyRefusal(enqueue.code, enqueue.message, back);
        return null;
      }
      final flat = (await wait).flat;
      // A phone push carries `success` as text ("false").
      final ok = flat['success'];
      if (ok == false || ok?.toString().toLowerCase() == 'false') {
        _applyRefusal(
          flat['code']?.toString(),
          flat['message']?.toString(),
          back,
        );
        return null;
      }
      return flat;
    } on ApiException catch (e) {
      coordinator.cancelPendingWait(wait);
      _applyRefusal(
        isQuotaExceededApiError(e) ? quotaExceededErrorCode : e.errorCode,
        e.message,
        back,
      );
      return null;
    } catch (e) {
      coordinator.cancelPendingWait(wait);
      if (!ref.mounted) {
        return null;
      }
      _log.warning('shadow job $expected failed: $e');
      _failBack(
        back,
        isGameFcmWaitTimeout(e)
            ? 'The shadow is taking a while. Try again.'
            : null,
      );
      return null;
    }
  }

  void _applyRefusal(String? code, String? message, ShadowPhase back) {
    if (!ref.mounted) {
      return;
    }
    _log.info('shadow refused code=$code');
    // Day's limit used up (402 or the job's own check): the same popup as
    // every other quota refusal; the shadow stays for later.
    if (code == quotaExceededErrorCode) {
      ref.read(quotaNotifierProvider.notifier).markExceeded();
      unawaited(SubscriptionLimitPrompt.showIfNeeded(ref.read, force: true));
      _failBack(back, message);
      return;
    }
    if (code != null && _goneCodes.contains(code)) {
      LocalNotification.showInfo('That shadow has gone.');
      _closeGone();
      return;
    }
    if (code != null && _rereadCodes.contains(code)) {
      unawaited(openFromTap());
      return;
    }
    if (code == 'naming') {
      // A name is already being saved; [_name] waits for its result.
      state = ShadowPhase.savingName;
      return;
    }
    if (code == 'no_location') {
      _failBack(back, 'Turn on location so it can stand where you are.');
      return;
    }
    if (code != null && _unavailableCodes.contains(code)) {
      _failBack(back, 'Try again in a moment.');
      return;
    }
    // bad_name, content_not_allowed: keep the box so they can try again.
    _failBack(back, message);
  }

  void _failBack(ShadowPhase phase, String? message) {
    state = phase;
    _error = (message == null || message.trim().isEmpty)
        ? 'Something went wrong. Try again.'
        : message.trim();
  }

  static double? _double(Object? v) {
    if (v is num) {
      return v.toDouble();
    }
    return double.tryParse(v?.toString() ?? '');
  }
}

/// The shadow shape for [shadowId] (`assets/images/shadow/shadow_<i>.png`):
/// the same one on its screen, its "??" tile and its pending map pin.
String waitingShadowAssetPath(String shadowId) =>
    'assets/images/shadow/shadow_${shadowShapeIndex(shadowId)}.png';

/// Number of bundled shapes (`assets/images/shadow/shadow_0..2.png`).
const int _shadowShapeCount = 3;

/// Which shape [shadowId] shows. Code-unit sum, not `hashCode`: stable
/// across app runs, so the map pin, the tile and the talk always match.
int shadowShapeIndex(String shadowId) =>
    shadowId.codeUnits.fold<int>(0, (a, b) => a + b) % _shadowShapeCount;

final shadowNpcProvider = NotifierProvider<ShadowNpcNotifier, ShadowPhase>(
  ShadowNpcNotifier.new,
);
