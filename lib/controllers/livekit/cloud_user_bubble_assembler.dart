import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit/cloud_user_bubble_merge.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/chat/models/chat_message.dart' as overlaychat;
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';

final _log = Logger('CloudUserBubbleAssembler');

/// Constructs metadata for user transcript chat messages.
Map<String, dynamic>? buildUserTranscriptMeta({
  required bool streaming,
  Map<String, dynamic>? base,
}) {
  final metadata = Map<String, dynamic>.from(base ?? const {});
  if (streaming) {
    metadata[ChatConstants.userTranscriptStreamingKey] = true;
  } else {
    metadata.remove(ChatConstants.userTranscriptStreamingKey);
  }
  // copyWith keeps old metadata on null — return a map when clearing Listening….
  if (!streaming) {
    return metadata;
  }
  return metadata.isEmpty ? null : metadata;
}

/// Encapsulates user chat bubble assembly, interim debouncing, and overlay upsert
/// for hybrid and cloud-only LiveKit voice/text turns.
class CloudUserBubbleAssembler {
  CloudUserBubbleAssembler({
    required this.ref,
    required this.getSessionId,
    required this.onAppendUserChunk,
    this.onResetAdapterTurn,
    this.onScheduleChatTypingTimeout,
  });

  final Ref ref;
  final String? Function() getSessionId;
  final void Function(String text) onAppendUserChunk;
  final void Function()? onResetAdapterTurn;
  final void Function()? onScheduleChatTypingTimeout;

  String? _openCloudUserMessageId;
  bool _cloudUserBubbleSealed = false;
  bool _forceNewCloudUserBubble = false;
  String _lastCommittedCloudUserText = '';
  String _pendingCloudUserTranscript = '';
  Timer? _cloudUserBubbleCommitTimer;

  bool get isSealed => _cloudUserBubbleSealed;
  String? get openMessageId => _openCloudUserMessageId;
  String get pendingTranscript => _pendingCloudUserTranscript;
  String get lastCommittedText => _lastCommittedCloudUserText;

  /// Pending or last-painted hybrid/cloud user STT for this turn.
  String get hybridCloudUserTranscript {
    final pending = _pendingCloudUserTranscript.trim();
    if (pending.isNotEmpty) {
      return pending;
    }
    return _lastCommittedCloudUserText.trim();
  }

  /// Ingests a new cumulative transcript update from UtteranceAssembler or LiveKit.
  void onStreamUpdate({
    required String cumulativeText,
    bool isFinal = false,
    bool newBubble = false,
  }) {
    final text = cumulativeText.trim();
    if (text.isEmpty) {
      return;
    }

    // Agent already took the turn — keep filling the same blue bubble.
    // Replacing pending with a later Soniox fragment is what cut long replies
    // down to a mid-sentence tail.
    if (_cloudUserBubbleSealed) {
      if (newBubble && VasCapability.realtimeAgentSession) {
        _addLateUserRow(text);
        return;
      }
      _pendingCloudUserTranscript = text;
      if (_openCloudUserMessageId == null) {
        return;
      }
      if (isFinal) {
        flushPending(reason: 'sealed-final');
        return;
      }
      scheduleCommit();
      return;
    }

    if (newBubble) {
      // Flush any pending join into the current bubble, then open a new row.
      _cloudUserBubbleCommitTimer?.cancel();
      if (_pendingCloudUserTranscript.trim().isNotEmpty) {
        flushPending(reason: 'join-gap');
      }
      _openCloudUserMessageId = null;
      _lastCommittedCloudUserText = '';
      _forceNewCloudUserBubble = true;
    }

    _pendingCloudUserTranscript = text;
    if (isFinal) {
      flushPending(reason: 'final');
      return;
    }
    scheduleCommit();
  }

  /// Realtime agents send the user's words once, after the agent already took
  /// the turn. Held until the reply ends, they would land below it.
  void _addLateUserRow(String text) {
    if (!ref.mounted) {
      return;
    }
    _cloudUserBubbleCommitTimer?.cancel();
    _cloudUserBubbleCommitTimer = null;
    _pendingCloudUserTranscript = '';
    _forceNewCloudUserBubble = false;
    final overlay = ref.read(chatOverlayNotifierProvider.notifier);
    final message = overlaychat.ChatMessage.user(
      content: text,
      sessionId: getSessionId(),
    );
    _openCloudUserMessageId = message.id;
    _lastCommittedCloudUserText = text;
    overlay.ensureSurfaceForLiveKitTurn();
    overlay.addLateUserMessage(message);
    onAppendUserChunk(text);
  }

  void scheduleCommit() {
    _cloudUserBubbleCommitTimer?.cancel();
    _cloudUserBubbleCommitTimer = Timer(
      LiveKitConfig.cloudUserBubbleCommitDelay,
      () => flushPending(reason: 'debounce'),
    );
  }

