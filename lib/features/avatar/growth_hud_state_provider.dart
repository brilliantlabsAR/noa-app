import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/navigation/providers/shell_interaction_lock_provider.dart';

/// Controls Growth HUD (Attributes) visibility.
///
/// Do **not** [Ref.listen] [shellInteractionLockProvider] here — that provider
/// watches encounters, and encounter start also calls [close], which created a
/// Riverpod circular dependency on this notifier. Auto-close on shell lock
/// lives in [growthHudCloseOnShellLockProvider].
class GrowthHudOpenController extends Notifier<bool> {
  @override
  bool build() => false;

  void open() {
    state = true;
  }

  void close() {
    if (!state) {
      return;
    }
    state = false;
  }

  void toggle() {
    if (state) {
      close();
      return;
    }
    open();
  }
}

final growthHudOpenProvider = NotifierProvider<GrowthHudOpenController, bool>(
  GrowthHudOpenController.new,
);

/// Closes Attributes when a blocking flow *starts* (encounter / wizard / genesis).
///
/// Deferred with [Future.microtask] so lock recomputation from
/// [encounterControllerProvider] does not cycle with [growthHudOpenProvider] in the
/// same sync frame. Wire by `ref.watch` from [NavigationShell] (or equivalent).
final growthHudCloseOnShellLockProvider = Provider<void>((ref) {
  ref.listen<bool>(shellLockExcludingGrowthHudProvider, (prev, next) {
    if (next && prev != true) {
      Future.microtask(() {
        ref.read(growthHudOpenProvider.notifier).close();
      });
    }
  });
});

/// Carousel page while Growth HUD is open (Attributes = 0, Friends = 1, …).
class GrowthHudPageIndexController extends Notifier<int> {
  @override
  int build() => 0;

  void setIndex(int index) {
    if (state == index) {
      return;
    }
    state = index;
  }

  void reset() {
    if (state == 0) {
      return;
    }
    state = 0;
  }
}

final growthHudPageIndexProvider =
    NotifierProvider<GrowthHudPageIndexController, int>(
      GrowthHudPageIndexController.new,
    );

/// Nested Attributes scroll offset (px) — drives post-hatch scroll coach.
class GrowthHudAttributesScrollController extends Notifier<double> {
  @override
  double build() => 0;

  void setOffset(double pixels) {
    if ((state - pixels).abs() < 0.5) {
      return;
    }
    state = pixels;
  }

  void reset() {
    if (state == 0) {
      return;
    }
    state = 0;
  }
}

final growthHudAttributesScrollOffsetProvider =
    NotifierProvider<GrowthHudAttributesScrollController, double>(
      GrowthHudAttributesScrollController.new,
    );
