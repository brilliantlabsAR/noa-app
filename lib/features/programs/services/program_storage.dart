import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:path_provider/path_provider.dart';

final _log = Logger('ProgramStorage');

class ProgramStorage {
  static const String _folder = 'programs_store';
  static const String _programsFile = 'programs.json';
  static const String _mappingFile = 'mapping.json';
  static const String _voiceFile = 'voice.json';

  /// Removes the on-disk program catalog (and co-located chat cache files).
  ///
  /// Called on logout so the next user never bootstraps from the previous
  /// account's `programs.json`.
  static Future<void> clearDiskCache() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}/$_folder');
      if (await dir.exists()) {
        await dir.delete(recursive: true);
        _log.info('ProgramStorage: cleared $_folder');
      }
    } catch (e, st) {
      _log.warning('ProgramStorage: failed to clear $_folder: $e', e, st);
    }
  }

  Future<Directory> _dir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/$_folder');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _file(String name) async {
    final dir = await _dir();
    return File('${dir.path}/$name');
  }

  Future<void> savePrograms(List<Program> programs) async {
    try {
      final f = await _file(_programsFile);
      final List<Map<String, dynamic>> jsonList = [];
      for (final p in programs) {
        try {
          final json = p.toJson();
          // Normalize color to ARGB int
          final rawColor = json['color'];
          if (rawColor == null) {
            json['color'] = 0xFF4eaef9;
          } else if (rawColor is String) {
            try {
              final s = rawColor.trim();
              if (s.startsWith('0x') || s.startsWith('0X')) {
                json['color'] = int.parse(s);
              } else if (s.startsWith('#')) {
                json['color'] = int.parse('0xFF${s.substring(1)}');
              } else {
                json['color'] = int.parse(s);
              }
            } catch (_) {
              json['color'] = 0xFF4eaef9;
            }
          } else if (rawColor is num) {
            json['color'] = rawColor.toInt();
          }

          // Ensure flnodesProject is populated (convert legacy if needed)
          if ((json['flnodesProject'] as Map<String, dynamic>? ?? {}).isEmpty) {
            final nodes = json['nodes'] as List? ?? [];
            final connections = json['connections'] as List? ?? [];
            if (nodes.isNotEmpty || connections.isNotEmpty) {
              json['flnodesProject'] = {
                'version': '1.0.0',
                'nodes': nodes,
                'connections': connections,
              };
            }
          }
          jsonList.add(json);
        } catch (e) {
          _log.warning(
            'ProgramStorage: skip during save (id=${p.id}, name=${p.name}): ${e.runtimeType}: $e',
          );
        }
      }
      await f.writeAsString(jsonEncode({'version': 2, 'programs': jsonList}));
      _log.fine('ProgramStorage: saved ${jsonList.length} programs');
    } catch (e) {
      _log.severe(
        'ProgramStorage: failed to save programs file: ${e.runtimeType}: $e',
      );
    }
  }

  Future<List<Program>> loadPrograms() async {
    try {
      final f = await _file(_programsFile);
      if (!await f.exists()) {
        return [];
      }
      final s = await f.readAsString();
      if (s.trim().isEmpty) {
        _log.warning('programs.json exists but is empty — returning []');
        return [];
      }
      final data = jsonDecode(s) as Map<String, dynamic>;
      final verRaw = data['version'];
      final version = verRaw is int ? verRaw : 2;
      final list = (data['programs'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();

      // Handle migration from v1 to v2 (legacy to FlNodes)
      if (version == 1) {
        return list.map((json) {
          final program = Program.fromJson(json);
          // Convert legacy nodes/connections to flnodesProject if needed
          if (program.flnodesProject.isEmpty && program.nodes.isNotEmpty) {
            return program.copyWith(
              flnodesProject: {
                'version': '1.0.0',
                'nodes': program.nodes.map((n) => n.toJson()).toList(),
                'connections': program.connections
                    .map((c) => c.toJson())
                    .toList(),
              },
            );
          }
          return program;
        }).toList();
      }

      final out = <Program>[];
      for (final j in list) {
        try {
          final rawColor = j['color'];
          if (rawColor == null) {
            j['color'] = 0xFF4eaef9;
          } else if (rawColor is String) {
            try {
              final s = rawColor.trim();
              if (s.startsWith('0x') || s.startsWith('0X')) {
                j['color'] = int.parse(s);
              } else if (s.startsWith('#')) {
                j['color'] = int.parse('0xFF${s.substring(1)}');
              } else {
                j['color'] = int.parse(s);
              }
            } catch (_) {
              j['color'] = 0xFF4eaef9;
            }
          } else if (rawColor is num) {
            j['color'] = rawColor.toInt();
          }
          out.add(Program.fromJson(j));
        } catch (e) {
          _log.warning(
            'ProgramStorage: skipping malformed program from disk: ${e.runtimeType}: $e | json=$j',
          );
        }
      }
      return out;
    } catch (e) {
      _log.warning('Failed to load programs: $e');
      return [];
    }
  }

  Future<void> saveMapping(TriggerMapping mapping) async {
    try {
      final f = await _file(_mappingFile);
      await f.writeAsString(
        jsonEncode({'version': 1, 'mapping': mapping.toJson()}),
      );
    } catch (e) {
      _log.warning('Failed to save mapping: $e');
    }
  }

  Future<TriggerMapping> loadMapping() async {
    try {
      final f = await _file(_mappingFile);
      if (!await f.exists()) {
        return const TriggerMapping();
      }
      final s = await f.readAsString();
      if (s.trim().isEmpty) {
        _log.warning('mapping.json exists but is empty — returning default');
        return const TriggerMapping();
      }
      final data = jsonDecode(s) as Map<String, dynamic>;
      return TriggerMapping.fromJson(
        (data['mapping'] as Map).cast<String, dynamic>(),
      );
    } catch (e) {
      _log.warning('Failed to load mapping: $e');
      return const TriggerMapping();
    }
  }

  Future<void> saveVoice(List<VoiceCommand> voices) async {
    try {
      final f = await _file(_voiceFile);
      await f.writeAsString(
        jsonEncode({
          'version': 1,
          'voices': voices.map((v) => v.toJson()).toList(),
        }),
      );
    } catch (e) {
      _log.warning('Failed to save voice commands: $e');
    }
  }

  Future<List<VoiceCommand>> loadVoice() async {
    try {
      final f = await _file(_voiceFile);
      if (!await f.exists()) {
        return [];
      }
      final s = await f.readAsString();
      if (s.trim().isEmpty) {
        _log.warning('voice.json exists but is empty — returning []');
        return [];
      }
      final data = jsonDecode(s) as Map<String, dynamic>;
      final list = (data['voices'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      return list.map(VoiceCommand.fromJson).toList();
    } catch (e) {
      _log.warning('Failed to load voice commands: $e');
      return [];
    }
  }
}
