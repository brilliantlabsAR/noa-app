part of 'package:noa/features/programs/simple/simple_program_executor.dart';

/// Speech text helpers, text to speech, speech to text and caption nodes.
extension on SimpleProgramExecutor {
  Map<String, dynamic> _normalizeNoaAiCloudResult(Map<String, dynamic> result) {
    final normalized = NodeResultMedia.unwrapCloudResult(
      result,
      extractTextAliases: true,
    );
    var text = NodeResultMedia.extractDisplayText(normalized['output']);
    if (text.isEmpty) {
      text = NodeResultMedia.extractDisplayText(result);
    }
    normalized['data'] = text;
    normalized['text'] = text;
    normalized['raw'] = result;
    return normalized;
  }

  /// Log execution feedback for real-time monitoring
  void _logExecutionFeedback(SimpleNode node, String message) {
    _log.fine('Node ${node.id} (${node.label}): $message');

    // Could emit to a stream for real-time UI updates
    // final executionFeedback = {
    //   'nodeId': node.id,
    //   'nodeType': node.type,
    //   'nodeLabel': node.label,
    //   'message': message,
    //   'timestamp': DateTime.now().toIso8601String(),
    // };
    // _executionFeedbackController?.add(executionFeedback);
  }

  /// Check if device is available for device control operations
  bool _isDeviceAvailable() {
    try {
      final deviceState = ref.read(deviceControllerProvider);
      return deviceState.device != null;
    } catch (e) {
      _log.warning('Cannot check device availability: $e');
      return false;
    }
  }

  /// Resolves speakable text from a config slot or wired upstream result.
  ///
  /// Skips non-speakable STT/TTS status payloads (`detail` / empty `text`).
  /// When [allowLiteral] is true, a non-template string that is not a context
  /// key is spoken as typed text (manual Speak Text input).
  String? _resolveSpeechText(
    dynamic slot,
    Map<String, dynamic> context, {
    bool allowLiteral = false,
  }) {
    if (slot == null) {
      return null;
    }

    dynamic raw;
    if (slot is String && slot.contains('{{')) {
      raw = _resolveVariables(slot, context);
    } else {
      raw = NodeResultMedia.resolveConfigSlot(
        slot,
        context,
        lookupPath: _resolvePath,
      );
    }

    final extracted = NodeResultMedia.extractDisplayText(raw);
    if (extracted.isNotEmpty) {
      return extracted;
    }
    if (raw is Map) {
      final text = raw['text'];
      if (text is String && text.trim().isNotEmpty) {
        return text.trim();
      }
      final status = raw['status']?.toString();
      if (status == 'skipped' || status == 'warning' || status == 'error') {
        return null;
      }
    }
    if (raw is String && raw.trim().isNotEmpty && !raw.trim().startsWith('{')) {
      return raw.trim();
    }
    if (allowLiteral &&
        slot is String &&
        slot.trim().isNotEmpty &&
        !slot.contains('{{')) {
      return slot.trim();
    }
    return null;
  }

  /// Most recent non-empty text from upstream execution results (for TTS fallback).
  String? _latestUpstreamDisplayText() {
    for (final id in _executionResults.keys.toList().reversed) {
      final extracted = NodeResultMedia.extractDisplayText(
        _executionResults[id],
      );
      if (extracted.isNotEmpty) {
        return extracted;
      }
    }
    return null;
  }

