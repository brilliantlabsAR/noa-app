import 'package:flutter_riverpod/flutter_riverpod.dart';

/// True while the tour's Settings step has Settings open for the Privacy
/// coach. The AI model section stays visible then, even with every model
/// already on the phone, so the coach always has its target.
final settingsPrivacyTourStepProvider =
    NotifierProvider<SettingsPrivacyTourStepNotifier, bool>(
      SettingsPrivacyTourStepNotifier.new,
    );

class SettingsPrivacyTourStepNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool active) {
    if (state != active) {
      state = active;
    }
  }
}
