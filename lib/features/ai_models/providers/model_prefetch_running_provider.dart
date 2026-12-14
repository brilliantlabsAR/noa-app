import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'model_prefetch_running_provider.g.dart';

/// Drives UI rebuilds when the prefetch loop starts or stops.
@Riverpod(keepAlive: true)
class ModelPrefetchRunning extends _$ModelPrefetchRunning {
  @override
  bool build() => false;

  void setRunning(bool running) {
    state = running;
  }
}
