import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/features/navigation/providers/shell_interaction_lock_provider.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';

final _log = Logger('WorldMapGestures');

/// Flutter [GestureDetector] (onScale*) owner for the MapLibre surface.
///
/// The map itself must be wrapped in [IgnorePointer] so Android does not split
/// multitouch across native + Flutter view trees.
///
/// Ladder (Home tab map only — not a Worlds shell tab):
/// - Pinch together → farther (Local → Global)
/// - Spread apart → closer (Global → Local)
/// - On Global, pinch together returns to Local
class WorldMapGestureHandler {
  WorldMapGestureHandler({
    required this.ref,
    required this.isProfileOpen,
    required this.onMapTap,
    this.onPinchPreview,
    this.onPinchPreviewEnd,
    this.onPinchSnapBack,
    this.onMapPan,
    this.onMapPanEnd,
    this.isMapOff,
    this.onMapOffTap,
  });

  final WidgetRef ref;
  final bool Function() isProfileOpen;
  final void Function(Offset localPosition) onMapTap;

  /// Live camera feedback while two fingers are down ([ScaleUpdateDetails.scale]).
  final void Function(double scale)? onPinchPreview;

  /// Fingers lifted — called before the rung commit so preview state is clear.
  final VoidCallback? onPinchPreviewEnd;

  /// Pinch did not reach a rung threshold — ease back to the current rung.
  final VoidCallback? onPinchSnapBack;

  /// One-finger drag at World level: move the camera by this screen delta.
  /// Null at Local, where the camera follows the player instead.
  final void Function(Offset delta)? onMapPan;

  /// World level: a one-finger pan lifted with this velocity (snap target).
  final void Function(Velocity velocity)? onMapPanEnd;

  /// No map on screen (location off): tab swipes still work, pinch and map
  /// taps do nothing.
  final bool Function()? isMapOff;

  /// A tap on the empty surface while [isMapOff]: explain why there is no map.
  final VoidCallback? onMapOffTap;

  bool get _mapOff => isMapOff?.call() ?? false;

  double _pinchScaleMax = 1.0;
  double _pinchScaleMin = 1.0;
  int _maxPointerCount = 0;
  Offset? _scaleStartFocal;
  bool _movedFar = false;
  double _tabSwipeDx = 0;
  double _tabSwipeLastDx = 0;

  /// After a two-finger gesture, ScaleGestureRecognizer often starts a fresh
  /// one-finger sequence when the last finger lifts — that must not become a tap.
  DateTime? _suppressTapUntil;

  /// Independent of [ScaleGestureRecognizer] — Android often marks tiny finger
  /// jitter as a pan, which previously cancelled every marker tap.
  int? _tapPointer;
  Offset? _tapDownLocal;
  DateTime? _tapDownAt;
  bool _tapInvalid = false;

  static const double _pinchInThreshold = 1.04;
  static const double _pinchOutThreshold = 0.96;

  /// World level is for exploring, and a finger brushing the glass mid-drag
  /// used to read as a 4% pinch and throw the player back to Local. Leaving
  /// World takes a deliberate squeeze.
  static const double _worldPinchInThreshold = 1.25;
  static const double _worldPinchOutThreshold = 0.80;
  static const double _tapSlopPx = 36.0;

  /// Do not steal the page for tab swipe until the finger clearly pans.
  static const double _tabSwipeArmSlopPx = 16.0;
  static const Duration _tapMaxDuration = Duration(milliseconds: 700);
  static const Duration _tapSuppressAfterPinch = Duration(milliseconds: 450);

  bool get _gesturesLocked => ref.read(shellInteractionLockProvider);

  bool get _tabSwipeLocked => ref.read(shellTabSwipeLockProvider);

  bool get _markerTapsBlocked {
    final flow = ref.read(postTabWalkthroughProvider).flow;
    return tourFlowBlocksMapMarkerTaps(flow);
  }

  void _resetTracking() {
    _pinchScaleMax = 1.0;
    _pinchScaleMin = 1.0;
    _maxPointerCount = 0;
    _scaleStartFocal = null;
    _movedFar = false;
    _tabSwipeDx = 0;
    _tabSwipeLastDx = 0;
  }

  void onScaleStart(ScaleStartDetails details) {
    if (_gesturesLocked) {
      _log.info('Pinch ignored — shell interaction locked');
      return;
    }
    _resetTracking();
    // Must be local to the GestureDetector — map hit-test uses map-local
    // toScreenLocations rects. focalPoint is global and misses every marker.
    _scaleStartFocal = details.localFocalPoint;
    _maxPointerCount = details.pointerCount;
    if (details.pointerCount >= 2) {
      _log.info(
        'Pinch start level='
        '${ref.read(mapZoomLevelNotifierProvider).name}',
      );
    }
  }

