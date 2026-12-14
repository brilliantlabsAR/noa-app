import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One-shot Store listing to open after landing on Tools (deeplink / auth resume).
final pendingStoreProgramIdProvider =
    NotifierProvider<PendingStoreProgramId, String?>(PendingStoreProgramId.new);

class PendingStoreProgramId extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String programId) {
    final trimmed = programId.trim();
    if (trimmed.isEmpty) {
      return;
    }
    state = trimmed;
  }

  void clear() => state = null;
}
