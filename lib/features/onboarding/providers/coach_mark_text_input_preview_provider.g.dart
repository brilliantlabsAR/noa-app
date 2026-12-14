// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'coach_mark_text_input_preview_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// True while the home coach mark spotlights [HomeCoachMarkKeys.textInputKey].
/// Tutorial hides chat input by default; this flag shows it only for that target.

@ProviderFor(CoachMarkTextInputPreview)
final coachMarkTextInputPreviewProvider = CoachMarkTextInputPreviewProvider._();

/// True while the home coach mark spotlights [HomeCoachMarkKeys.textInputKey].
/// Tutorial hides chat input by default; this flag shows it only for that target.
final class CoachMarkTextInputPreviewProvider
    extends $NotifierProvider<CoachMarkTextInputPreview, bool> {
  /// True while the home coach mark spotlights [HomeCoachMarkKeys.textInputKey].
  /// Tutorial hides chat input by default; this flag shows it only for that target.
  CoachMarkTextInputPreviewProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'coachMarkTextInputPreviewProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$coachMarkTextInputPreviewHash();

  @$internal
  @override
  CoachMarkTextInputPreview create() => CoachMarkTextInputPreview();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$coachMarkTextInputPreviewHash() =>
    r'0106ad60e0b2ed0bd48dda46e2e1f2a3c295ec41';

/// True while the home coach mark spotlights [HomeCoachMarkKeys.textInputKey].
/// Tutorial hides chat input by default; this flag shows it only for that target.

abstract class _$CoachMarkTextInputPreview extends $Notifier<bool> {
  bool build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
