import 'package:noa/features/ai_models/services/smart_turn_policy.dart';

/// Lab policy preset. Full (AppleSDK style) and Hybrid match production.
enum SmartTurnLabKnob { full, hybrid }

extension SmartTurnLabKnobX on SmartTurnLabKnob {
  bool get isHybrid => this == SmartTurnLabKnob.hybrid;

  String get shortLabel {
    switch (this) {
      case SmartTurnLabKnob.full:
        return 'Full';
      case SmartTurnLabKnob.hybrid:
        return 'Hybrid';
    }
  }

  /// Both modes run the same policy; the knob only changes the split timing.
  SmartTurnConfig get policyConfig => const SmartTurnConfig();
}
