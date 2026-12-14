import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/programs/providers/user_expansion_preferences_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'category_expansion_provider.freezed.dart';
part 'category_expansion_provider.g.dart';

final _log = Logger('CategoryExpansionProvider');

/// Expansion context types for different UI components
enum ExpansionContext {
  nodePanel('node_panel'),
  fieldSection('field_section'),
  programEditor('program_editor'),
  settingsPanel('settings_panel'),
  debugPanel('debug_panel');

  const ExpansionContext(this.key);
  final String key;
}

/// Expansion state data for a specific category/section
@freezed
sealed class CategoryExpansionData with _$CategoryExpansionData {
  const factory CategoryExpansionData({
    required String categoryId,
    required ExpansionContext context,
    @Default(false) bool isExpanded,
    @Default(0) int usageCount,
    DateTime? lastUsed,
    DateTime? lastToggled,
    @Default(false) bool isUserPreference,
    @Default(false) bool isPinned,
    Map<String, dynamic>? metadata,
  }) = _CategoryExpansionData;

  const CategoryExpansionData._();

  /// Check if this expansion should be suggested as smart default
  bool get shouldSuggestExpansion {
    if (isPinned) return true;
    if (usageCount >= 5) return true;
    if (lastUsed != null) {
      final hoursSinceLastUse = DateTime.now().difference(lastUsed!).inHours;
      return hoursSinceLastUse < 24 && usageCount >= 2;
    }
    return false;
  }

  /// Get the expansion priority for smart ordering
  int get expansionPriority {
    int priority = 0;
    if (isPinned) priority += 1000;
    priority += usageCount * 10;
    if (lastUsed != null) {
      final hoursSinceLastUse = DateTime.now().difference(lastUsed!).inHours;
      priority += (168 - hoursSinceLastUse).clamp(0, 168); // Week bonus
    }
    return priority;
  }

  /// Create a copy with updated usage tracking
  CategoryExpansionData withUsage() {
    return copyWith(usageCount: usageCount + 1, lastUsed: DateTime.now());
  }

  /// Create a copy with updated toggle tracking
  CategoryExpansionData withToggle(bool expanded) {
    return copyWith(
      isExpanded: expanded,
      lastToggled: DateTime.now(),
      isUserPreference: true,
    );
  }
}

/// Global state for category expansion management
@freezed
sealed class CategoryExpansionState with _$CategoryExpansionState {
  const factory CategoryExpansionState({
    @Default(<String, CategoryExpansionData>{})
    Map<String, CategoryExpansionData> expansions,
    @Default(false) bool isLoading,
    String? lastError,
    @Default(<String>[]) List<String> smartSuggestions,
    DateTime? lastSync,
  }) = _CategoryExpansionState;

  const CategoryExpansionState._();

  /// Get expansion data for a specific category and context
  CategoryExpansionData? getExpansion(
    String categoryId,
    ExpansionContext context,
  ) {
    final key = _makeKey(categoryId, context);
    return expansions[key];
  }

  /// Check if a category is expanded in a specific context
  bool isExpanded(String categoryId, ExpansionContext context) {
    final expansion = getExpansion(categoryId, context);
    return expansion?.isExpanded ?? false;
  }

  /// Get all expansions for a specific context
  List<CategoryExpansionData> getExpansionsForContext(
    ExpansionContext context,
  ) {
    return expansions.values.where((e) => e.context == context).toList()
      ..sort((a, b) => b.expansionPriority.compareTo(a.expansionPriority));
  }

  /// Get smart expansion suggestions for a context
  List<String> getSmartSuggestions(ExpansionContext context) {
    final contextExpansions = getExpansionsForContext(context);
    return contextExpansions
        .where((e) => e.shouldSuggestExpansion)
        .map((e) => e.categoryId)
        .toList();
  }

  /// Create a key for the expansion map
  static String _makeKey(String categoryId, ExpansionContext context) {
    return '${context.key}:$categoryId';
  }
}

/// Category expansion provider with smart expansion logic
@riverpod
class CategoryExpansionNotifier extends _$CategoryExpansionNotifier {
  @override
  CategoryExpansionState build() {
    // Initialize with default state and load user preferences
    _loadUserPreferences();
    return const CategoryExpansionState();
  }

