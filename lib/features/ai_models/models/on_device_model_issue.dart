import 'dart:io';

import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/services/model_storage_planner.dart';
import 'package:noa/features/ai_models/models/model_configs.dart';

/// How an on-device model failed — drives user-facing copy.
enum OnDeviceModelIssueKind {
  /// Not enough free storage to download it (checked first, or it ran out
  /// partway through).
  storage,
  download,
  playPack,
  timeout,
  notLoaded,
  startFailed,
  unknown,
}

/// One on-device model that failed to load or run inference.
class OnDeviceModelIssue {
  const OnDeviceModelIssue({
    required this.id,
    required this.label,
    required this.userMessage,
    required this.rawMessage,
    required this.kind,
    this.storageNeededBytes = 0,
  });

  final ModelId id;
  final String label;

  /// Short status copy for the banner.
  final String userMessage;

  /// Unfiltered SDK / Dart error for Copy.
  final String rawMessage;

  final OnDeviceModelIssueKind kind;

  /// Storage issues: free bytes the download needs (what to ask the system
  /// to free up). Zero otherwise.
  final int storageNeededBytes;

  /// Compat alias used by older call sites.
  String get message => userMessage;
}

/// Classifies [raw] into a kind + user sentence. Clipboard should use [raw].
OnDeviceModelIssue classifyOnDeviceModelIssue({
  required ModelId id,
  required String label,
  String? raw,
}) {
  final rawMessage = (raw == null || raw.trim().isEmpty)
      ? 'Load failed (no error text)'
      : raw.trim();
  final lower = rawMessage.toLowerCase();
  final kind = _kindFor(lower);
  return OnDeviceModelIssue(
    id: id,
    label: label,
    kind: kind,
    rawMessage: rawMessage,
    storageNeededBytes: kind == OnDeviceModelIssueKind.storage
        ? ModelStoragePlanner.neededBytes([
            id,
          ], ttsModelName: modelConfigs[ModelId.tts]?.modelName ?? '')
        : 0,
    // A refused download already says how much is needed and where to free
    // it up; keep that sentence.
    userMessage: rawMessage.startsWith(_refusedLead)
        ? '$label: ${rawMessage.substring(_refusedLead.length)}'
        : _userMessage(label: label, kind: kind),
  );
}

/// How a download refused by the free-space check starts (exact case).
const _refusedLead = '${ModelStoragePlanner.messagePrefix}: ';

final _storagePrefixLower = ModelStoragePlanner.messagePrefix.toLowerCase();

OnDeviceModelIssueKind _kindFor(String lower) {
  // Before the download / Play checks: a full disk often fails the download.
  if (lower.startsWith(_storagePrefixLower) ||
      lower.contains('enospc') ||
      lower.contains('no space left') ||
      lower.contains('out of space') ||
      lower.contains('outofspace') ||
      lower.contains('insufficient storage') ||
      lower.contains('insufficient_storage') ||
      lower.contains('not enough space')) {
    return OnDeviceModelIssueKind.storage;
  }
  if (lower.contains('timeout') || lower.contains('stalled')) {
    return OnDeviceModelIssueKind.timeout;
  }
  if (lower.contains('aipack') ||
      lower.contains('asset pack') ||
      lower.contains('waiting_for')) {
    return OnDeviceModelIssueKind.playPack;
  }
  if (lower.contains('unknown model')) {
    return OnDeviceModelIssueKind.notLoaded;
  }
  if (lower.contains('socket') ||
      lower.contains('failed host lookup') ||
      lower.contains('network') ||
      lower.contains('huggingface') ||
      lower.contains('403') ||
      lower.contains('404') ||
      lower.contains('download')) {
    return OnDeviceModelIssueKind.download;
  }
  if (lower.contains('qlip_sdk_error') ||
      lower.contains('platformexception') ||
      lower.contains('startmodel')) {
    return OnDeviceModelIssueKind.startFailed;
  }
  return OnDeviceModelIssueKind.unknown;
}

