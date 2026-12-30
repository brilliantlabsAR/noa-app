import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/audio_constants.dart';

final _log = Logger("AudioManagementService");

/// Service for managing audio routing and Bluetooth audio optimization on Android
class AudioManagementService {
  static AudioManagementService? _instance;
  static const MethodChannel _channel = MethodChannel(
    'xyz.brilliant.noa/audio_management',
  );

  // Stream controllers for audio device events
  final StreamController<BluetoothDeviceEvent> _bluetoothEventController =
      StreamController<BluetoothDeviceEvent>.broadcast();

  /// Last iOS thermal state ('nominal' / 'fair' / 'serious' / 'critical');
  /// 'unknown' until the first read, and always on Android.
  String _thermalState = 'unknown';

  AudioManagementService._internal() {
    _setupMethodChannelHandler();
    unawaited(_refreshThermalState());
  }

  static AudioManagementService get instance {
    _instance ??= AudioManagementService._internal();
    return _instance!;
  }

  /// Stream of Bluetooth device connection/disconnection events
  Stream<BluetoothDeviceEvent> get bluetoothDeviceEvents =>
      _bluetoothEventController.stream;

  /// Current iOS thermal state name, for TTS speed logs. Cached: the plugin
  /// pushes changes, so reading it costs nothing per sentence.
  String get thermalState => _thermalState;

  Future<void> _refreshThermalState() async {
    if (!Platform.isIOS) {
      return;
    }
    try {
      final result = await _channel.invokeMethod<String>('getThermalState');
      _thermalState = result ?? 'unknown';
    } catch (e) {
      _log.warning('Failed to read thermal state: $e');
    }
  }

