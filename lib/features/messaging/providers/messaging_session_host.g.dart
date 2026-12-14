// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'messaging_session_host.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Keeps realtime WebSocket + messaging dedupe active while signed in.

@ProviderFor(messagingSessionHost)
final messagingSessionHostProvider = MessagingSessionHostProvider._();

/// Keeps realtime WebSocket + messaging dedupe active while signed in.

final class MessagingSessionHostProvider
    extends $FunctionalProvider<void, void, void>
    with $Provider<void> {
  /// Keeps realtime WebSocket + messaging dedupe active while signed in.
  MessagingSessionHostProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'messagingSessionHostProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$messagingSessionHostHash();

  @$internal
  @override
  $ProviderElement<void> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  void create(Ref ref) {
    return messagingSessionHost(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$messagingSessionHostHash() =>
    r'ce3af4690d930ca3d86e2b93ead90dbb0f5ddf30';
