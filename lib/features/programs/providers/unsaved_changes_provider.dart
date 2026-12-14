import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'unsaved_changes_provider.freezed.dart';
part 'unsaved_changes_provider.g.dart';

final _log = Logger('UnsavedChangesProvider');

@freezed
sealed class UnsavedChangesState with _$UnsavedChangesState {
  const factory UnsavedChangesState({
    @Default(false) bool hasUnsavedChanges,
    DateTime? lastSaveTime,
    DateTime? lastModificationTime,
    String? programId,
  }) = _UnsavedChangesState;

  const UnsavedChangesState._();

  /// Check if there are unsaved changes for a specific program
  bool hasUnsavedChangesForProgram(String targetProgramId) {
    return programId == targetProgramId && hasUnsavedChanges;
  }

  /// Get time since last modification in seconds
  int? get secondsSinceLastModification {
    if (lastModificationTime == null) return null;
    return DateTime.now().difference(lastModificationTime!).inSeconds;
  }

  /// Get time since last save in seconds
  int? get secondsSinceLastSave {
    if (lastSaveTime == null) return null;
    return DateTime.now().difference(lastSaveTime!).inSeconds;
  }
}

@riverpod
class UnsavedChangesNotifier extends _$UnsavedChangesNotifier {
  @override
  UnsavedChangesState build() {
    return const UnsavedChangesState();
  }

  /// Mark the current program as having unsaved modifications
  void markAsModified(String programId) {
    final now = DateTime.now();
    _log.fine('Marking program $programId as modified at $now');

    state = state.copyWith(
      hasUnsavedChanges: true,
      lastModificationTime: now,
      programId: programId,
    );
  }

  /// Mark the current program as saved
  void markAsSaved(String programId) {
    final now = DateTime.now();
    _log.fine('Marking program $programId as saved at $now');

    state = state.copyWith(
      hasUnsavedChanges: false,
      lastSaveTime: now,
      programId: programId,
    );
  }

  /// Clear all unsaved changes state
  void clearUnsavedChanges() {
    _log.fine('Clearing all unsaved changes state');

    state = const UnsavedChangesState();
  }

  /// Check if a specific program has unsaved changes
  bool hasUnsavedChangesForProgram(String programId) {
    return state.hasUnsavedChangesForProgram(programId);
  }

  /// Switch to tracking a different program (useful for navigation)
  void switchToProgram(String programId) {
    _log.fine('Switching unsaved changes tracking to program $programId');

    // If switching to a different program, clear unsaved state
    if (state.programId != null && state.programId != programId) {
      state = state.copyWith(
        hasUnsavedChanges: false,
        programId: programId,
        lastModificationTime: null,
      );
    } else if (state.programId == null) {
      // First time setting a program
      state = state.copyWith(programId: programId);
    }
  }

  /// Get a human-readable status message
  String getStatusMessage() {
    if (!state.hasUnsavedChanges) {
      if (state.lastSaveTime != null) {
        final secondsAgo = state.secondsSinceLastSave ?? 0;
        if (secondsAgo < 60) {
          return 'Saved $secondsAgo seconds ago';
        } else {
          final minutesAgo = (secondsAgo / 60).round();
          return 'Saved $minutesAgo minutes ago';
        }
      }
      return 'All changes saved';
    }

    final secondsAgo = state.secondsSinceLastModification ?? 0;
    if (secondsAgo < 10) {
      return 'Unsaved changes';
    } else if (secondsAgo < 60) {
      return 'Unsaved changes ($secondsAgo seconds ago)';
    } else {
      final minutesAgo = (secondsAgo / 60).round();
      return 'Unsaved changes ($minutesAgo minutes ago)';
    }
  }
}
