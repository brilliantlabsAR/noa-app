import 'package:flutter_riverpod/flutter_riverpod.dart';

enum UserSendState { connecting, failed }

class UserSendStatus {
  const UserSendStatus({
    required this.text,
    required this.state,
    required this.isVoice,
  });

  final String text;
  final UserSendState state;
  final bool isVoice;
}

/// The user message (typed or spoken) held or refused while Noa's room is
/// down. Drives the soft status (and Resend) under its bubble.
final userSendStatusProvider =
    NotifierProvider<UserSendStatusNotifier, UserSendStatus?>(
      UserSendStatusNotifier.new,
    );

class UserSendStatusNotifier extends Notifier<UserSendStatus?> {
  @override
  UserSendStatus? build() => null;

  void markConnecting(String text, {required bool isVoice}) {
    state = UserSendStatus(
      text: text,
      state: UserSendState.connecting,
      isVoice: isVoice,
    );
  }

  void markFailed(String text, {required bool isVoice}) {
    state = UserSendStatus(
      text: text,
      state: UserSendState.failed,
      isVoice: isVoice,
    );
  }

  void clear() {
    if (state != null) {
      state = null;
    }
  }
}
