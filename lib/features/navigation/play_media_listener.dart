import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noa/features/programs/providers/run_popup_open_provider.dart';
import 'package:noa/core/router/router_config.dart' as app_router;
import 'package:noa/features/programs/providers/program_nodes_provider.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';
import 'package:noa/features/programs/simple/nodes/play_media_node.dart';
import 'package:noa/features/programs/simple/simple_execution_results_provider.dart';
import 'package:noa/features/programs/simple/utils/node_result_media.dart';
import 'package:logging/logging.dart';

final _log = Logger('PlayMediaListener');

/// True when the guided program editor is the active root route.
bool isGuidedProgramEditorActive() {
  final rootCtx = app_router.RouterConfig.rootNavigatorKey.currentContext;
  if (rootCtx == null) {
    return false;
  }
  final path = GoRouter.of(rootCtx).state.uri.path;
  return path.contains('/programs/');
}

/// Registers a [ref.listen] on [simpleExecutionResultsProvider] and
/// automatically shows a [PlayMediaNode.showMediaDialog] whenever a
/// `playMedia` node produces a new result.
///
/// Call from [SwipeTabsPage] (library/tools runs) and [GuidedProgramEditor]
/// (mini-app editor). The shell listener skips when the editor route is on top
/// so only one dialog is shown.

void listenForPlayMediaResults({
  required BuildContext context,
  required WidgetRef ref,
  required bool mounted,
  bool shellListener = false,
}) {
  ref.listen<Map<String, dynamic>>(simpleExecutionResultsProvider, (
    Map<String, dynamic>? previous,
    Map<String, dynamic> next,
  ) {
    if (!mounted) {
      return;
    }

    if (shellListener && isGuidedProgramEditorActive()) {
      return;
    }
    // The run popup already shows the output — no second dialog on top.
    if (shellListener && ref.read(runPopupOpenProvider) != null) {
      return;
    }

    for (final nodeId in next.keys) {
      final nextResult = next[nodeId];
      final prevResult = previous?[nodeId];
      if (nextResult == prevResult) {
        continue;
      }

      final node = ref.read(nodeByIdProvider(nodeId));
      if (node == null || nextResult is! Map) {
        continue;
      }
      // Show on Glasses with no Halo connected: show it on the phone.
      if (nextResult[NodeOutputKeys.shownOn] == NodeOutputKeys.shownOnPhone) {
        _showOnPhone(context, mounted, nodeId, nextResult);
        continue;
      }
      if (node.type != 'playMedia') {
        continue;
      }

      Map<String, dynamic> config = {};
      if (node.noaConfig != null && node.noaConfig!.isNotEmpty) {
        try {
          config = jsonDecode(node.noaConfig!) as Map<String, dynamic>;
        } catch (e) {
          _log.warning('error decoding noaConfig: $e');
        }
      }

      final Uint8List? imageBytes = _extractImageBytes(nextResult, config);
      final Uint8List? audioBytes = _extractAudioBytes(nextResult);
      final String? textContent = _extractText(nextResult, config, next, ref);

      final safeText = (imageBytes != null) ? null : textContent;
      if (imageBytes == null && audioBytes == null && safeText == null) {
        continue;
      }

      final dedupeKey =
          '$nodeId-${imageBytes?.lengthInBytes ?? 0}-'
          '${audioBytes?.lengthInBytes ?? 0}-'
          '${safeText?.hashCode ?? 0}';

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        PlayMediaNode.showMediaDialog(
          context: context,
          imageBytes: imageBytes,
          audioBytes: audioBytes,
          textContent: safeText,
          config: config,
          dedupeKey: dedupeKey,
        );
      });
    }
  });
}

void _showOnPhone(
  BuildContext context,
  bool mounted,
  String nodeId,
  Map<dynamic, dynamic> result,
) {
  final image = result[NodeOutputKeys.shownImage];
  final imageBytes = image is Uint8List ? image : null;
  final text = result['text']?.toString().trim() ?? '';
  final safeText = imageBytes == null && text.isNotEmpty ? text : null;
  if (imageBytes == null && safeText == null) {
    return;
  }
  final dedupeKey =
      '$nodeId-phone-${imageBytes?.lengthInBytes ?? 0}-'
      '${safeText?.hashCode ?? 0}';
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) {
      return;
    }
    PlayMediaNode.showMediaDialog(
      context: context,
      imageBytes: imageBytes,
      textContent: safeText,
      dedupeKey: dedupeKey,
    );
  });
}

Uint8List? _extractImageBytes(
  Map<dynamic, dynamic> result,
  Map<String, dynamic> config,
) {
  final hasImageSlot = (config['imageInputPath']?.toString() ?? '')
      .trim()
      .isNotEmpty;
  if (!hasImageSlot) {
    return null;
  }
  return NodeResultMedia.extractImageBytes(result);
}

Uint8List? _extractAudioBytes(Map<dynamic, dynamic> result) {
  return NodeResultMedia.extractAudioBytes(result);
}

String? _extractText(
  Map<dynamic, dynamic> result,
  Map<String, dynamic> config,
  Map<String, dynamic> allResults,
  WidgetRef ref,
) {
  final tpl = config['textInputPath']?.toString() ?? '';
  if (!tpl.contains('{{')) {
    final execText = NodeResultMedia.extractPlayMediaDisplayText(result);
    if (execText != null && !execText.startsWith('__')) {
      return execText;
    }
  }

  final Map<String, dynamic> labelCtx = {};
  for (final entry in allResults.entries) {
    final n = ref.read(nodeByIdProvider(entry.key));
    if (n != null) {
      final label = n.label ?? entry.key;
      labelCtx[label] = entry.value;
      if (n.noaConfig != null && n.noaConfig!.isNotEmpty) {
        try {
          final cfg = jsonDecode(n.noaConfig!) as Map<String, dynamic>;
          final saveAs = cfg['saveAs']?.toString();
          if (saveAs != null && saveAs.isNotEmpty) {
            labelCtx[saveAs] = entry.value;
          }
        } catch (_) {}
      }
    }
  }

  dynamic resolvedValue;
  final match = RegExp(r'^\{\{([^}]+)\}\}$').firstMatch(tpl.trim());
  if (match != null) {
    final parts = match.group(1)!.trim().split('.');
    dynamic cur = labelCtx;
    for (final p in parts) {
      if (cur is Map) {
        cur = cur[p];
      } else {
        cur = null;
        break;
      }
    }
    resolvedValue = cur;
  } else {
    resolvedValue = tpl.replaceAllMapped(RegExp(r'\{\{([^}]+)\}\}'), (m) {
      final parts = m.group(1)!.trim().split('.');
      dynamic cur = labelCtx;
      for (final p in parts) {
        if (cur is Map) {
          cur = cur[p];
        } else {
          cur = null;
          break;
        }
      }
      return NodeResultMedia.extractDisplayText(cur);
    });
  }

  final text = NodeResultMedia.extractDisplayText(resolvedValue);
  if (text.isNotEmpty) {
    return text;
  }
  if (resolvedValue is String &&
      resolvedValue.isNotEmpty &&
      resolvedValue != tpl &&
      !resolvedValue.trim().startsWith('{')) {
    return resolvedValue;
  }
  return null;
}
