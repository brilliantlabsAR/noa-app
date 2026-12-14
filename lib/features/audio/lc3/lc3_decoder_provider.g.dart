// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'lc3_decoder_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Singleton Riverpod provider for the shared [Lc3DecoderService] isolate.
///
/// ### Design
/// One isolate decodes all LC3 frames from the Halo mic. Any number of
/// consumers (VAS, LiveKit, MiniApp, Game, Genesis Etc) can subscribe to [outputStream]
/// simultaneously — it is a Dart broadcast stream so every subscriber
/// receives every decoded PCM frame with zero extra decoding work.
///
/// ### Lifecycle
/// * **[ensureReady]** — await until isolate is ready before feeding BLE.
/// * **[initialize]** — idempotent spawn; concurrent callers share one Future.
/// * **[sendBytes]** / **[clearBuffer]** / **[disposeDecoder]** — see methods.

@ProviderFor(Lc3DecoderNotifier)
final lc3DecoderNotifierProvider = Lc3DecoderNotifierProvider._();

/// Singleton Riverpod provider for the shared [Lc3DecoderService] isolate.
///
/// ### Design
/// One isolate decodes all LC3 frames from the Halo mic. Any number of
/// consumers (VAS, LiveKit, MiniApp, Game, Genesis Etc) can subscribe to [outputStream]
/// simultaneously — it is a Dart broadcast stream so every subscriber
/// receives every decoded PCM frame with zero extra decoding work.
///
/// ### Lifecycle
/// * **[ensureReady]** — await until isolate is ready before feeding BLE.
/// * **[initialize]** — idempotent spawn; concurrent callers share one Future.
/// * **[sendBytes]** / **[clearBuffer]** / **[disposeDecoder]** — see methods.
final class Lc3DecoderNotifierProvider
    extends $NotifierProvider<Lc3DecoderNotifier, bool> {
  /// Singleton Riverpod provider for the shared [Lc3DecoderService] isolate.
  ///
  /// ### Design
  /// One isolate decodes all LC3 frames from the Halo mic. Any number of
  /// consumers (VAS, LiveKit, MiniApp, Game, Genesis Etc) can subscribe to [outputStream]
  /// simultaneously — it is a Dart broadcast stream so every subscriber
  /// receives every decoded PCM frame with zero extra decoding work.
  ///
  /// ### Lifecycle
  /// * **[ensureReady]** — await until isolate is ready before feeding BLE.
  /// * **[initialize]** — idempotent spawn; concurrent callers share one Future.
  /// * **[sendBytes]** / **[clearBuffer]** / **[disposeDecoder]** — see methods.
  Lc3DecoderNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'lc3DecoderNotifierProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$lc3DecoderNotifierHash();

  @$internal
  @override
  Lc3DecoderNotifier create() => Lc3DecoderNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$lc3DecoderNotifierHash() =>
    r'f850963c838c4e7f453f409c6477c3aeb82e9e33';

/// Singleton Riverpod provider for the shared [Lc3DecoderService] isolate.
///
/// ### Design
/// One isolate decodes all LC3 frames from the Halo mic. Any number of
/// consumers (VAS, LiveKit, MiniApp, Game, Genesis Etc) can subscribe to [outputStream]
/// simultaneously — it is a Dart broadcast stream so every subscriber
/// receives every decoded PCM frame with zero extra decoding work.
///
/// ### Lifecycle
/// * **[ensureReady]** — await until isolate is ready before feeding BLE.
/// * **[initialize]** — idempotent spawn; concurrent callers share one Future.
/// * **[sendBytes]** / **[clearBuffer]** / **[disposeDecoder]** — see methods.

abstract class _$Lc3DecoderNotifier extends $Notifier<bool> {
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
