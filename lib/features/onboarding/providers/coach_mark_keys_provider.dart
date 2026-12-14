import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'coach_mark_keys_provider.g.dart';

/// Shared GlobalKeys for the home page elements that need coach marks
/// or measurement. Kept alive so they survive rebuilds.
@Riverpod(keepAlive: true)
class CoachMarkKeys extends _$CoachMarkKeys {
  @override
  HomeCoachMarkKeys build() => HomeCoachMarkKeys();
}

/// Holds GlobalKeys for home page elements targeted by the coach mark
/// walkthrough. These are assigned to the actual widgets in their
/// respective build methods.
class HomeCoachMarkKeys {
  /// The dock's Halo tile, which opens Settings.
  final GlobalKey haloTileKey = GlobalKey(debugLabel: 'coach_halo_tile');

  /// The Settings sheet's grab handle (swipe down there to close).
  final GlobalKey settingsSheetHandleKey = GlobalKey(
    debugLabel: 'coach_settings_handle',
  );
  final GlobalKey avatarKey = GlobalKey(debugLabel: 'coach_avatar');
  final GlobalKey bubbleKey = GlobalKey(debugLabel: 'coach_bubble');
  final GlobalKey textInputKey = GlobalKey(debugLabel: 'coach_text_input');

  /// Key for the Halo settings CTA that starts BLE scanning.
  final GlobalKey scanButtonKey = GlobalKey(debugLabel: 'coach_scan_button');

  /// Phone-track: Start Voice Session button in Settings.
  final GlobalKey startVoiceSessionKey = GlobalKey(
    debugLabel: 'coach_start_voice_session',
  );

  /// Friend-search field only (not the typeahead list above it).
  final GlobalKey friendSearchFieldKey = GlobalKey(
    debugLabel: 'coach_friend_search_field',
  );

  /// Speaker-ID enrollment panel inside Settings.
  final GlobalKey speakerEnrollmentKey = GlobalKey(
    debugLabel: 'coach_speaker_enrollment',
  );

  /// Settings Bluetooth panel's model download list (first-run wait coach).
  final GlobalKey modelDownloadListKey = GlobalKey(
    debugLabel: 'coach_model_download_list',
  );

  /// Settings "AI MODEL DOWNLOAD" section (tour Privacy coach).
  final GlobalKey aiModelsSectionKey = GlobalKey(
    debugLabel: 'coach_ai_models_section',
  );

  /// Key for the "Watch Video" row in the settings page.
  /// Used by the troubleshoot coach mark to highlight the section.
  final GlobalKey watchVideoKey = GlobalKey(debugLabel: 'coach_watch_video');

  /// Worlds / Home shared map spotlight (Local, Global, clusters).
  final GlobalKey worldMapKey = GlobalKey(debugLabel: 'coach_world_map');

  /// Box over the native self pin on the map ("Open Attributes" after the
  /// hatch, when the Flutter avatar layer is hidden).
  final GlobalKey selfPinSpotlightKey = GlobalKey(
    debugLabel: 'coach_self_pin_spotlight',
  );

  /// 👾 Play (Play hub: friends, challenge a friend, connections).
  final GlobalKey playButtonKey = GlobalKey(debugLabel: 'coach_play_button');

  /// Center hole on the map so Global/Local coaches have a visible spotlight
  /// (full-map [worldMapKey] is screen-sized, so the hint sits off-screen).
  final GlobalKey worldMapSpotlightKey = GlobalKey(
    debugLabel: 'coach_world_map_spotlight',
  );

  /// MiniApps Library / Store / Create controls row.
  final GlobalKey miniAppsTabsRowKey = GlobalKey(
    debugLabel: 'coach_mini_apps_tabs',
  );

  /// MiniApps downloaded programs area (Library tab body).
  final GlobalKey miniAppsLibraryAreaKey = GlobalKey(
    debugLabel: 'coach_mini_apps_library_area',
  );

  /// Growth HUD Attributes card (post-hatch tour).
  final GlobalKey growthHudCardKey = GlobalKey(
    debugLabel: 'coach_growth_hud_card',
  );

  /// Attributes nested scroll body inside the Growth HUD card.
  final GlobalKey growthHudAttributesScrollKey = GlobalKey(
    debugLabel: 'coach_growth_hud_attributes_scroll',
  );
}
