import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/bluetooth/widgets/bluetooth_inline_panel.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/prefs/providers/pref_catalog_provider.dart';
import 'package:noa/features/profile/widgets/settings_about_section.dart';
import 'package:noa/features/profile/widgets/settings_account_section.dart';
import 'package:noa/features/profile/widgets/settings_app_version_badge.dart';
import 'package:noa/features/profile/widgets/settings_audio_output_section.dart';
import 'package:noa/features/profile/widgets/settings_game_section.dart';
import 'package:noa/features/profile/widgets/settings_halo_section.dart';
import 'package:noa/features/profile/widgets/settings_plan_section.dart';
import 'package:noa/features/profile/widgets/settings_voice_conversation_section.dart';
import 'package:noa/widgets/components/base_button.dart';
import 'package:noa/widgets/global/header_aware_content.dart';
import 'package:logging/logging.dart';

final _log = Logger('SettingsPage');

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key, this.externalController});

  final ScrollController? externalController;

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  static const _bottomPadding = EdgeInsets.only(
    left: 16,
    right: 16,
    bottom: 18,
  );
  static const _logoutButtonHeight = 48.0;

  late final ScrollController _internalScrollController;

  // Single source of truth for the in-flight logout attempt. Kept local
  // (rather than trusting only the provider's isAuthLoading) so the button
  // disables on the very first frame after tap, before the async notifier
  // call has a chance to update global state.
  bool _isLoggingOut = false;

  @override
  void initState() {
    super.initState();
    _internalScrollController = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      ref.read(prefCatalogProvider.notifier).ensureLoaded();
    });
  }

  @override
  void dispose() {
    _internalScrollController.dispose();
    super.dispose();
  }

  Future<void> _handleLogout(bool alreadyLoggingOut) async {
    if (_isLoggingOut || alreadyLoggingOut) {
      return;
    }

    setState(() => _isLoggingOut = true);

    // Local logout (clearing session/state) should be treated as always-
    // succeeds — it's what actually gets the user out and redirected.
    // Remote teardown (LiveKit, BLE, FCM token revoke) is best-effort and
    // must not block or fail the user-facing logout.
    try {
      await ref.read(appStateManagerProvider.notifier).logout();
      // Success path: router redirect unmounts this page. No setState needed.
    } catch (error, stackTrace) {
      // If we get here, something in the *local* state clear itself failed
      // (rare — e.g. secure storage write error), not just a network hiccup.
      // Log it for visibility, but still don't trap the user on this screen.
      _logLogoutError(error, stackTrace);
      if (!mounted) return;
      setState(() => _isLoggingOut = false);
    }
  }

  void _logLogoutError(Object error, StackTrace stackTrace) {
    // Wire into existing logging/crash reporting.
    _log.warning('Logout error: $error');
  }

  @override
  Widget build(BuildContext context) {
    final isLoggingOut = ref.watch(
      appStateManagerProvider.select((s) => s.isAuthLoading),
    );
    final logoutDisabled = _isLoggingOut || isLoggingOut;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusScope.of(context).unfocus(),
        child: HeaderAwareListView(
          controller: widget.externalController ?? _internalScrollController,
          padding: _bottomPadding,
          suppressHeaderPadding: widget.externalController != null,
          useBottomSafeArea: false,
          children: [
            const BluetoothInlinePanel(),
            const SettingsAudioOutputSection(),
            SettingsHaloSection(
              attachCoachMarkKey: widget.externalController != null,
            ),
            const SettingsPlanSection(),
            const SettingsVoiceConversationSection(),
            const SettingsAccountSection(),
            const SettingsGameSection(),
            const SettingsAboutSection(),
            const SizedBox(height: 8),
            Semantics(
              button: true,
              label: logoutDisabled ? 'Logging out' : 'Log out',
              child: BaseButton(
                text: 'LOG OUT',
                width: double.infinity,
                height: _logoutButtonHeight,
                primaryColor: AppColors.accentColor,
                fillOpacity: 0.85,
                animatedGlow: !logoutDisabled,
                glowColor: AppColors.accentColor.withValues(alpha: 0.7),
                loading: logoutDisabled,
                enabled: !logoutDisabled,
                onPressed: () => _handleLogout(isLoggingOut),
              ),
            ),
            const SizedBox(height: 16),
            const SettingsAppVersionBadge(),
            const SizedBox(height: 16),
            SizedBox(height: MediaQuery.of(context).viewInsets.bottom),
          ],
        ),
      ),
    );
  }
}