  /// Load user preferences from persistent storage
  Future<void> _loadUserPreferences() async {
    try {
      state = state.copyWith(isLoading: true);

      final userPrefs = await ref.read(
        userExpansionPreferencesNotifierProvider.future,
      );
      final expansions = <String, CategoryExpansionData>{};

      // Convert user preferences to expansion data
      for (final entry in userPrefs.expansions.entries) {
        final parts = entry.key.split(':');
        if (parts.length == 2) {
          final contextKey = parts[0];
          final categoryId = parts[1];
          final context = ExpansionContext.values
              .where((c) => c.key == contextKey)
              .firstOrNull;

          if (context != null) {
            final key = CategoryExpansionState._makeKey(categoryId, context);
            expansions[key] = CategoryExpansionData(
              categoryId: categoryId,
              context: context,
              isExpanded: entry.value.isExpanded,
              usageCount: entry.value.usageCount,
              lastUsed: entry.value.lastUsed,
              lastToggled: entry.value.lastToggled,
              isUserPreference: entry.value.isUserPreference,
              isPinned: entry.value.isPinned,
              metadata: entry.value.metadata,
            );
          }
        }
      }

      state = state.copyWith(
        expansions: expansions,
        isLoading: false,
        lastError: null,
        lastSync: DateTime.now(),
      );
    } catch (e) {
      _log.warning('Failed to load user expansion preferences: $e');
      state = state.copyWith(isLoading: false, lastError: e.toString());
    }
  }

  /// Save current state to user preferences
  Future<void> _saveUserPreferences() async {
    try {
      final prefsMap = <String, UserExpansionData>{};

      for (final entry in state.expansions.entries) {
        final expansion = entry.value;
        prefsMap[entry.key] = UserExpansionData(
          isExpanded: expansion.isExpanded,
          usageCount: expansion.usageCount,
          lastUsed: expansion.lastUsed,
          lastToggled: expansion.lastToggled,
          isUserPreference: expansion.isUserPreference,
          isPinned: expansion.isPinned,
          metadata: expansion.metadata,
        );
      }

      await ref
          .read(userExpansionPreferencesNotifierProvider.notifier)
          .updateExpansions(prefsMap);
    } catch (e) {
      _log.warning('Failed to save expansion preferences: $e');
    }
  }

  /// Toggle expansion state for a category
  Future<void> toggle(String categoryId, ExpansionContext context) async {
    final key = CategoryExpansionState._makeKey(categoryId, context);
    final current = state.expansions[key];
    final isCurrentlyExpanded = current?.isExpanded ?? false;

    final updated =
        (current ??
                CategoryExpansionData(categoryId: categoryId, context: context))
            .withToggle(!isCurrentlyExpanded);

    state = state.copyWith(expansions: {...state.expansions, key: updated});

    await _saveUserPreferences();
  }

  /// Expand a specific category
  Future<void> expand(String categoryId, ExpansionContext context) async {
    if (state.isExpanded(categoryId, context)) return;
    await toggle(categoryId, context);
  }

  /// Collapse a specific category
  Future<void> collapse(String categoryId, ExpansionContext context) async {
    if (!state.isExpanded(categoryId, context)) return;
    await toggle(categoryId, context);
  }

  /// Expand all categories in a context
  Future<void> expandAll(ExpansionContext context) async {
    final updates = <String, CategoryExpansionData>{};

    // Get all known categories for this context
    final contextExpansions = state.getExpansionsForContext(context);
    for (final expansion in contextExpansions) {
      if (!expansion.isExpanded) {
        final key = CategoryExpansionState._makeKey(
          expansion.categoryId,
          context,
        );
        updates[key] = expansion.withToggle(true);
      }
    }

    if (updates.isNotEmpty) {
      state = state.copyWith(expansions: {...state.expansions, ...updates});
      await _saveUserPreferences();
    }
  }

