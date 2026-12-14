import 'package:noa/core/constants/program_constants.dart';

class NodeFieldMetadata {
  NodeFieldMetadata._();

  // ── Multiline text areas ───────────────────────────────────────────────────
  static const Set<String> multilineFields = {
    NodeFieldKeys.prompt,
    'systemPrompt',
    'system',
    'instruction',
    'instructions',
    NodeFieldKeys.text,
    'content',
    'template',
    NodeFieldKeys.body,
    'description',
    'notes',
    NodeFieldKeys.query,
    NodeFieldKeys.message,
    'command',
  };

  // ── Numeric keyboards ──────────────────────────────────────────────────────
  /// String-typed schema fields that semantically store integer values.
  /// Rendered with a digits-only keyboard ([TextInputType.number]).
  static const Set<String> integerFields = {
    NodeFieldKeys.duration,
    NodeFieldKeys.recordDuration,
    NodeFieldKeys.timeout,
    NodeFieldKeys.timeoutMs,
    'retries',
    'maxRetries',
    'interval',
    'intervalMs',
    'pollIntervalMs',
    'port',
  };

  /// String-typed schema fields that semantically store decimal values.
  /// Rendered with a decimal number keyboard.
  static const Set<String> decimalFields = {
    'latitude',
    'longitude',
    'lat',
    'lon',
    'threshold',
    'confidenceThreshold',
    'temperature',
    'topP',
  };

  /// String-typed schema fields that hold email addresses.
  static const Set<String> emailFields = {'email', 'emailAddress', 'userEmail'};

  // ── DeviceControl category → allowed field names ──────────────────────────
  static const Map<String, Set<String>> deviceControlAllowedFields = {
    NodeConfigValues.categoryDisplay: {
      NodeFieldKeys.category,
      NodeFieldKeys.displayAction,
      NodeFieldKeys.text,
      NodeFieldKeys.textInputPath,
      NodeFieldKeys.imageInputPath,
      NodeFieldKeys.duration,
    },
    NodeConfigValues.categoryCamera: {
      NodeFieldKeys.category,
      NodeFieldKeys.cameraAction,
      NodeFieldKeys.captureFormat,
      NodeFieldKeys.quality,
    },
    NodeConfigValues.categoryMicrophone: {
      NodeFieldKeys.category,
      NodeFieldKeys.audioAction,
      NodeFieldKeys.recordDuration,
      NodeFieldKeys.returnAudioBytes,
    },
    NodeConfigValues.categoryImu: {
      NodeFieldKeys.category,
      NodeFieldKeys.imuAction,
    },
  };
}
