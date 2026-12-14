import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/bluetooth_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';

/// Content widget for pairing state in bluetooth modal
/// Shows pairing progress and handles CDM/regular pairing
class PairingContent extends ConsumerStatefulWidget {
  final BluetoothControllerState bluetoothState;
  final VoidCallback onPairingComplete;

  const PairingContent({
    super.key,
    required this.bluetoothState,
    required this.onPairingComplete,
  });

  @override
  ConsumerState<PairingContent> createState() => _PairingContentState();
}

class _PairingContentState extends ConsumerState<PairingContent>
    with TickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _setupAnimations();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _setupAnimations() {
    _pulseController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    );

    _pulseAnimation = Tween<double>(begin: 0.8, end: 1.2).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _pulseController.repeat(reverse: true);
  }

  @override
  Widget build(BuildContext context) {
    // Listen for pairing completion
    ref.listen<BluetoothControllerState>(bluetoothControllerProvider, (
      previous,
      next,
    ) {
      if (previous?.connectionState == BluetoothConnectionState.connecting &&
          (next.connectionState == BluetoothConnectionState.checking ||
              next.connectionState == BluetoothConnectionState.connected)) {
        // Pairing completed successfully
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted) {
            widget.onPairingComplete();
          }
        });
      }
    });

    final deviceName =
        widget.bluetoothState.selectedDevice?.device.advName ??
        (widget.bluetoothState.deviceName.isNotEmpty
            ? widget.bluetoothState.deviceName
            : 'Halo');

    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          // Pairing animation
          _buildPairingAnimation(context),

          const SizedBox(height: 24),

          // Pairing status
          _buildPairingStatus(context, deviceName),

          const SizedBox(height: 24),

          // Pairing instructions
          _buildPairingInstructions(context),
        ],
      ),
    );
  }

  /// Build animated pairing indicator
  Widget _buildPairingAnimation(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      child: AnimatedBuilder(
        animation: _pulseAnimation,
        builder: (context, child) {
          return Transform.scale(
            scale: _pulseAnimation.value,
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.2),
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.primary, width: 2),
              ),
              child: const Center(
                child: Icon(
                  Icons.bluetooth_connected,
                  size: 40,
                  color: AppColors.primary,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Build pairing status text
  Widget _buildPairingStatus(BuildContext context, String deviceName) {
    return Column(
      children: [
        Text(
          'Connecting to $deviceName',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'Establishing secure connection...',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: 0.7),
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  /// Build pairing instructions with enhanced Frame-specific guidance
  Widget _buildPairingInstructions(BuildContext context) {
    final errorMessage = widget.bluetoothState.errorMessage;
    final isPairingError =
        errorMessage != null &&
        (BluetoothConstants.isPairingGuidanceMessage(errorMessage) ||
            errorMessage.contains('Bonding failed') ||
            errorMessage.contains('bond request'));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isPairingError
            ? Theme.of(context).colorScheme.errorContainer
                  .withValues(alpha: 0.1)
            : Theme.of(context).colorScheme.surfaceContainerHighest
                  .withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isPairingError
              ? Theme.of(context).colorScheme.error.withValues(alpha: 0.5)
              : Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isPairingError ? Icons.warning_outlined : Icons.info_outline,
                size: 20,
                color: isPairingError
                    ? Theme.of(context).colorScheme.error
                    : AppColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isPairingError
                      ? 'Halo Pairing Required'
                      : 'Pairing Instructions',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isPairingError
                        ? Theme.of(context).colorScheme.error
                        : null,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (isPairingError) ...[
            ...[
              Text(
                errorMessage,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 12),
            ],
            _buildInstructionStep(
              context,
              '1.',
              BluetoothConstants.haloPairingHoldInstruction,
              isHighlighted: true,
            ),
            const SizedBox(height: 8),
            _buildInstructionStep(
              context,
              '2.',
              'If Halo is connected to another phone, disconnect it there first.',
            ),
            const SizedBox(height: 8),
            _buildInstructionStep(
              context,
              '3.',
              'Check your phone notifications for pairing requests and tap Pair.',
            ),
          ] else ...[
            // Standard instructions
            _buildInstructionStep(
              context,
              '1.',
              'Check your device notifications for pairing requests',
            ),
            const SizedBox(height: 8),
            _buildInstructionStep(
              context,
              '2.',
              'Tap "Pair" or "Allow" when prompted',
            ),
          ],
          const SizedBox(height: 8),
          _buildInstructionStep(
            context,
            isPairingError ? '4.' : '3.',
            'Keep your Halo close to your phone during pairing',
          ),
        ],
      ),
    );
  }

  /// Build individual instruction step with optional highlighting
  Widget _buildInstructionStep(
    BuildContext context,
    String number,
    String text, {
    bool isHighlighted = false,
  }) {
    final highlightColor = isHighlighted
        ? Theme.of(context).colorScheme.error
        : AppColors.primary;

    return Container(
      padding: isHighlighted ? const EdgeInsets.all(8) : EdgeInsets.zero,
      decoration: isHighlighted
          ? BoxDecoration(
              color: Theme.of(context).colorScheme.errorContainer
                  .withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: Theme.of(context).colorScheme.error
                    .withValues(alpha: 0.3),
              ),
            )
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: highlightColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
              border: Border.all(color: highlightColor.withValues(alpha: 0.3)),
            ),
            child: Center(
              child: Text(
                number,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: highlightColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: isHighlighted
                    ? Theme.of(context).colorScheme.error
                    : Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: 0.8),
                fontWeight: isHighlighted ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
