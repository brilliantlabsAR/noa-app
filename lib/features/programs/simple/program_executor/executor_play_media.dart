part of 'package:noa/features/programs/simple/simple_program_executor.dart';

/// The Play Media node.
extension on SimpleProgramExecutor {
  /// Execute Play Media node by resolving image/audio inputs
  Future<Map<String, dynamic>> _executePlayMedia(
    SimpleNode node,
    Map<String, dynamic> context,
  ) async {
    // imageInputPath / audioInputPath may already be resolved to Uint8List (or List<int>)
    // by _applyTemplates when the config contained a pure {{expr}} template.
    // Reading them via .toString() would corrupt binary data into "[255, 216, ...]".
    final imageKeyRaw = node.config[NodeFieldKeys.imageInputPath];
    final audioKeyRaw = node.config[NodeFieldKeys.audioInputPath];
    final textKeyRaw = node.config[NodeFieldKeys.textInputPath];
    final inputKeyRaw = node.config[NodeFieldKeys.inputPath];

    dynamic imageData;
    dynamic audioData;
    String? textData;

    // ── Resolve Image / Audio / Text (shared media helpers) ───────────────
    imageData = NodeResultMedia.resolveImageSlot(
      imageKeyRaw,
      context,
      lookupPath: _resolvePath,
    );
    audioData = NodeResultMedia.resolveAudioSlot(
      audioKeyRaw,
      context,
      lookupPath: _resolvePath,
    );

    final textRaw = node.config[NodeFieldKeys.text];
    if (textRaw != null && !NodeResultMedia.isFailedNodeResult(textRaw)) {
      if (textRaw is String && textRaw.contains('{{')) {
        final resolved = _resolveVariables(textRaw, context);
        if (!NodeResultMedia.isFailedNodeResult(resolved)) {
          textData = NodeResultMedia.extractDisplayText(resolved);
          if (textData.isEmpty &&
              resolved is String &&
              resolved.trim().isNotEmpty) {
            textData = resolved.trim();
          }
        }
      } else {
        textData = NodeResultMedia.extractDisplayText(textRaw);
        if (textData.isEmpty &&
            textRaw is String &&
            textRaw.trim().isNotEmpty &&
            !textRaw.trim().startsWith('{')) {
          textData = textRaw.trim();
        }
      }
    }
    if (textData == null || textData.isEmpty) {
      textData = NodeResultMedia.extractDisplayText(
        _resolveSlotValue(textKeyRaw, context),
      );
    }
    if (textData.isEmpty) {
      textData = _resolvePlayMediaTextFallback(textKeyRaw, context);
    }

    // Fallback: wired inputPath (auto-wire from upstream nodes)
    final wantsImage = _isPlayMediaSlotFilled(imageKeyRaw);
    if (inputKeyRaw != null) {
      final inputData = _resolveSlotValue(inputKeyRaw, context);
      if (wantsImage || _isPlayMediaSlotFilled(inputKeyRaw)) {
        imageData ??= NodeResultMedia.extractImageBytes(inputData);
      }
      audioData ??= NodeResultMedia.extractAudioBytes(inputData);
      if (textData.isEmpty) {
        textData = NodeResultMedia.extractDisplayText(inputData);
      }
    }

    if (wantsImage) {
      imageData ??= NodeResultMedia.findLatestWiredImageBytes(context);
      imageData ??= _latestBinaryFromExecutionResults(
        NodeResultMedia.extractImageBytes,
      );
      imageData ??= NodeResultMedia.findLatestImageBytes(context);
    }
    final wantsAudio = _isPlayMediaSlotFilled(audioKeyRaw);
    if (wantsAudio) {
      audioData ??= NodeResultMedia.findLatestWiredAudioBytes(context);
      audioData ??= _latestBinaryFromExecutionResults(
        NodeResultMedia.extractAudioBytes,
      );
      audioData ??= NodeResultMedia.findLatestAudioBytes(context);
    }

    MiniAppLog.dump('playMedia id=${node.id} config', node.config);
    MiniAppLog.dump('playMedia id=${node.id} resolved', {
      'imageInputPath': imageKeyRaw,
      'audioInputPath': audioKeyRaw,
      'textInputPath': textKeyRaw,
      'inputPath': inputKeyRaw,
      'resolvedImage': imageData,
      'resolvedAudio': audioData,
      'resolvedText': textData,
    });

    // Validation
    final result = <String, dynamic>{
      'status': 'success',
      'message': 'Media prepared for playback',
    };

    if (textData.isNotEmpty) {
      result['text'] = textData;
      _log.info('PlayMedia: Resolved text data');
    }

    if (imageData != null) {
      result['imageBytes'] = imageData;
      _log.info('PlayMedia: Resolved image data.');
    }

    if (audioData != null) {
      final audioBytes = NodeResultMedia.extractAudioBytes(audioData);
      if (NodeResultMedia.hasPlayableAudioBytes(audioBytes)) {
        result['audioBytes'] = audioBytes;
        _log.info('PlayMedia: Resolved audio data');
      }
    }

    if (imageData == null && audioData == null) {
      if (textData.isNotEmpty) {
        result['status'] = 'success';
        result['message'] = 'Text prepared for playback';
        _log.info('PlayMedia: Resolved text-only playback');
      } else {
        MiniAppLog.warn(
          'playMedia id=${node.id} no media — image/audio/text all empty '
          '(check upstream node actually produces bytes)',
        );
        result['status'] = 'warning';
        result['message'] = 'No media found to play';
      }
    }

    return result;
  }

  /// Get required configuration keys for a node type
  List<String> _getRequiredConfig(String nodeType) {
    final registryConfig = NodeConfigRegistry.getConfig(nodeType);
    if (registryConfig != null && registryConfig.requiredFields.isNotEmpty) {
      return registryConfig.requiredFields;
    }

    switch (nodeType) {
      case NodeTypeIds.deviceControl:
        return [NodeFieldKeys.displayAction];
      case NodeTypeIds.httpApi:
        return [NodeFieldKeys.url, NodeFieldKeys.method];
      case NodeTypeIds.noaAi:
      case NodeTypeIds.aiImageEdit:
        return [NodeFieldKeys.prompt];
      default:
        return [];
    }
  }
}
