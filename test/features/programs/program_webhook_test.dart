import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/models/program_webhook.dart';

void main() {
  test('ProgramWebhook.fromJson reads nested safe apiKey', () {
    final webhook = ProgramWebhook.fromJson({
      'id': 'hook-1',
      'name': 'n8n',
      'programId': 'prog-1',
      'nodeId': 'node-1',
      'enabled': true,
      'webhookUrl': 'https://example.test/api/webhooks/miniapps/hook-1/',
      'apiKey': {'id': 12, 'name': 'Mini-app webhook', 'prefix': 'noa_abcd'},
      'lastTriggeredAt': '2026-09-04T12:00:00Z',
    });

    expect(webhook.id, 'hook-1');
    expect(webhook.apiKey?.id, 12);
    expect(webhook.apiKey?.prefix, 'noa_abcd');
    expect(webhook.webhookUrl, contains('hook-1'));
    expect(webhook.lastTriggeredAt, isNotNull);
  });
}
