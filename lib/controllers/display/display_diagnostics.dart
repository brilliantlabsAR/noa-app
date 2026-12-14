/// Snapshot of [DisplayController] internal state for stress tests and logging.
class DisplayDiagnostics {
  const DisplayDiagnostics({
    required this.displayState,
    required this.currentLayout,
    required this.baseLayout,
    required this.textRevertGeneration,
    required this.encounterCinematicHold,
    required this.haloMicStreaming,
    required this.canSendToHaloDisplay,
    required this.bluetoothConnectionState,
    required this.queueDepth,
    required this.hardRecoverScheduled,
    required this.contentBreathHoldMs,
    required this.contentLatched,
  });

  final String displayState;
  final String? currentLayout;
  final String baseLayout;
  final int textRevertGeneration;
  final int encounterCinematicHold;
  final bool haloMicStreaming;
  final bool canSendToHaloDisplay;
  final String bluetoothConnectionState;
  final int queueDepth;
  final bool hardRecoverScheduled;
  final int contentBreathHoldMs;
  final bool contentLatched;

  @override
  String toString() {
    return 'DisplayDiagnostics('
        'state=$displayState, '
        'layout=$currentLayout, '
        'base=$baseLayout, '
        'textGen=$textRevertGeneration, '
        'cinematicHold=$encounterCinematicHold, '
        'micStreaming=$haloMicStreaming, '
        'canSend=$canSendToHaloDisplay, '
        'bt=$bluetoothConnectionState, '
        'queueDepth=$queueDepth, '
        'hardRecoverScheduled=$hardRecoverScheduled, '
        'contentBreathHoldMs=$contentBreathHoldMs, '
        'contentLatched=$contentLatched)';
  }
}
