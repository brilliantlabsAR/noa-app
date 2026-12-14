/// Model for parsing device version information from Frame responses
///
/// Parses the format: "f_v:X|a_v:Y|p_v:Z" where:
/// - f_v: Firmware version
/// - a_v: App version
/// - p_v: Package version
/// - eui: the Halo's EUI-64 (`frame.get_eui()`, Lua from build 107; absent
///   on older scripts)
class DeviceVersionInfo {
  /// Firmware version string
  final String firmwareVersion;

  /// App version string
  final String appVersion;

  /// Package version string
  final String pkgVersion;

  /// The Halo's EUI-64, 16 hex characters; empty when the script sent none.
  final String eui;

  DeviceVersionInfo({
    required this.firmwareVersion,
    required this.appVersion,
    required this.pkgVersion,
    this.eui = '',
  });

  /// Parse device response format: "f_v:version|a_v:version|p_v:version"
  ///
  /// Example: "f_v:1.2.3|a_v:2.0.1|p_v:3.1.0"
  ///
  /// Returns a DeviceVersionInfo with empty strings for any missing fields
  factory DeviceVersionInfo.fromDeviceResponse(String response) {
    final parts = response.split('|');
    final Map<String, String> versions = {};

    for (final part in parts) {
      final kv = part.split(':');
      if (kv.length == 2) {
        versions[kv[0]] = kv[1];
      }
    }

    return DeviceVersionInfo(
      firmwareVersion: versions['f_v'] ?? '',
      appVersion: versions['a_v'] ?? '',
      pkgVersion: versions['p_v'] ?? '',
      eui: (versions['eui'] ?? '').trim(),
    );
  }

  /// Check if all version fields are present (non-empty)
  bool get isComplete =>
      firmwareVersion.isNotEmpty &&
      appVersion.isNotEmpty &&
      pkgVersion.isNotEmpty;

  /// Check if any version field is present
  bool get hasAnyVersion =>
      firmwareVersion.isNotEmpty ||
      appVersion.isNotEmpty ||
      pkgVersion.isNotEmpty;

  @override
  String toString() {
    return 'DeviceVersionInfo(firmware: $firmwareVersion, app: $appVersion, pkg: $pkgVersion, eui: $eui)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is DeviceVersionInfo &&
        other.firmwareVersion == firmwareVersion &&
        other.appVersion == appVersion &&
        other.pkgVersion == pkgVersion &&
        other.eui == eui;
  }

  @override
  int get hashCode =>
      firmwareVersion.hashCode ^
      appVersion.hashCode ^
      pkgVersion.hashCode ^
      eui.hashCode;
}