String _userMessage({
  required String label,
  required OnDeviceModelIssueKind kind,
}) {
  switch (kind) {
    case OnDeviceModelIssueKind.storage:
      return Platform.isIOS
          ? '$label ran out of storage while downloading. Free up space in '
                'Settings → General → iPhone Storage, then Reload.'
          : '$label ran out of storage while downloading. Free up some '
                'space, then Reload.';
    case OnDeviceModelIssueKind.download:
      return '$label did not finish downloading. Use Wi‑Fi and try Reload.';
    case OnDeviceModelIssueKind.playPack:
      return '$label did not arrive from Play. Stay on the app, then Reload.';
    case OnDeviceModelIssueKind.timeout:
      return '$label took too long to start. Keep the app open and Reload.';
    case OnDeviceModelIssueKind.notLoaded:
      return '$label is not in memory yet. Reload after the download finishes.';
    case OnDeviceModelIssueKind.startFailed:
      return '$label failed to start on this device. Reload.';
    case OnDeviceModelIssueKind.unknown:
      return '$label hit an error. Reload.';
  }
}

/// The one line under the rows: what to do next for what actually failed,
/// in Phone or Halo mode. Null when the rows already say it all (only
/// storage issues: each row says how much to free and where).
String? onDeviceModelIssuesAdvice(
  List<OnDeviceModelIssue> issues, {
  required bool phoneMode,
}) {
  final kinds = {for (final i in issues) i.kind}
    ..remove(OnDeviceModelIssueKind.storage);
  if (kinds.isEmpty) {
    return null;
  }
  final String advice;
  if (kinds.contains(OnDeviceModelIssueKind.download)) {
    advice = 'Use Wi‑Fi and keep Noa open, then Reload.';
  } else if (kinds.contains(OnDeviceModelIssueKind.playPack)) {
    advice = 'Keep Noa open so Google Play can finish, then Reload.';
  } else if (kinds.contains(OnDeviceModelIssueKind.startFailed) ||
      kinds.contains(OnDeviceModelIssueKind.unknown)) {
    advice = phoneMode
        ? 'Reload. If it keeps failing, close and reopen Noa.'
        : 'Reload. If it keeps failing, disconnect and reconnect Halo.';
  } else {
    // Timed out / not loaded yet.
    advice = 'Keep Noa open, then Reload.';
  }
  final someStorage = issues.any(
    (i) => i.kind == OnDeviceModelIssueKind.storage,
  );
  return someStorage ? '$advice Free up space for the others.' : advice;
}

String onDeviceModelIssuesCopyText(List<OnDeviceModelIssue> issues) {
  if (issues.isEmpty) {
    return 'No on-device AI issues';
  }
  final buf = StringBuffer('On-device AI issues (${issues.length})\n');
  for (final issue in issues) {
    buf.writeln();
    buf.writeln('${issue.label} [${issue.kind.name}]');
    buf.writeln('User: ${issue.userMessage}');
    buf.writeln('Raw: ${issue.rawMessage}');
  }
  return buf.toString().trim();
}

String onDeviceModelIssuesHeadline(List<OnDeviceModelIssue> issues) {
  if (issues.isEmpty) {
    return 'On-device AI issue';
  }
  if (issues.length == 1) {
    final issue = issues.first;
    switch (issue.kind) {
      case OnDeviceModelIssueKind.storage:
        return 'Not enough space for ${issue.label}';
      case OnDeviceModelIssueKind.download:
        return 'Couldn’t download ${issue.label}';
      case OnDeviceModelIssueKind.playPack:
        return '${issue.label} pack missing';
      case OnDeviceModelIssueKind.timeout:
        return '${issue.label} timed out';
      case OnDeviceModelIssueKind.notLoaded:
        return '${issue.label} isn’t loaded';
      case OnDeviceModelIssueKind.startFailed:
        return 'Couldn’t start ${issue.label}';
      case OnDeviceModelIssueKind.unknown:
        return '${issue.label} failed';
    }
  }
  if (issues.every((i) => i.kind == OnDeviceModelIssueKind.storage)) {
    return 'Not enough space for on-device AI';
  }
  return '${issues.length} on-device AI issues';
}
