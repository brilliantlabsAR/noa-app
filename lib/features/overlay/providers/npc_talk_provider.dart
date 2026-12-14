import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/utils/on_device_ai_capability.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/overlay/providers/overlay_speech_mute_provider.dart';
import 'package:noa/providers/voice_overlay_session_owner.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:noa/services/voice/voice_interaction_coordinator.dart';
import 'package:noa/services/voice/voice_session_owner.dart';

final _log = Logger('NpcTalk');

/// Who is talking: name and picture (none for Noa itself). [imageUrl] is
/// signed, so [cacheKey] (e.g. the NPC id) keys the cached bytes; a bundled
/// [assetPath] (a shadow still a shadow) is drawn when there is no URL.
class NpcTalkSpeaker {
  const NpcTalkSpeaker({
    required this.name,
    this.imageUrl,
    this.cacheKey,
    this.assetPath,
  });

  final String name;
  final String? imageUrl;
  final String? cacheKey;
  final String? assetPath;
}

/// A button in an NPC talk (Add friend, See on map, Skip, Approve).
/// [onTapWithReply] gets what is in the reply box (e.g. an edited question).
class NpcTalkAction {
  const NpcTalkAction({
    required this.label,
    this.onTap,
    this.onTapWithReply,
    this.primary = false,
  }) : assert(onTap != null || onTapWithReply != null);

  final String label;
  final void Function()? onTap;
  final void Function(String replyText)? onTapWithReply;
  final bool primary;
}

/// A player the NPC introduces: picture, name (tap = their card) and actions.
class NpcTalkContact {
  const NpcTalkContact({
    required this.name,
    this.avatarUrl,
    this.avatarCacheKey,
    this.onTap,
    this.actions = const [],
  });

  final String name;
  final String? avatarUrl;

  /// Stable key for [avatarUrl]'s bytes (signed links change hourly).
  final String? avatarCacheKey;
  final void Function()? onTap;
  final List<NpcTalkAction> actions;
}

/// The player's typed reply in the overlay's input bar, and what was said
/// either way. [onSend] answers true once sent (the box then clears); a
/// refusal keeps the text so it can be edited.
class NpcTalkReply {
  const NpcTalkReply({
    required this.hint,
    required this.onSend,
    this.canSend = true,
    this.sending = false,
    this.sent,
    this.received,
    this.error,
    this.initialText,
    this.note,
    this.sentFirst = false,
  });

  /// The player wrote first: [sent] shows above [received] (oldest on top).
  final bool sentFirst;

  final String hint;

  /// A muted line under what was said (e.g. "One message each way."), so a
  /// box that is gone after sending does not read as broken.
  final String? note;

  /// Put in the box when the talk opens (e.g. the question to edit).
  final String? initialText;
  final Future<bool> Function(String text) onSend;
  final bool canSend;
  final bool sending;

  /// What the player already sent.
  final String? sent;

  /// What the other side sent (shown, never read aloud).
  final String? received;
  final String? error;
}

/// An earlier page above the talk (a past daily chapter), shown as plain
/// text: scroll up to reread, like old Story Mode's transcript.
class NpcTalkEarlier {
  const NpcTalkEarlier({
    required this.title,
    required this.text,
    this.header,
    this.footer,
  });

  final String title;
  final String text;

  /// A muted line above the page (e.g. "Chapter 1 · 2026-11-06").
  final String? header;
  final String? footer;
}

/// Answers to pick from under the bubble (a shadow's trivia), drawn with
/// the quiz buttons the NPC challenge and PvP quiz use: once judged, the right
/// one turns green and a wrong pick red.
class NpcTalkAnswers {
  const NpcTalkAnswers({
    required this.options,
    required this.onSelected,
    this.selectedIndex,
    this.correctIndex,
  });

  final List<String> options;
  final ValueChanged<int> onSelected;

  /// The tapped answer; taps are off while it is set.
  final int? selectedIndex;

  /// Set once judged (-1: wrong, the right one not known).
  final int? correctIndex;
}

/// One message in a [NpcTalkThread]: a reply under a post, or a DM.
class NpcTalkThreadEntry {
  const NpcTalkThreadEntry({
    required this.id,
    required this.name,
    required this.text,
    this.mine = false,
    this.avatarUrl,
    this.avatarCacheKey,
    this.avatarAsset,
    this.maxLines,
    this.caption,
    this.onMenu,
    this.onTap,
    this.onAuthorTap,
    this.unread = false,
  });

