import 'package:noa/core/constants/audio_constants.dart';

/// Audio output routes allowed for the current Halo / Phone device mode.
abstract final class AudioRouteDeviceMode {
  AudioRouteDeviceMode._();

  /// Halo glasses speaker over BLE — only valid in Halo mode.
  static bool isHaloGlassesRoute(String route) =>
      route == AudioConstants.bluetooth;

  /// Wired / BT phone headphones (Android Halo mode UI only).
  static bool isHeadphonesRoute(String route) =>
      route == AudioConstants.headphones;

  /// Phone loudspeaker / earpiece.
  static bool isPhoneSpeakerRoute(String route) =>
      route == AudioConstants.speaker || route == AudioConstants.earpiece;

  /// Default when no preference is stored (fresh install / cleared prefs).
  static const String defaultRoute = AudioConstants.speaker;

  /// Default route when entering Phone mode from an incompatible selection.
  static const String phoneModeDefault = defaultRoute;

  /// Whether [route] is valid for the active device mode.
  static bool isRouteAllowed({required String route, required bool phoneMode}) {
    if (route == AudioConstants.none) {
      return true;
    }
    if (phoneMode) {
      return isPhoneSpeakerRoute(route) || route == AudioConstants.auto;
    }
    return isHaloGlassesRoute(route) ||
        isHeadphonesRoute(route) ||
        isPhoneSpeakerRoute(route) ||
        route == AudioConstants.auto;
  }

  static String normalizeRoute({
    required String route,
    required bool phoneMode,
  }) {
    if (route == AudioConstants.none) {
      return route;
    }
    if (!isRouteAllowed(route: route, phoneMode: phoneMode)) {
      return defaultRoute;
    }
    if (!isRouteVisibleForMode(routeValue: route, phoneMode: phoneMode)) {
      return defaultRoute;
    }
    return route;
  }

  /// Halo mode: Mute, Halo, Headphones (Android), Phone. Phone mode: Mute, Phone.
  static bool isRouteVisibleForMode({
    required String routeValue,
    required bool phoneMode,
  }) {
    if (routeValue == AudioConstants.none) {
      return true;
    }
    if (phoneMode) {
      return routeValue == AudioConstants.speaker;
    }
    return routeValue == AudioConstants.bluetooth ||
        routeValue == AudioConstants.headphones ||
        routeValue == AudioConstants.speaker;
  }

  /// Halo BLE speaker volume — not phone headphones (separate audio stack).
  static bool showsHaloVolumeSlider({
    required String route,
    required bool phoneMode,
  }) {
    if (phoneMode) {
      return false;
    }
    return isHaloGlassesRoute(route);
  }

  /// Profile API stores headphones as `bluetooth`; local prefs keep `headphones`.
  static String profileApiRoute(String route) {
    if (route == AudioConstants.headphones) {
      return AudioConstants.bluetooth;
    }
    return route;
  }

  /// Whether a profile `audioOutputRoute` should overwrite local prefs.
  ///
  /// The API collapses [AudioConstants.headphones] into [AudioConstants.bluetooth],
  /// so a profile round-trip must not clobber a local headphones selection.
  static bool shouldApplyProfileAudioRoute({
    required String localRoute,
    required String profileRoute,
  }) {
    if (profileRoute.isEmpty) {
      return false;
    }
    if (localRoute == profileRoute) {
      return false;
    }
    if (localRoute == AudioConstants.headphones &&
        profileRoute == AudioConstants.bluetooth) {
      return false;
    }
    return true;
  }
}
