import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/core/utils/avatar_cache_key.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/widgets/noa_avatar.dart';

/// Resolves the embryo sprite index for a program author's genesis fallback.
int programAuthorEmbryoStageIndex(Program program) {
  final state = GenesisV3State.fromString(program.authorGenesisState);
  if (state == GenesisV3State.readyToHatch || state == GenesisV3State.hatched) {
    return GenesisV3Steps.maxEmbryoDisplayStage;
  }

  return program.authorGenesisOnboardingStep.clamp(
    0,
    AvatarConstants.maxEmbryoStageAssetIndex,
  );
}

String programAuthorEmbryoAssetPath(Program program) {
  final stage = programAuthorEmbryoStageIndex(program);
  return 'assets/images/embryo/stage_$stage.png';
}

/// Author artwork for mini-app cards and detail sheets.
///
/// Same rules as the world map: completed genesis → [Program.authorAvatar];
/// otherwise embryo stage from [Program.authorGenesisOnboardingStep].
class ProgramAuthorArtwork extends StatelessWidget {
  final Program program;
  final double size;
  final BoxFit fit;
  final bool useRoundedClip;

  const ProgramAuthorArtwork({
    super.key,
    required this.program,
    this.size = 72,
    this.fit = BoxFit.contain,
    this.useRoundedClip = true,
  });

  @override
  Widget build(BuildContext context) {
    if (program.authorIsGenesisCompleted) {
      final avatarUrl = program.authorAvatar.trim();
      // The card shows the happy-bust pose: its own key (the server's, or
      // built the same way for older servers), never the map's full-body
      // `avatarId@version`, so neither picture overwrites the other.
      final serverKey = program.authorAvatarCacheKey?.trim() ?? '';
      final cacheKey = serverKey.isNotEmpty
          ? serverKey
          : buildHappyBustCacheKey(
              program.authorAvatarId,
              program.authorAvatarVersion,
            );
      if (avatarUrl.isNotEmpty && cacheKey != null && cacheKey.isNotEmpty) {
        final image = NoaAvatar(
          url: avatarUrl,
          cacheKey: cacheKey,
          size: size,
          fit: fit,
        );
        return SizedBox(
          width: size,
          height: size,
          child: useRoundedClip
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(size * 0.12),
                  child: image,
                )
              : image,
        );
      }

      if (avatarUrl.isNotEmpty) {
        // URL but no cacheKey: loader, not embryo.
        return SizedBox(width: size, height: size);
      }

      return _EmbryoFallback(
        assetPath: 'assets/images/embryo/stage_0.png',
        size: size,
        fit: fit,
      );
    }

    return _EmbryoFallback(
      assetPath: programAuthorEmbryoAssetPath(program),
      size: size,
      fit: fit,
    );
  }
}

class _EmbryoFallback extends StatelessWidget {
  final String assetPath;
  final double size;
  final BoxFit fit;

  const _EmbryoFallback({
    required this.assetPath,
    required this.size,
    required this.fit,
  });

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      assetPath,
      width: size,
      height: size,
      fit: fit,
      filterQuality: FilterQuality.none,
      isAntiAlias: false,
      errorBuilder: (_, _, _) => Image.asset(
        'assets/images/embryo/stage_0.png',
        width: size,
        height: size,
        fit: fit,
        filterQuality: FilterQuality.none,
        isAntiAlias: false,
      ),
    );
  }
}
