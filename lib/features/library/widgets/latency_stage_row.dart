import 'package:material_ui/material_ui.dart';
import 'package:noa/services/voice/voice_turn_latency_tracker.dart'
    show formatVoiceLatencyDuration;

/// One label · value · note row, shared by the voice and vision latency panels.
class LatencyStageRow extends StatelessWidget {
  const LatencyStageRow({
    super.key,
    required this.label,
    this.valueMs,
    this.valueText,
    this.suffix,
  });

  final String label;
  final int? valueMs;

  /// Overrides the formatted duration (e.g. an embedding fingerprint).
  final String? valueText;
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    final hasValue = valueText != null || valueMs != null;
    final text =
        valueText ??
        (valueMs != null ? formatVoiceLatencyDuration(valueMs!) : '—');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              text,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: hasValue ? Colors.black : Colors.grey[400],
              ),
            ),
          ),
          if (suffix != null && suffix!.isNotEmpty) ...[
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: Text(
                suffix!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.grey[600],
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
