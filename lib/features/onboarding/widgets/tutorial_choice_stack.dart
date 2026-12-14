import 'package:material_ui/material_ui.dart';
import 'package:noa/features/onboarding/models/tutorial_flow_models.dart';
import 'package:noa/features/onboarding/theme/onboarding_theme.dart';

/// Choice buttons rendered inside the tutorial speech bubble (not a second card).
class TutorialChoiceStack extends StatelessWidget {
  const TutorialChoiceStack({
    super.key,
    required this.choices,
    required this.onChoice,
    required this.enabled,
  });

  final List<TutorialChoice> choices;
  final void Function(TutorialChoice choice) onChoice;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (choices.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < choices.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _ChoiceButton(
            choice: choices[i],
            enabled: enabled,
            onTap: () => onChoice(choices[i]),
          ),
        ],
      ],
    );
  }
}

class _ChoiceButton extends StatelessWidget {
  const _ChoiceButton({
    required this.choice,
    required this.enabled,
    required this.onTap,
  });

  final TutorialChoice choice;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isPrimary = choice.primary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Opacity(
          opacity: enabled ? 1.0 : 0.45,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
            decoration: BoxDecoration(
              color: isPrimary
                  ? OnboardingTheme.choicePrimary
                  : Colors.transparent,
              border: isPrimary
                  ? null
                  : Border.all(color: OnboardingTheme.choicePrimary),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Text(
                choice.label,
                style: OnboardingTheme.tutorialChoiceLabel(
                  context,
                  isPrimary: isPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
