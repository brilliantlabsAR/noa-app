import 'package:flutter_riverpod/flutter_riverpod.dart';

class ExecutionCancelledNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void cancel() => state = true;
  void reset() => state = false;
}

final executionCancelledProvider =
    NotifierProvider<ExecutionCancelledNotifier, bool>(
      ExecutionCancelledNotifier.new,
    );
