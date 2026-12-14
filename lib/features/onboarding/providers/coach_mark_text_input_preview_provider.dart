import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'coach_mark_text_input_preview_provider.g.dart';

/// True while the home coach mark spotlights [HomeCoachMarkKeys.textInputKey].
/// Tutorial hides chat input by default; this flag shows it only for that target.
@Riverpod(keepAlive: true)
class CoachMarkTextInputPreview extends _$CoachMarkTextInputPreview {
  @override
  bool build() => false;

  void setVisible(bool visible) {
    if (state == visible) {
      return;
    }
    state = visible;
  }
}
