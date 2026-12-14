import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/profile/widgets/cloud_ai_consent_settings_tile.dart';
import 'package:noa/features/profile/providers/email_verification_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/profile/utils/settings_delete_account_dialog.dart';
import 'package:noa/features/profile/widgets/email_verification_sheet.dart';
import 'package:noa/features/profile/widgets/settings_list_tile.dart';
import 'package:noa/features/profile/widgets/settings_auto_photos_tile.dart';
import 'package:noa/features/profile/widgets/settings_live_location_tile.dart';
import 'package:noa/widgets/collapsible_container.dart';
import 'package:noa/features/profile/widgets/user_info_card.dart';

/// Collapsed-by-default account settings: display name, email, delete.
///
/// Identity comes from central [userInfoProvider] (MMKV → API via ensureLoaded).
class SettingsAccountSection extends ConsumerStatefulWidget {
  const SettingsAccountSection({super.key});

  @override
  ConsumerState<SettingsAccountSection> createState() =>
      _SettingsAccountSectionState();
}

class _SettingsAccountSectionState
    extends ConsumerState<SettingsAccountSection> {
  bool _ensureRequested = false;

  @override
  Widget build(BuildContext context) {
    final isLoggedIn = ref.watch(
      appStateManagerProvider.select((s) => s.isLoggedIn),
    );
    final email = ref.watch(currentUserEmailProvider);
    final displayNameRaw = ref.watch(currentUserDisplayNameProvider);
    final profile = ref.watch(profileProvider).value;

    final displayEmail = !isLoggedIn
        ? 'Not logged in'
        : (email.isNotEmpty ? email : '—');
    final displayName = !isLoggedIn ? 'Not logged in' : displayNameRaw;
    final emailVerified = profile?.emailVerified ?? true;

    if (isLoggedIn && !_ensureRequested) {
      _ensureRequested = true;
      Future.microtask(() {
        ref.read(userInfoProvider.notifier).ensureLoaded();
      });
    }

    final divider = Divider(
      height: 1,
      thickness: 0.3,
      color: Theme.of(context).dividerColor,
    );

    return CollapsibleContainer(
      title: 'Account Settings',
      initiallyExpanded: false,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UserInfoCard(
            displayName: displayName,
            email: displayEmail,
            emailVerified: !isLoggedIn || emailVerified,
            onVerifyEmail: isLoggedIn && !emailVerified
                ? () => _openEmailVerification(displayEmail)
                : null,
          ),
          divider,
          if (isLoggedIn) ...[
            const SettingsLiveLocationTile(),
            divider,
            const SettingsAutoPhotosTile(),
            divider,
            const CloudAiConsentSettingsTile(),
            divider,
          ],
          SettingsListTile(
            title: 'Delete Account',
            titleColor: Colors.red,
            onTap: () => showDeleteAccountDialog(context, ref),
            suffix: const Icon(
              Icons.chevron_right,
              color: Colors.red,
              size: 20,
            ),
            showChevron: false,
          ),
        ],
      ),
    );
  }

  void _openEmailVerification(String email) {
    final profileEmail = ref.read(profileProvider).value?.email ?? email;
    ref
        .read(emailVerificationProvider.notifier)
        .prepareFromProfile(email: profileEmail);
    showEmailVerificationSheet(context, ref);
  }
}
