/// Shared avatar asset paths (no logic).
abstract final class AvatarConstants {
  /// Default PvC NPC portrait when [npc_avatar_url] is null or empty.
  static const String pvcNpcDefaultAvatarAsset =
      'assets/images/embryo/stage_0.png';

  /// Highest shipped embryo sprite index (`stage_0` … `stage_4`).
  static const int maxEmbryoStageAssetIndex = 4;

  /// The embryo sprite for a genesis onboarding [step] (clamped to the
  /// shipped ones), as the map draws someone not hatched yet.
  static String embryoAsset(int step) =>
      'assets/images/embryo/stage_${step.clamp(0, maxEmbryoStageAssetIndex)}.png';

  /// Hatch blast sprite (animated WebP). Played by [HatchBlastPhase] via Skia
  /// codec, with a dart `image` fallback when iOS returns a still frame.
  static const String hatchBlastAsset = 'assets/gif/blast.webp';
}