  void onScaleUpdate(ScaleUpdateDetails details) {
    if (_gesturesLocked) {
      _resetTracking();
      return;
    }

    if (details.pointerCount > _maxPointerCount) {
      _maxPointerCount = details.pointerCount;
    }

    if (details.pointerCount >= 2 || _maxPointerCount >= 2) {
      final scale = details.scale;
      if (scale > _pinchScaleMax) {
        _pinchScaleMax = scale;
      }
      if (scale < _pinchScaleMin) {
        _pinchScaleMin = scale;
      }
      if (!_mapOff) {
        onPinchPreview?.call(scale);
      }
      return;
    }

    final start = _scaleStartFocal;
    final local = details.localFocalPoint;
    if (start != null && (local - start).distance > _tapSlopPx) {
      _movedFar = true;
    }
    // World level: one finger explores the map. The tab swipe is off here
    // (see SwipeTabsPage), so the drag is unambiguous.
    if (ref.read(mapZoomLevelNotifierProvider) == MapZoomLevel.global) {
      if (_movedFar) {
        onMapPan?.call(details.focalPointDelta);
      }
      return;
    }
    // Arm tab-swipe only after clear pan — otherwise tiny dx kills marker taps.
    if (!_tabSwipeLocked &&
        !isProfileOpen() &&
        _movedFar &&
        start != null &&
        (local - start).distance >= _tabSwipeArmSlopPx &&
        details.focalPointDelta.dx.abs() >= details.focalPointDelta.dy.abs()) {
      _tabSwipeDx += details.focalPointDelta.dx;
      _tabSwipeLastDx = details.focalPointDelta.dx;
      _onTabSwipeUpdate(details.focalPointDelta.dx);
    }
  }

  void onScaleEnd(ScaleEndDetails details) {
    if (_gesturesLocked) {
      _resetTracking();
      return;
    }

    final wasMulti = _maxPointerCount >= 2;
    final movedFar = _movedFar;
    final tabDx = _tabSwipeDx;
    final tabLast = _tabSwipeLastDx;
    final scaleMax = _pinchScaleMax;
    final scaleMin = _pinchScaleMin;
    _resetTracking();

    if (wasMulti) {
      _suppressTapUntil = DateTime.now().add(_tapSuppressAfterPinch);
      if (_mapOff) {
        return;
      }
      onPinchPreviewEnd?.call();
      final committed = _commitPinchZoom(
        scaleMax: scaleMax,
        scaleMin: scaleMin,
      );
      if (!committed) {
        onPinchSnapBack?.call();
      }
      return;
    }

    // World pan lifted: the page may snap to the next cluster that way.
    if (movedFar &&
        ref.read(mapZoomLevelNotifierProvider) == MapZoomLevel.global) {
      onMapPanEnd?.call(details.velocity);
      return;
    }

    // Taps are handled by [onPointerUp] (Listener) — Scale end is pan/swipe only.
    if (!isProfileOpen() && movedFar && tabDx.abs() > 8) {
      _onTabSwipeEnd(tabLast * 60, totalDx: tabDx);
    }
  }

  void onPointerDown(PointerDownEvent event) {
    if (_gesturesLocked) {
      return;
    }
    if (_tapPointer != null) {
      // Second finger — this is a pinch/pan, not a tap.
      _tapInvalid = true;
      return;
    }
    _tapPointer = event.pointer;
    _tapDownLocal = event.localPosition;
    _tapDownAt = DateTime.now();
    _tapInvalid = false;
  }

