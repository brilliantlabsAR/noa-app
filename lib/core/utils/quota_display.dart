import 'package:intl/intl.dart';
import 'package:noa/providers/quota_provider.dart';

/// Title for the daily usage gauge.
String quotaUsageTitle() => 'Daily usage';

/// Percent label for the daily usage fraction (0–100+, capped for display).
String quotaUsagePercentLabel(double usage) {
  final pct = (usage * 100).round().clamp(0, 999);
  return '$pct%';
}

/// Progress bar value in `[0.0, 1.0]` (values above 1.0 render full).
double quotaUsageProgressValue(double usage) {
  return usage.clamp(0.0, 1.0);
}

/// Next daily quota boundary (UTC midnight strictly after [nowUtc]).
DateTime nextUtcMidnight(DateTime nowUtc) {
  final utc = nowUtc.toUtc();
  return DateTime.utc(utc.year, utc.month, utc.day + 1);
}

/// Local-facing reset copy for the daily UTC quota window.
///
/// Backend still resets at UTC midnight; UI shows the user’s clock:
/// - ≥ 1 hour left → `Resets at 5:00 PM` (local wall time of next UTC midnight)
/// - &lt; 1 hour → `Resets in 45 min`
String quotaResetCaption({
  DateTime? now,
  bool limitReached = false,
  DateFormat? timeFormat,
}) {
  final nowUtc = (now ?? DateTime.now()).toUtc();
  final resetUtc = nextUtcMidnight(nowUtc);
  final remaining = resetUtc.difference(nowUtc);
  final when = _quotaResetWhenPhrase(
    remaining: remaining,
    resetLocal: resetUtc.toLocal(),
    timeFormat: timeFormat ?? DateFormat.jm(),
  );

  if (limitReached) {
    final lower = when[0].toLowerCase() + when.substring(1);
    return 'Daily limit reached · $lower';
  }
  return when;
}

String _quotaResetWhenPhrase({
  required Duration remaining,
  required DateTime resetLocal,
  required DateFormat timeFormat,
}) {
  if (remaining.inMinutes < 60) {
    final mins = remaining.inMinutes;
    if (mins <= 0) {
      return 'Resets in under a minute';
    }
    return 'Resets in $mins min';
  }
  return 'Resets at ${timeFormat.format(resetLocal)}';
}

/// Short caption under the gauge — matches settings bodySmall tone.
String quotaUsageCaption(QuotaState state, {DateTime? now}) {
  if (state.isByokSession) {
    if (state.exceeded) {
      return 'Your daily limit reached · voice still uses your API key';
    }
    if (state.isNearLimit) {
      return 'Your daily limit almost reached · voice uses your API key';
    }
    if (state.usage == 0.0) {
      return 'Voice uses your API key · no usage yet today';
    }
    return 'Voice uses your API key · bar is your daily usage';
  }

  if (state.shouldBlockClientInputs) {
    return quotaResetCaption(now: now, limitReached: true);
  }
  if (state.isNearLimit) {
    return 'Daily limit almost reached';
  }
  if (state.isUnlimited) {
    return 'No usage yet today';
  }
  return quotaResetCaption(now: now);
}

/// Relative reset phrase for TTS / chat (always "in N min/hours", never UTC).
///
/// Examples: `resets in 20 min`, `resets in 1 hour`, `resets in 9 hours`.
String quotaResetRelativePhrase({DateTime? now}) {
  final nowUtc = (now ?? DateTime.now()).toUtc();
  final remaining = nextUtcMidnight(nowUtc).difference(nowUtc);
  if (remaining.inMinutes < 60) {
    final mins = remaining.inMinutes;
    if (mins <= 0) {
      return 'resets in under a minute';
    }
    return 'resets in $mins min';
  }
  final hours = remaining.inHours;
  if (hours <= 1) {
    return 'resets in 1 hour';
  }
  return 'resets in $hours hours';
}

/// Spoken / toast copy when the daily assistant quota is exceeded.
String quotaExceededSpokenMessage({DateTime? now}) {
  return "You've reached your daily assistant limit. "
      'It ${quotaResetRelativePhrase(now: now)}.';
}