  void flushPending({required String reason}) {
    _cloudUserBubbleCommitTimer?.cancel();
    _cloudUserBubbleCommitTimer = null;
    final text = _pendingCloudUserTranscript.trim();
    if (text.isEmpty) {
      return;
    }
    // No open row and agent owns the turn — do not spawn a second blue bubble.
    if (_cloudUserBubbleSealed && _openCloudUserMessageId == null) {
      return;
    }
    if (kDebugMode) {
      _log.info('[LK_TRANSCRIPT] UI user bubble commit ($reason): "$text"');
    }
    // Do not re-arm Listening… after the user turn is sealed.
    final streamingPaint =
        !_cloudUserBubbleSealed &&
        reason != 'final' &&
        reason != 'sealed-final' &&
        reason != 'join-gap' &&
        reason != 'hybrid-commit' &&
        reason != 'unseal' &&
        !reason.startsWith('agent ');
    upsertOverlay(text, streaming: streamingPaint);
    if (!streamingPaint) {
      clearAllStreamingFlags();
    }
    onAppendUserChunk(text);
    _lastCommittedCloudUserText = text;
    if (!_cloudUserBubbleSealed) {
      _pendingCloudUserTranscript = '';
    }
  }

  /// Seals the user bubble when agent begins thinking or speaking.
  void closeBubble({required String reason}) {
    _cloudUserBubbleCommitTimer?.cancel();
    _cloudUserBubbleCommitTimer = null;
    _cloudUserBubbleSealed = true;
    clearAllStreamingFlags();
    _log.fine('[TRANSCRIPTION] Sealing cloud user bubble ($reason)');
  }

  /// Ready for the next user turn (agent returned to listening).
  void unsealBubble() {
    _cloudUserBubbleCommitTimer?.cancel();
    _cloudUserBubbleCommitTimer = null;
    final hadPending = _pendingCloudUserTranscript.trim().isNotEmpty;
    _cloudUserBubbleSealed = false;
    if (hadPending) {
      // Late fill for the turn that just ended — do not clear forceNew yet.
      _forceNewCloudUserBubble = false;
      flushPending(reason: 'unseal');
      _pendingCloudUserTranscript = '';
    }
    // Next listen always starts a new user row (never rewrite history).
    _openCloudUserMessageId = null;
    _lastCommittedCloudUserText = '';
    _forceNewCloudUserBubble = true;
    onResetAdapterTurn?.call();
  }

  /// Hybrid `commit_turn` sealed — flush UI bubble and reset assembler for next speech.
  void onHybridUserTurnCommitted() {
    _cloudUserBubbleCommitTimer?.cancel();
    _cloudUserBubbleCommitTimer = null;
    if (_pendingCloudUserTranscript.trim().isNotEmpty) {
      flushPending(reason: 'hybrid-commit');
    }
    // Drop Listening… as soon as commit_turn seals (like thinking → reply).
    _cloudUserBubbleSealed = true;
    clearAllStreamingFlags();
    _openCloudUserMessageId = null;
    _lastCommittedCloudUserText = '';
    _forceNewCloudUserBubble = true;
  }

  /// Barge-in: start a fresh user turn immediately.
  void resetForBargeIn() {
    _cloudUserBubbleCommitTimer?.cancel();
    _cloudUserBubbleCommitTimer = null;
    _openCloudUserMessageId = null;
    _cloudUserBubbleSealed = false;
    _forceNewCloudUserBubble = true;
    _lastCommittedCloudUserText = '';
    _pendingCloudUserTranscript = '';
    onResetAdapterTurn?.call();
  }

  /// Fresh conversing turn after Hey Noa — drop stale STT.
  void resetOnWake() {
    _cloudUserBubbleCommitTimer?.cancel();
    _cloudUserBubbleCommitTimer = null;
    _pendingCloudUserTranscript = '';
    _lastCommittedCloudUserText = '';
    _openCloudUserMessageId = null;
    _cloudUserBubbleSealed = false;
    _forceNewCloudUserBubble = false;
  }

  /// Clear all streaming/listening flags from user bubbles in the overlay.
  void clearAllStreamingFlags() {
    if (!ref.mounted) {
      return;
    }
    try {
      final overlay = ref.read(chatOverlayNotifierProvider.notifier);
      final messages = ref.read(chatOverlayNotifierProvider).messages;
      var changed = false;
      final updated = <overlaychat.ChatMessage>[];
      for (final message in messages) {
        if (message.isUser &&
            message.metadata?[ChatConstants.userTranscriptStreamingKey] ==
                true) {
          changed = true;
          updated.add(
            message.copyWith(
              metadata:
                  buildUserTranscriptMeta(
                    streaming: false,
                    base: message.metadata,
                  ) ??
                  <String, dynamic>{},
            ),
          );
        } else {
          updated.add(message);
        }
      }
      if (changed) {
        overlay.updateMessages(updated);
      }
    } catch (_) {}
  }