  /// Execute TTS (Text-to-Speech) node — speaks resolved text via on-device
  /// TTS on supported phones. Skipped gracefully when unavailable so the
  /// rest of the program continues uninterrupted.
  Future<Map<String, dynamic>> _executeTts(
    SimpleNode node,
    Map<String, dynamic> context,
  ) async {
    // Text Source (textInputPath) wins over typed text. Only one is spoken.
    String? text = _resolveSpeechText(
      node.config[NodeFieldKeys.textInputPath],
      context,
    );
    if (text == null || text.isEmpty) {
      text = _resolveSpeechText(
        node.config[NodeFieldKeys.text],
        context,
        allowLiteral: true,
      );
    }
    if (text == null || text.isEmpty) {
      text = _resolveSpeechText(node.config[NodeFieldKeys.inputPath], context);
    }
    // Newest earlier text only when the Text Source was left to auto-wire —
    // never when the user cleared it or picked a source that came up empty.
    if ((text == null || text.isEmpty) &&
        SlotOwnership.runtimeMayFill(
          node.config,
          NodeFieldKeys.textInputPath,
        )) {
      text = _latestUpstreamDisplayText();
      if (text != null) {
        MiniAppLog.note(
          'tts id=${node.id} no text source — newest earlier text',
        );
      }
    }

    if (text == null || text.trim().isEmpty) {
      MiniAppLog.warn('tts id=${node.id} no text resolved — not speaking');
      _log.warning('[TTS Node] No text resolved — skipping.');
      return {'status': 'warning', 'message': 'No text to speak'};
    }

    if (PhoneCallAudioGate.isActive) {
      _log.info('[TTS Node] Skipping program TTS while a phone call is active');
      return {
        'status': 'skipped',
        'message': GuidedUiStrings.ttsSkippedPhoneCall,
        'text': text,
      };
    }

    final policy = ref.read(voicePolicyProvider);
    if (policy.encounterOrGenesisOwnsOverlay) {
      _log.info(
        '[TTS Node] Skipping program TTS while ${policy.overlaySessionOwner} owns the voice surface',
      );
      return {
        'status': 'skipped',
        'message':
            'Voice is in use by Genesis or a fight — program TTS skipped.',
        'text': text,
      };
    }

    _log.fine(
      '[TTS Node] Speaking: '
      '"${text.substring(0, text.length.clamp(0, 60))}"',
    );

    final language = MiniappCloudAudioFallback.resolveLanguage(
      nodeLanguage: node.config[NodeFieldKeys.language]?.toString(),
      whisperCode: ref.read(currentVoiceLanguageProvider).whisperCode,
    );

    if (VasCapability.isOnDeviceSpeechSupported()) {
      try {
        final handle = await ref
            .read(ttsAudioServiceProvider.notifier)
            .speak(text);
        await handle.done;
        _throwIfExecutionCancelled();
        if (handle.isCancelled) {
          throw _ExecutionCancelledException();
        }
        if (handle.totalSamples > 0) {
          _log.fine('[TTS Node] Local playback complete.');
          return MiniappCloudAudioFallback.ttsSuccess(
            text: text,
            provider: MiniappCloudAudioFallback.providerLocal,
          );
        }
        _log.warning(
          '[TTS Node] Local TTS produced no audio — falling back to cloud.',
        );
      } catch (e) {
        if (e is _ExecutionCancelledException) {
          rethrow;
        }
        _log.warning('[TTS Node] speak() failed: $e — falling back to cloud.');
      }
    } else {
      _log.info('[TTS Node] On-device speech not supported — using cloud TTS.');
    }

    return _executeCloudTts(text: text, language: language);
  }

  // ── STT (Speech-to-Text) using local Whisper via QlipSdk ──────────────────

