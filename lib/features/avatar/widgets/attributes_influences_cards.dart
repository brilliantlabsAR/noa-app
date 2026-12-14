import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/avatar/constants/growth_hud_layout_constants.dart';
import 'package:noa/features/avatar/constants/stat_card_constants.dart';
import 'package:noa/features/avatar/theme/growth_hud_theme.dart';
import 'package:noa/features/avatar/utils/stat_card_growth_format.dart';
import 'package:noa/features/avatar/widgets/my_npc_grid_tile.dart';
import 'package:noa/models/game/avatar_influences.dart';

// The rows of "What shapes your avatar": short by default (one line per
// look part, two for the day's line), the whole text on a tap.

TextStyle influenceBody(BuildContext context) => GrowthHudTheme.summaryBody(
  context,
  fontSize: GrowthHudLayoutConstants.statSummaryFontSize,
).copyWith(height: 1.45);

TextStyle influenceMuted(BuildContext context) =>
    influenceBody(context).copyWith(color: AppColors.textSecondary(context));

TextStyle influenceStrong(BuildContext context) =>
    influenceBody(context).copyWith(fontWeight: FontWeight.w700);

/// A light tile, the My NPCs portrait colour; tapping it opens the full text.
class _Card extends StatelessWidget {
  const _Card({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: MyNpcGridTile.portraitSurface,
          borderRadius: BorderRadius.circular(14),
        ),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topLeft,
          child: child,
        ),
      ),
    );
  }
}

/// The ▾ / ▴ on a card that has more to show.
class _Chevron extends StatelessWidget {
  const _Chevron({required this.open});

  final bool open;

  @override
  Widget build(BuildContext context) {
    return AnimatedRotation(
      turns: open ? 0.5 : 0,
      duration: const Duration(milliseconds: 200),
      child: const Icon(
        Icons.keyboard_arrow_down_rounded,
        size: 18,
        color: GrowthHudTheme.cardBlue,
      ),
    );
  }
}

/// An icon and one line of text (the whole text when [open]).
Widget _line(
  BuildContext context,
  String icon,
  String text, {
  required bool open,
  TextStyle? style,
}) {
  return Padding(
    padding: const EdgeInsets.only(top: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 22, child: Text(icon, style: influenceBody(context))),
        Expanded(
          child: Text(
            text,
            maxLines: open ? null : 1,
            overflow: open ? null : TextOverflow.ellipsis,
            style: style ?? influenceBody(context),
          ),
        ),
      ],
    ),
  );
}

/// One day: the date, the look in three short lines, the day's line in two,
/// and what the day had (💬 · 📷 · 📍). A kept day says so in one line.
class InfluenceDayCard extends StatefulWidget {
  const InfluenceDayCard(this.day, {super.key});

  final AvatarDailyLook day;

  @override
  State<InfluenceDayCard> createState() => _InfluenceDayCardState();
}

class _InfluenceDayCardState extends State<InfluenceDayCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final day = widget.day;
    final date = day.date;
    final counts = _counts(day.sources);
    return _Card(
      onTap: day.changed ? () => setState(() => _open = !_open) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  date == null ? '' : DateFormat('EEE d MMM').format(date),
                  style: influenceStrong(context),
                ),
              ),
              if (day.changed) _Chevron(open: _open),
            ],
          ),
          if (!day.changed)
            Text(
              StatCardConstants.influencesDayKept,
              style: influenceMuted(context),
            )
          else ...[
            if (day.costume.isNotEmpty)
              _line(context, '👕', day.costume, open: _open),
            if (day.prop.isNotEmpty)
              _line(context, '🪄', day.prop, open: _open),
            if (day.expression.isNotEmpty)
              _line(context, '🙂', day.expression, open: _open),
            if (day.fromDay != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  day.fromDay!,
                  maxLines: _open ? null : 2,
                  overflow: _open ? null : TextOverflow.ellipsis,
                  style: influenceMuted(context),
                ),
              ),
            if (counts.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  counts,
                  maxLines: _open ? null : 1,
                  overflow: _open ? null : TextOverflow.ellipsis,
                  style: influenceBody(context),
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// "💬 6 · 📷 1 · 📍 Boracay"; empty when the day has none.
  static String _counts(AvatarDaySources? sources) {
    if (sources == null) {
      return '';
    }
    return [
      if (sources.conversations > 0) '💬 ${sources.conversations}',
      if (sources.captures > 0) '📷 ${sources.captures}',
      for (final place in sources.places) '📍 $place',
    ].join(' · ');
  }
}

