import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/features/ai_models/services/turn_patience.dart';
import 'package:noa/widgets/base_container.dart';

/// Developer Tools "Turn patience" picker. Level 1 is the shipped Smart Turn
/// timing; each step waits a little longer before a confident "finished"
/// verdict ends the user's turn. Saved on this phone only and applied from
/// the next pause — no reconnect.
class TurnPatiencePanel extends StatefulWidget {
  const TurnPatiencePanel({super.key});

  @override
  State<TurnPatiencePanel> createState() => _TurnPatiencePanelState();
}

class _TurnPatiencePanelState extends State<TurnPatiencePanel> {
  late int _level = TurnPatience.clamp(UserPrefs().turnPatienceLevel);

  Future<void> _select(int level) async {
    setState(() {
      _level = level;
    });
    await UserPrefs().saveTurnPatienceLevel(level);
  }

  @override
  Widget build(BuildContext context) {
    final isDefault = _level == TurnPatience.defaultLevel;
    return BaseContainerWithHeader(
      title: 'Turn Patience',
      margin: const EdgeInsets.only(bottom: 16),
      children: [
        Text(
          'How long a pause must be before Noa decides you finished. '
          '1 = today. Higher waits longer only when the model thinks you are '
          'done; talking again cancels the wait. Applies from your next pause.',
          style: TextStyle(fontSize: 11, color: Colors.grey[700]),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (
              var level = TurnPatience.minLevel;
              level <= TurnPatience.maxLevel;
              level++
            )
              _buildLevelChip(level),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Level $_level${isDefault ? ' (today)' : ''} · confident pause ends '
          '${TurnPatience.approxEndLabel(_level)}',
          style: const TextStyle(
            fontSize: 10,
            fontFamily: 'Courier',
            fontWeight: FontWeight.bold,
            color: AppColors.primaryColor,
          ),
        ),
      ],
    );
  }

  Widget _buildLevelChip(int level) {
    final selected = level == _level;
    return ChoiceChip(
      label: Text(
        '$level',
        style: TextStyle(
          fontFamily: AppFonts.pixel,
          fontSize: 9,
          fontWeight: FontWeight.bold,
          color: selected ? Colors.white : AppColors.textColorBlack,
        ),
      ),
      selected: selected,
      onSelected: (_) {
        _select(level);
      },
      selectedColor: AppColors.primaryColor,
      backgroundColor: Colors.white,
      side: const BorderSide(color: AppColors.primaryColor, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      showCheckmark: false,
    );
  }
}