  /// Execute STT node — transcribes [audioBytes] from the context via the
  /// on-device Whisper model (QlipSdk). Runs on supported phones; gracefully
  /// skipped when on-device speech is unavailable.
  Future<Map<String, dynamic>> _executeStt(
    SimpleNode node,
    Map<String, dynamic> context,
  ) async {
    // ── Resolve audio bytes ───────────────────────────────────────────────
    //
    // Three-strategy resolution (most-specific first):
    //
    // Strategy 1: graph-aware expression resolution — handles
    //   {{NodeLabel.audioBytes}} templates using upstream execution results
    //   keyed by node ID (same engine as _applyTemplates).
    // Strategy 2: direct scan of _executionResults — finds the most-recent
    //   upstream result that contains raw audioBytes (like HTTP multipart).
    // Strategy 3: flat context lookup for bare keys / saveAs variables.

    final audioSlot = node.config[NodeFieldKeys.audioInputPath];
    Uint8List? audioBytes;

    audioBytes = NodeResultMedia.extractAudioBytes(
      NodeResultMedia.resolveConfigSlot(
        audioSlot,
        context,
        lookupPath: _resolvePath,
      ),
    );

    final audioKey = audioSlot is String ? audioSlot : '';

    // ── Strategy 1: graph-aware (handles {{NodeLabel.audioBytes}}) ────────
    if ((audioBytes == null || audioBytes.isEmpty) && audioKey.isNotEmpty) {
      dynamic resolved;
      // Extract the expression from {{…}} wrapper if present
      final exprMatch = RegExp(r'^\{\{(.+)\}\}$').firstMatch(audioKey.trim());
      if (exprMatch != null) {
        final expr = exprMatch.group(1)!.trim();
        // We need graph access — read it from any currently loaded program.
        // _executionResults keys are node IDs, so we can find the graph by
        // trying all simpleGraphProvider instances. Simplest: use the node ID
        // to find a matching graph (the node must exist in exactly one program).
        // Instead, use the well-known pattern: split expr into prefix.field and
        // scan _executionResults for a matching node result.
        final parts = expr.split('.');
        if (parts.length >= 2) {
          final prefix = parts[0].toLowerCase();
          final field = parts.sublist(1).join('.');
          for (final entry in _executionResults.entries) {
            final result = entry.value;
            if (result is! Map) continue;
            // Accept any result whose node id starts with prefix, OR whose
            // nodeLabel (stored in result map, if available) starts with prefix.
            final nodeId = entry.key.toLowerCase();
            if (nodeId.startsWith(prefix)) {
              resolved = _deepGet(result, field.split('.'));
              if (resolved != null) {
                _log.info('[STT] Strategy-1 matched by node ID prefix');
                break;
              }
            }
          }
          // Also try matching by scanning label via context keys
          if (resolved == null) {
            for (final entry in _executionResults.entries) {
              final result = entry.value;
              if (result is! Map) continue;
              final label = (result['_nodeLabel'] ?? '')
                  .toString()
                  .toLowerCase();
              if (label.startsWith(prefix)) {
                resolved = _deepGet(result, field.split('.'));
                if (resolved != null) {
                  _log.info('[STT] Strategy-1 matched by _nodeLabel');
                  break;
                }
              }
            }
          }
        }
        resolved ??= _resolveVariables(audioKey, context);
      } else {
        // Bare key — flat context / saveAs variable
        resolved = context[audioKey] ?? _executionResults[audioKey];
      }

      if (resolved is Map) {
        resolved =
            resolved['audioBytes'] ??
            (resolved['output'] is Map
                ? resolved['output']['audioBytes']
                : null);
      }
      if (resolved is Uint8List) {
        audioBytes = resolved;
      } else if (resolved is List<dynamic>) {
        try {
          audioBytes = Uint8List.fromList(resolved.cast<int>());
        } catch (_) {}
      }
    }

    // ── Strategy 2: scan _executionResults for audioBytes (most-recent) ──
    if (audioBytes == null || audioBytes.isEmpty) {
      _log.info(
        '[STT] Strategy-1 found nothing; scanning execution results for audioBytes',
      );
      for (final entry in _executionResults.entries.toList().reversed) {
        final val = entry.value;
        if (val is! Map) continue;
        final raw = val['audioBytes'];
        if (raw is Uint8List && raw.isNotEmpty) {
          audioBytes = raw;
          _log.info(
            '[STT] Strategy-2: found audioBytes (${audioBytes.length} B) from ${entry.key}',
          );
          break;
        } else if (raw is List && raw.isNotEmpty) {
          try {
            audioBytes = Uint8List.fromList(raw.cast<int>());
            _log.info(
              '[STT] Strategy-2: found audioBytes list (${audioBytes.length} B) from ${entry.key}',
            );
            break;
          } catch (_) {}
        }
      }
    }

    // ── Strategy 3: flat context scan ─────────────────────────────────────
    if (audioBytes == null || audioBytes.isEmpty) {
      final raw = context['audioBytes'];
      if (raw is Uint8List && raw.isNotEmpty) {
        audioBytes = raw;
        _log.info('[STT] Strategy-3: found audioBytes in context');
      } else if (raw is List && raw.isNotEmpty) {
        try {
          audioBytes = Uint8List.fromList(raw.cast<int>());
        } catch (_) {}
      }
    }

    if (audioBytes == null || audioBytes.isEmpty) {
      _log.warning('[STT Node] No audioBytes resolved — skipping.');
      return {
        'status': 'warning',
        'text': '',
        'detail': 'No audio bytes to transcribe',
      };
    }

    final language = MiniappCloudAudioFallback.resolveLanguage(
      nodeLanguage: node.config[NodeFieldKeys.language]?.toString(),
      whisperCode: ref.read(currentVoiceLanguageProvider).whisperCode,
    );

    final supported = VasCapability.isOnDeviceSpeechSupported();
    if (supported) {
      ref.read(voiceActivityServiceProvider.notifier).suspendInference();
      try {
        final whisperReady = await ref
            .read(modelRegistryProvider.notifier)
            .ensureWhisperReadyForInference();
        if (!whisperReady) {
          _log.warning(
            '[STT Node] Whisper not ready — falling back to cloud STT.',
          );
        } else {
          final audioFormat = AudioResampler.isWav(audioBytes)
              ? 'wav'
              : 'pcm/raw';
          _log.info(
            '[STT Node] Transcribing ${audioBytes.length} audio bytes '
            '($audioFormat) via Whisper…',
          );
          final float32 = AudioResampler.bytesToWhisperFloat32(audioBytes);
          if (float32.isEmpty) {
            _log.warning(
              '[STT Node] Could not decode audio for Whisper — '
              'falling back to cloud STT.',
            );
          } else {
            final result = await QlipSdk.infer(
              modelName: ModelConstants.whisperModelName,
              inputJson: <String, dynamic>{
                'audio': qlipInferAudioInputFromFloat32(float32),
                'language': language,
                'max_new_tokens': PipelineConfig.whisperMaxTokens,
              },
            );
            if (result.isEmpty) {
              _log.warning(
                '[STT Node] Whisper returned empty result — '
                'falling back to cloud STT.',
              );
            } else {
              final text = result.first['transcription'] as String?;
              if (text == null || text.trim().isEmpty) {
                _log.warning('[STT Node] Whisper transcription is empty.');
                _throwIfExecutionCancelled();
                return {
                  'status': 'warning',
                  'text': '',
                  'detail': 'Empty transcription',
                };
              }
              final trimmed = text.trim();
              _log.info('[STT Node] Transcribed: "$trimmed"');
              _throwIfExecutionCancelled();
              _transcribedAudio.add(audioBytes);
              return MiniappCloudAudioFallback.sttSuccess(
                text: trimmed,
                provider: MiniappCloudAudioFallback.providerLocal,
              );
            }
          }
        }
      } catch (e) {
        if (e is _ExecutionCancelledException) {
          rethrow;
        }
        _log.warning(
          '[STT Node] Whisper inference failed: $e — falling back to cloud.',
        );
        scheduleUnknownNativeRecover(e, fallbackId: ModelId.whisper);
      } finally {
        ref
            .read(voiceActivityServiceProvider.notifier)
            .resumeInference(force: true);
      }
    } else {
      _log.info('[STT Node] On-device speech not supported — using cloud STT.');
    }

    _throwIfExecutionCancelled();
    final cloudResult = await _executeCloudStt(
      audio: audioBytes,
      language: language,
    );
    if (cloudResult['status'] == 'success') {
      _transcribedAudio.add(audioBytes);
    }
    return cloudResult;
  }

