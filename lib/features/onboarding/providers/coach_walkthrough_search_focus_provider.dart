import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'coach_walkthrough_search_focus_provider.g.dart';

/// Incremented when a post-tab coach mark focuses the bottom search field so
/// [HomeChatInput] can call [FocusNode.requestFocus] (map or programs mode).
@Riverpod(keepAlive: true)
class CoachWalkthroughSearchFocusBump
    extends _$CoachWalkthroughSearchFocusBump {
  @override
  int build() => 0;

  void bump() => state++;
}
