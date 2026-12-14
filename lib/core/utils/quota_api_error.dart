import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/utils/api_user_message.dart';
import 'package:noa/widgets/subscription_limit_dialog.dart';

const String quotaExceededErrorCode = 'quota_exceeded';

ApiException? apiExceptionFrom(Object? error) {
  if (error is ApiException) {
    return error;
  }
  return null;
}

/// HTTP 402 from usage-server-backed game enqueue endpoints.
bool isQuotaExceededApiError(Object? error) {
  final api = apiExceptionFrom(error);
  if (api == null) {
    return false;
  }
  if (api.statusCode == 402) {
    return true;
  }
  return api.errorCode == quotaExceededErrorCode;
}

/// User-facing copy from a quota-denied API response.
String quotaExceededMessage(Object? error, {String? fallback}) {
  final api = apiExceptionFrom(error);
  if (api == null) {
    return fallback ?? 'This feature is not available right now.';
  }
  return quotaUserMessage(api.message);
}

/// Shows the daily-limit prompt when [error] is a quota denial. Returns true if handled.
///
/// Pass [ref] from a Riverpod [Ref]/[WidgetRef]; dialog uses [ref.read].
bool showGameQuotaErrorIfNeeded(Object? error, [Ref? ref]) {
  if (!isQuotaExceededApiError(error)) {
    return false;
  }
  if (ref != null) {
    // ignore: discarded_futures
    SubscriptionLimitPrompt.showIfNeeded(ref.read, force: true);
  } else {
    // ignore: discarded_futures
    showSubscriptionLimitDialog();
  }
  return true;
}
