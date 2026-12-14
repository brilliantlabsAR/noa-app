import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/programs/simple/theme/simple_program_theme.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

import '../simple_graph.dart';

/// Result of connectivity validation for nodes requiring device connection
class ConnectivityValidationResult {
  final bool isConnected;
  final bool isRequired;
  final String? message;
  final BluetoothConnectionState? connectionState;

  const ConnectivityValidationResult({
    required this.isConnected,
    required this.isRequired,
    required this.message,
    this.connectionState,
  });

  bool get hasIssue => isRequired && !isConnected;
}

/// Visual validation states for node fields and overall validation
enum ValidationState {
  valid,
  warning,
  error,
  unknown,
  disconnected, // New state for connectivity issues
}

/// Validation UI component that provides real-time feedback on node configuration
class NodeValidator extends ConsumerWidget {
  final SimpleNode node;
  final bool showSummary;
  final bool compact;

  const NodeValidator({
    super.key,
    required this.node,
    this.showSummary = true,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final validation = node.validate();
    final connectivityValidation = _validateConnectivity(ref);
    final validationState = _getValidationState(
      validation,
      connectivityValidation,
    );

    if (compact) {
      return _buildCompactValidator(
        context,
        validation,
        validationState,
        connectivityValidation,
      );
    }

    return _buildFullValidator(
      context,
      validation,
      validationState,
      connectivityValidation,
    );
  }

  Widget _buildCompactValidator(
    BuildContext context,
    NodeValidationResult validation,
    ValidationState state,
    ConnectivityValidationResult connectivity,
  ) {
    final icon = _getValidationIcon(state);
    final color = _getValidationColor(state);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: _getTooltipMessage(state, validation, connectivity),
          child: Icon(icon, color: color, size: 16),
        ),
        if (validation.errors.isNotEmpty ||
            validation.warnings.isNotEmpty ||
            connectivity.hasIssue) ...[
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: color.withValues(alpha: 0.3)),
            ),
            child: Text(
              '${validation.errors.length + validation.warnings.length + (connectivity.hasIssue ? 1 : 0)}',
              style: SimpleProgramTheme.validationBadgeCount(
                context,
                color: color,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFullValidator(
    BuildContext context,
    NodeValidationResult validation,
    ValidationState state,
    ConnectivityValidationResult connectivity,
  ) {
    final theme = Theme.of(context);
    final icon = _getValidationIcon(state);
    final color = _getValidationColor(state);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showSummary) ...[
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _getValidationTitle(state, validation, connectivity),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],

        // Display errors
        if (validation.errors.isNotEmpty) ...[
          for (final error in validation.errors)
            _buildValidationMessage(
              context,
              error,
              ValidationState.error,
              Icons.error_outline,
            ),
        ],

        // Display warnings
        if (validation.warnings.isNotEmpty) ...[
          for (final warning in validation.warnings)
            _buildValidationMessage(
              context,
              warning,
              ValidationState.warning,
              Icons.warning_outlined,
            ),
        ],

        // Display connectivity issues
        if (connectivity.hasIssue) ...[
          _buildValidationMessage(
            context,
            connectivity.message ?? 'Device connection required',
            ValidationState.disconnected,
            Icons.bluetooth_disabled,
          ),
        ],

        // Display success message if all valid
        if (validation.isValid &&
            validation.warnings.isEmpty &&
            !connectivity.hasIssue) ...[
          _buildValidationMessage(
            context,
            connectivity.isRequired && connectivity.isConnected
                ? 'Node ready with device connected'
                : 'Node configuration is valid',
            ValidationState.valid,
            Icons.check_circle_outline,
          ),
        ],
      ],
    );
  }

  Widget _buildValidationMessage(
    BuildContext context,
    String message,
    ValidationState state,
    IconData icon,
  ) {
    final color = _getValidationColor(state);

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: SimpleProgramTheme.validationMessage(
                context,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Validate connectivity requirements for nodes that need device connection
  ConnectivityValidationResult _validateConnectivity(WidgetRef ref) {
    // Check if this node type requires Bluetooth connectivity
    final requiresConnection = _nodeRequiresConnection(node.type);

    if (!requiresConnection) {
      return const ConnectivityValidationResult(
        isConnected: true,
        isRequired: false,
        message: null,
      );
    }

    // Check Bluetooth connection status
    final connectionState = ref.watch(
      bluetoothControllerProvider.select((s) => s.connectionState),
    );
    final isConnected = connectionState == BluetoothConnectionState.connected;

    String message;
    if (!isConnected) {
      switch (connectionState) {
        case BluetoothConnectionState.disconnected:
          message = 'Halo device not connected. Tap to connect.';
          break;
        case BluetoothConnectionState.scanning:
          message = 'Scanning for Halo device...';
          break;
        case BluetoothConnectionState.connecting:
          message = 'Connecting to Halo device...';
          break;
        case BluetoothConnectionState.error:
          message = 'Bluetooth connection error. Check device.';
          break;
        case BluetoothConnectionState.uploading:
          message = 'Device busy uploading...';
          break;
        case BluetoothConnectionState.sleeping:
          message = 'Halo device is sleeping. Wake device.';
          break;
        case BluetoothConnectionState.offline:
          message = 'Bluetooth is offline. Enable Bluetooth.';
          break;
        default:
          message = 'Halo device connection required.';
      }
    } else {
      message = 'Halo device connected';
    }

    return ConnectivityValidationResult(
      isConnected: isConnected,
      isRequired: true,
      message: message,
      connectionState: connectionState,
    );
  }

  /// Check if a node type requires Bluetooth connectivity
  bool _nodeRequiresConnection(String nodeType) {
    const connectivityRequiredNodes = {'deviceControl'};
    return connectivityRequiredNodes.contains(nodeType);
  }

  ValidationState _getValidationState(
    NodeValidationResult validation,
    ConnectivityValidationResult connectivity,
  ) {
    // Check connectivity first for nodes that require it
    if (connectivity.isRequired && !connectivity.isConnected) {
      return ValidationState.disconnected;
    }

    if (!validation.isValid) {
      return ValidationState.error;
    }
    if (validation.warnings.isNotEmpty) {
      return ValidationState.warning;
    }
    return ValidationState.valid;
  }

  IconData _getValidationIcon(ValidationState state) {
    switch (state) {
      case ValidationState.valid:
        return Icons.check_circle_outline;
      case ValidationState.warning:
        return Icons.warning_outlined;
      case ValidationState.error:
        return Icons.error_outline;
      case ValidationState.unknown:
        return Icons.help_outline;
      case ValidationState.disconnected:
        return Icons.bluetooth_disabled;
    }
  }

  Color _getValidationColor(ValidationState state) {
    switch (state) {
      case ValidationState.valid:
        return ProgramTheme.success;
      case ValidationState.warning:
        return ProgramTheme.warning;
      case ValidationState.error:
        return ProgramTheme.error;
      case ValidationState.unknown:
        return Colors.grey;
      case ValidationState.disconnected:
        return Colors.blue.shade700; // Bluetooth disconnected color
    }
  }

  String _getValidationTitle(
    ValidationState state,
    NodeValidationResult validation,
    ConnectivityValidationResult connectivity,
  ) {
    switch (state) {
      case ValidationState.valid:
        return 'Configuration Valid';
      case ValidationState.warning:
        return '${validation.warnings.length} Warning${validation.warnings.length > 1 ? 's' : ''}';
      case ValidationState.error:
        return '${validation.errors.length} Error${validation.errors.length > 1 ? 's' : ''}';
      case ValidationState.unknown:
        return 'Unknown Validation State';
      case ValidationState.disconnected:
        return 'Device Connection Required';
    }
  }

  String _getTooltipMessage(
    ValidationState state,
    NodeValidationResult validation,
    ConnectivityValidationResult connectivity,
  ) {
    if (connectivity.hasIssue) {
      return connectivity.message ?? 'Device connection required';
    }

    if (!validation.isValid) {
      return validation.errors.isNotEmpty
          ? validation.errors.first
          : 'Configuration has errors';
    }

    if (validation.warnings.isNotEmpty) {
      return validation.warnings.first;
    }

    return connectivity.isRequired && connectivity.isConnected
        ? 'Node ready with device connected'
        : 'Node configuration is valid';
  }
}

/// Field-specific validation indicator for individual form fields
class FieldValidator extends ConsumerWidget {
  final String nodeType;
  final String fieldName;
  final dynamic fieldValue;
  final bool showLabel;

  const FieldValidator({
    super.key,
    required this.nodeType,
    required this.fieldName,
    required this.fieldValue,
    this.showLabel = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isValid = ProgramConstants.isValidFieldValue(
      nodeType,
      fieldName,
      fieldValue,
    );
    final constraints = ProgramConstants.getFieldConstraints(
      nodeType,
      fieldName,
    );
    final metadata = ProgramConstants.getFieldMetadata(nodeType, fieldName);

    final state = _getFieldValidationState(
      isValid,
      constraints,
      fieldValue,
      metadata,
    );
    final color = _getValidationColor(state);
    final icon = _getValidationIcon(state);

    if (!showLabel) {
      return Icon(icon, color: color, size: 16);
    }

    return Row(
      mainAxisSize: MainAxisSize.max,
      children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            _getFieldValidationLabel(state, fieldName, constraints, fieldValue),
            style: SimpleProgramTheme.validationFieldLabel(
              context,
              color: color,
            ),
            softWrap: true,
          ),
        ),
      ],
    );
  }

  ValidationState _getFieldValidationState(
    bool isValid,
    List<ValidationConstraint> constraints,
    dynamic value,
    Map<String, dynamic> metadata,
  ) {
    if (!isValid) {
      return ValidationState.error;
    }

    // Check for warnings (like missing optional but recommended fields)
    final isRequired = metadata['required'] ?? false;
    if (!isRequired && (value == null || value.toString().isEmpty)) {
      return ValidationState.unknown;
    }

    return ValidationState.valid;
  }

  IconData _getValidationIcon(ValidationState state) {
    switch (state) {
      case ValidationState.valid:
        return Icons.check_circle_outline;
      case ValidationState.warning:
        return Icons.warning_outlined;
      case ValidationState.error:
        return Icons.error_outline;
      case ValidationState.unknown:
        return Icons.help_outline;
      case ValidationState.disconnected:
        return Icons.bluetooth_disabled;
    }
  }

  Color _getValidationColor(ValidationState state) {
    switch (state) {
      case ValidationState.valid:
        return ProgramTheme.success;
      case ValidationState.warning:
        return ProgramTheme.warning;
      case ValidationState.error:
        return ProgramTheme.error;
      case ValidationState.unknown:
        return Colors.grey;
      case ValidationState.disconnected:
        return Colors.blue.shade700; // Bluetooth disconnected color
    }
  }

  String _getFieldValidationLabel(
    ValidationState state,
    String fieldName,
    List<ValidationConstraint> constraints,
    dynamic value,
  ) {
    switch (state) {
      case ValidationState.valid:
        return 'Valid';
      case ValidationState.warning:
        return 'Warning';
      case ValidationState.error:
        // Find specific constraint that failed
        for (final constraint in constraints) {
          if (!constraint.validate(value)) {
            return constraint.errorMessage;
          }
        }
        return 'Invalid';
      case ValidationState.unknown:
        return 'Optional';
      case ValidationState.disconnected:
        return 'Disconnected';
    }
  }
}

