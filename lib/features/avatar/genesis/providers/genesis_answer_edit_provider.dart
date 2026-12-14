import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/services/genesis/genesis_service.dart';

final _log = Logger('GenesisAnswerEdit');

/// True while the player is changing answers after a refused hatch.
final genesisAnswerEditProvider =
    NotifierProvider<GenesisAnswerEditNotifier, bool>(
      GenesisAnswerEditNotifier.new,
    );

/// After `genesis_hatch_failed` with `reason: character_refused`: the same
/// answers would be refused again, so each answer the server offers for a
/// change (form and look) is asked again in the NPC talk overlay with the
/// old answer in the box. A changed answer is sent for its step (the row
/// stays `ready_to_hatch`); an unchanged one is not sent. After the last,
/// step 4 starts the hatch with the newest answers.
///
/// X on any question stops; what was already changed stays changed, and the
/// guide still offers "Change answers".
class GenesisAnswerEditNotifier extends Notifier<bool> {
  static const String _talkId = 'genesis-answer-edit';

  int _gen = 0;
  List<GenesisAnswer> _queue = const [];
  int _index = 0;

  /// The narrator's reaction to the last change, said before the next one.
  String? _narration;
  bool _sending = false;
  String? _error;
  int? _hatchInboxId;
  VoidCallback? _onHatchStarted;

  /// Some answer was changed this time: a hatch with none changed would be
  /// refused again.
  bool _changedAny = false;

  @override
  bool build() {
    // Another talk took the overlay (a shadow, a connection) or it was
    // closed by the app: this edit is over, so "Change answers" works again.
    ref.listen<String?>(npcTalkProvider.select((s) => s.talk?.id), (
      previous,
      next,
    ) {
      if (state && previous == _talkId && next != _talkId) {
        _stop();
      }
    });
    return false;
  }

  /// Loads the answers (step 0) and asks [editSteps] again. [hatchInboxId]
  /// is the failure's inbox row, acked by the hatch POST; [onHatchStarted]
  /// runs once the hatch is under way again.
  Future<void> start({
    required List<int> editSteps,
    required VoidCallback onHatchStarted,
    int? hatchInboxId,
  }) async {
    if (state) {
      return;
    }
    final gen = ++_gen;
    state = true;
    _queue = const [];
    _index = 0;
    _narration = null;
    _sending = false;
    _error = null;
    _changedAny = false;
    _hatchInboxId = hatchInboxId;
    _onHatchStarted = onHatchStarted;
    _openNotice('Getting your answers…');

    final GenesisV3InteractResponse parsed;
    try {
      parsed = await ref
          .read(genesisServiceProvider)
          .interact(onboardingStep: 0);
    } catch (e) {
      _log.warning('answers load failed: $e');
      if (_isCurrent(gen)) {
        _openNotice(
          "Couldn't load your answers. Close this and tap Change answers "
          'to try again.',
          done: true,
        );
      }
      return;
    }
    if (!_isCurrent(gen)) {
      return;
    }
    if (GenesisV3State.fromString(parsed.state) !=
        GenesisV3State.readyToHatch) {
      // Hatched meanwhile (a retry got through), or not at the hatch at
      // all: nothing to change here; the hatch / questionnaire flows own it.
      _log.info('answers load: state ${parsed.state}, nothing to edit');
      _finish();
      return;
    }
    final wanted = editSteps.toSet();
    _queue = [
      for (final a in parsed.answers)
        if (wanted.contains(a.step) && a.question.isNotEmpty) a,
    ];
    if (_queue.isEmpty) {
      _log.warning('answers load: none to edit (got ${parsed.answers.length})');
      _openNotice(
        "Couldn't load your answers. Close this and tap Change answers to "
        'try again.',
        done: true,
      );
      return;
    }
    _openQuestion();
  }

  bool _isCurrent(int gen) => ref.mounted && state && gen == _gen;

  void _openNotice(String message, {bool done = false}) {
    ref
        .read(npcTalkProvider.notifier)
        .open(
          NpcTalk(
            id: _talkId,
            speaker: const NpcTalkSpeaker(name: 'Noa'),
            message: message,
            speaks: false,
            doneLabel: done ? 'Close' : null,
            onClose: _stop,
          ),
        );
    if (done) {
      // Closed by its button (not the X): the edit is over either way.
      state = false;
    }
  }

  GenesisAnswer get _current => _queue[_index];

