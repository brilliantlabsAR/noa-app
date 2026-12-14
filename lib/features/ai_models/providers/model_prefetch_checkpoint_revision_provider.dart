import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'model_prefetch_checkpoint_revision_provider.g.dart';

/// Bumped when disk prefetch checkpoints change so [modelPrefetchUiProvider]
/// rebuilds without watching [modelPrefetchCoordinatorProvider] (avoids
/// circular invalidation from the coordinator loop).
@Riverpod(keepAlive: true)
class ModelPrefetchCheckpointRevision
    extends _$ModelPrefetchCheckpointRevision {
  @override
  int build() => 0;

  void bump() {
    state++;
  }
}
