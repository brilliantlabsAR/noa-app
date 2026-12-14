import 'dart:async';

import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

/// Service for managing iOS Bluetooth state restoration
class BluetoothRestorationService {
  static final BluetoothRestorationService instance =
      BluetoothRestorationService._();

  BluetoothRestorationService._();

  final _log = Logger('BluetoothRestorationService');

  static const _channel = MethodChannel(
    'xyz.brilliant.noa/bluetooth_restoration',
  );

  // Callbacks for restoration events
  Function(String uuid, String name)? _onPeripheralRestored;
  Function(String uuid, String name)? _onSavedPeripheralFound;
  Function()? _onBluetoothRestoration;

  /// Initialize the restoration service with callbacks
  void initialize({
    required Function(String uuid, String name) onPeripheralRestored,
    required Function(String uuid, String name) onSavedPeripheralFound,
    required Function() onBluetoothRestoration,
  }) {
    _onPeripheralRestored = onPeripheralRestored;
    _onSavedPeripheralFound = onSavedPeripheralFound;
    _onBluetoothRestoration = onBluetoothRestoration;

    _channel.setMethodCallHandler(_handleMethodCall);
    _log.info('Bluetooth restoration service initialized');
  }

  Future<void> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'onPeripheralRestored':
        final args = call.arguments as Map<dynamic, dynamic>;
        final uuid = args['uuid'] as String;
        final name = args['name'] as String;
        _log.info('Peripheral restored: $name ($uuid)');
        _onPeripheralRestored?.call(uuid, name);
        break;

      case 'onSavedPeripheralFound':
        final args = call.arguments as Map<dynamic, dynamic>;
        final uuid = args['uuid'] as String;
        final name = args['name'] as String;
        _log.info('Saved peripheral found: $name ($uuid)');
        _onSavedPeripheralFound?.call(uuid, name);
        break;

      case 'onBluetoothRestoration':
        _log.info('App launched for Bluetooth restoration');
        _onBluetoothRestoration?.call();
        break;

      default:
        _log.warning('Unknown method call: ${call.method}');
    }
  }

  /// Save a peripheral identifier for state restoration
  Future<void> savePeripheralIdentifier(
    String uuid, {
    required String name,
  }) async {
    try {
      await _channel.invokeMethod('savePeripheralIdentifier', {
        'uuid': uuid,
        'name': name,
      });
      _log.info('Saved peripheral: $name ($uuid)');
    } catch (e) {
      _log.warning('Failed to save peripheral: $e');
    }
  }

  /// Clear saved peripheral
  Future<void> clearSavedPeripheral() async {
    try {
      await _channel.invokeMethod('clearSavedPeripheral');
      _log.info('Cleared saved peripheral');
    } catch (e) {
      _log.warning('Failed to clear saved peripheral: $e');
    }
  }

  /// Get saved peripheral identifier
  Future<SavedPeripheral?> getSavedPeripheralIdentifier() async {
    try {
      final result = await _channel.invokeMethod<Map>(
        'getSavedPeripheralIdentifier',
      );
      if (result != null) {
        return SavedPeripheral(
          uuid: result['uuid'] as String,
          name: result['name'] as String,
        );
      }
    } catch (e) {
      _log.warning('Failed to get saved peripheral: $e');
    }
    return null;
  }

  /// Check if there's a saved peripheral
  Future<bool> hasSavedPeripheral() async {
    final saved = await getSavedPeripheralIdentifier();
    return saved != null;
  }
}

/// Saved peripheral information
class SavedPeripheral {
  final String uuid;
  final String name;

  SavedPeripheral({required this.uuid, required this.name});
}
