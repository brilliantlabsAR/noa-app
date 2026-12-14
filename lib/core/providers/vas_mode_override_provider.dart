import 'package:logging/logging.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'vas_mode_override_provider.g.dart';

final _log = Logger('VasModeOverrideProvider');

/// Persistent Riverpod notifier for the Developer Tools voice-pipeline
/// override (Auto / Hybrid / Full On-Device).
///
/// Reads from [UserPrefs.vasModeOverride] on first build and keeps
/// [VasCapability.setModeOverride] in sync whenever the value changes.
///
/// **Changing the override is only allowed while no device is connected**
/// (same rule as the On-Device Models toggle — the UI enforces this), so
/// running models never need mid-session teardown. The next session join
/// resolves `VoiceSessionMode` through the overridden capability gates.
@Riverpod(keepAlive: true)
class VasModeOverrideNotifier extends _$VasModeOverrideNotifier {
  @override
  VasModeOverride build() {
    if (!VasCapability.devPipelineOverrideEnabled) {
      return VasModeOverride.auto;
    }
    final value = VasModeOverride.fromName(UserPrefs().vasModeOverride);
    VasCapability.setModeOverride(value);
    _log.info('[VAS] Pipeline mode override: ${value.name}');
    return value;
  }

  /// Set the override, persist it, and sync [VasCapability].
  Future<void> setOverride(VasModeOverride override) async {
    if (!VasCapability.devPipelineOverrideEnabled) {
      _log.warning('[VAS] Pipeline override disabled for production — ignored');
      return;
    }
    if (state == override) {
      return;
    }
    state = override;
    await UserPrefs().saveVasModeOverride(override.name);
    VasCapability.setModeOverride(override);
    _log.info('[VAS] Pipeline mode override → ${override.name}');
  }
}
