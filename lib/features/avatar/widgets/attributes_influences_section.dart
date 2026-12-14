import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/avatar/constants/growth_hud_layout_constants.dart';
import 'package:noa/features/avatar/constants/stat_card_constants.dart';
import 'package:noa/features/avatar/providers/avatar_influences_provider.dart';
import 'package:noa/features/avatar/theme/growth_hud_theme.dart';
import 'package:noa/features/avatar/widgets/attributes_influences_cards.dart';
import 'package:noa/models/game/avatar_influences.dart';
import 'package:noa/widgets/sliding_pill_segmented_control.dart';

/// Attributes "What shapes your avatar", under Traits:
/// the daily looks, evolutions, the hatch and growth points, one at a time
/// under the Library / Store pill. Counts and places only, never what the
/// player said. Hidden while loading, on a failed read, and when there is
/// nothing.
class AttributesInfluencesSection extends ConsumerWidget {
  const AttributesInfluencesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(avatarInfluencesProvider).value;
    if (data == null || data.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: AvatarInfluencesView(influences: data),
    );
  }
}

enum _Part {
  daily(StatCardConstants.influencesDailyTab, 'daily'),
  evolutions(StatCardConstants.influencesEvolutionsTab, 'evolutions'),
  hatch(StatCardConstants.influencesHatchTab, 'hatch'),
  growth(StatCardConstants.influencesGrowthTab, 'growth');

  const _Part(this.label, this.aboutKey);

  final String label;

  /// Its line in the response's `about`.
  final String aboutKey;
}

/// The section body for [influences] (no loading or error states).
class AvatarInfluencesView extends StatefulWidget {
  const AvatarInfluencesView({super.key, required this.influences});

  final AvatarInfluences influences;

  @override
  State<AvatarInfluencesView> createState() => _AvatarInfluencesViewState();
}

class _AvatarInfluencesViewState extends State<AvatarInfluencesView> {
  _Part? _picked;
  bool _showAbout = false;

  /// Parts with something to show, in tab order.
  List<_Part> get _parts {
    final i = widget.influences;
    return [
      if (i.daily.isNotEmpty) _Part.daily,
      if (i.evolutions.isNotEmpty) _Part.evolutions,
      if (i.hatch != null) _Part.hatch,
      if (i.growth != null) _Part.growth,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final parts = _parts;
    if (parts.isEmpty) {
      return const SizedBox.shrink();
    }
    final part = parts.contains(_picked) ? _picked! : parts.first;
    final about = widget.influences.about[part.aboutKey];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                AppTypography.structuralLabel(
                  StatCardConstants.influencesHeading,
                ),
                style: GrowthHudTheme.summaryHeading(
                  context,
                  fontSize: GrowthHudLayoutConstants.statSummaryFontSize,
                ),
              ),
            ),
            if (about != null)
              Semantics(
                button: true,
                toggled: _showAbout,
                label: 'About ${part.label}',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _showAbout = !_showAbout),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Icon(
                      _showAbout
                          ? Icons.info_rounded
                          : Icons.info_outline_rounded,
                      size: 20,
                      color: GrowthHudTheme.cardBlue,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (parts.length > 1) ...[
          const SizedBox(height: 10),
          SlidingPillSegmentedControl<_Part>(
            selected: part,
            onSelected: (p) => setState(() => _picked = p),
            segments: [
              for (final p in parts)
                PillSegment<_Part>(value: p, label: p.label),
            ],
          ),
        ],
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _showAbout && about != null
              ? Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(about, style: influenceMuted(context)),
                )
              : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: 10),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [...previous, ?current],
          ),
          child: KeyedSubtree(key: ValueKey(part), child: _body(part)),
        ),
      ],
    );
  }

  Widget _body(_Part part) {
    final i = widget.influences;
    final List<Widget> rows = switch (part) {
      _Part.daily => [for (final day in i.daily) InfluenceDayCard(day)],
      _Part.evolutions => [
        for (final evolution in i.evolutions) InfluenceEvolutionCard(evolution),
      ],
      _Part.hatch => [InfluenceHatchChips(i.hatch!)],
      _Part.growth => [InfluenceGrowthRows(i.growth!)],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var n = 0; n < rows.length; n++) ...[
          if (n > 0) const SizedBox(height: 8),
          rows[n],
        ],
      ],
    );
  }
}