  /// Tap on the face or name: that person's profile card.
  final VoidCallback? onAuthorTap;

  final String id;
  final String name;

  /// A dot before the caption (a chat with unread messages).
  final bool unread;
  final String text;

  /// The player's own: right, in the blue answer bubble.
  final bool mine;
  final String? avatarUrl;
  final String? avatarCacheKey;

  /// Drawn when there is no [avatarUrl] (an embryo not hatched yet).
  final String? avatarAsset;

  /// Cut to this many lines with "…" (a list row whose full text opens on
  /// tap); null shows all of it. Screen readers always get the full text.
  final int? maxLines;

  /// A muted line under it ("5m", "Seen").
  final String? caption;

  /// Long-press: report, delete, block. Gets the overlay's context and
  /// where the finger is (to place the menu).
  final void Function(BuildContext context, Offset at)? onMenu;

  /// Tap (a chat in the chats list opens it).
  final VoidCallback? onTap;
}

/// Messages under the talk, oldest at the top, like a chat (a post's
/// replies, a DM chat). The view opens at the newest; scrolling to the top
/// asks for [onLoadEarlier] while [hasEarlier].
class NpcTalkThread {
  const NpcTalkThread({
    this.entries = const [],
    this.hasEarlier = false,
    this.loading = false,
    this.onLoadEarlier,
    this.emptyText,
    this.onMessageMenu,
    this.onSpeakerTap,
  });

  /// Tap on the speaker's name tag: their profile card.
  final VoidCallback? onSpeakerTap;

  /// Oldest first.
  final List<NpcTalkThreadEntry> entries;
  final bool hasEarlier;

  /// The first page is still loading.
  final bool loading;
  final VoidCallback? onLoadEarlier;

  /// Shown when there are no entries ("No replies yet").
  final String? emptyText;

  /// ⋯ beside the speaker's name (the post itself: report, delete).
  final void Function(BuildContext context, Offset at)? onMessageMenu;
}

/// One thing an NPC tells the player in the shared overlay: a [message]
/// bubble, optional [points] under it, an optional [footer] line, and
/// optionally a [contact] to act on and a [reply] box.
class NpcTalk {
  const NpcTalk({
    required this.speaker,
    required this.message,
    this.id,
    this.points = const [],
    this.header,
    this.footer,
    this.speaks = true,
    this.contact,
    this.reply,
    this.actions = const [],
    this.onClose,
    this.doneLabel,
    this.pictureUrl,
    this.pictureCacheKey,
    this.lineFade = false,
    this.earlier = const [],
    this.answers,
    this.thread,
    this.mirrorOnHalo = true,
  });

  /// Show the speaker's card on Halo while the talk is open. Off for talks
  /// the player is only reading or typing in on the phone (Posts & Chat), so
  /// the glass stays free.
  final bool mirrorOnHalo;

  /// Messages under the bubble (a post's replies, a DM chat). With an empty
  /// [message] only the thread shows (a DM chat has no opening line).
  final NpcTalkThread? thread;

  /// Answers to pick from (quiz buttons), above [actions].
  final NpcTalkAnswers? answers;

  final NpcTalkSpeaker speaker;
  final String message;

  /// What the talk is about (e.g. a connection id), so its owner can tell
  /// whether it is still the one on screen.
  final String? id;
  final List<String> points;

  /// A muted line above everything (a chapter's "Chapter 2 · date"), so
  /// each page reads as one group under its own heading.
  final String? header;
  final String? footer;
  final NpcTalkContact? contact;
  final NpcTalkReply? reply;

  /// Buttons under the bubble (e.g. a shadow's Skip).
  final List<NpcTalkAction> actions;

  /// A picture above the bubble (the daily chapter's scene), signed; its
  /// bytes are kept under [pictureCacheKey].
  /// The player closed it with the header X (not called when the app
  /// closes it, e.g. after a sent reply): the X is the "no" (no Skip /
  /// Don't ask buttons; send = yes, X = no).
  final VoidCallback? onClose;

  /// A talk with nothing to answer ends on this button (e.g. "Got it"), so
  /// the moment closes properly instead of only on the X. Closes like the
  /// app does: [onClose] is not called.
  final String? doneLabel;

