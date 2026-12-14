// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_log.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(appLog)
final appLogProvider = AppLogProvider._();

final class AppLogProvider extends $FunctionalProvider<AppLog, AppLog, AppLog>
    with $Provider<AppLog> {
  AppLogProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appLogProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appLogHash();

  @$internal
  @override
  $ProviderElement<AppLog> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AppLog create(Ref ref) {
    return appLog(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppLog value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppLog>(value),
    );
  }
}

String _$appLogHash() => r'ee6f0d688dfbcdf1388b15a18b109e543b10b7b1';
