import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/device_controller.dart';
import 'package:noa/core/constants/device_constants.dart';

/// Dev Tools Halo speaker budget (10..100). Not persisted, like the mic gain:
/// every app launch and every Halo (re)connect starts at
/// [HaloSpeakerBudget.defaultBudget], so a test value never leaks into
/// normal use. The device controller drops its override on connect too.
class HaloSpeakerBudgetNotifier extends Notifier<int> {
  @override
  int build() {
    ref.listen<String?>(
      deviceControllerProvider.select((s) => s.device?.uuid),
      (previous, next) {
        if (previous != next) {
          state = HaloSpeakerBudget.defaultBudget;
        }
      },
    );
    return HaloSpeakerBudget.defaultBudget;
  }

  /// Clamp, remember, and push to the glasses (no-op without a Halo).
  Future<void> apply(int budget) async {
    final clamped = budget.clamp(HaloSpeakerBudget.min, HaloSpeakerBudget.max);
    state = clamped;
    await ref
        .read(deviceControllerProvider.notifier)
        .setHaloSpeakerBudgetOverride(
          clamped == HaloSpeakerBudget.defaultBudget ? null : clamped,
        );
  }

  Future<void> step(int delta) => apply(state + delta);

  Future<void> reset() => apply(HaloSpeakerBudget.defaultBudget);
}

final haloSpeakerBudgetProvider =
    NotifierProvider<HaloSpeakerBudgetNotifier, int>(
      HaloSpeakerBudgetNotifier.new,
    );
