import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';

void main() {
  test('pvpDraw defaults to false (wins / losses unchanged)', () {
    expect(EncounterState().pvpDraw, isFalse);
  });

  test('pvpDraw survives the copyWith steps the outcome flow takes', () {
    final drawn = EncounterState().copyWith(pvpDraw: true);
    final ended = drawn.copyWith(
      status: EncounterStatus.defeat,
      showOutcomeOverlay: true,
    );
    expect(ended.pvpDraw, isTrue);
  });

  test('a fresh encounter state never inherits a previous draw', () {
    EncounterState().copyWith(pvpDraw: true);
    expect(EncounterState().pvpDraw, isFalse);
  });
}
