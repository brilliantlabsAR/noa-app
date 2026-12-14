import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/features/display_pan/theme/display_pan_theme.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/services/halo_device_bus.dart';

/// Display Pan adjustment widget.
///
/// Lets users nudge the glasses display content ±50 px in X and Y using
/// `frame.display.set_pan(x, y)` / `frame.display.get_pan()` Lua commands.
/// Values are persisted in firmware and survive reboots.
/// Only shown when a Frame device is connected.
class DisplayPanWidget extends ConsumerStatefulWidget {
  const DisplayPanWidget({
    super.key,
    this.embedInCollapsible = false,
    this.onPanValuesChanged,
  });

  /// When true, omits the section title (parent [CollapsibleContainer] provides it).
  final bool embedInCollapsible;

  /// Notified when pan is read from the device or adjusted locally.
  final void Function(int x, int y)? onPanValuesChanged;

  @override
  ConsumerState<DisplayPanWidget> createState() => _DisplayPanWidgetState();
}

class _DisplayPanWidgetState extends ConsumerState<DisplayPanWidget> {
  int _panX = 0;
  int _panY = 0;
  bool _isFetching = false;
  bool _isSending = false;
  bool _sendPanQueued = false;
  String? _statusMessage;
  Timer? _debounceTimer;

  static const int _minPan = -50;
  static const int _maxPan = 50;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(const Duration(milliseconds: 500));
      if (mounted) {
        _fetchPan();
      }
    });
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    super.dispose();
  }

  BrilliantDevice? get _device => ref.read(connectedBluetoothDeviceProvider);
  Future<void> _fetchPan() async {
    final device = _device;
    if (device == null) return;

    setState(() {
      _isFetching = true;
      _statusMessage = null;
    });

    try {
      // GET_PAN_FLAG (0xFA) runs inside handle_messages() in the main loop,
      // calls get_pan() and prints "get_pan:x,y" via Lua string channel
      final completer = Completer<String?>();
      StreamSubscription<String>? sub;
      sub = device.stringResponse.listen((msg) {
        if (msg.startsWith('get_pan:') && !completer.isCompleted) {
          completer.complete(msg.substring('get_pan:'.length).trim());
          sub?.cancel();
        }
      });

      await ref
          .read(haloDeviceBusProvider.notifier)
          .sendCommand(device, DeviceProtocolFlags.getPanFlag);

      final raw = await completer.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () {
          sub?.cancel();
          return null;
        },
      );

      if (raw != null && mounted) {
        final parts = raw.split(',');
        if (parts.length == 2) {
          final x = int.tryParse(parts[0].trim());
          final y = int.tryParse(parts[1].trim());
          if (x != null && y != null) {
            setState(() {
              _panX = x.clamp(_minPan, _maxPan);
              _panY = y.clamp(_minPan, _maxPan);
              _statusMessage = 'Fetched from device';
            });
            widget.onPanValuesChanged?.call(_panX, _panY);
            _clearStatusAfterDelay();
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Could not read pan values');
        _clearStatusAfterDelay();
      }
    } finally {
      if (mounted) setState(() => _isFetching = false);
    }
  }

  void _scheduleSend() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 600), _sendPan);
  }

  Future<void> _sendPan() async {
    if (_isSending) {
      _sendPanQueued = true;
      return;
    }
    final device = _device;
    if (device == null) {
      return;
    }

    setState(() => _isSending = true);
    try {
      // Two BLE messages: X index first (pending), then Y applies set_pan(x, y).
      // Encoding matches main.lua: n = (val + 50) / 5, n in 0..20 → val = n*5 - 50.
      final xN = ((_panX + 50) / 5).round().clamp(0, 20);
      final yN = ((_panY + 50) / 5).round().clamp(0, 20);
      await ref
          .read(haloDeviceBusProvider.notifier)
          .sendCommand(device, DeviceProtocolFlags.panXBaseFlag + xN);
      await ref
          .read(haloDeviceBusProvider.notifier)
          .sendCommand(device, DeviceProtocolFlags.panYBaseFlag + yN);
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Error: $e');
        _clearStatusAfterDelay();
      }
    } finally {
      if (!mounted) {
        return;
      }
      setState(() => _isSending = false);
      if (_sendPanQueued) {
        _sendPanQueued = false;
        unawaited(_sendPan());
      }
    }
  }

  Future<void> _resetPan() async {
    setState(() {
      _panX = 0;
      _panY = 0;
    });
    widget.onPanValuesChanged?.call(_panX, _panY);
    _debounceTimer?.cancel();
    await _sendPan();
    if (mounted) {
      setState(() => _statusMessage = 'Reset to center');
      _clearStatusAfterDelay();
    }
  }

  void _clearStatusAfterDelay() {
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _statusMessage = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    const titleColor = AppColors.textColorBlack;
    const subtitleColor = AppColors.textColorGrey;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: widget.embedInCollapsible ? 0 : 16,
        vertical: widget.embedInCollapsible ? 0 : 12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.embedInCollapsible) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    'DISPLAY PAN',
                    style: DisplayPanTheme.sectionLabel(context).copyWith(
                      fontSize: 11,
                      color: titleColor,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: _isFetching ? null : _fetchPan,
                  child: _isFetching
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.5,
                            color: AppColors.primaryColorDark,
                          ),
                        )
                      : const Icon(
                          Icons.refresh_rounded,
                          size: 18,
                          color: AppColors.primaryColorDark,
                        ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Fine-tune glasses display position (±50 px)',
              style: DisplayPanTheme.axisLabel(
                context,
              ).copyWith(fontSize: 9, color: subtitleColor, letterSpacing: 0.5),
            ),
            const SizedBox(height: 16),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Fine-tune glasses display position (±50 px)',
                    style: DisplayPanTheme.axisLabel(context).copyWith(
                      fontSize: 9,
                      color: subtitleColor,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: _isFetching ? null : _fetchPan,
                  child: _isFetching
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.5,
                            color: AppColors.primaryColorDark,
                          ),
                        )
                      : const Icon(
                          Icons.refresh_rounded,
                          size: 18,
                          color: AppColors.primaryColorDark,
                        ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],

          // Crosshair visualiser
          _buildCrosshair(),

          const SizedBox(height: 16),

          // X axis slider
          _buildAxisSlider(
            label: 'X',
            value: _panX,
            onChanged: (v) {
              setState(() => _panX = v);
              widget.onPanValuesChanged?.call(_panX, _panY);
              _scheduleSend();
            },
          ),

          const SizedBox(height: 12),

          // Y axis slider
          _buildAxisSlider(
            label: 'Y',
            value: _panY,
            onChanged: (v) {
              setState(() => _panY = v);
              widget.onPanValuesChanged?.call(_panX, _panY);
              _scheduleSend();
            },
          ),

          const SizedBox(height: 14),

          // Reset + status row
          Row(
            children: [
              GestureDetector(
                onTap: _isSending ? null : _resetPan,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: AppColors.primaryColorDark,
                      width: 1.5,
                    ),
                    borderRadius: BorderRadius.circular(6),
                    color: AppColors.primaryColorDark.withValues(alpha: 0.08),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.center_focus_strong_rounded,
                        size: 13,
                        color: AppColors.primaryColorDark,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'RESET',
                        style: DisplayPanTheme.sectionLabel(context).copyWith(
                          fontSize: 9,
                          color: AppColors.primaryColorDark,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              if (_isSending)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: AppColors.primaryColorDark,
                  ),
                ),
              if (_statusMessage != null)
                Expanded(
                  child: Text(
                    _statusMessage!,
                    style: DisplayPanTheme.axisLabel(context)
                        .copyWith(fontSize: 9, color: subtitleColor),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAxisSlider({
    required String label,
    required int value,
    required ValueChanged<int> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 14,
          child: Text(
            label,
            style: DisplayPanTheme.axisLabel(context).copyWith(
              color: AppColors.primaryColorDark,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppColors.primaryColorDark,
              inactiveTrackColor: AppColors.primaryColorDark.withValues(
                alpha: 0.2,
              ),
              thumbColor: AppColors.primaryColorDark,
              overlayColor: AppColors.primaryColorDark.withValues(alpha: 0.15),
              trackHeight: 2,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              showValueIndicator: ShowValueIndicator.never,
            ),
            child: Slider(
              min: _minPan.toDouble(),
              max: _maxPan.toDouble(),
              value: value.toDouble(),
              // No divisions — avoids LeaderLayer/FollowerLayer render crash.
              // Snap to nearest 5px manually instead.
              onChanged: (v) =>
                  onChanged(((v / 5).round() * 5).clamp(_minPan, _maxPan)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 34,
          child: Text(
            value >= 0 ? '+$value' : '$value',
            textAlign: TextAlign.right,
            style: DisplayPanTheme.axisLabel(context).copyWith(
              fontWeight: FontWeight.bold,
              color: AppColors.textColorBlack,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCrosshair() {
    // Normalize pan to [-1, 1]
    final normX = _panX / _maxPan;
    final normY = _panY / _maxPan;

    return Center(
      child: SizedBox(
        width: 120,
        height: 80,
        child: CustomPaint(
          painter: _CrosshairPainter(normX: normX, normY: normY),
        ),
      ),
    );
  }
}

class _CrosshairPainter extends CustomPainter {
  final double normX;
  final double normY;

  _CrosshairPainter({required this.normX, required this.normY});

  @override
  void paint(Canvas canvas, Size size) {
    const bgColor = Color(0xFFF0F4FF);
    final gridColor = AppColors.primaryColorDark.withValues(alpha: 0.12);
    final axisColor = AppColors.primaryColorDark.withValues(alpha: 0.35);
    const dotColor = AppColors.primaryColorDark;
    final borderColor = AppColors.primaryColorDark.withValues(alpha: 0.5);

    final rect = Offset.zero & size;

    // Background
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(8)),
      Paint()..color = bgColor,
    );

    // Border
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(8)),
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Grid lines
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.5;
    for (int i = 1; i < 4; i++) {
      final x = size.width * i / 4;
      final y = size.height * i / 4;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Center axes
    final axisPaint = Paint()
      ..color = axisColor
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(size.width / 2, 0),
      Offset(size.width / 2, size.height),
      axisPaint,
    );
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      axisPaint,
    );

    // Dot position (inverted Y so positive Y = up)
    final dotX = size.width / 2 + normX * (size.width / 2 - 10);
    final dotY = size.height / 2 - normY * (size.height / 2 - 8);

    // Crosshair lines from center to dot
    final crosshairPaint = Paint()
      ..color = dotColor.withValues(alpha: 0.4)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(size.width / 2, size.height / 2),
      Offset(dotX, dotY),
      crosshairPaint,
    );

    // Outer glow
    canvas.drawCircle(
      Offset(dotX, dotY),
      8,
      Paint()..color = dotColor.withValues(alpha: 0.15),
    );

    // Dot
    canvas.drawCircle(Offset(dotX, dotY), 5, Paint()..color = dotColor);

    // Center marker
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      2,
      Paint()..color = axisColor,
    );
  }

  @override
  bool shouldRepaint(_CrosshairPainter old) =>
      old.normX != normX || old.normY != normY;
}
