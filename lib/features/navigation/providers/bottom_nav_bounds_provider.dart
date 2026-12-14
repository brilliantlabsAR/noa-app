import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'bottom_nav_bounds_provider.g.dart';

/// Holds row and button rects for bottom nav in overlay coordinates
class BottomNavBounds {
  final Rect row; // whole row bounds
  final Rect? left; // whole button tap area
  final Rect? center; // whole button tap area
  final Rect? right; // whole button tap area
  final Rect? leftCircle; // visible 68x circle
  final Rect? centerCircle; // visible 68x circle
  final Rect? rightCircle; // visible 68x circle

  const BottomNavBounds({
    required this.row,
    this.left,
    this.center,
    this.right,
    this.leftCircle,
    this.centerCircle,
    this.rightCircle,
  });
}

/// Holds the global Rect (in overlay coordinates) covering the entire bottom
/// navigation row area. Optional; null until first layout completes.
@riverpod
class BottomNavRect extends _$BottomNavRect {
  @override
  BottomNavBounds? build() => null;

  void setBounds(BottomNavBounds? b) => state = b;
  void clear() => state = null;
}
