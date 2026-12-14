import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';

/// Helpers for auto-wiring text slots from live HTTP / n8n JSON results.
abstract final class GraphAutoWireLiveResult {
  static const int maxLeafDepth = 4;

  static const Set<String> complexJsonNodeTypes = {
    NodeTypeIds.httpApi,
    NodeTypeIds.n8n,
    NodeTypeIds.openclaw,
    NodeTypeIds.webhookTrigger,
  };

  /// Common REST JSON scalar paths used before the first program run.
  static const List<String> commonScalarLeafPaths = [
    'body.message',
    'body.title',
    'body.text',
    'body.name',
    'body.description',
    'rawBody',
  ];

  static const Set<String> _nonDisplayRootKeys = {
    'statusCode',
    'status',
    'multipart',
    'headers',
  };

  static const Set<String> _binaryLeafKeys = {
    NodeOutputKeys.imageBytes,
    NodeOutputKeys.audioBytes,
  };

  /// Field names that usually hold the readable answer, best first.
  static const List<String> preferredTextKeys = [
    'text',
    'message',
    'title',
    'result',
    'answer',
    'summary',
    'content',
    'description',
    'name',
  ];

  /// Dot-path of the most readable text in [data]: the shallowest non-empty
  /// string under a [preferredTextKeys] name (in that order), else
  /// [firstScalarLeaf]. Avoids speaking `"ok"` or an id from an API reply.
  static String? bestTextLeaf(dynamic data) {
    final leaves = <({String path, String key, int depth})>[];
    void collect(dynamic node, String prefix, int depth) {
      if (depth > maxLeafDepth) {
        return;
      }
      if (node is Map) {
        for (final entry in node.entries) {
          final key = entry.key.toString();
          if (_binaryLeafKeys.contains(key)) {
            continue;
          }
          final path = prefix.isEmpty ? key : '$prefix.$key';
          final child = entry.value;
          if (child is String && child.trim().isNotEmpty) {
            leaves.add((path: path, key: key.toLowerCase(), depth: depth));
          } else if (child is Map || child is List) {
            collect(child, path, depth + 1);
          }
        }
      } else if (node is List && node.isNotEmpty) {
        collect(node.first, prefix.isEmpty ? '0' : '$prefix.0', depth + 1);
      }
    }

    collect(data, '', 0);
    for (final wanted in preferredTextKeys) {
      final matches = leaves.where((l) => l.key == wanted).toList()
        ..sort((a, b) => a.depth.compareTo(b.depth));
      if (matches.isNotEmpty) {
        return matches.first.path;
      }
    }
    return firstScalarLeaf(data);
  }

  /// First scalar dot-path inside [data] (e.g. `body.datetime`), skipping binaries.
  static String? firstScalarLeaf(
    dynamic data, {
    String prefix = '',
    int depth = 0,
  }) {
    if (depth > maxLeafDepth) {
      return null;
    }
    if (data is Map) {
      for (final entry in data.entries) {
        final key = entry.key.toString();
        if (_binaryLeafKeys.contains(key)) {
          continue;
        }
        if (prefix.isEmpty && _nonDisplayRootKeys.contains(key)) {
          continue;
        }
        final path = prefix.isEmpty ? key : '$prefix.$key';
        final child = entry.value;
        if (child is String && child.isNotEmpty) {
          return path;
        }
        if (child is num || child is bool) {
          return path;
        }
        if (child is Map || child is List) {
          final found = firstScalarLeaf(child, prefix: path, depth: depth + 1);
          if (found != null) {
            return found;
          }
        }
      }
    } else if (data is List && data.isNotEmpty) {
      final listPath = prefix.isEmpty ? '0' : '$prefix.0';
      final first = data.first;
      if (first is String && first.isNotEmpty) {
        return listPath;
      }
      if (first is num || first is bool) {
        return listPath;
      }
      if (first is Map || first is List) {
        return firstScalarLeaf(first, prefix: listPath, depth: depth + 1);
      }
    }
    return null;
  }

  /// Pre-run text template for HTTP / n8n / Openclaw when [saveAs] is set.
  static String? staticTextTemplate({
    required String nodeType,
    required String? saveAs,
  }) {
    if (saveAs == null || saveAs.isEmpty) {
      return null;
    }
    if (!complexJsonNodeTypes.contains(nodeType)) {
      return null;
    }
    return '{{$saveAs.${commonScalarLeafPaths.first}}}';
  }
}
