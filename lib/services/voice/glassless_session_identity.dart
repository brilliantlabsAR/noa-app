/// Pure rules for Phone (glassless) vs Halo capture identity after VAS load.
///
/// When the user is in Phone mode, leftover BLE GATT must not steal the
/// session onto the Halo capture path.
abstract final class GlasslessSessionIdentity {
  GlasslessSessionIdentity._();

  /// Device used for VAS_LOAD capture / enrollment identity.
  ///
  /// [phoneMode] always returns null — never fall back to a BLE device.
  static T? resolveVasLoadDevice<T>({
    required bool phoneMode,
    required T? liveKitDevice,
    required T? bluetoothConnectedDevice,
  }) {
    if (phoneMode) {
      return null;
    }
    return liveKitDevice ?? bluetoothConnectedDevice;
  }

  /// True when this session should start the phone mic (not Halo capture).
  static bool isGlasslessPhoneSession({
    required bool phoneMode,
    required Object? device,
  }) {
    return phoneMode && device == null;
  }
}
