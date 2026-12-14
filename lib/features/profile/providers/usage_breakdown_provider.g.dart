// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'usage_breakdown_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Whether this server has `GET /api/users/me/usage/today/`. Null until a
/// reading says so; false after a 404 (route not deployed there). Settings
/// offers the breakdown only when true, so until then the bar is unchanged.

@ProviderFor(UsageTodayAvailable)
final usageTodayAvailableProvider = UsageTodayAvailableProvider._();

/// Whether this server has `GET /api/users/me/usage/today/`. Null until a
/// reading says so; false after a 404 (route not deployed there). Settings
/// offers the breakdown only when true, so until then the bar is unchanged.
final class UsageTodayAvailableProvider
    extends $NotifierProvider<UsageTodayAvailable, bool?> {
  /// Whether this server has `GET /api/users/me/usage/today/`. Null until a
  /// reading says so; false after a 404 (route not deployed there). Settings
  /// offers the breakdown only when true, so until then the bar is unchanged.
  UsageTodayAvailableProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'usageTodayAvailableProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$usageTodayAvailableHash();

  @$internal
  @override
  UsageTodayAvailable create() => UsageTodayAvailable();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool?>(value),
    );
  }
}

String _$usageTodayAvailableHash() =>
    r'0df7917a2610caa1bbf8fb6d4f225cdc776c43d4';

/// Whether this server has `GET /api/users/me/usage/today/`. Null until a
/// reading says so; false after a 404 (route not deployed there). Settings
/// offers the breakdown only when true, so until then the bar is unchanged.

abstract class _$UsageTodayAvailable extends $Notifier<bool?> {
  bool? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<bool?, bool?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool?, bool?>,
              bool?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Today's usage by area. Auto-disposed: it fetches only while the
/// breakdown is open, then refreshes when the quota total moves, at most
/// once per [minRefreshInterval].

@ProviderFor(UsageBreakdown)
final usageBreakdownProvider = UsageBreakdownProvider._();

/// Today's usage by area. Auto-disposed: it fetches only while the
/// breakdown is open, then refreshes when the quota total moves, at most
/// once per [minRefreshInterval].
final class UsageBreakdownProvider
    extends $NotifierProvider<UsageBreakdown, UsageBreakdownState> {
  /// Today's usage by area. Auto-disposed: it fetches only while the
  /// breakdown is open, then refreshes when the quota total moves, at most
  /// once per [minRefreshInterval].
  UsageBreakdownProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'usageBreakdownProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$usageBreakdownHash();

  @$internal
  @override
  UsageBreakdown create() => UsageBreakdown();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(UsageBreakdownState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<UsageBreakdownState>(value),
    );
  }
}

String _$usageBreakdownHash() => r'dc99c36b00a134be6b4bc9a65e152fd5c132bc56';

/// Today's usage by area. Auto-disposed: it fetches only while the
/// breakdown is open, then refreshes when the quota total moves, at most
/// once per [minRefreshInterval].

abstract class _$UsageBreakdown extends $Notifier<UsageBreakdownState> {
  UsageBreakdownState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<UsageBreakdownState, UsageBreakdownState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<UsageBreakdownState, UsageBreakdownState>,
              UsageBreakdownState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
