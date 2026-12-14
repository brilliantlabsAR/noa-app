import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/repositories/safety_repository.dart';
import 'package:noa/services/safety_service.dart';

ApiException _err(int status, {String message = 'x'}) => ApiException(
  type: ApiExceptionType.server,
  message: message,
  statusCode: status,
);

void main() {
  test('each server refusal gets its own message', () {
    expect(
      reportFailureMessage(_err(400, message: 'You cannot report yourself.')),
      "You can't report yourself.",
    );
    expect(reportFailureMessage(_err(403)), contains("can't send reports"));
    expect(
      reportFailureMessage(_err(404), target: ReportTargetType.npc),
      contains('character has already been removed'),
    );
    expect(
      reportFailureMessage(_err(404), target: ReportTargetType.program),
      contains('app has already been removed'),
    );
    expect(reportFailureMessage(_err(413)), contains('note is too long'));
    expect(reportFailureMessage(_err(429)), contains('last hour'));
    expect(reportFailureMessage(_err(503)), contains("isn't working"));
  });

  test('offline and unknown errors say the report was not sent', () {
    expect(
      reportFailureMessage(ApiException.network()),
      contains('Check your connection'),
    );
    expect(
      reportFailureMessage(StateError('boom')),
      "Your report wasn't sent. Please try again.",
    );
    expect(
      reportFailureMessage(_err(400)),
      "Your report wasn't sent. Please try again.",
    );
  });
}
