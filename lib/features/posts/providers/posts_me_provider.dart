import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/services/posts_repository.dart';

/// Whether this account may post (Halo in the last 3 days) and which
/// posting rules it still has to accept. Read fresh when Post is tapped, so
/// a Halo connected a minute ago counts.
class PostsMeNotifier extends AsyncNotifier<PostsMe> {
  @override
  Future<PostsMe> build() => ref.read(postsRepositoryProvider).me();

  Future<PostsMe> refresh() async {
    final me = await ref.read(postsRepositoryProvider).me();
    if (ref.mounted) {
      state = AsyncData(me);
    }
    return me;
  }

  Future<PostsMe> acceptTerms(String version) async {
    final me = await ref.read(postsRepositoryProvider).acceptTerms(version);
    if (ref.mounted) {
      state = AsyncData(me);
    }
    return me;
  }
}

final postsMeProvider = AsyncNotifierProvider<PostsMeNotifier, PostsMe>(
  PostsMeNotifier.new,
);
