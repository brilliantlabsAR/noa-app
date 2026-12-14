import 'package:noa/features/posts/constants/posts_constants.dart';
import 'package:noa/core/api/api_response.dart';

/// One calm line for a refused post, reply or DM (shown in the overlay,
/// never a popup). [maxChars] fills "Keep it under …".
String postsErrorText(
  Object error, {
  int maxChars = PostsConstants.postMaxChars,
  String? recipientName,
}) {
  if (error is! ApiException) {
    return "Couldn't send. Try again.";
  }
  switch (postsErrorCode(error)) {
    case 'halo_required':
      return 'Posting, replies and messages need a Halo connected in the '
          'last 3 days.';
    case 'terms_required':
    case 'terms_version_mismatch':
      return 'Please accept the posting rules first.';
    case 'empty':
      return 'Write something first.';
    case 'too_long':
      return 'Keep it under $maxChars characters.';
    case 'content_refused':
      return "This can't be posted. Please change it.";
    case 'rate_limited':
      final wait = postsRetryAfter(error);
      if (wait == null || wait <= 0) {
        return "You're sending a lot. Try again in a bit.";
      }
      final minutes = (wait / 60).ceil();
      return minutes <= 1
          ? "You're sending a lot. Try again in a minute."
          : "You're sending a lot. Try again in $minutes min.";
    case 'not_found':
      return 'This post is gone.';
    case 'not_friends':
      return 'You can only message friends.';
    case 'recipient_halo_required':
      final who = recipientName?.trim() ?? '';
      return who.isEmpty
          ? 'They need a Halo to get messages.'
          : '$who needs a Halo to get messages.';
    case 'cannot_dm_self':
      return "You can't message yourself.";
  }
  if (error.type == ApiExceptionType.network ||
      error.type == ApiExceptionType.timeout) {
    return "Couldn't send. Check your connection.";
  }
  return "Couldn't send. Try again.";
}

/// "18 h left" / "45 min left" / "Ending".
String postTimeLeft(DateTime? expiresAt, DateTime now) {
  if (expiresAt == null) {
    return '';
  }
  final left = expiresAt.difference(now);
  if (left.inMinutes < 1) {
    return 'Ending';
  }
  if (left.inMinutes < 60) {
    return '${left.inMinutes} min left';
  }
  return '${left.inHours} h left';
}

/// "now" / "5m" / "3h" / "2d", for a line under a message.
String postAge(DateTime? at, DateTime now) {
  if (at == null) {
    return '';
  }
  final age = now.difference(at);
  if (age.inMinutes < 1) {
    return 'now';
  }
  if (age.inMinutes < 60) {
    return '${age.inMinutes}m';
  }
  if (age.inHours < 24) {
    return '${age.inHours}h';
  }
  return '${age.inDays}d';
}

/// The server's `errorCode`, also for 429 (where the interceptor keeps the
/// body in [ApiException.errors]).
String? postsErrorCode(ApiException e) {
  final fromBody = e.errors?['errorCode']?.toString();
  if (fromBody != null && fromBody.isNotEmpty) {
    return fromBody;
  }
  return e.errorCode;
}

/// Seconds to wait after `rate_limited`, when the server said.
int? postsRetryAfter(ApiException e) {
  final value = e.errors?['retry_after'];
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse(value?.toString() ?? '');
}
