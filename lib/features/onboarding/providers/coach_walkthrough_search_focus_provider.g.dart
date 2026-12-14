// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'coach_walkthrough_search_focus_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Incremented when a post-tab coach mark focuses the bottom search field so
/// [HomeChatInput] can call [FocusNode.requestFocus] (map or programs mode).

@ProviderFor(CoachWalkthroughSearchFocusBump)
final coachWalkthroughSearchFocusBumpProvider =
    CoachWalkthroughSearchFocusBumpProvider._();

/// Incremented when a post-tab coach mark focuses the bottom search field so
/// [HomeChatInput] can call [FocusNode.requestFocus] (map or programs mode).
final class CoachWalkthroughSearchFocusBumpProvider
    extends $NotifierProvider<CoachWalkthroughSearchFocusBump, int> {
  /// Incremented when a post-tab coach mark focuses the bottom search field so
  /// [HomeChatInput] can call [FocusNode.requestFocus] (map or programs mode).
  CoachWalkthroughSearchFocusBumpProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'coachWalkthroughSearchFocusBumpProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$coachWalkthroughSearchFocusBumpHash();

  @$internal
  @override
  CoachWalkthroughSearchFocusBump create() => CoachWalkthroughSearchFocusBump();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(int value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<int>(value),
    );
  }
}

String _$coachWalkthroughSearchFocusBumpHash() =>
    r'f4112a6bab709c0bad18192afdb3a71f4c57bc9d';

/// Incremented when a post-tab coach mark focuses the bottom search field so
/// [HomeChatInput] can call [FocusNode.requestFocus] (map or programs mode).

abstract class _$CoachWalkthroughSearchFocusBump extends $Notifier<int> {
  int build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<int, int>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<int, int>,
              int,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
