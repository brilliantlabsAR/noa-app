// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'aec_bridge_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Phone AEC preference + Halo mic session flag.
///
/// - **Phone / glassless:** [AecMode.builtin] enables OS AEC on capture
///   (`record` echoCancel + voiceCommunication / voiceChat).
/// - **Halo:** firmware AEC on-device; Dart does not process near/far-end PCM.

@ProviderFor(AecBridgeService)
final aecBridgeServiceProvider = AecBridgeServiceProvider._();

/// Phone AEC preference + Halo mic session flag.
///
/// - **Phone / glassless:** [AecMode.builtin] enables OS AEC on capture
///   (`record` echoCancel + voiceCommunication / voiceChat).
/// - **Halo:** firmware AEC on-device; Dart does not process near/far-end PCM.
final class AecBridgeServiceProvider
    extends $NotifierProvider<AecBridgeService, AecMode> {
  /// Phone AEC preference + Halo mic session flag.
  ///
  /// - **Phone / glassless:** [AecMode.builtin] enables OS AEC on capture
  ///   (`record` echoCancel + voiceCommunication / voiceChat).
  /// - **Halo:** firmware AEC on-device; Dart does not process near/far-end PCM.
  AecBridgeServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'aecBridgeServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$aecBridgeServiceHash();

  @$internal
  @override
  AecBridgeService create() => AecBridgeService();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AecMode value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AecMode>(value),
    );
  }
}

String _$aecBridgeServiceHash() => r'73ec87428e2b837897f2268a3b608f89499315d8';

/// Phone AEC preference + Halo mic session flag.
///
/// - **Phone / glassless:** [AecMode.builtin] enables OS AEC on capture
///   (`record` echoCancel + voiceCommunication / voiceChat).
/// - **Halo:** firmware AEC on-device; Dart does not process near/far-end PCM.

abstract class _$AecBridgeService extends $Notifier<AecMode> {
  AecMode build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AecMode, AecMode>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AecMode, AecMode>,
              AecMode,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