/// One evolution: level, title and two lines of what changed; a tap shows
/// the whole text and the player's answers that chose it.
class InfluenceEvolutionCard extends StatefulWidget {
  const InfluenceEvolutionCard(this.evolution, {super.key});

  final AvatarEvolutionInfluence evolution;

  @override
  State<InfluenceEvolutionCard> createState() => _InfluenceEvolutionCardState();
}

class _InfluenceEvolutionCardState extends State<InfluenceEvolutionCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final evolution = widget.evolution;
    final answers = evolution.answers;
    return _Card(
      onTap: () => setState(() => _open = !_open),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Level ${evolution.level}',
                  style: influenceMuted(context),
                ),
              ),
              _Chevron(open: _open),
            ],
          ),
          if (evolution.title != null)
            Text(
              evolution.title!,
              maxLines: _open ? null : 2,
              overflow: _open ? null : TextOverflow.ellipsis,
              style: influenceStrong(context),
            ),
          if (evolution.description != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                evolution.description!,
                maxLines: _open ? null : 2,
                overflow: _open ? null : TextOverflow.ellipsis,
                style: influenceBody(context),
              ),
            ),
          if (answers.isNotEmpty && !_open)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                StatCardConstants.influencesYourAnswers(answers.length),
                style: influenceMuted(context),
              ),
            ),
          if (_open)
            for (final qa in answers)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (qa.question.isNotEmpty)
                      Text(qa.question, style: influenceMuted(context)),
                    Text('“${qa.answer}”', style: influenceStrong(context)),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

/// The hatch: creature, colour and playing style as chips. Its summary is
/// left out: it is the Character text just above.
class InfluenceHatchChips extends StatelessWidget {
  const InfluenceHatchChips(this.hatch, {super.key});

  final AvatarHatchInfluence hatch;

  @override
  Widget build(BuildContext context) {
    final facts = [
      if (hatch.creature != null) hatch.creature!,
      if (hatch.color != null) hatch.color!,
      if (hatch.playingStyle != null) hatch.playingStyle!,
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final fact in facts)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            // The cards' corner, not a pill: a long playing style wraps to
            // several lines and a pill turned into a blob.
            decoration: BoxDecoration(
              color: MyNpcGridTile.portraitSurface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(fact, style: influenceStrong(context)),
          ),
      ],
    );
  }
}

/// Where growth stands, and what gave points in the last days.
class InfluenceGrowthRows extends StatelessWidget {
  const InfluenceGrowthRows(this.growth, {super.key});

  final AvatarGrowthInfluence growth;

  /// Icons by the server's fixed `source` keys; others get a plain dot.
  static const Map<String, String> _icons = {
    'graph_digest': '✨',
    'daily_activity': '💬',
    'halo_wear': '👓',
    'shadow_npc': '👤',
    'player_npc_influence': '🤝',
  };

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Level ${growth.level} · '
            '${formatGrowthPointsToNextLevelLabel(growth.pointsToNextLevel)}',
            style: influenceStrong(context),
          ),
          for (final s in growth.sources)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 22,
                    child: Text(
                      _icons[s.source] ?? '•',
                      style: influenceBody(context),
                    ),
                  ),
                  Expanded(child: Text(s.label, style: influenceBody(context))),
                  const SizedBox(width: 8),
                  Text(
                    '+${_points(s.points)}',
                    style: influenceStrong(context),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Whole numbers plain, else one decimal (2, 0.5).
  static String _points(double points) => points == points.roundToDouble()
      ? points.round().toString()
      : points.toStringAsFixed(1);
}
