/// Normalizes legacy snake_case program config keys/values to camelCase.
///
/// Applied on ingest (API, VibeCode, persisted graphs) so runtime code uses
/// one canonical shape. See matching rules in noaapi `config_migrate.py`.
abstract final class ProgramConfigMigrate {
  ProgramConfigMigrate._();

  /// Legacy field name → canonical camelCase field name.
  /// Empty since Narrative AI was removed — kept as the hook for the next
  /// legacy field-key rename.
  static const Map<String, String> legacyFieldKeys = <String, String>{};

  /// Legacy stored **config values** → canonical camelCase (not node types).
  ///
  /// Applied when loading old saved programs so field enums and `{{…}}`
  /// templates match current schemas. Flow-control **node types** are dropped
  /// separately via [RemovedProgramNodeTypes] — do not add them here.
  ///
  /// Note: `wait_for_tap` → `waitForTap` is an IMU **action**, not the removed
  /// `waitFor` node type.
  static const Map<String, String> legacyValues = {
    // Device control — display / camera / IMU field values
    'show_text': 'showText',
    'show_rich_text': 'showRichText',
    'auto_expose': 'autoExpose',
    'get_raw': 'getRaw',
    'get_direction': 'getDirection',
    'wait_for_tap': 'waitForTap', // IMU action
    'device_tap': 'tap',
    'device_double_tap': 'doubleTap',
    'double_tap': 'doubleTap',
    // saveAs / output keys for supported nodes
    'noa_result': 'noaResult',
    'display_result': 'displayResult',
    'edited_image': 'editedImage',
    'imu_data': 'imuData',
    'status_code': 'statusCode',
    'saved_path': 'savedPath',
    'api_response': 'apiResponse',
    'openclaw_result': 'openclawResult',
    'save_file': 'saveFile',
    'file_info': 'fileInfo',
    'ai_text': 'aiText',
    'ai_tool_result': 'aiToolResult',
    'translated_text': 'translatedText',
    'agent_response': 'agentResponse',
  };

  static Map<String, dynamic> migrateConfig(Map<String, dynamic> config) {
    final out = <String, dynamic>{};
    for (final entry in config.entries) {
      final canonicalKey = legacyFieldKeys[entry.key] ?? entry.key;
      if (out.containsKey(canonicalKey)) {
        continue;
      }
      out[canonicalKey] = _migrateValue(entry.value);
    }
    return out;
  }

  static dynamic _migrateValue(dynamic value) {
    if (value is String) {
      return migrateTemplateString(value);
    }
    if (value is Map) {
      return migrateConfig(Map<String, dynamic>.from(value));
    }
    if (value is List) {
      return value.map(_migrateValue).toList();
    }
    return value;
  }

  /// Rewrites legacy tokens inside plain strings and `{{…}}` templates.
  static String migrateTemplateString(String value) {
    final direct = legacyValues[value];
    if (direct != null) {
      return direct;
    }

    var result = value;
    for (final entry in legacyValues.entries) {
      if (entry.key.contains('_') || entry.key == 'noaResult') {
        result = result.replaceAll('{{${entry.key}}}', '{{${entry.value}}}');
        result = result.replaceAll('.${entry.key}}}', '.${entry.value}}}');
        result = result.replaceAll('.${entry.key}.', '.${entry.value}.');
      }
    }
    result = result.replaceAll('.output}}}', '.noaResult}}}');
    result = result.replaceAll('.output}.', '.noaResult}.');
    return result;
  }
}
