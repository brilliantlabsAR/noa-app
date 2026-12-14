// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'outcome_avatar_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Controls which avatar [InteractiveAvatarDisplay] shows during the
/// victory / defeat outcome screen.
///
/// false (default) = opponent avatar
/// true            = player avatar
///
/// Set to `true` by [EncounterOutcomeWidget] at the right moment
/// (_exitBadge when no NPC line, or _onNpcLineTypingComplete otherwise).
/// Reset to `false` in [EncounterOutcomeWidget.dispose].

@ProviderFor(OutcomeShowPlayer)
final outcomeShowPlayerProvider = OutcomeShowPlayerProvider._();

/// Controls which avatar [InteractiveAvatarDisplay] shows during the
/// victory / defeat outcome screen.
///
/// false (default) = opponent avatar
/// true            = player avatar
///
/// Set to `true` by [EncounterOutcomeWidget] at the right moment
/// (_exitBadge when no NPC line, or _onNpcLineTypingComplete otherwise).
/// Reset to `false` in [EncounterOutcomeWidget.dispose].
final class OutcomeShowPlayerProvider
    extends $NotifierProvider<OutcomeShowPlayer, bool> {
  /// Controls which avatar [InteractiveAvatarDisplay] shows during the
  /// victory / defeat outcome screen.
  ///
  /// false (default) = opponent avatar
  /// true            = player avatar
  ///
  /// Set to `true` by [EncounterOutcomeWidget] at the right moment
  /// (_exitBadge when no NPC line, or _onNpcLineTypingComplete otherwise).
  /// Reset to `false` in [EncounterOutcomeWidget.dispose].
  OutcomeShowPlayerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'outcomeShowPlayerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$outcomeShowPlayerHash();

  @$internal
  @override
  OutcomeShowPlayer create() => OutcomeShowPlayer();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$outcomeShowPlayerHash() => r'2eef098e91e439ceb1174897c43bc9c646533465';

/// Controls which avatar [InteractiveAvatarDisplay] shows during the
/// victory / defeat outcome screen.
///
/// false (default) = opponent avatar
/// true            = player avatar
///
/// Set to `true` by [EncounterOutcomeWidget] at the right moment
/// (_exitBadge when no NPC line, or _onNpcLineTypingComplete otherwise).
/// Reset to `false` in [EncounterOutcomeWidget.dispose].

abstract class _$OutcomeShowPlayer extends $Notifier<bool> {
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