  // ── Caption (image → text) using the local VLM ────────────────────────────

  /// Execute Caption node — describes [imageBytes] from the context via the
  /// on-device VLM. Runs on VLM-capable phones only; fails the step with a
  /// clear reason when on-device vision is unavailable. Never cloud.
  Future<Map<String, dynamic>> _executeCaption(
    SimpleNode node,
    Map<String, dynamic> context,
  ) async {
    // ── Resolve image bytes ───────────────────────────────────────────────
    // Slot may already be Uint8List (type-preserving template), a context
    // key / dot-path, or a {{Label.imageBytes}} template.
    final imageSlot = node.config[NodeFieldKeys.imageInputPath];
    Uint8List? imageBytes = NodeResultMedia.resolveImageSlot(
      imageSlot,
      context,
      lookupPath: _resolvePath,
    );
    if (imageBytes == null &&
        imageSlot is String &&
        imageSlot.trim().isNotEmpty) {
      imageBytes = NodeResultMedia.extractImageBytes(
        _resolveVariables(imageSlot, context),
      );
    }
    // Newest upstream photo — wired keys first, then any execution result.
    imageBytes ??= NodeResultMedia.findLatestWiredImageBytes(context);
    if (imageBytes == null) {
      for (final entry in _executionResults.entries.toList().reversed) {
        final found = NodeResultMedia.extractImageBytes(entry.value);
        if (found != null) {
          imageBytes = found;
          _log.info('[Caption Node] Using imageBytes from ${entry.key}');
          break;
        }
      }
    }

    if (imageBytes == null || imageBytes.isEmpty) {
      _log.warning('[Caption Node] No imageBytes resolved — skipping.');
      return {
        'status': 'warning',
        'text': '',
        'detail': 'No image bytes to describe',
      };
    }

    if (!VlmCapability.isSupported()) {
      _log.warning('[Caption Node] On-device vision not supported.');
      throw Exception(GuidedUiStrings.onDeviceVisionSkipped);
    }

    _log.info(
      '[Caption Node] Describing ${imageBytes.length} image bytes via VLM…',
    );
    final promptRaw = node.config[NodeFieldKeys.prompt]?.toString().trim();
    final prompt = promptRaw == null || promptRaw.isEmpty
        ? CaptionNodeDefaults.prompt
        : promptRaw;
    final caption = await ref
        .read(visionLanguageServiceProvider.notifier)
        .captionImageForMiniApp(imageBytes, prompt: prompt);
    _throwIfExecutionCancelled();
    if (caption == null || caption.trim().isEmpty) {
      throw Exception(GuidedUiStrings.onDeviceVisionFailed);
    }
    final trimmed = caption.trim();
    _log.info('[Caption Node] Caption: "$trimmed"');
    return {
      'status': 'success',
      NodeOutputKeys.caption: trimmed,
      'text': trimmed,
      'provider': MiniappCloudAudioFallback.providerLocal,
    };
  }

