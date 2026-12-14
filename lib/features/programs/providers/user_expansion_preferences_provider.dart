import 'dart:convert';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'user_expansion_preferences_provider.freezed.dart';
part 'user_expansion_preferences_provider.g.dart';

final _log = Logger('UserExpansionPreferencesProvider');

/// User expansion data for a specific category
@freezed
sealed class UserExpansionData with _$UserExpansionData {
  const factory UserExpansionData({
    @Default(false) bool isExpanded,
    @Default(0) int usageCount,
    DateTime? lastUsed,
    DateTime? lastToggled,
    @Default(false) bool isUserPreference,
    @Default(false) bool isPinned,
    Map<String, dynamic>? metadata,
  }) = _UserExpansionData;

  factory UserExpansionData.fromJson(Map<String, dynamic> json) =>
      _$UserExpansionDataFromJson(json);

  const UserExpansionData._();

  @override
  Map<String, dynamic> toJson() =>
      _$UserExpansionDataToJson(this as _UserExpansionData);
}

/// User expansion preferences model
@freezed
sealed class UserExpansionPreferences with _$UserExpansionPreferences {
  const factory UserExpansionPreferences({
    @Default(<String, UserExpansionData>{})
    Map<String, UserExpansionData> expansions,
    @Default(true) bool smartExpansionEnabled,
    @Default(5) int smartExpansionThreshold,
    @Default(24) int smartExpansionHours,
    DateTime? lastSync,
    @Default('1.0.0') String version,
  }) = _UserExpansionPreferences;

  factory UserExpansionPreferences.fromJson(Map<String, dynamic> json) =>
      _$UserExpansionPreferencesFromJson(json);

  const UserExpansionPreferences._();

  @override
  Map<String, dynamic> toJson() =>
      _$UserExpansionPreferencesToJson(this as _UserExpansionPreferences);

  /// Create default preferences
  factory UserExpansionPreferences.defaultPrefs() {
    return const UserExpansionPreferences();
  }

  /// Check if smart expansion is enabled for a category
  bool shouldSuggestExpansion(UserExpansionData data) {
    if (!smartExpansionEnabled) return false;
    if (data.isPinned) return true;
    if (data.usageCount >= smartExpansionThreshold) return true;

    if (data.lastUsed != null) {
      final hoursSinceLastUse = DateTime.now()
          .difference(data.lastUsed!)
          .inHours;
      return hoursSinceLastUse < smartExpansionHours && data.usageCount >= 2;
    }

    return false;
  }

  /// Get expansion data for a specific category key
  UserExpansionData? getExpansionData(String categoryKey) {
    return expansions[categoryKey];
  }

  /// Get all categories that should be suggested for expansion
  List<String> getSmartSuggestions() {
    return expansions.entries
        .where((entry) => shouldSuggestExpansion(entry.value))
        .map((entry) => entry.key)
        .toList();
  }

  /// Update expansion data for a category
  UserExpansionPreferences updateExpansion(
    String categoryKey,
    UserExpansionData data,
  ) {
    return copyWith(
      expansions: {...expansions, categoryKey: data},
      lastSync: DateTime.now(),
    );
  }

  /// Remove expansion data for a category
  UserExpansionPreferences removeExpansion(String categoryKey) {
    final updated = Map<String, UserExpansionData>.from(expansions);
    updated.remove(categoryKey);
    return copyWith(expansions: updated, lastSync: DateTime.now());
  }

  /// Bulk update multiple expansions
  UserExpansionPreferences updateExpansions(
    Map<String, UserExpansionData> updates,
  ) {
    return copyWith(
      expansions: {...expansions, ...updates},
      lastSync: DateTime.now(),
    );
  }

  /// Clear all expansion data
  UserExpansionPreferences clearExpansions() {
    return copyWith(
      expansions: <String, UserExpansionData>{},
      lastSync: DateTime.now(),
    );
  }

  /// Update smart expansion settings
  UserExpansionPreferences updateSmartSettings({
    bool? enabled,
    int? threshold,
    int? hours,
  }) {
    return copyWith(
      smartExpansionEnabled: enabled ?? smartExpansionEnabled,
      smartExpansionThreshold: threshold ?? smartExpansionThreshold,
      smartExpansionHours: hours ?? smartExpansionHours,
      lastSync: DateTime.now(),
    );
  }
}

