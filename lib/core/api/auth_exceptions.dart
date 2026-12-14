/// Thrown when the user's account has been blocked or deactivated.
class UserBlockedException implements Exception {
  const UserBlockedException([this.message]);

  final String? message;

  @override
  String toString() =>
      message ??
      'Your account has been deleted/deactivated. Please contact our support team.';
}
