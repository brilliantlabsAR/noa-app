import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Single source of truth for the Programs/Library search query.
///
/// The bottom persistent input owns the UX; pages (Library/Store) react to it.
class LibrarySearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String query) {
    state = query;
  }

  void clear() {
    state = '';
  }
}

final librarySearchQueryProvider =
    NotifierProvider<LibrarySearchQueryNotifier, String>(
      LibrarySearchQueryNotifier.new,
    );

/// True while the Create New App modal bottom sheet is open.
/// The search input hides itself while this is true.
class LibraryCreatingProgramNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setCreating(bool value) => state = value;
}

final libraryCreatingProgramProvider =
    NotifierProvider<LibraryCreatingProgramNotifier, bool>(
      LibraryCreatingProgramNotifier.new,
    );