/// States for the enhanced validation display
enum _GraphValidationDisplayState { hidden, showing, fadingOut, collapsed }

/// Graph-level validation summary for the entire node graph with enhanced UX
class GraphValidator extends ConsumerStatefulWidget {
  final SimpleGraph graph;
  final bool expanded;

  const GraphValidator({super.key, required this.graph, this.expanded = false});

  @override
  ConsumerState<GraphValidator> createState() => _GraphValidatorState();
}

class _GraphValidatorState extends ConsumerState<GraphValidator>
    with TickerProviderStateMixin {
  late AnimationController _fadeController;
  late AnimationController _collapseController;
  late Animation<double> _fadeAnimation;

  ValidationState? _previousValidationState;
  _GraphValidationDisplayState _displayState =
      _GraphValidationDisplayState.hidden;
  bool _userDismissed = false;

  @override
  void initState() {
    super.initState();

    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    _collapseController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );

    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: const RetroStepCurve(steps: 8),
    );
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _collapseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final validation = widget.graph.validate();
    final theme = Theme.of(context);

    final totalErrors = validation.errors.length;
    final totalWarnings = validation.warnings.length;
    final invalidNodes = validation.invalidNodeIds.length;

    final currentState = totalErrors > 0
        ? ValidationState.error
        : totalWarnings > 0
        ? ValidationState.warning
        : ValidationState.valid;

    // Handle state transitions for smart display logic
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _handleValidationStateChange(currentState);
    });

    final color = _getValidationColor(currentState);
    final icon = _getValidationIcon(currentState);

    // Don't show anything if hidden or if it's a valid state that shouldn't be shown
    if (_displayState == _GraphValidationDisplayState.hidden ||
        (currentState == ValidationState.valid && !_shouldShowValidState())) {
      return const SizedBox.shrink();
    }

    // Collapsed state - small green checkmark
    if (_displayState == _GraphValidationDisplayState.collapsed) {
      return GestureDetector(
        onTap: _expandFromCollapsed,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.green.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Colors.green.withValues(alpha: 0.3),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.check_circle_outline,
                color: ProgramTheme.success,
                size: 16,
              ),
              const SizedBox(width: 4),
              Text(
                'Valid',
                style: SimpleProgramTheme.validationGraphValid(context),
              ),
            ],
          ),
        ),
      ).retro(RetroAnimationStyle.pixelPop, duration: 300.ms);
    }

    // Full validation display
    return AnimatedBuilder(
      animation: _fadeAnimation,
      builder: (context, child) {
        return Opacity(
          opacity: _fadeAnimation.value,
          child: Transform.scale(
            scale: 0.9 + (_fadeAnimation.value * 0.1),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(icon, color: color, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _getGraphSummary(
                              currentState,
                              totalErrors,
                              totalWarnings,
                              invalidNodes,
                            ),
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: color,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        // Dismiss button for success messages
                        if (currentState == ValidationState.valid)
                          GestureDetector(
                            onTap: _dismissMessage,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.close,
                                color: color.withValues(alpha: 0.7),
                                size: 16,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (widget.expanded &&
                        (totalErrors > 0 || totalWarnings > 0)) ...[
                      const SizedBox(height: 12),
                      const Divider(),
                      const SizedBox(height: 8),

                      // Show error details
                      if (validation.errors.isNotEmpty) ...[
                        Text(
                          'Errors:',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: Colors.red,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        for (final error in validation.errors)
                          Padding(
                            padding: const EdgeInsets.only(left: 16, bottom: 2),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.error_outline,
                                  color: Colors.red,
                                  size: 14,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    error,
                                    style:
                                        SimpleProgramTheme.validationGraphDetail(
                                          context,
                                          color: ProgramTheme.error,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 8),
                      ],

                      // Show warning details
                      if (validation.warnings.isNotEmpty) ...[
                        Text(
                          'Warnings:',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: Colors.orange,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        for (final warning in validation.warnings)
                          Padding(
                            padding: const EdgeInsets.only(left: 16, bottom: 2),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.warning_outlined,
                                  color: Colors.orange,
                                  size: 14,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    warning,
                                    style:
                                        SimpleProgramTheme.validationGraphDetail(
                                          context,
                                          color: ProgramTheme.warning,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Handle validation state changes and implement smart display logic
  void _handleValidationStateChange(ValidationState newState) {
    // Skip if no actual change
    if (_previousValidationState == newState) return;

    final isNowValid = newState == ValidationState.valid;
    final wasInvalid =
        _previousValidationState != null &&
        _previousValidationState != ValidationState.valid;

    // Smart contextual display: only show success when transitioning from invalid → valid
    if (isNowValid && wasInvalid && !_userDismissed) {
      _showSuccessMessage();
    } else if (isNowValid && _previousValidationState == null) {
      // Initial load of valid graph - don't show
      _displayState = _GraphValidationDisplayState.hidden;
    } else if (!isNowValid) {
      // Show errors/warnings immediately
      _showValidationMessage();
      _userDismissed = false; // Reset dismissal for errors
    }

    _previousValidationState = newState;
  }

  /// Show success message with auto-fade behavior
  void _showSuccessMessage() {
    setState(() {
      _displayState = _GraphValidationDisplayState.showing;
    });

    _fadeController.forward();

    // Auto-fade after 3 seconds
    Future.delayed(const Duration(seconds: 3), () {
      if (_displayState == _GraphValidationDisplayState.showing && mounted) {
        _startFadeToCollapsed();
      }
    });
  }

  /// Show validation message for errors/warnings (no auto-fade)
  void _showValidationMessage() {
    setState(() {
      _displayState = _GraphValidationDisplayState.showing;
    });

    _fadeController.forward();
  }

  /// Start fade out animation and transition to collapsed state
  void _startFadeToCollapsed() {
    setState(() {
      _displayState = _GraphValidationDisplayState.fadingOut;
    });

    _fadeController.reverse().then((_) {
      if (mounted) {
        setState(() {
          _displayState = _GraphValidationDisplayState.collapsed;
        });
        _collapseController.forward();
      }
    });
  }

  /// Dismiss message manually
  void _dismissMessage() {
    _userDismissed = true;
    _startFadeToCollapsed();
  }

  /// Expand from collapsed state
  void _expandFromCollapsed() {
    _collapseController.reverse().then((_) {
      if (mounted) {
        setState(() {
          _displayState = _GraphValidationDisplayState.showing;
        });
        _fadeController.forward();

        // Auto-fade again after 3 seconds
        Future.delayed(const Duration(seconds: 3), () {
          if (_displayState == _GraphValidationDisplayState.showing &&
              mounted) {
            _startFadeToCollapsed();
          }
        });
      }
    });
  }

  /// Determine if valid state should be shown based on context
  bool _shouldShowValidState() {
    return _displayState == _GraphValidationDisplayState.showing ||
        _displayState == _GraphValidationDisplayState.fadingOut;
  }

  IconData _getValidationIcon(ValidationState state) {
    switch (state) {
      case ValidationState.valid:
        return Icons.check_circle_outline;
      case ValidationState.warning:
        return Icons.warning_outlined;
      case ValidationState.error:
        return Icons.error_outline;
      case ValidationState.unknown:
        return Icons.help_outline;
      case ValidationState.disconnected:
        return Icons.bluetooth_disabled;
    }
  }

  Color _getValidationColor(ValidationState state) {
    switch (state) {
      case ValidationState.valid:
        return ProgramTheme.success;
      case ValidationState.warning:
        return ProgramTheme.warning;
      case ValidationState.error:
        return ProgramTheme.error;
      case ValidationState.unknown:
        return Colors.grey;
      case ValidationState.disconnected:
        return Colors.blue.shade700; // Bluetooth disconnected color
    }
  }

  String _getGraphSummary(
    ValidationState state,
    int errors,
    int warnings,
    int invalidNodes,
  ) {
    switch (state) {
      case ValidationState.valid:
        return 'Graph is valid and ready to execute';
      case ValidationState.warning:
        return '$warnings warning${warnings > 1 ? 's' : ''} found';
      case ValidationState.error:
        final issues = errors + warnings;
        return '$issues issue${issues > 1 ? 's' : ''} in $invalidNodes node${invalidNodes > 1 ? 's' : ''}';
      case ValidationState.unknown:
        return 'Graph validation status unknown';
      case ValidationState.disconnected:
        return 'Device connection required for some nodes';
    }
  }
}

/// Quick validation status badge for compact displays
class ValidationBadge extends ConsumerWidget {
  final SimpleNode node;

  const ValidationBadge({super.key, required this.node});

  /// Validate connectivity requirements for nodes that need device connection
  ConnectivityValidationResult _validateConnectivity(WidgetRef ref) {
    // Check if this node type requires Bluetooth connectivity
    final requiresConnection = _nodeRequiresConnection(node.type);

    if (!requiresConnection) {
      return const ConnectivityValidationResult(
        isConnected: true,
        isRequired: false,
        message: null,
      );
    }

    // Check Bluetooth connection status
    final connectionState = ref.watch(
      bluetoothControllerProvider.select((s) => s.connectionState),
    );
    final isConnected = connectionState == BluetoothConnectionState.connected;

    String message;
    if (!isConnected) {
      switch (connectionState) {
        case BluetoothConnectionState.disconnected:
          message = 'Halo device not connected. Tap to connect.';
          break;
        case BluetoothConnectionState.scanning:
          message = 'Scanning for Halo device...';
          break;
        case BluetoothConnectionState.connecting:
          message = 'Connecting to Halo device...';
          break;
        case BluetoothConnectionState.error:
          message = 'Bluetooth connection error. Check device.';
          break;
        case BluetoothConnectionState.uploading:
          message = 'Device busy uploading...';
          break;
        case BluetoothConnectionState.sleeping:
          message = 'Halo device is sleeping. Wake device.';
          break;
        case BluetoothConnectionState.offline:
          message = 'Bluetooth is offline. Enable Bluetooth.';
          break;
        default:
          message = 'Halo device connection required.';
      }
    } else {
      message = 'Halo device connected';
    }

    return ConnectivityValidationResult(
      isConnected: isConnected,
      isRequired: true,
      message: message,
      connectionState: connectionState,
    );
  }

  /// Check if a node type requires Bluetooth connectivity
  bool _nodeRequiresConnection(String nodeType) {
    const connectivityRequiredNodes = {'deviceControl'};
    return connectivityRequiredNodes.contains(nodeType);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final validation = node.validate();
    final connectivity = _validateConnectivity(ref);

    if (validation.isValid &&
        validation.warnings.isEmpty &&
        !connectivity.hasIssue) {
      return const SizedBox.shrink(); // Don't show badge for valid nodes
    }

    final errorCount = validation.errors.length;
    final warningCount = validation.warnings.length;
    final connectivityIssues = connectivity.hasIssue ? 1 : 0;
    final totalIssues = errorCount + warningCount + connectivityIssues;

    Color color;
    IconData icon;

    if (connectivity.hasIssue) {
      color = Colors.blue.shade700;
      icon = Icons.bluetooth_disabled;
    } else if (errorCount > 0) {
      color = Colors.red;
      icon = Icons.error;
    } else {
      color = Colors.orange;
      icon = Icons.warning;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 12),
          const SizedBox(width: 4),
          Text(
            totalIssues.toString(),
            style: SimpleProgramTheme.validationBadgeCount(
              context,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Connectivity status indicator for nodes requiring device connection
class ConnectivityIndicator extends ConsumerWidget {
  final String nodeType;
  final bool showLabel;
  final bool isCompact;

  const ConnectivityIndicator({
    super.key,
    required this.nodeType,
    this.showLabel = true,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Check if this node type requires connectivity
    const connectivityRequiredNodes = {'deviceControl'};

    if (!connectivityRequiredNodes.contains(nodeType)) {
      return const SizedBox.shrink(); // Don't show for nodes that don't need connectivity
    }

    final connectionState = ref.watch(
      bluetoothControllerProvider.select((s) => s.connectionState),
    );

    Color color;
    IconData icon;
    String label;

    switch (connectionState) {
      case BluetoothConnectionState.connected:
        color = Colors.green;
        icon = Icons.bluetooth_connected;
        label = 'Connected';
        break;
      case BluetoothConnectionState.connecting:
        color = Colors.orange;
        icon = Icons.bluetooth_searching;
        label = 'Connecting...';
        break;
      case BluetoothConnectionState.scanning:
        color = Colors.blue;
        icon = Icons.bluetooth_searching;
        label = 'Scanning...';
        break;
      case BluetoothConnectionState.error:
        color = Colors.red;
        icon = Icons.bluetooth_disabled;
        label = 'Error';
        break;
      case BluetoothConnectionState.uploading:
        color = Colors.purple;
        icon = Icons.upload;
        label = 'Uploading...';
        break;
      case BluetoothConnectionState.sleeping:
        color = Colors.grey;
        icon = Icons.bluetooth_disabled;
        label = 'Sleeping';
        break;
      case BluetoothConnectionState.offline:
        color = Colors.grey.shade600;
        icon = Icons.bluetooth_disabled;
        label = 'Offline';
        break;
      case BluetoothConnectionState.disconnected:
      default:
        color = Colors.red.shade300;
        icon = Icons.bluetooth_disabled;
        label = 'Disconnected';
        break;
    }

    if (isCompact) {
      return Tooltip(
        message: '$label - Halo device required for this node',
        child: Icon(icon, color: color, size: 16),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 16),
        if (showLabel) ...[
          const SizedBox(width: 4),
          Text(
            label,
            style: SimpleProgramTheme.validationFieldLabel(
              context,
              color: color,
            ),
          ),
        ],
      ],
    );
  }
}

/// Enhanced validation badge that combines configuration and connectivity status
class EnhancedValidationBadge extends ConsumerWidget {
  final SimpleNode node;
  final bool showConnectivity;

  const EnhancedValidationBadge({
    super.key,
    required this.node,
    this.showConnectivity = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValidationBadge(node: node),
        if (showConnectivity) ...[
          const SizedBox(width: 4),
          ConnectivityIndicator(
            nodeType: node.type,
            showLabel: false,
            isCompact: true,
          ),
        ],
      ],
    );
  }
}
