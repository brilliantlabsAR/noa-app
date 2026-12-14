// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'programs_session_host.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Keeps program catalog + pending-request FCM bridge active while signed in.
///
/// Gates on [AppState.isLoggedIn]; child providers assume [ApiClient] auth.

@ProviderFor(programsSessionHost)
final programsSessionHostProvider = ProgramsSessionHostProvider._();

/// Keeps program catalog + pending-request FCM bridge active while signed in.
///
/// Gates on [AppState.isLoggedIn]; child providers assume [ApiClient] auth.

final class ProgramsSessionHostProvider
    extends $FunctionalProvider<void, void, void>
    with $Provider<void> {
  /// Keeps program catalog + pending-request FCM bridge active while signed in.
  ///
  /// Gates on [AppState.isLoggedIn]; child providers assume [ApiClient] auth.
  ProgramsSessionHostProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'programsSessionHostProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$programsSessionHostHash();

  @$internal
  @override
  $ProviderElement<void> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  void create(Ref ref) {
    return programsSessionHost(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$programsSessionHostHash() =>
    r'3af1f0600355310245672383da51833257eb6a04';