  final String? pictureUrl;
  final String? pictureCacheKey;

  /// Long text read out: fades in line by line (Story Mode's reading)
  /// instead of the typewriter.
  final bool lineFade;

  /// Earlier pages above this one, oldest first (the view opens at the
  /// newest, at the bottom).
  final List<NpcTalkEarlier> earlier;

  /// Read aloud (on-device TTS, unless muted). A shadow that is still a
  /// shadow never speaks.
  final bool speaks;

  String get spokenText => [message, ...points].join('\n');
}

class NpcTalkState {
  const NpcTalkState({this.talk, this.tick = 0, this.speaking = false});

  final NpcTalk? talk;

  /// Bumps on every [NpcTalkNotifier.open], so the overlay re-types.
  final int tick;

  /// The lines are being read aloud right now.
  final bool speaking;

  bool get isActive => talk != null;
}

/// An NPC talking to the player in [UniversalInteractionOverlay]: the same
/// bubble, typing and header close / mute as every other NPC conversation.
/// Voice is bounded: it speaks only when TTS is resident, and every wait
/// is capped, so [NpcTalkState.speaking] always returns to false.
class NpcTalkNotifier extends Notifier<NpcTalkState> {
  static const Duration _speakStartCap = Duration(seconds: 15);
  static const Duration _speakGrace = Duration(seconds: 10);

  /// Longest a talk waits for TTS still loading when it opens (a push
  /// tapped from a killed app). A warm launch has it resident ~5–10 s after
  /// start; past this the talk stays text — never feels stuck. Same bound
  /// Story used.
  static const Duration _voiceLoadWait = Duration(seconds: 10);
  static const Duration _voiceLoadPoll = Duration(milliseconds: 200);

  int _generation = 0;
  TtsSpeechHandle? _handle;

  @override
  NpcTalkState build() {
    ref.listen<bool>(overlaySpeechMuteProvider, (_, muted) {
      if (muted) {
        _stopVoice();
      }
    });
    ref.onDispose(() {
      _generation++;
      final handle = _handle;
      _handle = null;
      if (handle != null) {
        unawaited(handle.cancel());
      }
    });
    return const NpcTalkState();
  }

  void open(NpcTalk talk) {
    _stopVoice();
    state = NpcTalkState(talk: talk, tick: state.tick + 1);
    if (talk.speaks) {
      unawaited(_speak(talk));
    }
  }

  /// Replaces what is shown for the talk on screen (a reply sent, a profile
  /// picture loaded) without typing or speaking it again. Ignored when that
  /// talk is no longer open.
  void update(NpcTalk talk) {
    final current = state.talk;
    if (current == null || current.id != talk.id) {
      return;
    }
    state = NpcTalkState(
      talk: talk,
      tick: state.tick,
      speaking: state.speaking,
    );
  }

  /// Header X: the player's "no" ([NpcTalk.onClose]), then closes.
  void closeByPlayer() {
    final onClose = state.talk?.onClose;
    dismiss();
    onClose?.call();
  }

  void dismiss() {
    _stopVoice();
    if (state.isActive) {
      state = NpcTalkState(tick: state.tick);
    }
  }

