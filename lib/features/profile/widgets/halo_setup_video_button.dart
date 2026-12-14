import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/profile/widgets/settings_link_row.dart';
import 'package:url_launcher/url_launcher.dart';

/// "Watch Video" row that opens the Halo setup playlist.
///
/// [attachCoachMarkKey] must be true only on the overlay [SettingsPage] instance
/// so [watchVideoKey] is not shared with the IndexedStack copy.
class HaloSetupVideoButton extends ConsumerWidget {
  const HaloSetupVideoButton({super.key, this.attachCoachMarkKey = false});

  final bool attachCoachMarkKey;

  static final Uri _setupVideoUri = Uri.parse(
    'https://youtube.com/playlist?list=PLfbaC5GRVJJhUbszegByyJZztS-FM1v9I',
  );

  Future<void> _openSetupVideo() async {
    await launchUrl(_setupVideoUri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final watchVideoKey = attachCoachMarkKey
        ? ref.watch(coachMarkKeysProvider).watchVideoKey
        : null;

    return KeyedSubtree(
      key: watchVideoKey,
      child: SettingsLinkRow(
        title: 'Watch Video',
        trailingIcon: Icons.open_in_new,
        onTap: _openSetupVideo,
      ),
    );
  }
}
