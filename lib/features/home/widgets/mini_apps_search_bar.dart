import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/core/theme/input_theme.dart';
import 'package:noa/widgets/global/home_candy_tile.dart';

/// The Lab's bottom bar: a yellow home candy tile, the
/// "Search apps" field as a candy face with a darker bottom edge, and a blue
/// → candy tile. Same pieces as the Home dock.
///
/// UI only: the caller owns the controller, focus and what search does.
class MiniAppsSearchBar extends StatelessWidget {
  const MiniAppsSearchBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.hintText,
    required this.onChanged,
    required this.onSearch,
    required this.onHome,
    this.homeHidden = false,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSearch;
  final VoidCallback onHome;

  /// A flow owns the screen: 🏠 fades out but keeps its place.
  final bool homeHidden;

  static const double _gap = 8;
  static const double _fieldFaceHeight = 48;
  static const double _edge = HomeCandyTile.edge;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IgnorePointer(
          ignoring: homeHidden,
          child: ExcludeSemantics(
            excluding: homeHidden,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: homeHidden ? 0 : 1,
              child: HomeCandyTile(
                color: AppColors.candyYellow,
                label: 'Home',
                showLabel: false,
                onTap: onHome,
                child: const Text(
                  '🏠',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 26, height: 1),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: _gap),
        Expanded(child: _field(context)),
        const SizedBox(width: _gap),
        // Part of the field for the app-wide tap-outside unfocus: tapping →
        // keeps the keyboard up, as the old send disc did.
        TextFieldTapRegion(
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              final empty = value.text.trim().isEmpty;
              return HomeCandyTile(
                color: AppColors.primary,
                label: 'Search',
                showLabel: false,
                dimmed: empty,
                // Nothing typed yet: → opens the keyboard instead.
                onTap: () => empty
                    ? focusNode.requestFocus()
                    : onSearch(controller.text),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  size: 26,
                  color: AppColors.surfaceCardLight,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _field(BuildContext context) {
    // Fixed-height face: cap large text so the field never overflows it
    // (same cap as the toast).
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Builder(builder: _face),
    );
  }

  Widget _face(BuildContext context) {
    // Always a light face, so its ink is fixed dark (light theme only).
    final face = Color.lerp(
      AppColors.candyYellow,
      AppColors.surfaceCardLight,
      0.85,
    )!;
    final edgeColor = Color.lerp(face, Colors.black, 0.28)!;
    final shape = BorderRadius.circular(16);
    final border = Border.all(color: AppColors.overlayBubbleBorder, width: 1.5);
    return SizedBox(
      height: _fieldFaceHeight + _edge,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: _edge,
            height: _fieldFaceHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: edgeColor,
                borderRadius: shape,
                border: border,
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: _fieldFaceHeight,
            child: Container(
              decoration: BoxDecoration(
                color: face,
                borderRadius: shape,
                border: border,
              ),
              alignment: Alignment.center,
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                maxLines: 1,
                textInputAction: TextInputAction.search,
                cursorColor: AppColors.primary,
                style: InputTheme.text(context)
                    .copyWith(color: AppColors.textOnLightIsland),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: AppTypography.structuralLabel(hintText),
                  hintStyle: InputTheme.hint(context)
                      .copyWith(color: AppColors.textSecondaryLight),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 22,
                    color: AppColors.textOnLightIsland,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 40,
                    minHeight: 40,
                  ),
                  contentPadding: const EdgeInsets.fromLTRB(0, 10, 12, 10),
                ),
                onChanged: onChanged,
                onSubmitted: onSearch,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
