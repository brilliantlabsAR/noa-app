// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'pref_catalog_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Single session cache for `GET /api/pref/agents/`.
///
/// Call [ensureLoaded] once after login / restore — not on every settings open.

@ProviderFor(PrefCatalog)
final prefCatalogProvider = PrefCatalogProvider._();

/// Single session cache for `GET /api/pref/agents/`.
///
/// Call [ensureLoaded] once after login / restore — not on every settings open.
final class PrefCatalogProvider
    extends $AsyncNotifierProvider<PrefCatalog, PrefCatalogState> {
  /// Single session cache for `GET /api/pref/agents/`.
  ///
  /// Call [ensureLoaded] once after login / restore — not on every settings open.
  PrefCatalogProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'prefCatalogProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$prefCatalogHash();

  @$internal
  @override
  PrefCatalog create() => PrefCatalog();
}

String _$prefCatalogHash() => r'897dd22dd56354773e41690b58048aae4e1b7b83';

/// Single session cache for `GET /api/pref/agents/`.
///
/// Call [ensureLoaded] once after login / restore — not on every settings open.

abstract class _$PrefCatalog extends $AsyncNotifier<PrefCatalogState> {
  FutureOr<PrefCatalogState> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<AsyncValue<PrefCatalogState>, PrefCatalogState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<PrefCatalogState>, PrefCatalogState>,
              AsyncValue<PrefCatalogState>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
