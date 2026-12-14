import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/ai_models/models/on_device_model_issue.dart';
import 'package:noa/features/ai_models/models/vas_model_display_info.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';

export 'package:noa/features/ai_models/models/on_device_model_issue.dart';

/// `true` when a model this voice tier uses is in [ModelPhase.error] (the
/// same list the banner shows: a model the tier does not use, such as
/// Whisper in cloud voice, is not an issue).
final hasOnDeviceModelIssuesProvider = Provider<bool>((ref) {
  return ref.watch(onDeviceModelIssuesProvider).isNotEmpty;
});

/// Models currently in error, with user-facing copy and raw SDK text.
final onDeviceModelIssuesProvider = Provider<List<OnDeviceModelIssue>>((ref) {
  final registry = ref.watch(modelRegistryProvider);
  final issues = <OnDeviceModelIssue>[];

  for (final info in vasModelDisplayInfosForTier()) {
    final status = registry[info.id]!;
    if (!status.hasError) {
      continue;
    }
    issues.add(
      classifyOnDeviceModelIssue(
        id: info.id,
        label: info.label,
        raw: status.errorMessage,
      ),
    );
  }

  return issues;
});
