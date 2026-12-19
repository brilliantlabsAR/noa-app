import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/constants/api_error_codes.dart';
import 'package:noa/core/utils/quota_display.dart';

/// Options for [userFacingApiMessage].
class ApiUserMessageOptions {
  const ApiUserMessageOptions({
    this.fallback,
    this.fieldLabels = const {},
    this.preferServerMessageForCodes = const {},
  });

  /// Used when nothing better is known.
  final String? fallback;

  /// Maps API field keys → human labels for validation ``details`` / ``errors``.
  final Map<String, String> fieldLabels;

  /// When set, use the server ``message`` for these ``errorCode``s (already
  /// written for humans on the backend).
  final Set<String> preferServerMessageForCodes;
}

/// Central user-facing copy for API / network failures.
///
/// Priority:
/// 1. Known [ApiException.errorCode] registry
/// 2. Field validation details
/// 3. Safe server message (when not generic / technical)
/// 4. [ApiExceptionType] defaults
/// 5. [ApiUserMessageOptions.fallback]
String userFacingApiMessage(
  Object error, {
  ApiUserMessageOptions options = const ApiUserMessageOptions(),
}) {
  if (error is! ApiException) {
    return options.fallback ?? 'Something went wrong. Please try again.';
  }

  final code = error.errorCode?.trim();
  if (code != null && code.isNotEmpty) {
    if (options.preferServerMessageForCodes.contains(code) &&
        !_isGenericApiMessage(error.message)) {
      return error.message.trim();
    }
    final byCode = _messageForErrorCode(code, error);
    if (byCode != null) {
      return byCode;
    }
  }

  // Transport failures: never surface raw socket / DNS strings.
  if (error.type == ApiExceptionType.network ||
      error.type == ApiExceptionType.timeout ||
      error.type == ApiExceptionType.cancelled) {
    return _messageForType(error, options.fallback);
  }

  final fromFields = formatApiFieldErrors(
    error.errors,
    fieldLabels: options.fieldLabels,
  );
  if (fromFields != null) {
    return fromFields;
  }

  // Legacy game bodies used ``message`` without ``errorCode``.
  final legacy = _legacyMessageHint(error.message);
  if (legacy != null) {
    return legacy;
  }

  if (!_isGenericApiMessage(error.message) && !_looksTechnical(error.message)) {
    return error.message.trim();
  }

  return _messageForType(error, options.fallback);
}

/// Formats DRF-style field maps into a single short line.
String? formatApiFieldErrors(
  Map<String, dynamic>? errors, {
  Map<String, String> fieldLabels = const {},
}) {
  if (errors == null || errors.isEmpty) {
    return null;
  }

  // Platform exception handler nests serializer errors under ``details``.
  final nested = errors['details'];
  if (nested is Map<String, dynamic>) {
    return formatApiFieldErrors(nested, fieldLabels: fieldLabels);
  }

  for (final entry in errors.entries) {
    // `message` is envelope text unless it carries a field's error list
    // (the player NPC form has a field by that name).
    if (entry.key == 'details' ||
        entry.key == 'errorCode' ||
        (entry.key == 'message' && entry.value is! List)) {
      continue;
    }
    final label = fieldLabels[entry.key] ?? _defaultFieldLabel(entry.key);
    final value = entry.value;
    String detail;
    if (value is List && value.isNotEmpty) {
      detail = value.first.toString();
    } else if (value is Map) {
      detail = value.values.isNotEmpty
          ? value.values.first.toString()
          : value.toString();
    } else {
      detail = value.toString();
    }
    detail = detail.trim();
    if (detail.isEmpty) {
      continue;
    }
    return '$label: $detail';
  }
  return null;
}

String? _messageForErrorCode(String code, ApiException error) {
  switch (code) {
    case ApiErrorCodes.quotaExceeded:
      return quotaUserMessage(error.message);
    case ApiErrorCodes.playerNpcUserNotFound:
      return 'That person was not found. Pick yourself or a friend.';
    case ApiErrorCodes.playerNpcNotFriend:
      return 'You can only place an NPC on yourself or a friend.';
    case ApiErrorCodes.playerNpcNoLocation:
      return 'No saved location for that person yet. '
          'Ask them to turn location on once, or place the NPC on yourself.';
    case ApiErrorCodes.playerNpcEnqueueFailed:
      return 'Could not start creating your NPC. Try again in a moment.';
    case ApiErrorCodes.playerNpcNotFound:
      return 'This NPC is already gone.';
    case ApiErrorCodes.gameModeOff:
      return 'Game features are off. Turn them on in Settings to play.';
    case ApiErrorCodes.gameEnqueueFailed:
      return error.message.trim().isNotEmpty &&
              !_isGenericApiMessage(error.message)
          ? error.message.trim()
          : 'Could not start that request. Try again in a moment.';
    case ApiErrorCodes.narrativeUnavailable:
      return 'Game service is temporarily unavailable. Try again shortly.';
    case ApiErrorCodes.requestTooLarge:
      return 'That is too large to send. Try a smaller photo or file.';
    case ApiErrorCodes.validationError:
      final fields = formatApiFieldErrors(error.errors);
      if (fields != null) {
        return fields;
      }
      if (!_isGenericApiMessage(error.message)) {
        return error.message.trim();
      }
      return 'Please check the form and try again.';
    case ApiErrorCodes.serverError:
      return 'Something went wrong on our side. Try again in a moment.';
    case 'permission_denied':
      return 'You do not have permission to do that.';
    case 'not_authenticated':
    case 'authentication_failed':
      return 'Your session expired. Sign in again and try again.';
    case 'billing_already_subscribed':
      return error.message.trim().isNotEmpty
          ? error.message.trim()
          : 'That is already active on your account.';
    case 'invalid_realtime_key':
      return 'That API key looks invalid. Check it and try again.';
    default:
      // Prefer human server message when backend already localized it.
      if (!_isGenericApiMessage(error.message) &&
          !_looksTechnical(error.message)) {
        return error.message.trim();
      }
      return null;
  }
}