/// User expansion preferences provider with localStorage persistence
@Riverpod(keepAlive: true)
class UserExpansionPreferencesNotifier
    extends _$UserExpansionPreferencesNotifier {
  static const String _storageKey = StorageKeys.userExpansionPreferences;
  static const String _legacyKey =
      StorageKeys.expansionPreferencesLegacy; // For migration

  @override
  Future<UserExpansionPreferences> build() async {
    return await _loadFromStorage();
  }

  /// Load preferences from localStorage
  Future<UserExpansionPreferences> _loadFromStorage() async {
    try {
      final prefs = UserPrefs();

      // Try to load from new storage format first
      final jsonString = prefs.prefs.getString(_storageKey);
      if (jsonString != null && jsonString.isNotEmpty) {
        final Map<String, dynamic> json = jsonDecode(jsonString);
        return UserExpansionPreferences.fromJson(json);
      }

      // Check for legacy format and migrate
      final legacyString = prefs.prefs.getString(_legacyKey);
      if (legacyString != null && legacyString.isNotEmpty) {
        final legacyData = _migrateLegacyFormat(legacyString);
        await _saveToStorage(legacyData);
        // Clean up legacy key
        await prefs.prefs.delete(_legacyKey);
        return legacyData;
      }

      // Return default preferences
      return UserExpansionPreferences.defaultPrefs();
    } catch (e) {
      _log.warning('Failed to load expansion preferences, using defaults: $e');
      return UserExpansionPreferences.defaultPrefs();
    }
  }

  /// Save preferences to localStorage
  Future<void> _saveToStorage(UserExpansionPreferences preferences) async {
    try {
      final prefs = UserPrefs();
      final jsonString = jsonEncode(preferences.toJson());
      await prefs.prefs.setString(_storageKey, jsonString);
    } catch (e) {
      _log.warning('Failed to save expansion preferences: $e');
    }
  }

  /// Migrate legacy storage format
  UserExpansionPreferences _migrateLegacyFormat(String legacyData) {
    try {
      final Map<String, dynamic> legacyJson = jsonDecode(legacyData);
      final expansions = <String, UserExpansionData>{};

      // Convert legacy format to new format
      for (final entry in legacyJson.entries) {
        if (entry.value is Map<String, dynamic>) {
          final legacyItem = entry.value as Map<String, dynamic>;
          expansions[entry.key] = UserExpansionData(
            isExpanded: legacyItem['expanded'] as bool? ?? false,
            usageCount: legacyItem['usageCount'] as int? ?? 0,
            lastUsed: legacyItem['lastUsed'] != null
                ? DateTime.tryParse(legacyItem['lastUsed'] as String)
                : null,
            lastToggled: legacyItem['lastToggled'] != null
                ? DateTime.tryParse(legacyItem['lastToggled'] as String)
                : null,
            isUserPreference: legacyItem['isUserPreference'] as bool? ?? false,
            isPinned: legacyItem['pinned'] as bool? ?? false,
          );
        }
      }

      return UserExpansionPreferences(
        expansions: expansions,
        version: '1.0.0',
        lastSync: DateTime.now(),
      );
    } catch (e) {
      _log.warning('Failed to migrate legacy expansion preferences: $e');
      return UserExpansionPreferences.defaultPrefs();
    }
  }

  /// Update expansion data for a category
  Future<void> updateExpansion(
    String categoryKey,
    UserExpansionData data,
  ) async {
    final current = await future;
    final updated = current.updateExpansion(categoryKey, data);
    state = AsyncData(updated);
    await _saveToStorage(updated);
  }

  /// Remove expansion data for a category
  Future<void> removeExpansion(String categoryKey) async {
    final current = await future;
    final updated = current.removeExpansion(categoryKey);
    state = AsyncData(updated);
    await _saveToStorage(updated);
  }

  /// Bulk update multiple expansions
  Future<void> updateExpansions(Map<String, UserExpansionData> updates) async {
    final current = await future;
    final updated = current.updateExpansions(updates);
    state = AsyncData(updated);
    await _saveToStorage(updated);
  }

  /// Clear all expansion data
  Future<void> clear() async {
    final current = await future;
    final updated = current.clearExpansions();
    state = AsyncData(updated);
    await _saveToStorage(updated);
  }

  /// Update smart expansion settings
  Future<void> updateSmartSettings({
    bool? enabled,
    int? threshold,
    int? hours,
  }) async {
    final current = await future;
    final updated = current.updateSmartSettings(
      enabled: enabled,
      threshold: threshold,
      hours: hours,
    );
    state = AsyncData(updated);
    await _saveToStorage(updated);
  }

  /// Toggle smart expansion globally
  Future<void> toggleSmartExpansion() async {
    final current = await future;
    final updated = current.updateSmartSettings(
      enabled: !current.smartExpansionEnabled,
    );
    state = AsyncData(updated);
    await _saveToStorage(updated);
  }

  /// Reset to default preferences
  Future<void> resetToDefaults() async {
    final defaults = UserExpansionPreferences.defaultPrefs();
    state = AsyncData(defaults);
    await _saveToStorage(defaults);
  }

  /// Export preferences as JSON string
  Future<String> exportPreferences() async {
    final current = await future;
    return jsonEncode(current.toJson());
  }

  /// Import preferences from JSON string
  Future<void> importPreferences(String jsonString) async {
    try {
      final Map<String, dynamic> json = jsonDecode(jsonString);
      final imported = UserExpansionPreferences.fromJson(json);
      state = AsyncData(imported);
      await _saveToStorage(imported);
    } catch (e) {
      _log.warning('Failed to import expansion preferences: $e');
      throw Exception('Invalid preferences format');
    }
  }

  /// Get usage statistics
  Future<Map<String, dynamic>> getUsageStats() async {
    final current = await future;
    final totalCategories = current.expansions.length;
    final expandedCategories = current.expansions.values
        .where((data) => data.isExpanded)
        .length;
    final pinnedCategories = current.expansions.values
        .where((data) => data.isPinned)
        .length;
    final totalUsage = current.expansions.values
        .map((data) => data.usageCount)
        .fold<int>(0, (sum, count) => sum + count);

    return {
      'totalCategories': totalCategories,
      'expandedCategories': expandedCategories,
      'pinnedCategories': pinnedCategories,
      'totalUsage': totalUsage,
      'smartExpansionEnabled': current.smartExpansionEnabled,
      'smartSuggestions': current.getSmartSuggestions().length,
      'lastSync': current.lastSync?.toIso8601String(),
      'version': current.version,
    };
  }
}