  Future<void> _speak(NpcTalk talk) async {
    final gen = ++_generation;
    if (!_ttsPlayable && !await _awaitVoice(gen)) {
      _log.info('[NpcTalk] not read aloud — TTS not playable or muted');
      return;
    }
    if (gen != _generation || !ref.mounted) {
      return;
    }
    // `ref.container`: both depend on this provider (through the active
    // overlay kind), and Riverpod 3 rejects a plain read of a dependent.
    if (ref.container.read(voiceOverlaySessionOwnerProvider) !=
        VoiceSessionOwner.npcTalk) {
      return;
    }
    // Hold the voice surface first, so the overlay's own owner sync is a
    // no-op rather than a preempt that cuts the readout off.
    ref.container
        .read(voiceInteractionCoordinatorProvider.notifier)
        .syncToDesiredOwner(VoiceSessionOwner.npcTalk);
    final text = talk.spokenText;
    final spokenLength = InteractionConstants.estimateTtsSyncWindowForLength(
      text.length,
    );
    TtsSpeechHandle? handle;
    final starting = ref.read(ttsAudioServiceProvider.notifier).speak(text);
    try {
      handle = await starting.timeout(_speakStartCap);
      if (gen != _generation) {
        unawaited(handle.cancel());
        return;
      }
      _handle = handle;
      state = NpcTalkState(talk: state.talk, tick: state.tick, speaking: true);
      // Cap for a stream that never ends; speech ran slower than the
      // typewriter estimate with NeuTTS, so allow twice it.
      await handle.done.timeout(spokenLength * 2 + _speakGrace);
    } on TimeoutException {
      _log.warning('[NpcTalk] readout timed out (${text.length} chars)');
      if (handle != null) {
        unawaited(handle.cancel());
      } else {
        // The start missed its cap: stop it when it does start, so it never
        // plays over whatever came next.
        unawaited(
          starting.then((late) => late.cancel()).catchError((Object _) {}),
        );
      }
    } catch (e) {
      _log.fine('[NpcTalk] readout failed: $e');
    } finally {
      if (gen == _generation) {
        _handle = null;
        if (state.speaking) {
          state = NpcTalkState(talk: state.talk, tick: state.tick);
        }
      }
    }
  }

  /// Whether [talk] will be read aloud now (the overlay types it in step
  /// with the voice instead of fading it in).
  bool willSpeak(NpcTalk talk) => talk.speaks && _ttsPlayable;

  /// Waits (bounded) for TTS to become playable. False right away when it
  /// cannot come (muted, no on-device speech, load failed); false when the
  /// wait ran out or the talk changed (closed, muted, another opened).
  Future<bool> _awaitVoice(int gen) async {
    if (!_voiceMayLoad) {
      return false;
    }
    final watch = Stopwatch()..start();
    while (watch.elapsed < _voiceLoadWait) {
      await Future<void>.delayed(_voiceLoadPoll);
      if (gen != _generation || !ref.mounted || !_voiceMayLoad) {
        return false;
      }
      if (_ttsPlayable) {
        _log.info('[NpcTalk] TTS ready after ${watch.elapsedMilliseconds} ms');
        return true;
      }
    }
    _log.info(
      '[NpcTalk] TTS not ready after ${_voiceLoadWait.inSeconds} s — text only',
    );
    return false;
  }

  bool get _voiceMayLoad {
    if (!VasCapability.isOnDeviceSpeechSupported() &&
        !_androidSpeechProbePending) {
      return false;
    }
    if (ref.read(overlaySpeechMuteProvider)) {
      return false;
    }
    return !(ref.read(modelRegistryProvider)[ModelId.tts]?.hasError ?? false);
  }

  /// Android reports no on-device speech until its hardware probe answers
  /// (up to ~8 s after launch): keep waiting until it says.
  static bool get _androidSpeechProbePending =>
      Platform.isAndroid &&
      VasCapability.isPlatformSupported() &&
      VasCapability.modeOverride != VasModeOverride.hybridListening &&
      OnDeviceAiCapability.speechHardwareSupported == null &&
      !OnDeviceAiCapability.lastProbeNetworkUnreachable;

  /// TTS can speak now: on-device speech, model resident, unmuted.
  bool get _ttsPlayable {
    if (!VasCapability.isOnDeviceSpeechSupported()) {
      return false;
    }
    if (ref.read(overlaySpeechMuteProvider)) {
      return false;
    }
    return ref.read(modelRegistryProvider)[ModelId.tts]?.isReady ?? false;
  }

  void _stopVoice() {
    _generation++;
    final handle = _handle;
    _handle = null;
    if (handle != null) {
      unawaited(handle.cancel());
    }
    if (state.speaking) {
      state = NpcTalkState(talk: state.talk, tick: state.tick);
    }
  }
}

final npcTalkProvider = NotifierProvider<NpcTalkNotifier, NpcTalkState>(
  NpcTalkNotifier.new,
);

/// The open talk shows a speaker picture in the avatar slot. False (Noa
/// speaking, no picture): the player's own avatar stays on the map.
final npcTalkHasPortraitProvider = Provider<bool>((ref) {
  return ref.watch(
    npcTalkProvider.select((s) {
      final speaker = s.talk?.speaker;
      return (speaker?.imageUrl?.trim().isNotEmpty ?? false) ||
          (speaker?.assetPath?.trim().isNotEmpty ?? false);
    }),
  );
});
