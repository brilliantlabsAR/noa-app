import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/user_prefs.dart';

final _log = Logger('WelcomeIntro');

/// Whether the Ask / Make / Play welcome was seen on this phone.
///
/// The router shows the welcome before consent and login until this is true.
/// Device-local and never cleared on sign-out, so it shows once per install.
/// A signed-in session never sees it (people updating the app skip it).
final welcomeIntroSeenProvider = NotifierProvider<WelcomeIntroSeen, bool>(
  WelcomeIntroSeen.new,
);

class WelcomeIntroSeen extends Notifier<bool> {
  @override
  bool build() => UserPrefs().welcomeIntroSeen;

  Future<void> markSeen() async {
    if (state) {
      return;
    }
    await UserPrefs().saveWelcomeIntroSeen(true);
    state = true;
    _log.info('[WELCOME] seen');
  }
}
