import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/stt/assistant_name_fix.dart';

void main() {
  test('Noah is written Noa, case kept', () {
    expect(
      AssistantNameFix.apply('Hey Noah, how are you doing today?'),
      'Hey Noa, how are you doing today?',
    );
    expect(AssistantNameFix.apply('noah what is this'), 'noa what is this');
    expect(AssistantNameFix.apply('HEY NOAH'), 'HEY NOA');
    expect(
      AssistantNameFix.apply("Is that Noah's idea?"),
      "Is that Noa's idea?",
    );
    expect(AssistantNameFix.apply('Noah. Noah!'), 'Noa. Noa!');
  });

  test('other words are left alone', () {
    expect(AssistantNameFix.apply('Hey Noa, hi'), 'Hey Noa, hi');
    expect(AssistantNameFix.apply('Noahs ark and Nora'), 'Noahs ark and Nora');
    expect(AssistantNameFix.apply(''), '');
  });
}
