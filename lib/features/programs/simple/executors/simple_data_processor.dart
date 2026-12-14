import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/utils/node_result_media.dart';
import 'package:noa/features/programs/simple/utils/save_file_name.dart';
import 'package:noa/features/programs/simple/utils/share_bytes_to_phone.dart';
import 'package:share_plus/share_plus.dart';

final _log = Logger('SimpleDataProcessor');

final simpleDataProcessorProvider = Provider<SimpleDataProcessor>((ref) {
  return SimpleDataProcessor(ref);
});

/// Local executor for [saveFile] nodes.
///
/// Opens the system share sheet (same UX as View Media → Save to phone) so the
/// user picks destination and can rename. Does not hide files in app sandbox.
class SimpleDataProcessor {
  SimpleDataProcessor(this.ref);

  final Ref ref;

  Future<Map<String, dynamic>> executeSaveFile(
    SimpleNode node,
    Map<String, dynamic> context,
  ) async {
    if (node.type != NodeTypeIds.saveFile) {
      throw Exception('SimpleDataProcessor only supports saveFile nodes');
    }
    return _saveFile(node.config, context);
  }

  Future<Map<String, dynamic>> _saveFile(
    Map<String, dynamic> config,
    Map<String, dynamic> context,
  ) async {
    final inputRaw = config['inputPath'];
    final rawFileName = config['fileName']?.toString() ?? 'output';
    final format = config['format']?.toString() ?? 'bytes';

    // Templates may already be type-preserved (Map / Uint8List) by the
    // executor — do not stringify those before lookup.
    final dynamic inputData;
    if (inputRaw is String) {
      inputData = _slotData(inputRaw, context);
    } else {
      inputData = inputRaw;
    }
    if (inputData == null) {
      throw Exception(
        'No input data found for saveFile at path: ${inputRaw ?? '<empty>'}',
      );
    }

    Uint8List? bytes;
    if (inputData is Uint8List) {
      bytes = inputData;
    } else if (inputData is List<int>) {
      bytes = Uint8List.fromList(inputData);
    } else if (inputData is String) {
      bytes = Uint8List.fromList(utf8.encode(inputData));
    } else if (inputData is Map) {
      // Prefer explicit binary payloads; otherwise persist display text
      // (e.g. STT {{transcript}} → {status, text}).
      bytes =
          NodeResultMedia.extractImageBytes(inputData) ??
          NodeResultMedia.extractAudioBytes(inputData);
      if (bytes == null || bytes.isEmpty) {
        final text = NodeResultMedia.extractDisplayText(inputData).trim();
        if (text.isNotEmpty) {
          bytes = Uint8List.fromList(utf8.encode(text));
        }
      }
    }

    if (bytes == null || bytes.isEmpty) {
      throw Exception('saveFile input is not binary or text data');
    }

    final fileName = SaveFileName.withExtension(
      name: rawFileName,
      format: format,
      bytes: bytes,
    );
    final mime =
        SaveFileName.mimeForFormat(format) ??
        SaveFileName.mimeForExtension(fileName);

    _log.info(
      'Sharing file "$fileName" (${bytes.length} bytes) via system sheet',
    );

    final shareResult = await ShareBytesToPhone.share(
      bytes: bytes,
      fileName: fileName,
      mimeType: mime,
    );

    final shared =
        shareResult.status == ShareResultStatus.success ||
        shareResult.status == ShareResultStatus.dismissed;

    // Dismissed still often means the user saved via Files on iOS (status is
    // unreliable). Only treat unavailable as a hard miss.
    if (shareResult.status == ShareResultStatus.unavailable) {
      throw Exception('Share sheet unavailable — cannot save to phone');
    }

    return {
      'savedPath': fileName,
      'fileName': fileName,
      'directory': 'share',
      'size': bytes.length,
      'shared': shared,
      'shareStatus': shareResult.status.name,
    };
  }

  dynamic _slotData(String path, Map<String, dynamic> context) {
    if (path.isEmpty) {
      return null;
    }
    if (path.startsWith('{{') && path.endsWith('}}')) {
      final key = path.substring(2, path.length - 2).trim();
      return _lookupContext(key, context);
    }
    return _lookupContext(path, context);
  }

  dynamic _lookupContext(String key, Map<String, dynamic> context) {
    if (context.containsKey(key)) {
      return context[key];
    }
    final parts = key.split('.');
    dynamic current = context;
    for (final part in parts) {
      if (current is! Map || !current.containsKey(part)) {
        return null;
      }
      current = current[part];
    }
    return current;
  }
}
