import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/node_enums.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';

final _log = Logger('SimpleFilePicker');

final simpleFilePickerProvider = Provider<SimpleFilePicker>((ref) {
  return SimpleFilePicker();
});

/// Local executor for [NodeTypeIds.pickFile] nodes.
///
/// Opens the phone's own picker on every run (system photo picker for
/// images, Files for .txt / .md). The OS hands over only the chosen file, so
/// no photo-library or storage permission is asked for. The file stays on
/// the phone; its bytes or text only pass to the next steps of this run.
class SimpleFilePicker {
  /// A picked photo is scaled and saved as JPEG, so it fits the cloud step's
  /// upload limit (well under 1 MB) without the user doing anything.
  static const int _maxImageSide = 1600;
  static const int _imageQuality = 85;

  static const XTypeGroup _textFiles = XTypeGroup(
    label: 'Text',
    extensions: ['txt', 'md'],
    mimeTypes: ['text/plain', 'text/markdown'],
    uniformTypeIdentifiers: [
      'public.plain-text',
      'net.daringfireball.markdown',
    ],
  );

  Future<Map<String, dynamic>> executePickFile(SimpleNode node) async {
    if (node.type != NodeTypeIds.pickFile) {
      throw Exception('SimpleFilePicker only supports pickFile nodes');
    }
    // A run started from Halo while the phone is locked has no screen for
    // the picker to show on.
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      throw Exception('Open Noa on your phone to pick a file');
    }

    final kind =
        node.config['fileKind']?.toString() ?? PickFileKind.image.value;
    if (kind == PickFileKind.text.value) {
      return _pickText();
    }
    return _pickImage();
  }

  Future<Map<String, dynamic>> _pickImage() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: _maxImageSide.toDouble(),
      maxHeight: _maxImageSide.toDouble(),
      imageQuality: _imageQuality,
      requestFullMetadata: false,
    );
    if (file == null) {
      throw Exception('No file picked');
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw Exception('The picked image is empty');
    }
    _log.info('Picked image "${file.name}" (${bytes.length} bytes)');
    return {
      NodeOutputKeys.imageBytes: bytes,
      NodeOutputKeys.fileName: file.name,
    };
  }

  Future<Map<String, dynamic>> _pickText() async {
    final file = await openFile(acceptedTypeGroups: const [_textFiles]);
    if (file == null) {
      throw Exception('No file picked');
    }
    final bytes = await file.readAsBytes();
    final text = utf8.decode(bytes, allowMalformed: true);
    _log.info('Picked text file "${file.name}" (${text.length} chars)');
    return {NodeOutputKeys.fileText: text, NodeOutputKeys.fileName: file.name};
  }
}
