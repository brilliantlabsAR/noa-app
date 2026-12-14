import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Soft pale-red library card highlight after a failed run.
class LibraryRunError {
  const LibraryRunError({required this.programId, required this.message});

  final String programId;
  final String message;
}

class LibraryRunErrorNotifier extends Notifier<LibraryRunError?> {
  @override
  LibraryRunError? build() => null;

  void setError({required String programId, required String message}) {
    state = LibraryRunError(programId: programId, message: message);
  }

  void clear() {
    state = null;
  }

  /// Clear when the user taps this program or any other library mini-app.
  void clearOnInteraction(String programId) {
    if (state != null) {
      state = null;
    }
  }
}

final libraryRunErrorProvider =
    NotifierProvider<LibraryRunErrorNotifier, LibraryRunError?>(
      LibraryRunErrorNotifier.new,
    );
