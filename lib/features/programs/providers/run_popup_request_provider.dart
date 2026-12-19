import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A request from outside the Mini Apps page (the chat's run chip) to show a
/// program's run popup there. The page opens it and clears the request.
class RunPopupRequestNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void request(String programId) {
    state = programId;
  }

  void clear() {
    state = null;
  }
}

final runPopupRequestProvider =
    NotifierProvider<RunPopupRequestNotifier, String?>(
      RunPopupRequestNotifier.new,
    );
