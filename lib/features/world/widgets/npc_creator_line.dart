import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/world/providers/npc_creator_name_provider.dart';
import 'package:noa/features/world/theme/world_theme.dart';

/// "Created by Name" under the name on another player's NPC card. Nothing on
/// the player's own NPC (the card already says "Your NPC") and nothing until
/// the name is known.
class NpcCreatorLine extends ConsumerWidget {
  const NpcCreatorLine({
    required this.creatorId,
    required this.fontSize,
    required this.topGap,
    super.key,
  });

  final String creatorId;
  final double fontSize;
  final double topGap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (creatorId == ref.watch(userIdProvider)?.trim()) {
      return const SizedBox.shrink();
    }
    final name = ref.watch(npcCreatorNameProvider(creatorId)).value;
    if (name == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsets.only(top: topGap),
      child: Text(
        InteractionConstants.npcCreatedBy(name),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: WorldTheme.friendProfileLevel(context, fontSize: fontSize),
      ),
    );
  }
}
