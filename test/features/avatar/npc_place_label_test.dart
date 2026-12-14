import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/avatar/utils/npc_place_label.dart';

void main() {
  test('npcPlaceLabel drops a leading plus code and keeps two parts', () {
    expect(
      npcPlaceLabel('G63G+MMM, Sainik Farm, New Delhi, Delhi 110062, India'),
      'Sainik Farm, New Delhi',
    );
    expect(
      npcPlaceLabel('G63G+MMM Sainik Farm, New Delhi'),
      'Sainik Farm, New Delhi',
    );
    expect(npcPlaceLabel('7JWVG63G+MM, Saket'), 'Saket');
  });

  test('npcPlaceLabel keeps a plain name as is', () {
    expect(npcPlaceLabel('Hyde Park'), 'Hyde Park');
    expect(npcPlaceLabel(' Shibuya ,  Tokyo , Japan'), 'Shibuya, Tokyo');
  });

  test('npcPlaceLabel returns null when nothing is left', () {
    expect(npcPlaceLabel(null), isNull);
    expect(npcPlaceLabel('   '), isNull);
    expect(npcPlaceLabel('G63G+MMM'), isNull);
    expect(npcPlaceLabel(', ,'), isNull);
  });
}
