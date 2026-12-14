import 'package:freezed_annotation/freezed_annotation.dart';

part 'device_history.freezed.dart';
part 'device_history.g.dart';

/// Model for storing device connection history
@freezed
sealed class DeviceHistory with _$DeviceHistory {
  const factory DeviceHistory({
    required String id, // Device remote ID
    required String name, // Device name (e.g., "Frame", "Halo")
    required String macAddress, // MAC address for unique identification
    required DateTime lastConnected, // Last connection timestamp
    @Default('frame') String type, // Device type: 'frame' or 'halo'
    @Default(null) String? firmwareVersion, // Last known firmware version
    @Default(null) String? nickname, // User-defined nickname for the device
  }) = _DeviceHistory;

  factory DeviceHistory.fromJson(Map<String, dynamic> json) =>
      _$DeviceHistoryFromJson(json);
}
