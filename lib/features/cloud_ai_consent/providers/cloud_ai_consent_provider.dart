import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/user_prefs.dart';

final _log = Logger('CloudAiConsent');

/// Whether cloud AI sharing is allowed on this phone.
///
/// Asked before login (the router sends every route to the consent page
/// until this is true). Withdrawing clears it and the caller signs out, so
/// the next sign-in asks again. Also read by the LiveKit token fetch as a
/// hard stop, so no cloud session can start without it.
final cloudAiConsentProvider = NotifierProvider<CloudAiConsent, bool>(
  CloudAiConsent.new,
);

class CloudAiConsent extends Notifier<bool> {
  @override
  bool build() => UserPrefs().cloudAiConsentAccepted;

  Future<void> accept() async {
    await UserPrefs().saveCloudAiConsentAccepted(true);
    state = true;
    _log.info('[CLOUD_AI_CONSENT] accepted');
  }

  Future<void> withdraw() async {
    await UserPrefs().saveCloudAiConsentAccepted(false);
    state = false;
    _log.info('[CLOUD_AI_CONSENT] withdrawn');
  }
}