  void _throwIfExecutionCancelled() {
    _cancelToken?.throwIfCancelled();
  }

  CancelToken? _dioCancelForRun() {
    final token = _cancelToken;
    if (token == null) {
      return null;
    }
    if (token.isCancelled) {
      throw _ExecutionCancelledException();
    }
    final dioCancel = CancelToken();
    unawaited(
      token.asFuture.then((_) {
        if (!dioCancel.isCancelled) {
          dioCancel.cancel();
        }
      }),
    );
    return dioCancel;
  }

  Future<Map<String, dynamic>> _executeCloudStt({
    required Uint8List audio,
    required String language,
  }) async {
    _throwIfExecutionCancelled();
    if (MiniappCloudAudioFallback.exceedsSttLimit(audio.length)) {
      return {
        'status': 'error',
        'text': '',
        'detail': GuidedUiStrings.cloudSpeechAudioTooLarge,
      };
    }
    try {
      final result = await ref
          .read(programCloudAudioRepositoryProvider)
          .transcribe(
            audio: audio,
            language: language.isEmpty ? null : language,
            cancelToken: _dioCancelForRun(),
          );
      _throwIfExecutionCancelled();
      final trimmed = result.text.trim();
      if (trimmed.isEmpty) {
        return {
          'status': 'warning',
          'text': '',
          'detail': 'Empty transcription',
        };
      }
      _log.info('[STT Node] Cloud transcribed: "$trimmed"');
      return MiniappCloudAudioFallback.sttSuccess(
        text: trimmed,
        provider: MiniappCloudAudioFallback.providerCloud,
      );
    } catch (e) {
      if (e is _ExecutionCancelledException) {
        rethrow;
      }
      if (e is DioException && CancelToken.isCancel(e)) {
        throw _ExecutionCancelledException();
      }
      _log.warning('[STT Node] Cloud STT failed: $e');
      _noteQuotaRefusal(e);
      return {
        'status': 'error',
        'text': '',
        'detail': MiniappCloudAudioFallback.errorMessage(e),
      };
    }
  }

  Future<Map<String, dynamic>> _executeCloudTts({
    required String text,
    required String language,
  }) async {
    _throwIfExecutionCancelled();
    try {
      final synthesized = await ref
          .read(programCloudAudioRepositoryProvider)
          .synthesize(
            text: text,
            language: language.isEmpty ? null : language,
            cancelToken: _dioCancelForRun(),
          );
      _throwIfExecutionCancelled();
      final handle = await ref
          .read(ttsAudioServiceProvider.notifier)
          .playWavBytes(synthesized.wavBytes);
      await handle.done;
      _throwIfExecutionCancelled();
      if (handle.isCancelled) {
        throw _ExecutionCancelledException();
      }
      if (handle.totalSamples <= 0) {
        return {
          'status': 'error',
          'message': GuidedUiStrings.cloudSpeechFailed,
          'text': text,
        };
      }
      _log.fine('[TTS Node] Cloud playback complete.');
      return MiniappCloudAudioFallback.ttsSuccess(
        text: text,
        provider: MiniappCloudAudioFallback.providerCloud,
      );
    } catch (e) {
      if (e is _ExecutionCancelledException) {
        rethrow;
      }
      if (e is DioException && CancelToken.isCancel(e)) {
        throw _ExecutionCancelledException();
      }
      _log.warning('[TTS Node] Cloud TTS failed: $e');
      _noteQuotaRefusal(e);
      return {
        'status': 'error',
        'message': MiniappCloudAudioFallback.errorMessage(e),
        'text': text,
      };
    }
  }

  Uint8List? _extractImageBytes(Map<dynamic, dynamic> result) {
    return NodeResultMedia.extractImageBytes(result);
  }

  Uint8List? _extractAudioBytes(Map<dynamic, dynamic> result) {
    return NodeResultMedia.extractAudioBytes(result);
  }
}
