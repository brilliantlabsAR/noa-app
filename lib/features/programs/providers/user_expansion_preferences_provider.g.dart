// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'user_expansion_preferences_provider.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_UserExpansionData _$UserExpansionDataFromJson(Map<String, dynamic> json) =>
    _UserExpansionData(
      isExpanded: json['isExpanded'] as bool? ?? false,
      usageCount: (json['usageCount'] as num?)?.toInt() ?? 0,
      lastUsed: json['lastUsed'] == null
          ? null
          : DateTime.parse(json['lastUsed'] as String),
      lastToggled: json['lastToggled'] == null
          ? null
          : DateTime.parse(json['lastToggled'] as String),
      isUserPreference: json['isUserPreference'] as bool? ?? false,
      isPinned: json['isPinned'] as bool? ?? false,
      metadata: json['metadata'] as Map<String, dynamic>?,
    );

Map<String, dynamic> _$UserExpansionDataToJson(_UserExpansionData instance) =>
    <String, dynamic>{
      'isExpanded': instance.isExpanded,
      'usageCount': instance.usageCount,
      'lastUsed': instance.lastUsed?.toIso8601String(),
      'lastToggled': instance.lastToggled?.toIso8601String(),
      'isUserPreference': instance.isUserPreference,
      'isPinned': instance.isPinned,
      'metadata': instance.metadata,
    };

_UserExpansionPreferences _$UserExpansionPreferencesFromJson(
  Map<String, dynamic> json,
) => _UserExpansionPreferences(
  expansions:
      (json['expansions'] as Map<String, dynamic>?)?.map(
        (k, e) =>
            MapEntry(k, UserExpansionData.fromJson(e as Map<String, dynamic>)),
      ) ??
      const <String, UserExpansionData>{},
  smartExpansionEnabled: json['smartExpansionEnabled'] as bool? ?? true,
  smartExpansionThreshold:
      (json['smartExpansionThreshold'] as num?)?.toInt() ?? 5,
  smartExpansionHours: (json['smartExpansionHours'] as num?)?.toInt() ?? 24,
  lastSync: json['lastSync'] == null
      ? null
      : DateTime.parse(json['lastSync'] as String),
  version: json['version'] as String? ?? '1.0.0',
);

Map<String, dynamic> _$UserExpansionPreferencesToJson(
  _UserExpansionPreferences instance,
) => <String, dynamic>{
  'expansions': instance.expansions,
  'smartExpansionEnabled': instance.smartExpansionEnabled,
  'smartExpansionThreshold': instance.smartExpansionThreshold,
  'smartExpansionHours': instance.smartExpansionHours,
  'lastSync': instance.lastSync?.toIso8601String(),
  'version': instance.version,
};

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// User expansion preferences provider with localStorage persistence

@ProviderFor(UserExpansionPreferencesNotifier)
final userExpansionPreferencesNotifierProvider =
    UserExpansionPreferencesNotifierProvider._();

/// User expansion preferences provider with localStorage persistence
final class UserExpansionPreferencesNotifierProvider
    extends
        $AsyncNotifierProvider<
          UserExpansionPreferencesNotifier,
          UserExpansionPreferences
        > {
  /// User expansion preferences provider with localStorage persistence
  UserExpansionPreferencesNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'userExpansionPreferencesNotifierProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$userExpansionPreferencesNotifierHash();

  @$internal
  @override
  UserExpansionPreferencesNotifier create() =>
      UserExpansionPreferencesNotifier();
}

String _$userExpansionPreferencesNotifierHash() =>
    r'0d0c54ae5f0079f8d303242225ec51fb43ba079c';

/// User expansion preferences provider with localStorage persistence

abstract class _$UserExpansionPreferencesNotifier
    extends $AsyncNotifier<UserExpansionPreferences> {
  FutureOr<UserExpansionPreferences> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<
              AsyncValue<UserExpansionPreferences>,
              UserExpansionPreferences
            >;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                AsyncValue<UserExpansionPreferences>,
                UserExpansionPreferences
              >,
              AsyncValue<UserExpansionPreferences>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