  NpcTalk _questionTalk() {
    final a = _current;
    final narration = _narration?.trim() ?? '';
    final count = _queue.length > 1
        ? ' · ${_index + 1} of ${_queue.length}'
        : '';
    return NpcTalk(
      id: _talkId,
      speaker: const NpcTalkSpeaker(name: 'Noa'),
      header: a.stepName.isEmpty ? null : '${a.stepName}$count',
      message: narration.isEmpty ? a.question : '$narration\n\n${a.question}',
      onClose: _stop,
      reply: NpcTalkReply(
        hint: 'Describe it differently…',
        initialText: a.answer,
        note: 'Change it, or send it as it is to keep it.',
        sending: _sending,
        canSend: !_sending,
        error: _error,
        onSend: _send,
      ),
    );
  }

  void _openQuestion() {
    _sending = false;
    _error = null;
    ref.read(npcTalkProvider.notifier).open(_questionTalk());
  }

  void _refresh() {
    ref.read(npcTalkProvider.notifier).update(_questionTalk());
  }

  Future<bool> _send(String text) async {
    final gen = _gen;
    if (!state || _sending || _index >= _queue.length) {
      return false;
    }
    final answer = text.trim();
    if (answer.isEmpty) {
      return false;
    }
    final asked = _current;
    if (answer == asked.answer) {
      // Kept as it is: nothing to send (the server would treat it as a
      // resume anyway).
      _narration = null;
      _next(gen);
      return true;
    }
    _sending = true;
    _error = null;
    _refresh();
    try {
      final parsed = await ref
          .read(genesisServiceProvider)
          .interact(onboardingStep: asked.step, userResponse: answer);
      if (!_isCurrent(gen)) {
        return false;
      }
      _changedAny = true;
      _narration = parsed.systemResponse;
      _next(gen);
      return true;
    } catch (e) {
      _log.warning('answer ${asked.step} not saved: $e');
      if (!_isCurrent(gen)) {
        return false;
      }
      _sending = false;
      // 409: a hatch is running (an older retry); its result comes as a
      // push, so asking again later is the way out.
      _error = "Couldn't save that. Try again in a moment.";
      _refresh();
      return false;
    }
  }

  void _next(int gen) {
    if (!_isCurrent(gen)) {
      return;
    }
    _index++;
    if (_index < _queue.length) {
      _openQuestion();
      return;
    }
    if (!_changedAny) {
      _offerSameAnswers();
      return;
    }
    unawaited(_hatch(gen));
  }

  /// Every answer kept as it was: those exact answers were just turned
  /// down, so say so before spending another drawing on them.
  void _offerSameAnswers() {
    ref
        .read(npcTalkProvider.notifier)
        .open(
          NpcTalk(
            id: _talkId,
            speaker: const NpcTalkSpeaker(name: 'Noa'),
            message:
                "Those are the same answers that were turned down, so it "
                'will most likely happen again. Describe it a little '
                'differently?',
            speaks: false,
            onClose: _stop,
            actions: [
              NpcTalkAction(
                label: 'Change them',
                primary: true,
                onTap: () {
                  if (!state) {
                    return;
                  }
                  _index = 0;
                  _narration = null;
                  _openQuestion();
                },
              ),
              NpcTalkAction(
                label: 'Hatch anyway',
                onTap: () {
                  if (state) {
                    unawaited(_hatch(_gen));
                  }
                },
              ),
            ],
          ),
        );
  }

  /// Step 4: hatch with the newest answers (no answer sent: a plain retry
  /// that now draws from what was just changed).
  Future<void> _hatch(int gen) async {
    // Taken now: X while the POST is out still means a hatch is running,
    // and the guide must go back to waiting for it.
    final started = _onHatchStarted;
    _openNotice('Hatching your avatar with your new answers…');
    try {
      await ref
          .read(genesisServiceProvider)
          .retryHatch(inAppNotificationId: _hatchInboxId);
    } catch (e) {
      _log.warning('hatch after edit failed: $e');
      if (gen == _gen && ref.mounted) {
        _openNotice(
          "Couldn't start the hatch. Close this and tap Change answers to "
          'try again — your new answers are saved.',
          done: true,
        );
      }
      return;
    }
    if (!ref.mounted) {
      return;
    }
    if (gen == _gen) {
      _finish();
    }
    started?.call();
  }

  void _finish() {
    _gen++;
    state = false;
    _onHatchStarted = null;
    final talk = ref.read(npcTalkProvider).talk;
    if (talk?.id == _talkId) {
      ref.read(npcTalkProvider.notifier).dismiss();
    }
  }

  /// The X: stop editing. Changes already sent stay.
  void _stop() {
    if (!state) {
      return;
    }
    _log.info('answer edit closed at ${_index + 1}/${_queue.length}');
    _gen++;
    state = false;
    _onHatchStarted = null;
  }
}
