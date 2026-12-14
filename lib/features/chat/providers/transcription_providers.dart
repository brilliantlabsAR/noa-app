import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/models/transcription_log.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'transcription_providers.g.dart';

class TranscriptionUi {
  final String? selectedSessionId;
  final String selectedTab; // 'transcriptions' | 'normal' | 'programs'
  final bool userSelected; // has user explicitly chosen a session
  const TranscriptionUi({
    this.selectedSessionId,
    this.selectedTab = 'transcriptions',
    this.userSelected = false,
  });
  TranscriptionUi copyWith({
    String? selectedSessionId,
    String? selectedTab,
    bool? userSelected,
  }) => TranscriptionUi(
    selectedSessionId: selectedSessionId ?? this.selectedSessionId,
    selectedTab: selectedTab ?? this.selectedTab,
    userSelected: userSelected ?? this.userSelected,
  );
}

@Riverpod(keepAlive: true)
class TranscriptionUiState extends _$TranscriptionUiState {
  @override
  TranscriptionUi build() {
    // Initialize from prefs asynchronously
    Future.microtask(() async {
      final prefs = UserPrefs();
      final lastTab = await prefs.getChatLogsLastTab();
      final lastSession = await prefs.getChatLogsLastSession();
      final lastUserSel = await prefs.getChatLogsLastUserSelected();
      if (state.selectedTab != lastTab ||
          state.selectedSessionId != lastSession ||
          state.userSelected != lastUserSel) {
        state = state.copyWith(
          selectedTab: lastTab,
          selectedSessionId: lastSession,
          userSelected: lastUserSel,
        );
      }
    });
    return const TranscriptionUi();
  }

  void selectTab(String tab) {
    state = state.copyWith(selectedTab: tab);
    UserPrefs().setChatLogsLastTab(tab);
  }

  void selectSession(String? id, {bool userInitiated = true}) {
    // If the user explicitly cleared selection (id == null), remember that as a choice
    state = state.copyWith(selectedSessionId: id, userSelected: userInitiated);
    UserPrefs().setChatLogsLastSession(id);
    UserPrefs().setChatLogsLastUserSelected(userInitiated);
  }

  // Auto-select, but only if the user has not made a choice yet
  Future<void> autoSelectLatestIfNone(WidgetRef ref) async {
    if (state.userSelected && state.selectedSessionId != null) {
      return;
    }
    final ids = await ref.read(transcriptionIndexProvider.future);
    if (ids.isNotEmpty) {
      state = state.copyWith(selectedSessionId: ids.first, userSelected: false);
      UserPrefs().setChatLogsLastSession(ids.first);
    }
  }
}

@Riverpod(keepAlive: true)
class TranscriptionIndex extends _$TranscriptionIndex {
  @override
  Future<List<String>> build() async {
    final prefs = UserPrefs();
    return prefs.getLkSessionIds();
  }
}

@Riverpod()
class TranscriptionSession extends _$TranscriptionSession {
  @override
  Future<SessionLog?> build(String id) async {
    final prefs = UserPrefs();
    return prefs.getLkSession(id);
  }
}
