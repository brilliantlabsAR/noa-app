import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/noa_env_constants.dart';
import 'package:noa/features/posts/services/demo_posts_store.dart';

/// The demo only exists on debug runs and test-server (dev flavour)
/// builds: never in a prod store build.
bool get postsDemoAvailable =>
    kDebugMode || NoaEnvConstants.apiTarget == NoaApiTarget.dev;

/// Developer tools: Posts & Chat answered on the phone with made-up posts,
/// threads and chats, so every screen can be reviewed without the server
/// (or a Halo). Off by default.
///
/// The posts repository watches this, so the caller refreshes what is
/// already loaded (status, map, chats) after a change; reading those from
/// here would be a dependency cycle.
class PostsDemoModeNotifier extends Notifier<bool> {
  @override
  bool build() {
    // A new account (or a reset) starts from fresh demo data.
    DemoPostsStore.instance.reset();
    return false;
  }

  void set(bool on) {
    if (on && !postsDemoAvailable) {
      return;
    }
    state = on;
  }

  /// Fresh made-up data (posts are placed again on the next map load).
  void resetData() => DemoPostsStore.instance.reset();

  /// Demo only: no Halo, to see the "Posting is for Halo owners" card.
  bool get hasHalo => DemoPostsStore.instance.hasHalo;

  void setHasHalo(bool has) => DemoPostsStore.instance.hasHalo = has;

  /// Demo only: the posting rules card shows again on the next post.
  void showRulesAgain() => DemoPostsStore.instance.termsAccepted = false;
}

final postsDemoModeProvider = NotifierProvider<PostsDemoModeNotifier, bool>(
  PostsDemoModeNotifier.new,
);