  /// Upserts or appends the user message bubble in the chat overlay.
  void upsertOverlay(String text, {bool streaming = true}) {
    if (!ref.mounted) {
      return;
    }
    try {
      final overlay = ref.read(chatOverlayNotifierProvider.notifier);
      final messages = ref.read(chatOverlayNotifierProvider).messages;
      final forceNew = _forceNewCloudUserBubble;
      if (forceNew) {
        _forceNewCloudUserBubble = false;
        _openCloudUserMessageId = null;
      }

      final sessionId = getSessionId();

      // Same open bubble — assembler cumulative is authoritative.
      final openId = _openCloudUserMessageId;
      if (!forceNew && openId != null) {
        final idx = messages.indexWhere((m) => m.id == openId);
        if (idx >= 0 && messages[idx].isUser) {
          final existing = messages[idx];
          final nextMeta = buildUserTranscriptMeta(
            streaming: streaming,
            base: existing.metadata,
          );
          final sameText = existing.content.trim() == text.trim();
          final sameStreaming =
              (existing.metadata?[ChatConstants.userTranscriptStreamingKey] ==
                  true) ==
              streaming;
          if (sameText && sameStreaming) {
            return;
          }
          final updated = List<overlaychat.ChatMessage>.from(messages);
          updated[idx] = existing.copyWith(
            content: text,
            sessionId: existing.sessionId ?? sessionId,
            metadata: nextMeta ?? (streaming ? null : <String, dynamic>{}),
          );
          overlay.updateMessages(updated);
          _lastCommittedCloudUserText = text;
          return;
        }
        _openCloudUserMessageId = null;
      }

      // Tail is still the user row (interim / before agent content) → grow it.
      // Skip when join-gap requested a fresh bubble after a real pause.
      if (!forceNew && messages.isNotEmpty && messages.last.isUser) {
        final last = messages.last;
        final nextMeta = buildUserTranscriptMeta(
          streaming: streaming,
          base: last.metadata,
        );
        final sameText = last.content.trim() == text.trim();
        final sameStreaming =
            (last.metadata?[ChatConstants.userTranscriptStreamingKey] ==
                true) ==
            streaming;
        if (sameText && sameStreaming) {
          return;
        }
        _openCloudUserMessageId = last.id;
        final updated = List<overlaychat.ChatMessage>.from(messages);
        updated[updated.length - 1] = last.copyWith(
          content: text,
          sessionId: last.sessionId ?? sessionId,
          metadata: nextMeta ?? (streaming ? null : <String, dynamic>{}),
        );
        overlay.updateMessages(updated);
        _lastCommittedCloudUserText = text;
        return;
      }

      // Agent already painted after the last user → usually a new turn.
      // Late Soniox may grow sealed row; forceNew/barge/post-commit start new bubble.
      if (!forceNew && messages.isNotEmpty) {
        var lastUserIdx = -1;
        for (var i = messages.length - 1; i >= 0; i--) {
          if (messages[i].isUser) {
            lastUserIdx = i;
            break;
          }
        }
        if (lastUserIdx >= 0) {
          final lastText = messages[lastUserIdx].content.trim();
          var agentFinalAfter = false;
          for (var i = lastUserIdx + 1; i < messages.length; i++) {
            final m = messages[i];
            if (!m.isUser &&
                m.isTyping != true &&
                m.content.trim().isNotEmpty) {
              agentFinalAfter = true;
              break;
            }
          }
          if (agentFinalAfter) {
            if (text.trim() == lastText) {
              return;
            }
            if (shouldGrowPriorUserBubbleAfterAgent(
              forceNew: forceNew,
              lastUserText: lastText,
              incomingText: text,
            )) {
              final updated = List<overlaychat.ChatMessage>.from(messages);
              updated[lastUserIdx] = messages[lastUserIdx].copyWith(
                content: text.trim(),
                sessionId: messages[lastUserIdx].sessionId ?? sessionId,
                metadata: buildUserTranscriptMeta(
                  streaming: streaming,
                  base: messages[lastUserIdx].metadata,
                ),
              );
              overlay.updateMessages(updated);
              _openCloudUserMessageId = messages[lastUserIdx].id;
              _lastCommittedCloudUserText = text.trim();
              return;
            }
            // Shorter prefix / unrelated text after agent reply: keep history.
            // Fall through to add a new user bubble when not sealed.
            if (lastText.startsWith(text.trim())) {
              return;
            }
          }
        }
      }

      if (_cloudUserBubbleSealed) {
        return;
      }

      overlay.ensureSurfaceForLiveKitTurn();
      overlay.onUserTurnStarted();
      final userMsg = overlaychat.ChatMessage.user(
        content: text,
        sessionId: sessionId,
      ).copyWith(metadata: buildUserTranscriptMeta(streaming: streaming));
      _openCloudUserMessageId = userMsg.id;
      overlay.addMessage(userMsg);

      if (!overlay.isChatListExpanded && !VasCapability.isSupported()) {
        overlay.setTyping(true);
        onScheduleChatTypingTimeout?.call();
      }
    } catch (e) {
      _log.fine('[TRANSCRIPTION] Cloud user overlay upsert failed: $e');
    }
  }

  void dispose() {
    _cloudUserBubbleCommitTimer?.cancel();
    _cloudUserBubbleCommitTimer = null;
    _pendingCloudUserTranscript = '';
    _openCloudUserMessageId = null;
    _cloudUserBubbleSealed = false;
    _forceNewCloudUserBubble = false;
    _lastCommittedCloudUserText = '';
  }
}