  void _setupMethodChannelHandler() {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onThermalStateChanged':
          final state = _convertMap(call.arguments)['state'] as String?;
          _thermalState = state ?? 'unknown';
          _log.info('Thermal state → $_thermalState');
          break;

        case 'onBluetoothDeviceConnected':
          final event = BluetoothDeviceEvent.fromMap(
            _convertMap(call.arguments),
            BluetoothDeviceEventType.connected,
          );
          _bluetoothEventController.add(event);
          _log.fine('External audio output connected: ${event.name}');
          break;

        case 'onBluetoothDeviceDisconnected':
          final event = BluetoothDeviceEvent.fromMap(
            _convertMap(call.arguments),
            BluetoothDeviceEventType.disconnected,
          );
          _bluetoothEventController.add(event);
          _log.fine('External audio output disconnected: ${event.name}');
          break;

        default:
          _log.warning("Unknown method call from native: ${call.method}");
      }
    });
  }

  /// Get list of available audio output devices
  Future<List<AudioDevice>> getAvailableAudioDevices() async {
    // Platform check removed to support iOS
    if (!Platform.isAndroid && !Platform.isIOS) {
      return [];
    }

    try {
      final result = await _channel.invokeMethod('getAvailableAudioDevices');
      final devices = (result as List<dynamic>)
          .map((device) => AudioDevice.fromMap(_convertMap(device)))
          .toList();

      _log.info("Found ${devices.length} available audio devices");
      return devices;
    } catch (e) {
      _log.warning("Failed to get available audio devices: $e");
      return [];
    }
  }

  /// Get the currently active audio output device
  Future<AudioDevice?> getCurrentAudioDevice() async {
    // Platform check removed to support iOS
    if (!Platform.isAndroid && !Platform.isIOS) {
      return null;
    }

    try {
      final result = await _channel.invokeMethod('getCurrentAudioDevice');
      final device = AudioDevice.fromMap(_convertMap(result));
      _log.info("Current audio device: ${device.name} (${device.type})");
      return device;
    } catch (e) {
      _log.warning("Failed to get current audio device: $e");
      return null;
    }
  }

  /// What to ask iOS for when a route wants [requested].
  ///
  /// iOS has no separate headphones choice in the app: its "Phone" route is
  /// the speaker route. Forcing the loudspeaker wins over connected headphones
  /// and moves the mic to the phone, so it is only forced while the sound is
  /// on the phone itself. [currentType] is the active output, null if unknown.
  @visibleForTesting
  static String iosDeviceFor(String requested, {String? currentType}) {
    if (requested != AudioConstants.speaker) {
      return requested;
    }
    final onPhone =
        currentType == null ||
        currentType == 'speaker' ||
        currentType == 'receiver';
    return onPhone ? AudioConstants.speaker : AudioConstants.auto;
  }

  /// Set the audio output device
  Future<bool> setAudioDevice(String deviceType) async {
    // Platform check removed to support iOS
    if (!Platform.isAndroid && !Platform.isIOS) {
      return false;
    }

    if (Platform.isIOS && deviceType == AudioConstants.speaker) {
      final current = await getCurrentAudioDevice();
      deviceType = iosDeviceFor(deviceType, currentType: current?.type);
    }

    try {
      final result = await _channel.invokeMethod('setAudioDevice', {
        'deviceType': deviceType,
      });

      final success = result as bool;
      _log.info(
        "Set audio device to '$deviceType': ${success ? 'success' : 'failed'}",
      );
      return success;
    } catch (e) {
      _log.warning("Failed to set audio device to '$deviceType': $e");
      return false;
    }
  }

  /// Check if Bluetooth A2DP device is connected (e.g., Pixel Buds)
  Future<bool> isBluetoothA2dpConnected() async {
    // Platform check removed to support iOS
    if (!Platform.isAndroid && !Platform.isIOS) {
      return false;
    }

    try {
      final result = await _channel.invokeMethod('isBluetoothA2dpConnected');
      final isConnected = result as bool;
      _log.info("Bluetooth A2DP connected: $isConnected");
      return isConnected;
    } catch (e) {
      _log.warning("Failed to check Bluetooth A2DP connection: $e");
      return false;
    }
  }

  /// Prevent Bluetooth SCO mode to avoid conflicts with A2DP audio
  Future<bool> preventBluetoothScoMode() async {
    // Platform check removed to support iOS
    if (!Platform.isAndroid && !Platform.isIOS) {
      return false;
    }

    try {
      final result = await _channel.invokeMethod('preventBluetoothScoMode');
      final success = result as bool;
      _log.info(
        "Prevented Bluetooth SCO mode: ${success ? 'success' : 'failed'}",
      );
      return success;
    } catch (e) {
      _log.warning("Failed to prevent Bluetooth SCO mode: $e");
      return false;
    }
  }

  /// Optimize audio routing for Bluetooth A2DP headphones (like Pixel Buds)
  Future<bool> optimizeForBluetoothHeadphones() async {
    // Platform check removed to support iOS
    if (!Platform.isAndroid && !Platform.isIOS) {
      return false;
    }

    try {
      final result = await _channel.invokeMethod(
        'optimizeForBluetoothHeadphones',
      );
      final success = result as bool;
      _log.info(
        "Optimized for Bluetooth headphones: ${success ? 'success' : 'failed'}",
      );
      return success;
    } catch (e) {
      _log.warning("Failed to optimize for Bluetooth headphones: $e");
      return false;
    }
  }

  /// Get comprehensive Bluetooth audio state information
  Future<BluetoothAudioState?> getBluetoothAudioState() async {
    if (!Platform.isAndroid) {
      return null;
    }

    try {
      final result = await _channel.invokeMethod('getBluetoothAudioState');
      final state = BluetoothAudioState.fromMap(_convertMap(result));
      _log.info(
        "Bluetooth audio state: A2DP=${state.isA2dpConnected}, SCO=${state.isScoOn}",
      );
      return state;
    } catch (e) {
      _log.warning("Failed to get Bluetooth audio state: $e");
      return null;
    }
  }

  /// Automatically handle Bluetooth audio optimization
  /// Call this when Bluetooth devices connect or when starting audio playback
  Future<void> autoOptimizeBluetoothAudio() async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return;
    }

    if (Platform.isIOS) {
      // On iOS, auto optimization just means clearing overrides
      await setAudioDevice(AudioConstants.auto);
      return;
    }

    try {
      final bluetoothState = await getBluetoothAudioState();
      if (bluetoothState == null) {
        return;
      }

      if (bluetoothState.isA2dpConnected) {
        _log.info("A2DP device detected, optimizing audio routing");

        // Prevent SCO mode conflicts
        await preventBluetoothScoMode();

        // Optimize for A2DP headphones
        await optimizeForBluetoothHeadphones();

        // Set audio to Bluetooth device
        await setAudioDevice(AudioConstants.bluetooth);

        _log.info("Bluetooth audio optimization completed");
      } else if (bluetoothState.isScoAvailable) {
        _log.info("Only SCO Bluetooth available, using standard mode");
        await setAudioDevice(AudioConstants.bluetooth);
      } else {
        _log.info("No Bluetooth audio devices available, using speaker");
        await setAudioDevice(AudioConstants.speaker);
      }
    } catch (e) {
      _log.warning("Failed to auto-optimize Bluetooth audio: $e");
    }
  }

  // Helper method to safely convert platform channel maps to Map<String, dynamic>
  static Map<String, dynamic> _convertMap(dynamic map) {
    if (map is Map<String, dynamic>) {
      return map;
    }
    if (map is Map) {
      return Map<String, dynamic>.from(map);
    }
    throw ArgumentError('Expected a Map but got ${map.runtimeType}');
  }

  void dispose() {
    _bluetoothEventController.close();
  }
}