  /// Collapse all categories in a context
  Future<void> collapseAll(ExpansionContext context) async {
    final updates = <String, CategoryExpansionData>{};

    // Get all known categories for this context
    final contextExpansions = state.getExpansionsForContext(context);
    for (final expansion in contextExpansions) {
      if (expansion.isExpanded) {
        final key = CategoryExpansionState._makeKey(
          expansion.categoryId,
          context,
        );
        updates[key] = expansion.withToggle(false);
      }
    }

    if (updates.isNotEmpty) {
      state = state.copyWith(expansions: {...state.expansions, ...updates});
      await _saveUserPreferences();
    }
  }

  /// Track usage of a category (for smart suggestions)
  Future<void> trackUsage(String categoryId, ExpansionContext context) async {
    final key = CategoryExpansionState._makeKey(categoryId, context);
    final current = state.expansions[key];

    final updated =
        (current ??
                CategoryExpansionData(categoryId: categoryId, context: context))
            .withUsage();

    state = state.copyWith(expansions: {...state.expansions, key: updated});

    await _saveUserPreferences();
  }

  /// Pin a category to always suggest expansion
  Future<void> pin(String categoryId, ExpansionContext context) async {
    final key = CategoryExpansionState._makeKey(categoryId, context);
    final current = state.expansions[key];

    final updated =
        (current ??
                CategoryExpansionData(categoryId: categoryId, context: context))
            .copyWith(isPinned: true, isUserPreference: true);

    state = state.copyWith(expansions: {...state.expansions, key: updated});

    await _saveUserPreferences();
  }

  /// Unpin a category
  Future<void> unpin(String categoryId, ExpansionContext context) async {
    final key = CategoryExpansionState._makeKey(categoryId, context);
    final current = state.expansions[key];

    if (current != null) {
      final updated = current.copyWith(isPinned: false);
      state = state.copyWith(expansions: {...state.expansions, key: updated});
      await _saveUserPreferences();
    }
  }

  /// Set default expansion state for a category type
  Future<void> setDefault(
    String categoryId,
    ExpansionContext context, {
    required bool defaultExpanded,
    Map<String, dynamic>? metadata,
  }) async {
    final key = CategoryExpansionState._makeKey(categoryId, context);
    final current = state.expansions[key];

    // Only apply default if user hasn't set a preference
    if (current == null || !current.isUserPreference) {
      final updated = CategoryExpansionData(
        categoryId: categoryId,
        context: context,
        isExpanded: defaultExpanded,
        usageCount: current?.usageCount ?? 0,
        lastUsed: current?.lastUsed,
        lastToggled: current?.lastToggled,
        isUserPreference: current?.isUserPreference ?? false,
        isPinned: current?.isPinned ?? false,
        metadata: metadata,
      );

      state = state.copyWith(expansions: {...state.expansions, key: updated});

      // Only save if this creates a meaningful preference
      if (current != null) {
        await _saveUserPreferences();
      }
    }
  }

  /// Apply smart expansion suggestions based on usage patterns
  Future<void> applySmartExpansion(ExpansionContext context) async {
    final suggestions = state.getSmartSuggestions(context);
    final updates = <String, CategoryExpansionData>{};

    for (final categoryId in suggestions) {
      final expansion = state.getExpansion(categoryId, context);
      if (expansion != null && !expansion.isExpanded) {
        final key = CategoryExpansionState._makeKey(categoryId, context);
        updates[key] = expansion.copyWith(isExpanded: true);
      }
    }

    if (updates.isNotEmpty) {
      state = state.copyWith(
        expansions: {...state.expansions, ...updates},
        smartSuggestions: suggestions,
      );
      await _saveUserPreferences();
    }
  }

  /// Reset all expansion preferences for a context
  Future<void> resetContext(ExpansionContext context) async {
    final toRemove = state.expansions.keys
        .where((key) => key.startsWith('${context.key}:'))
        .toList();

    final updated = Map<String, CategoryExpansionData>.from(state.expansions);
    for (final key in toRemove) {
      updated.remove(key);
    }

    state = state.copyWith(expansions: updated);
    await _saveUserPreferences();
  }

  /// Clear all expansion data
  Future<void> clearAll() async {
    state = const CategoryExpansionState();
    await ref.read(userExpansionPreferencesNotifierProvider.notifier).clear();
  }
}