String _messageForType(ApiException e, String? fallback) {
  switch (e.type) {
    case ApiExceptionType.network:
      return 'No internet connection. Check your network and try again.';
    case ApiExceptionType.timeout:
      return 'That took too long. Check your connection and try again.';
    case ApiExceptionType.cancelled:
      return 'Request was cancelled. Try again when you are ready.';
    case ApiExceptionType.auth:
      return 'Your session expired. Sign in again and try again.';
    case ApiExceptionType.forbidden:
      if (e.statusCode == 402) {
        return quotaUserMessage(e.message);
      }
      return 'You do not have permission to do that.';
    case ApiExceptionType.notFound:
      return 'We could not find what you were looking for.';
    case ApiExceptionType.validation:
      return 'Please check the form and try again.';
    case ApiExceptionType.server:
      if (e.statusCode == 429) {
        return 'Too many requests. Wait a moment and try again.';
      }
      return 'Something went wrong on our side. Try again in a moment.';
    case ApiExceptionType.unknown:
      return fallback ?? 'Something went wrong. Please try again.';
  }
}

/// Substring fallbacks for older game APIs that lacked ``errorCode``.
String? _legacyMessageHint(String? raw) {
  if (raw == null) {
    return null;
  }
  final lower = raw.toLowerCase();
  if (lower.contains('no location available')) {
    return 'No saved location for that person yet. '
        'Ask them to turn location on once, or place the NPC on yourself.';
  }
  if (lower.contains('accepted friend') || lower.contains('must be yourself')) {
    return 'You can only place an NPC on yourself or a friend.';
  }
  if (lower.contains('assignid user not found')) {
    return 'That person was not found. Pick yourself or a friend.';
  }
  if (lower.contains('failed to enqueue')) {
    return 'Could not start that request. Try again in a moment.';
  }
  if (lower.contains('failed to connect to narrative')) {
    return 'Game service is temporarily unavailable. Try again shortly.';
  }
  if (lower.contains('quota exceeded') ||
      lower.contains('feature not permitted')) {
    return quotaUserMessage(raw);
  }
  return null;
}

/// Quota refusal copy: the server's sentence when it wrote one, else the
/// daily-limit line. Usage-service reasons such as
/// `daily_cost_limit_exceeded` are codes, not copy.
String quotaUserMessage(String? serverMessage) {
  final message = serverMessage?.trim() ?? '';
  if (message.isNotEmpty &&
      !_isGenericApiMessage(message) &&
      !_looksTechnical(message)) {
    return message;
  }
  return quotaResetCaption(limitReached: true);
}

/// `snake_case` / `kebab-case` tokens are error codes, never user copy.
bool _looksLikeCode(String message) {
  final trimmed = message.trim();
  return !trimmed.contains(' ') &&
      RegExp(r'^[a-z0-9]+([_-][a-z0-9]+)+$').hasMatch(trimmed);
}

bool _isGenericApiMessage(String message) {
  final trimmed = message.trim().toLowerCase();
  return trimmed.isEmpty ||
      trimmed == 'request failed' ||
      trimmed == 'validation error' ||
      trimmed == 'server error' ||
      trimmed == 'access denied' ||
      trimmed == 'internal server error.' ||
      trimmed == 'internal server error';
}

bool _looksTechnical(String message) {
  if (_looksLikeCode(message)) {
    return true;
  }
  final lower = message.toLowerCase();
  // A whole HTML page (proxy / framework 404) is never user copy.
  if (lower.trimLeft().startsWith('<') ||
      lower.contains('<!doctype') ||
      lower.contains('<html')) {
    return true;
  }
  return lower.contains('traceback') ||
      lower.contains('exception') ||
      lower.contains('dioexception') ||
      lower.contains('status code') ||
      lower.startsWith('server error (') ||
      RegExp(r'\bnull\b').hasMatch(lower) && lower.contains('instance of');
}

String _defaultFieldLabel(String key) {
  switch (key) {
    case 'npc_name':
      return 'NPC name';
    case 'species_form':
      return 'Species / form';
    case 'opening_line':
      return 'Opening line';
    case 'message':
    case 'challenge':
      return 'Message';
    case 'assignID':
      return 'Place on';
    case 'profile_slug':
      return 'NPC';
    case 'non_field_errors':
      return 'Form';
    default:
      return key.replaceAll('_', ' ');
  }
}
