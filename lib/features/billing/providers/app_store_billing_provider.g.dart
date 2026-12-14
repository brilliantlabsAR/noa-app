// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_store_billing_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(billingApi)
final billingApiProvider = BillingApiProvider._();

final class BillingApiProvider
    extends $FunctionalProvider<BillingApi, BillingApi, BillingApi>
    with $Provider<BillingApi> {
  BillingApiProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'billingApiProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$billingApiHash();

  @$internal
  @override
  $ProviderElement<BillingApi> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  BillingApi create(Ref ref) {
    return billingApi(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BillingApi value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BillingApi>(value),
    );
  }
}

String _$billingApiHash() => r'85e35672480b0ac0031aec27f8d5d4a14a360508';

@ProviderFor(appStoreBillingService)
final appStoreBillingServiceProvider = AppStoreBillingServiceProvider._();

final class AppStoreBillingServiceProvider
    extends
        $FunctionalProvider<
          AppStoreBillingService,
          AppStoreBillingService,
          AppStoreBillingService
        >
    with $Provider<AppStoreBillingService> {
  AppStoreBillingServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appStoreBillingServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appStoreBillingServiceHash();

  @$internal
  @override
  $ProviderElement<AppStoreBillingService> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AppStoreBillingService create(Ref ref) {
    return appStoreBillingService(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppStoreBillingService value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppStoreBillingService>(value),
    );
  }
}

String _$appStoreBillingServiceHash() =>
    r'fe69c06c272f2c4e88f5e4dc5d32e777e4bdd925';

/// The signed-in account's plan, or null when signed out or subscriptions
/// are off. Rebuilds for each account.

@ProviderFor(NoaEntitlementNotifier)
final noaEntitlementNotifierProvider = NoaEntitlementNotifierProvider._();

/// The signed-in account's plan, or null when signed out or subscriptions
/// are off. Rebuilds for each account.
final class NoaEntitlementNotifierProvider
    extends $AsyncNotifierProvider<NoaEntitlementNotifier, NoaEntitlement?> {
  /// The signed-in account's plan, or null when signed out or subscriptions
  /// are off. Rebuilds for each account.
  NoaEntitlementNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'noaEntitlementNotifierProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$noaEntitlementNotifierHash();

  @$internal
  @override
  NoaEntitlementNotifier create() => NoaEntitlementNotifier();
}

String _$noaEntitlementNotifierHash() =>
    r'4f76b2d76a0f311d0722b31f9f71cad0be4244a6';

/// The signed-in account's plan, or null when signed out or subscriptions
/// are off. Rebuilds for each account.

abstract class _$NoaEntitlementNotifier
    extends $AsyncNotifier<NoaEntitlement?> {
  FutureOr<NoaEntitlement?> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<NoaEntitlement?>, NoaEntitlement?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<NoaEntitlement?>, NoaEntitlement?>,
              AsyncValue<NoaEntitlement?>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Null while the plan is unknown (loading, error, signed out, or
/// subscriptions are off).

@ProviderFor(noaPlanSummary)
final noaPlanSummaryProvider = NoaPlanSummaryProvider._();

/// Null while the plan is unknown (loading, error, signed out, or
/// subscriptions are off).

final class NoaPlanSummaryProvider
    extends
        $FunctionalProvider<NoaPlanSummary?, NoaPlanSummary?, NoaPlanSummary?>
    with $Provider<NoaPlanSummary?> {
  /// Null while the plan is unknown (loading, error, signed out, or
  /// subscriptions are off).
  NoaPlanSummaryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'noaPlanSummaryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$noaPlanSummaryHash();

  @$internal
  @override
  $ProviderElement<NoaPlanSummary?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  NoaPlanSummary? create(Ref ref) {
    return noaPlanSummary(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(NoaPlanSummary? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<NoaPlanSummary?>(value),
    );
  }
}

String _$noaPlanSummaryHash() => r'e57d97644a6e60db2f4aafa076199d5ed0efb5aa';

/// Products from the App Store, in [NoaPlanCatalog] order. Missing products
/// (not yet approved, or the Paid Applications Agreement is inactive) are
/// left out.

@ProviderFor(noaPlanOffers)
final noaPlanOffersProvider = NoaPlanOffersProvider._();

/// Products from the App Store, in [NoaPlanCatalog] order. Missing products
/// (not yet approved, or the Paid Applications Agreement is inactive) are
/// left out.

final class NoaPlanOffersProvider
    extends
        $FunctionalProvider<
          AsyncValue<NoaPlanOffers>,
          NoaPlanOffers,
          FutureOr<NoaPlanOffers>
        >
    with $FutureModifier<NoaPlanOffers>, $FutureProvider<NoaPlanOffers> {
  /// Products from the App Store, in [NoaPlanCatalog] order. Missing products
  /// (not yet approved, or the Paid Applications Agreement is inactive) are
  /// left out.
  NoaPlanOffersProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'noaPlanOffersProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$noaPlanOffersHash();

  @$internal
  @override
  $FutureProviderElement<NoaPlanOffers> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<NoaPlanOffers> create(Ref ref) {
    return noaPlanOffers(ref);
  }
}

String _$noaPlanOffersHash() => r'1379e926d6964dbc0e0fb937066fc798909f1a5e';
