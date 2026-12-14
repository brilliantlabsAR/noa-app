import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';

/// Collapsed-by-default row inside a settings collapsible. Looks like a
/// [SettingsLinkRow]; the chevron turns down when open.
class SettingsExpandableSubsection extends StatefulWidget {
  const SettingsExpandableSubsection({
    super.key,
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  State<SettingsExpandableSubsection> createState() =>
      _SettingsExpandableSubsectionState();
}

class _SettingsExpandableSubsectionState
    extends State<SettingsExpandableSubsection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: SettingsTheme.linkTitle(context),
                    ),
                  ),
                  AnimatedRotation(
                    turns: _expanded ? 0.25 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: SvgPicture.asset(
                      'assets/icons/chevron-right.svg',
                      width: 8,
                      height: 12,
                      colorFilter: ColorFilter.mode(
                        SettingsTheme.muted(context),
                        BlendMode.srcIn,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ClipRect(
          child: AnimatedSize(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 8),
                    child: widget.child,
                  )
                : const SizedBox(width: double.infinity),
          ),
        ),
      ],
    );
  }
}
