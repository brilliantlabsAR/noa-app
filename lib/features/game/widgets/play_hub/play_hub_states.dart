import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/widgets/candy/candy.dart';

/// Loading state for a "+" sheet tab.
class PlayHubLoading extends StatelessWidget {
  const PlayHubLoading({super.key, this.compact = false});

  /// Inline in a list (a section still loading) instead of filling the tab.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    const spinner = SizedBox(
      width: 26,
      height: 26,
      child: CircularProgressIndicator(
        strokeWidth: 2.4,
        color: AppColors.primary,
      ),
    );
    if (compact) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: spinner),
      );
    }
    return const Center(child: spinner);
  }
}

/// Empty / error state: one centred line, optional action button.
class PlayHubMessage extends StatelessWidget {
  const PlayHubMessage({
    super.key,
    required this.text,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Inline under a section label instead of filling the tab.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final label = actionLabel;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 16,
        vertical: compact ? 12 : 32,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppTypography.body(
              context,
              color: AppColors.textSecondary(context),
            ),
          ),
          if (label != null && onAction != null) ...[
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: onAction,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.textOnPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                label,
                style: AppTypography.body(
                  context,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textOnPrimary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Small muted heading between groups in a "+" sheet list.
class PlayHubSectionLabel extends StatelessWidget {
  const PlayHubSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
      child: Text(
        text.toUpperCase(),
        style: AppTypography.caption(context, fontSize: 11).copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
          color: AppColors.textSecondary(context),
        ),
      ),
    );
  }
}

/// Island search box at the top of the Friends tab.
class PlayHubSearchField extends StatelessWidget {
  const PlayHubSearchField({
    super.key,
    required this.onChanged,
    this.hintText = 'Search friends',
    this.controller,
    this.focusNode,
    this.autofocus = false,
  });

  final ValueChanged<String> onChanged;
  final String hintText;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    // The candy field (the Lab bar's), so every search box looks alike.
    return CandyFieldFace(
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        autofocus: autofocus,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        cursorColor: AppColors.primary,
        style: AppTypography.body(context, color: AppColors.textOnLightIsland),
        decoration: InputDecoration(
          isDense: true,
          hintText: hintText,
          hintStyle: AppTypography.body(
            context,
            color: AppColors.textSecondaryLight,
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: AppColors.textOnLightIsland,
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.fromLTRB(0, 12, 12, 12),
        ),
      ),
    );
  }
}
