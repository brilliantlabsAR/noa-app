import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/programs/models/quick_build_plan.dart';

/// Quick plans waiting for their new app's editor to open, by program id.
/// The editor takes its plan once and adds the steps.
class QuickBuildPlans extends Notifier<Map<String, QuickBuildPlan>> {
  @override
  Map<String, QuickBuildPlan> build() => const {};

  void put(String programId, QuickBuildPlan plan) {
    state = {...state, programId: plan};
  }

  /// Returns the plan for [programId] and removes it, or null.
  QuickBuildPlan? take(String programId) {
    final plan = state[programId];
    if (plan != null) {
      state = {...state}..remove(programId);
    }
    return plan;
  }
}

final quickBuildPlansProvider =
    NotifierProvider<QuickBuildPlans, Map<String, QuickBuildPlan>>(
      QuickBuildPlans.new,
    );
