import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/messaging/app_message_deduper.dart';
import 'package:noa/services/messaging/app_message_parser.dart';

AppMessage _planChanged(String eventId) {
  // Same envelope as noaapi billing/apple_jobs.py (WS, no transport id).
  return AppMessageParser.parseFromWebSocket({
    'userId': '42',
    'type': BillingFcmTypes.planChangedRealtime,
    'category': BillingFcmTypes.category,
    'data': {'plan': 'plus', 'status': 'active', 'eventId': eventId},
  })!;
}

void main() {
  group('AppMessageDeduper — billing', () {
    test('each plan change is processed once', () {
      final deduper = AppMessageDeduper();

      expect(deduper.shouldProcess(_planChanged('7:realtime')), isTrue);
      expect(deduper.shouldProcess(_planChanged('7:realtime')), isFalse);
      expect(deduper.shouldProcess(_planChanged('8:realtime')), isTrue);
    });
  });
}
