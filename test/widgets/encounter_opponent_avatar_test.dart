import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/features/overlay/widgets/shared/encounter_opponent_avatar.dart';
import 'package:noa/widgets/noa_avatar_loader.dart';

void main() {
  testWidgets('unsized avatar takes the full slot width (small files too)', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 300,
            height: 400,
            child: Center(
              child: EncounterOpponentAvatar(
                avatarUrl: AvatarConstants.pvcNpcDefaultAvatarAsset,
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(EncounterOpponentAvatar)).width, 300);
  });

  testWidgets('explicit size is kept (precache 0×0)', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: EncounterOpponentAvatar(
            avatarUrl: AvatarConstants.pvcNpcDefaultAvatarAsset,
            width: 0,
            height: 0,
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(EncounterOpponentAvatar)), Size.zero);
  });

  testWidgets('NPC with no image never draws the embryo', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: EncounterOpponentAvatar(
            avatarUrl: AvatarConstants.pvcNpcDefaultAvatarAsset,
            isNpc: true,
            width: 100,
            height: 100,
          ),
        ),
      ),
    );
    expect(find.byType(Image), findsNothing);
    expect(find.byType(NoaAvatarLoader), findsOneWidget);
  });

  testWidgets('player opponent with no image keeps the embryo', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: EncounterOpponentAvatar(
            avatarUrl: '',
            width: 100,
            height: 100,
          ),
        ),
      ),
    );
    final image = tester.widget<Image>(find.byType(Image));
    expect(
      (image.image as AssetImage).assetName,
      AvatarConstants.pvcNpcDefaultAvatarAsset,
    );
  });
}
