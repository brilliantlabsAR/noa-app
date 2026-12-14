import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:noa/core/utils/livekit_assistant_error.dart';
import 'package:noa/core/utils/quota_display.dart';
import 'package:noa/providers/quota_provider.dart';

void main() {
  group('quotaUsageTitle', () {
    test('never names a plan', () {
      expect(quotaUsageTitle(), 'Daily usage');
    });
  });

  group('quotaUsagePercentLabel', () {
    test('rounds to whole percent', () {
      expect(quotaUsagePercentLabel(0.347), '35%');
      expect(quotaUsagePercentLabel(1.0), '100%');
    });
  });

  group('quotaUsageProgressValue', () {
    test('clamps to 0–1 for the bar', () {
      expect(quotaUsageProgressValue(0.5), 0.5);
      expect(quotaUsageProgressValue(1.2), 1.0);
      expect(quotaUsageProgressValue(-0.1), 0.0);
    });
  });

  group('nextUtcMidnight', () {
    test('returns the next UTC calendar day at 00:00', () {
      final now = DateTime.utc(2026, 7, 25, 14, 30);
      expect(nextUtcMidnight(now), DateTime.utc(2026, 7, 26));
    });

    test('rolls past exact midnight to the following day', () {
      final now = DateTime.utc(2026, 7, 26);
      expect(nextUtcMidnight(now), DateTime.utc(2026, 7, 27));
    });
  });

  group('quotaResetCaption', () {
    final fixedFormat = DateFormat('h:mm a');

    test('uses relative minutes when under one hour remains', () {
      final now = DateTime.utc(2026, 7, 25, 23, 15);
      expect(
        quotaResetCaption(now: now, timeFormat: fixedFormat),
        'Resets in 45 min',
      );
    });

    test('uses local wall clock when an hour or more remains', () {
      final now = DateTime.utc(2026, 7, 25, 12);
      final caption = quotaResetCaption(now: now, timeFormat: fixedFormat);
      expect(caption.startsWith('Resets at '), isTrue);
      expect(caption.contains('UTC'), isFalse);
      expect(caption.contains('midnight'), isFalse);
    });

    test('limitReached prefixes daily limit copy', () {
      final now = DateTime.utc(2026, 7, 25, 23, 20);
      expect(
        quotaResetCaption(
          now: now,
          limitReached: true,
          timeFormat: fixedFormat,
        ),
        'Daily limit reached · resets in 40 min',
      );
    });
  });

  group('quotaUsageCaption', () {
    final fixedFormat = DateFormat('h:mm a');

    test('classic near limit', () {
      const state = QuotaState(usage: 0.9, exceeded: false);
      expect(quotaUsageCaption(state), 'Daily limit almost reached');
    });

    test('classic blocked uses local reset wording', () {
      const state = QuotaState(usage: 1.0, exceeded: true);
      final now = DateTime.utc(2026, 7, 25, 23, 30);
      final caption = quotaUsageCaption(state, now: now);
      expect(caption.startsWith('Daily limit reached · resets '), isTrue);
      expect(caption.contains('UTC'), isFalse);
    });

    test('byok session explains usage bar', () {
      const state = QuotaState(
        usage: 0.4,
        exceeded: false,
        isByokSession: true,
      );
      expect(
        quotaUsageCaption(state),
        'Voice uses your API key · bar is your daily usage',
      );
    });

    test('byok session with no usage yet', () {
      const state = QuotaState(
        usage: 0.0,
        exceeded: false,
        isByokSession: true,
      );
      expect(
        quotaUsageCaption(state),
        'Voice uses your API key · no usage yet today',
      );
    });

    test('standard session at zero usage', () {
      const state = QuotaState(usage: 0.0, exceeded: false);
      expect(quotaUsageCaption(state), 'No usage yet today');
    });

    test('standard session with partial usage uses local reset', () {
      const state = QuotaState(usage: 0.4, exceeded: false);
      final now = DateTime.utc(2026, 7, 25, 10);
      final caption = quotaUsageCaption(state, now: now);
      expect(caption.contains('UTC'), isFalse);
      expect(caption.contains('midnight'), isFalse);
      // Force format path via quotaResetCaption directly for the ≥1h case.
      expect(
        quotaResetCaption(
          now: now,
          timeFormat: fixedFormat,
        ).startsWith('Resets at '),
        isTrue,
      );
    });
  });

  group('quotaExceededSpokenMessage', () {
    test('uses relative minutes when under one hour', () {
      final now = DateTime.utc(2026, 7, 25, 23, 40);
      expect(
        quotaExceededSpokenMessage(now: now),
        "You've reached your daily assistant limit. It resets in 20 min.",
      );
    });

    test('uses relative hours when an hour or more remains', () {
      final now = DateTime.utc(2026, 7, 25, 12);
      expect(
        quotaExceededSpokenMessage(now: now),
        "You've reached your daily assistant limit. It resets in 12 hours.",
      );
    });

    test('uses singular hour', () {
      final now = DateTime.utc(2026, 7, 25, 22, 30);
      expect(
        quotaExceededSpokenMessage(now: now),
        "You've reached your daily assistant limit. It resets in 1 hour.",
      );
    });
  });

  group('assistantErrorUserMessage', () {
    test('byok_key stage uses settings hint', () {
      expect(
        assistantErrorUserMessage({
          'stage': 'byok_key',
          'message': 'Invalid API key provided',
        }),
        'Voice API key missing or invalid. Check Settings → Voice.',
      );
    });

    test('byok_key with reconnect:false shows the agent text as-is', () {
      const text =
          'Your Gemini API key was rejected. Check the key in Settings, or '
          'remove it to use the standard assistant.';
      final event = {
        'type': 'assistant_error',
        'stage': 'byok_key',
        'label': 'NoaRealtimeGemini',
        'message': text,
        'recoverable': false,
        'reconnect': false,
        'reason': 'rejected',
      };
      expect(assistantErrorUserMessage(event), text);
      expect(assistantErrorForbidsReconnect(event), isTrue);
    });

    test('reconnect absent or true keeps the old behaviour', () {
      expect(assistantErrorForbidsReconnect({'stage': 'byok_key'}), isFalse);
      expect(
        assistantErrorForbidsReconnect({'stage': 'llm', 'reconnect': true}),
        isFalse,
      );
    });

    test('other stages pass through message', () {
      expect(
        assistantErrorUserMessage({
          'stage': 'provider',
          'message': 'Upstream timeout',
        }),
        'Upstream timeout',
      );
    });

    test('llm_error decode image uses friendly copy', () {
      expect(
        assistantErrorUserMessage({
          'stage': 'llm_error',
          'message': 'Failed to decode image',
        }),
        "I couldn't read that photo. Try again in a moment.",
      );
    });

    test('raw API errors use generic fallback', () {
      expect(
        assistantErrorUserMessage({
          'stage': 'llm_error',
          'message': 'PlatformException(status_code=500, ...)',
        }),
        'Something went wrong with the assistant. Please try again.',
      );
    });
  });
}
