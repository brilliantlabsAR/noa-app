// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'post_tab_walkthrough_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(PostTabWalkthrough)
final postTabWalkthroughProvider = PostTabWalkthroughProvider._();

final class PostTabWalkthroughProvider
    extends $NotifierProvider<PostTabWalkthrough, PostTabWalkthroughState> {
  PostTabWalkthroughProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'postTabWalkthroughProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$postTabWalkthroughHash();

  @$internal
  @override
  PostTabWalkthrough create() => PostTabWalkthrough();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PostTabWalkthroughState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PostTabWalkthroughState>(value),
    );
  }
}

String _$postTabWalkthroughHash() =>
    r'0fd504611ee4a01d73bfeb075db219c12b2fae38';

abstract class _$PostTabWalkthrough extends $Notifier<PostTabWalkthroughState> {
  PostTabWalkthroughState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<PostTabWalkthroughState, PostTabWalkthroughState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<PostTabWalkthroughState, PostTabWalkthroughState>,
              PostTabWalkthroughState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