  void onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _tapPointer || _tapDownLocal == null) {
      return;
    }
    if ((event.localPosition - _tapDownLocal!).distance > _tapSlopPx) {
      _tapInvalid = true;
    }
  }

  void onPointerUp(PointerUpEvent event) {
    if (event.pointer != _tapPointer) {
      return;
    }
    final start = _tapDownLocal;
    final downAt = _tapDownAt;
    final invalid = _tapInvalid || _maxPointerCount >= 2;
    _clearPointerTap();

    final tapBlocked =
        _suppressTapUntil != null &&
        DateTime.now().isBefore(_suppressTapUntil!);
    if (invalid || start == null || tapBlocked || downAt == null) {
      return;
    }
    if (DateTime.now().difference(downAt) > _tapMaxDuration) {
      return;
    }
    if ((event.localPosition - start).distance > _tapSlopPx) {
      return;
    }
    if (_markerTapsBlocked) {
      _log.info('Map tap ignored — product tour owns the map');
      return;
    }
    if (_mapOff) {
      onMapOffTap?.call();
      return;
    }
    _log.info(
      'Map tap at local=${start.dx.toStringAsFixed(1)},'
      '${start.dy.toStringAsFixed(1)} '
      'level=${ref.read(mapZoomLevelNotifierProvider).name}',
    );
    onMapTap(start);
  }

  void onPointerCancel(PointerCancelEvent event) {
    if (event.pointer == _tapPointer) {
      _clearPointerTap();
    }
  }

  void _clearPointerTap() {
    _tapPointer = null;
    _tapDownLocal = null;
    _tapDownAt = null;
    _tapInvalid = false;
  }

  /// Returns true when a rung change was committed.
  bool _commitPinchZoom({required double scaleMax, required double scaleMin}) {
    final notifier = ref.read(mapZoomLevelNotifierProvider.notifier);
    final level = ref.read(mapZoomLevelNotifierProvider);
    final inTravel = scaleMax - 1.0;
    final outTravel = 1.0 - scaleMin;
    final atWorld = level == MapZoomLevel.global;
    final inThreshold = atWorld ? _worldPinchInThreshold : _pinchInThreshold;
    final outThreshold = atWorld ? _worldPinchOutThreshold : _pinchOutThreshold;
    // Spread → closer (Global → Local).
    if (scaleMax >= inThreshold && inTravel >= outTravel) {
      _log.info(
        'Pinch commit in (scaleMax=${scaleMax.toStringAsFixed(2)}) '
        '${level.name} → ${level.pinchIn.name}',
      );
      notifier.pinchIn();
      ref.read(mapPinchCommitTickProvider.notifier).bump();
      return level.pinchIn != level;
    }

    // Pinch together (Local → Global, or Global → Local return).
    if (scaleMin <= outThreshold) {
      if (level == MapZoomLevel.global) {
        _log.info(
          'Pinch commit world-return (scaleMin=${scaleMin.toStringAsFixed(2)}) '
          'global → local',
        );
        notifier.pinchIn();
        ref.read(mapPinchCommitTickProvider.notifier).bump();
        return true;
      }
      _log.info(
        'Pinch commit out (scaleMin=${scaleMin.toStringAsFixed(2)}) '
        '${level.name} → ${level.pinchOut.name}',
      );
      notifier.pinchOut();
      ref.read(mapPinchCommitTickProvider.notifier).bump();
      return level.pinchOut != level;
    }

    _log.info(
      'Pinch ignored (max=${scaleMax.toStringAsFixed(2)} '
      'min=${scaleMin.toStringAsFixed(2)}) at ${level.name}',
    );
    return false;
  }

  void _onTabSwipeUpdate(double deltaDx) {
    if (_tabSwipeLocked) {
      return;
    }
    final c = ref.read(pageControllerProvider);
    if (!c.hasClients) {
      return;
    }
    c.position.moveTo(c.offset - deltaDx, clamp: true);
  }

  void _onTabSwipeEnd(double velocity, {double totalDx = 0}) {
    if (_tabSwipeLocked) {
      return;
    }
    final c = ref.read(pageControllerProvider);
    if (!c.hasClients || c.page == null) {
      return;
    }
    final cur = c.page!;
    const homeIndex = HeaderBrandConstants.homePageIndex;
    const maxIndex = HeaderBrandConstants.miniAppPageIndex;
    const swipeDx = 40.0;

    // Home map: horizontal swipes change tabs (left → MiniApp directly).
    if (cur.round() == homeIndex) {
      final swipeLeft = velocity < -250 || totalDx < -swipeDx;
      final swipeRight = velocity > 250 || totalDx > swipeDx;

      if (swipeLeft) {
        c.animateToPage(
          (cur + 1).floor().clamp(0, maxIndex).toInt(),
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
        return;
      }

      if (swipeRight) {
        c.animateToPage(
          homeIndex,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
        return;
      }

      c.animateToPage(
        cur.round().clamp(0, maxIndex).toInt(),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
      return;
    }

    final target = velocity < -300
        ? (cur + 1).floor().clamp(0, maxIndex).toInt()
        : velocity > 300
        ? (cur - 1).ceil().clamp(0, maxIndex).toInt()
        : cur.round().clamp(0, maxIndex).toInt();
    c.animateToPage(
      target,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }
}
