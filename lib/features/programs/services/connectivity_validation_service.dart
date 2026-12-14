import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'connectivity_validation_service.g.dart';

/// Centralized service for validating node connectivity requirements
/// This service provides a consistent way to check if nodes have the required
/// device connections and provides real-time updates when connectivity changes
@riverpod
class ConnectivityValidationService extends _$ConnectivityValidationService {
  @override
  ConnectivityValidationState build() {
    // Only connection/name — not discoveredDevices / progress (scan churn).
    final ble = ref.watch(
      bluetoothControllerProvider.select(
        (s) => (s.connectionState, s.deviceName),
      ),
    );

    return ConnectivityValidationState(
      isBluetoothConnected: ble.$1 == BluetoothConnectionState.connected,
      bluetoothConnectionState: ble.$1,
      deviceName: ble.$2,
      lastUpdated: DateTime.now(),
    );
  }

  /// Check if a node type requires Bluetooth connectivity
  bool nodeRequiresConnection(String nodeType) {
    return _connectivityRequiredNodes.contains(nodeType);
  }

  /// Get connectivity requirements for a specific node type
  ConnectivityRequirements getNodeRequirements(String nodeType) {
    return ConnectivityRequirements(
      requiresBluetooth: nodeRequiresConnection(nodeType),
      nodeType: nodeType,
      description: _getNodeConnectivityDescription(nodeType),
    );
  }

  /// Validate connectivity for a specific node
  NodeConnectivityResult validateNode(String nodeType, String nodeId) {
    final requirements = getNodeRequirements(nodeType);
    final currentState = state;

    if (!requirements.requiresBluetooth) {
      return NodeConnectivityResult(
        nodeId: nodeId,
        nodeType: nodeType,
        isValid: true,
        hasConnectivityRequirements: false,
        message: 'No connectivity requirements',
        severity: ConnectivitySeverity.none,
      );
    }

    final isConnected = currentState.isBluetoothConnected;
    final connectionState = currentState.bluetoothConnectionState;

    ConnectivitySeverity severity;
    String message;

    if (isConnected) {
      severity = ConnectivitySeverity.success;
      message = 'Halo device connected and ready';
    } else {
      switch (connectionState) {
        case BluetoothConnectionState.connecting:
        case BluetoothConnectionState.scanning:
          severity = ConnectivitySeverity.warning;
          message = _getConnectionStateMessage(connectionState);
          break;
        case BluetoothConnectionState.uploading:
          severity = ConnectivitySeverity.warning;
          message = 'Device busy uploading. Please wait.';
          break;
        case BluetoothConnectionState.sleeping:
          severity = ConnectivitySeverity.warning;
          message = 'Halo device is sleeping. Wake device to use.';
          break;
        case BluetoothConnectionState.error:
        case BluetoothConnectionState.offline:
        case BluetoothConnectionState.disconnected:
        default:
          severity = ConnectivitySeverity.error;
          message = _getConnectionStateMessage(connectionState);
          break;
      }
    }

    return NodeConnectivityResult(
      nodeId: nodeId,
      nodeType: nodeType,
      isValid: isConnected,
      hasConnectivityRequirements: true,
      message: message,
      severity: severity,
      connectionState: connectionState,
      deviceName: currentState.deviceName,
    );
  }

  /// Get all nodes with connectivity issues from a list
  List<NodeConnectivityResult> validateNodes(Map<String, String> nodes) {
    return nodes.entries
        .map((entry) => validateNode(entry.value, entry.key))
        .where((result) => result.hasConnectivityRequirements)
        .toList();
  }

  /// Get nodes that have connectivity issues
  List<NodeConnectivityResult> getNodesWithIssues(Map<String, String> nodes) {
    return validateNodes(nodes).where((result) => !result.isValid).toList();
  }

  String _getConnectionStateMessage(BluetoothConnectionState state) {
    switch (state) {
      case BluetoothConnectionState.disconnected:
        return 'Halo device not connected. Tap to connect.';
      case BluetoothConnectionState.scanning:
        return 'Scanning for Halo device...';
      case BluetoothConnectionState.connecting:
        return 'Connecting to Halo device...';
      case BluetoothConnectionState.error:
        return 'Bluetooth connection error. Check device and try again.';
      case BluetoothConnectionState.uploading:
        return 'Device busy uploading...';
      case BluetoothConnectionState.sleeping:
        return 'Halo device is sleeping. Wake device.';
      case BluetoothConnectionState.offline:
        return 'Bluetooth is offline. Enable Bluetooth.';
      case BluetoothConnectionState.connected:
        return 'Halo device connected';
      default:
        return 'Halo device connection required.';
    }
  }

  String _getNodeConnectivityDescription(String nodeType) {
    switch (nodeType) {
      case NodeTypeIds.deviceControl:
        return 'Controls Halo device functions like display, camera, audio, and sensors';
      default:
        return 'Requires Halo device connection';
    }
  }

  static const Set<String> _connectivityRequiredNodes = {
    NodeTypeIds.deviceControl,
  };
}

/// State representing current connectivity validation status
class ConnectivityValidationState {
  final bool isBluetoothConnected;
  final BluetoothConnectionState bluetoothConnectionState;
  final String deviceName;
  final DateTime lastUpdated;

  const ConnectivityValidationState({
    required this.isBluetoothConnected,
    required this.bluetoothConnectionState,
    required this.deviceName,
    required this.lastUpdated,
  });

  ConnectivityValidationState copyWith({
    bool? isBluetoothConnected,
    BluetoothConnectionState? bluetoothConnectionState,
    String? deviceName,
    DateTime? lastUpdated,
  }) {
    return ConnectivityValidationState(
      isBluetoothConnected: isBluetoothConnected ?? this.isBluetoothConnected,
      bluetoothConnectionState:
          bluetoothConnectionState ?? this.bluetoothConnectionState,
      deviceName: deviceName ?? this.deviceName,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }
}

/// Connectivity requirements for a node type
class ConnectivityRequirements {
  final bool requiresBluetooth;
  final String nodeType;
  final String description;

  const ConnectivityRequirements({
    required this.requiresBluetooth,
    required this.nodeType,
    required this.description,
  });
}

/// Result of connectivity validation for a specific node
class NodeConnectivityResult {
  final String nodeId;
  final String nodeType;
  final bool isValid;
  final bool hasConnectivityRequirements;
  final String message;
  final ConnectivitySeverity severity;
  final BluetoothConnectionState? connectionState;
  final String? deviceName;

  const NodeConnectivityResult({
    required this.nodeId,
    required this.nodeType,
    required this.isValid,
    required this.hasConnectivityRequirements,
    required this.message,
    required this.severity,
    this.connectionState,
    this.deviceName,
  });

  bool get hasIssue => hasConnectivityRequirements && !isValid;
  bool get isWarning => severity == ConnectivitySeverity.warning;
  bool get isError => severity == ConnectivitySeverity.error;
  bool get isSuccess => severity == ConnectivitySeverity.success;
}

/// Severity levels for connectivity validation
enum ConnectivitySeverity {
  none, // No connectivity requirements
  success, // All requirements met
  warning, // Temporary connectivity issues
  error, // Critical connectivity failures
}
