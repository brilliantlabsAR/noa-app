/// Outcome of preparing / running a mini-app via [ProgramRunPreparer].
enum ProgramRunFailureKind {
  none,
  validation,
  bluetooth,
  execution,

  /// A step's photo or recording is over the upload limit. Running again
  /// unchanged fails the same way, so the run popup offers no Retry.
  tooLarge,

  /// User stopped it, or a webhook run went idle. Not an error.
  cancelled,

  /// Another mini-app was running, so this one never started. Not an error.
  busy,
}

/// Structured run result so Library and guided editor can show the same
/// reason, highlight the failed step, and include the mini-app name.
class ProgramRunResult {
  const ProgramRunResult({
    required this.ok,
    this.reason,
    this.nodeId,
    this.kind = ProgramRunFailureKind.none,
  });

  const ProgramRunResult.success()
    : ok = true,
      reason = null,
      nodeId = null,
      kind = ProgramRunFailureKind.none;

  const ProgramRunResult.cancelled({this.reason})
    : ok = false,
      nodeId = null,
      kind = ProgramRunFailureKind.cancelled;

  const ProgramRunResult.busy()
    : ok = false,
      reason = 'Another mini-app is running.',
      nodeId = null,
      kind = ProgramRunFailureKind.busy;

  final bool ok;
  final String? reason;
  final String? nodeId;
  final ProgramRunFailureKind kind;

  /// A real failure to show as an error — not Stop and not "another app is
  /// running".
  bool get isFailure =>
      !ok &&
      kind != ProgramRunFailureKind.cancelled &&
      kind != ProgramRunFailureKind.busy;

  bool get hasStepFailure => !ok && nodeId != null && nodeId!.isNotEmpty;

  /// User-facing line: optional program name + reason.
  String displayMessage({String? programName}) {
    final body = (reason ?? 'Could not run this mini-app.').trim();
    final name = programName?.trim();
    if (name == null || name.isEmpty) {
      return body;
    }
    return '$name: $body';
  }
}