/// Represents an audio output device
class AudioDevice {
  final int id;
  final String name;
  final String type;
  final bool isActive;
  final bool isSource;
  final bool isSink;

  AudioDevice({
    required this.id,
    required this.name,
    required this.type,
    this.isActive = false,
    this.isSource = false,
    this.isSink = false,
  });

  factory AudioDevice.fromMap(Map<String, dynamic> map) {
    return AudioDevice(
      id: map['id'] as int? ?? -1,
      name: map['name'] as String? ?? 'Unknown Device',
      type: map['type'] as String? ?? 'unknown',
      isActive: map['isActive'] as bool? ?? false,
      isSource: map['isSource'] as bool? ?? false,
      isSink: map['isSink'] as bool? ?? false,
    );
  }

  @override
  String toString() {
    return 'AudioDevice(id: $id, name: $name, type: $type, active: $isActive)';
  }
}

/// Represents the state of Bluetooth audio
class BluetoothAudioState {
  final bool isA2dpConnected;
  final bool isScoOn;
  final bool isScoAvailable;
  final int audioMode;
  final bool isSpeakerOn;
  final List<BluetoothDevice> connectedDevices;

  BluetoothAudioState({
    required this.isA2dpConnected,
    required this.isScoOn,
    required this.isScoAvailable,
    required this.audioMode,
    required this.isSpeakerOn,
    required this.connectedDevices,
  });

  factory BluetoothAudioState.fromMap(Map<String, dynamic> map) {
    final devicesList = map['connectedDevices'] as List<dynamic>? ?? [];
    final devices = devicesList
        .map(
          (device) => BluetoothDevice.fromMap(
            AudioManagementService._convertMap(device),
          ),
        )
        .toList();

    return BluetoothAudioState(
      isA2dpConnected: map['isA2dpConnected'] as bool? ?? false,
      isScoOn: map['isScoOn'] as bool? ?? false,
      isScoAvailable: map['isScoAvailable'] as bool? ?? false,
      audioMode: map['audioMode'] as int? ?? 0,
      isSpeakerOn: map['isSpeakerOn'] as bool? ?? false,
      connectedDevices: devices,
    );
  }

  @override
  String toString() {
    return 'BluetoothAudioState(A2DP: $isA2dpConnected, SCO: $isScoOn, Speaker: $isSpeakerOn, Devices: ${connectedDevices.length})';
  }
}

/// Represents a Bluetooth device
class BluetoothDevice {
  final String name;
  final String address;
  final String type;

  BluetoothDevice({
    required this.name,
    required this.address,
    required this.type,
  });

  factory BluetoothDevice.fromMap(Map<String, dynamic> map) {
    return BluetoothDevice(
      name: map['name'] as String? ?? 'Unknown',
      address: map['address'] as String? ?? 'Unknown',
      type: map['type'] as String? ?? 'unknown',
    );
  }

  @override
  String toString() {
    return 'BluetoothDevice(name: $name, address: $address, type: $type)';
  }
}

/// Bluetooth device connection/disconnection event
enum BluetoothDeviceEventType { connected, disconnected }

class BluetoothDeviceEvent {
  final String name;
  final String address;
  final String type;
  final BluetoothDeviceEventType eventType;

  BluetoothDeviceEvent({
    required this.name,
    required this.address,
    required this.type,
    required this.eventType,
  });

  factory BluetoothDeviceEvent.fromMap(
    Map<String, dynamic> map,
    BluetoothDeviceEventType eventType,
  ) {
    return BluetoothDeviceEvent(
      name: map['name'] as String? ?? 'Unknown',
      address: map['address'] as String? ?? 'Unknown',
      type: map['type'] as String? ?? 'unknown',
      eventType: eventType,
    );
  }

  @override
  String toString() {
    return 'BluetoothDeviceEvent(${eventType.name}: $name, $address, $type)';
  }
}
