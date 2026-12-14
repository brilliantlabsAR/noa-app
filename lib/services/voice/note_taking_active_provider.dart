import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

final _log = Logger('NoteTakingActive');

/// Notifier tracking whether an owner-verified note-taking session is actively recording.
class NoteTakingActiveNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setActive(bool active) {
    state = active;
  }

  @override
  set state(bool value) {
    if (value != state) {
      // Every start/end of a capture is logged with its caller, so a capture
      // that "stopped on its own" always shows what ended it (tester 10-07:
      // a 46-min capture ended with no log line).
      final caller = StackTrace.current
          .toString()
          .split('\n')
          .skip(1)
          .take(5)
          .join(' | ');
      _log.info(
        '[NOTE] Capture ${value ? 'STARTED' : 'ENDED'} — caller: $caller',
      );
    }
    super.state = value;
  }
}

/// Indicates whether an owner-verified note-taking session is actively recording.
final isNoteTakingActiveProvider =
    NotifierProvider<NoteTakingActiveNotifier, bool>(
      NoteTakingActiveNotifier.new,
    );
