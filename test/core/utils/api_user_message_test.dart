import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/constants/api_error_codes.dart';
import 'package:noa/core/utils/api_user_message.dart';

void main() {
  test('an HTML error page is never shown; the status default is', () {
    const html =
        '<!DOCTYPE html>\n<html lang="en"><head><title>Page not found'
        '</title></head><body>Behold</body></html>';
    final msg = userFacingApiMessage(
      const ApiException(
        type: ApiExceptionType.notFound,
        message: html,
        statusCode: 404,
      ),
      options: const ApiUserMessageOptions(fallback: 'Could not load'),
    );
    expect(msg, isNot(contains('<')));
    expect(msg, 'We could not find what you were looking for.');
  });

  test('prefers errorCode over raw message', () {
    final msg = userFacingApiMessage(
      const ApiException(
        type: ApiExceptionType.server,
        message: 'Failed to enqueue player NPC create',
        statusCode: 500,
        errorCode: ApiErrorCodes.playerNpcEnqueueFailed,
      ),
    );
    expect(msg.toLowerCase(), contains('creating your npc'));
    expect(msg.toLowerCase(), isNot(contains('enqueue')));
  });

  test('game action with game features off says how to turn them on', () {
    final msg = userFacingApiMessage(
      const ApiException(
        type: ApiExceptionType.forbidden,
        message: 'You do not have permission to perform this action.',
        statusCode: 403,
        errorCode: ApiErrorCodes.gameModeOff,
      ),
    );
    expect(msg, 'Game features are off. Turn them on in Settings to play.');
  });

  test('formats nested details field errors', () {
    final msg = userFacingApiMessage(
      ApiException.validation(
        message: 'Request failed.',
        statusCode: 422,
        errorCode: ApiErrorCodes.validationError,
        errors: {
          'details': {
            'opening_line': ['Ensure this field has at least 3 characters.'],
          },
        },
      ),
      options: const ApiUserMessageOptions(
        fieldLabels: {'opening_line': 'Opening line'},
      ),
    );
    expect(msg, startsWith('Opening line:'));
  });

  test('PvP create refusal (409 / 403 detail) reaches the player', () {
    const fallback = 'Failed to send. Please try again.';
    for (final (type, status, detail) in [
      (
        ApiExceptionType.unknown,
        409,
        'There is already an active challenge between you two',
      ),
      (ApiExceptionType.forbidden, 403, 'You cannot challenge this player'),
    ]) {
      expect(
        userFacingApiMessage(
          ApiException(type: type, message: detail, statusCode: status),
          options: const ApiUserMessageOptions(fallback: fallback),
        ),
        detail,
      );
    }
  });
}
