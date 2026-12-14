import 'dart:collection';

import 'package:noa/core/constants/node_config_classes.dart';
import 'package:noa/core/constants/node_field_keys.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/core/constants/node_config_values.dart';
import 'package:noa/core/utils/case_normalize.dart';
import 'package:noa/core/utils/program_config_migrate.dart';

/// Flutter program editor: canonical node types and field validation.
///
/// Authoritative vibe node types match backend `PROGRAM_NODE_TYPES` (camelCase).
/// [CaseNormalize] converts occasional snake_case / legacy enum names at ingest.
class ProgramConstants {
  // ── Operation normalization ─────────────────────────────────────────────

  static const Map<String, String> _opMap = {
    'add_node': 'createNode',
    'create_node': 'createNode',
    'update_node': 'updateNode',
    'set_field': 'setField',
    'remove_node': 'deleteNode',
    'connect': 'createLink',
    'create_link': 'createLink',
    'remove_connection': 'deleteLink',
    'delete_link': 'deleteLink',
    'set_node_pos': 'setNodePos',
    'set_position': 'setNodePos',
  };

  static String normalizeOp(String? op) {
    if (op == null) {
      return '';
    }
    final k = op.trim();
    if (k.isEmpty) {
      return '';
    }
    final lower = k.toLowerCase();
    return _opMap[lower] ?? k;
  }

  // ── Canonical type list ─────────────────────────────────────────────────

  /// Same order and membership as backend `PROGRAM_NODE_TYPES`.
  static const List<String> typeOptions = NodeTypeIds.all;

  // ── Type normalization ──────────────────────────────────────────────────

  /// Returns canonical camelCase type id.
  ///
  /// Applies [CaseNormalize.snakeToCamel] when the backend sends snake_case.
  /// Device sub-type defaults are applied by [normalizeNodePayload].
  static String normalizeType(String? type, Map<String, dynamic> cfg) {
    return CaseNormalize.normalizeNodeType(type);
  }

  /// Normalizes VibeCode / legacy backend [rawType] and [config] to canonical
  /// types with executor defaults (e.g. displayAction on display nodes).
  ///
  /// Deprecated AI types fold into the cloud nodes [noaAi] and [aiImageEdit].
  /// Config fields are migrated where needed.
  static ({String type, Map<String, dynamic> config}) normalizeNodePayload(
    String? rawType,
    Map<String, dynamic> config,
  ) {
    final cfg = ProgramConfigMigrate.migrateConfig(
      Map<String, dynamic>.from(config),
    );
    _migrateLegacyConfig(CaseNormalize.preConsolidationType(rawType), cfg);
    final type = normalizeType(rawType, cfg);
    final withDefaults = populateDefaults(type, cfg);

    if (type == NodeTypeIds.deviceControl) {
      final category = (withDefaults['category'] ?? 'display').toString();
      switch (category) {
        case 'display':
          withDefaults.putIfAbsent(
            'displayAction',
            () => NodeConfigValues.displayShowText,
          );
        case 'camera':
          withDefaults.putIfAbsent('cameraAction', () => 'capture');
        case 'microphone':
          withDefaults.putIfAbsent('audioAction', () => 'record');
          withDefaults.putIfAbsent(
            NodeFieldKeys.recordDuration,
            () => NodeConfigValues.defaultRecordDurationSeconds,
          );
      }
    }

    return (type: type, config: withDefaults);
  }

  /// Rewires config when [rawCamelType] is folded into a primary cloud AI node.
  static void _migrateLegacyConfig(
    String rawCamelType,
    Map<String, dynamic> cfg,
  ) {
    switch (rawCamelType) {
      case 'aiText':
      case 'aiHandleText':
        cfg.putIfAbsent(
          'prompt',
          () => cfg['userPrompt'] ?? cfg['systemPrompt'] ?? '',
        );
        cfg.putIfAbsent('saveAs', () => NodeConfigValues.noaResultKey);
        break;
      case 'aiTranslate':
        if ((cfg['prompt']?.toString().trim().isEmpty ?? true)) {
          final target = cfg['targetLang']?.toString() ?? '';
          final source = cfg['sourceLang']?.toString() ?? 'auto';
          cfg['prompt'] =
              'Translate the wired text to $target (source language: $source).';
        }
        cfg.putIfAbsent('saveAs', () => NodeConfigValues.noaResultKey);
        break;
      case 'aiTool':
      case 'aiHandleTool':
        if ((cfg['prompt']?.toString().trim().isEmpty ?? true)) {
          final tool = cfg['toolName']?.toString() ?? 'tool';
          cfg['prompt'] = 'Run AI tool: $tool';
        }
        cfg.putIfAbsent('saveAs', () => NodeConfigValues.noaResultKey);
        break;
      case 'aiImage':
      case 'aiHandleImage':
        cfg.putIfAbsent('saveAs', () => 'imageBytes');
        break;
      default:
        break;
    }
  }

  static String inferTypeFromFields(Map<String, dynamic> fields) {
    final keys = fields.keys.map((e) => e.toString()).toList(growable: false);
    if (_hasAny(keys, const ['userPrompt', 'prompt', 'systemPrompt'])) {
      return NodeTypeIds.noaAi;
    }
    if (_hasAny(keys, const ['url', 'method', 'headers'])) {
      return NodeTypeIds.httpApi;
    }
    if (_hasAny(keys, const ['displayAction', 'text', 'emoji', 'category'])) {
      return NodeTypeIds.deviceControl;
    }
    return NodeTypeIds.deviceControl;
  }

  static bool _hasAny(List<String> keys, List<String> needles) {
    final set = HashSet<String>.from(keys);
    for (final n in needles) {
      if (set.contains(n)) {
        return true;
      }
    }
    return false;
  }

  static bool isCanonicalType(String? type) {
    if (type == null || type.isEmpty) {
      return false;
    }
    return typeOptions.contains(type);
  }

  // ── Config delegation helpers ───────────────────────────────────────────

  static NodeConfig? getNodeConfig(String nodeType) =>
      NodeConfigRegistry.getConfig(nodeType);

  static NodeValidationResult validateNodeConfig(
    String nodeType,
    Map<String, dynamic> config,
  ) {
    final migrated = ProgramConfigMigrate.migrateConfig(
      Map<String, dynamic>.from(config),
    );
    final nodeConfig = NodeConfigRegistry.getConfig(nodeType);
    if (nodeConfig == null) {
      return NodeValidationResult.failure(['Unknown node type: $nodeType']);
    }

    final errors = <String>[];
    final warnings = <String>[];
    final normalizedConfig = Map<String, dynamic>.from(migrated);

    for (final field in nodeConfig.requiredFields) {
      if (!migrated.containsKey(field) || migrated[field] == null) {
        errors.add('Missing required field: $field');
      }
    }

    if (nodeType == NodeTypeIds.tts && !ttsHasSpeakableInput(migrated)) {
      errors.add(
        'Speak Text needs typed text or a Text Source from a step above.',
      );
    }

    for (final entry in migrated.entries) {
      final fieldName = entry.key;
      final value = entry.value;

      if (!nodeConfig.allFields.contains(fieldName)) {
        warnings.add('Unknown field for $nodeType: $fieldName');
        continue;
      }

      final expectedType = nodeConfig.fieldTypes[fieldName];
      if (expectedType != null && !_isValidType(value, expectedType)) {
        errors.add(
          'Invalid type for field $fieldName: expected $expectedType, got ${value.runtimeType}',
        );
        continue;
      }

      final constraints = nodeConfig.validationConstraints[fieldName] ?? [];
      for (final constraint in constraints) {
        if (!constraint.validate(value)) {
          errors.add('Field $fieldName: ${constraint.errorMessage}');
        }
      }
    }

    if (errors.isNotEmpty) {
      return NodeValidationResult(
        isValid: false,
        errors: errors,
        warnings: warnings,
        normalizedConfig: normalizedConfig,
      );
    }
    return NodeValidationResult.success(normalizedConfig);
  }

  static Map<String, dynamic> populateDefaults(
    String nodeType,
    Map<String, dynamic> config,
  ) {
    final nodeConfig = NodeConfigRegistry.getConfig(nodeType);
    if (nodeConfig == null) {
      return Map<String, dynamic>.from(config);
    }
    final result = Map<String, dynamic>.from(config);
    for (final entry in nodeConfig.defaultValues.entries) {
      if (!result.containsKey(entry.key)) {
        result[entry.key] = entry.value;
      }
    }

    // Microphone record duration is category-specific — fill when missing/empty
    // so the node UI never shows a blank Record Duration field.
    if (nodeType == NodeTypeIds.deviceControl &&
        result[NodeFieldKeys.category] == NodeConfigValues.categoryMicrophone) {
      final rawDuration = result[NodeFieldKeys.recordDuration];
      final isEmpty =
          rawDuration == null || rawDuration.toString().trim().isEmpty;
      if (isEmpty) {
        result[NodeFieldKeys.recordDuration] =
            NodeConfigValues.defaultRecordDurationSeconds;
      } else {
        // Show the capped value the run uses, not a longer one it won't.
        final seconds = num.tryParse(rawDuration.toString().trim());
        if (seconds != null &&
            seconds > NodeConfigValues.maxRecordDurationSeconds) {
          result[NodeFieldKeys.recordDuration] =
              '${NodeConfigValues.maxRecordDurationSeconds}';
        }
      }
    }
    return result;
  }

  static List<String> getRequiredFields(String nodeType) {
    final nodeConfig = NodeConfigRegistry.getConfig(nodeType);
    if (nodeConfig == null) {
      return [];
    }
    return List<String>.from(nodeConfig.requiredFields);
  }

  /// True when [value] is a non-empty string (after trim).
  static bool isFilledConfigString(dynamic value) {
    return value != null && value.toString().trim().isNotEmpty;
  }

  /// Speak Text is valid when an upstream [textInputPath] or typed [text] is set.
  static bool ttsHasSpeakableInput(Map<String, dynamic> config) {
    return isFilledConfigString(config[NodeFieldKeys.textInputPath]) ||
        isFilledConfigString(config[NodeFieldKeys.text]);
  }

  static List<String> getOptionalFields(String nodeType) =>
      NodeConfigRegistry.getConfig(nodeType)?.optionalFields ?? [];

  static List<String> getAllFields(String nodeType) =>
      NodeConfigRegistry.getConfig(nodeType)?.allFields ?? [];

  static bool isValidFieldValue(String nodeType, String field, dynamic value) {
    final nodeConfig = NodeConfigRegistry.getConfig(nodeType);
    if (nodeConfig == null) {
      return false;
    }
    if (!nodeConfig.allFields.contains(field)) {
      return false;
    }
    final expectedType = nodeConfig.fieldTypes[field];
    if (expectedType != null && !_isValidType(value, expectedType)) {
      return false;
    }
    final constraints = nodeConfig.validationConstraints[field] ?? [];
    for (final constraint in constraints) {
      if (!constraint.validate(value)) {
        return false;
      }
    }
    return true;
  }

  static bool _isValidType(dynamic value, Type expectedType) {
    if (expectedType == String) return value is String || value is num;
    if (expectedType == int) return value is int;
    if (expectedType == double) return value is double || value is int;
    if (expectedType == num) return value is num;
    if (expectedType == bool) return value is bool;
    if (expectedType == Map) return value is Map;
    if (expectedType == List) return value is List;
    return true;
  }

  static List<String>? getFieldEnumValues(String nodeType, String field) {
    final nodeConfig = NodeConfigRegistry.getConfig(nodeType);
    if (nodeConfig == null) {
      return null;
    }
    final constraints = nodeConfig.validationConstraints[field] ?? [];
    for (final constraint in constraints) {
      if (constraint is EnumConstraint) {
        return constraint.validValues;
      }
    }
    return null;
  }

  static List<ValidationConstraint> getFieldConstraints(
    String nodeType,
    String field,
  ) =>
      NodeConfigRegistry.getConfig(nodeType)?.validationConstraints[field] ??
      [];

  static NodeValidationResult createValidatedConfig(
    String nodeType,
    Map<String, dynamic> input,
  ) {
    final migrated = ProgramConfigMigrate.migrateConfig(
      Map<String, dynamic>.from(input),
    );
    final configWithDefaults = populateDefaults(nodeType, migrated);
    return validateNodeConfig(nodeType, configWithDefaults);
  }

  static Map<String, dynamic> getFieldMetadata(String nodeType, String field) {
    final nodeConfig = NodeConfigRegistry.getConfig(nodeType);
    if (nodeConfig == null) {
      return {};
    }
    final metadata = <String, dynamic>{
      'required': nodeConfig.requiredFields.contains(field),
      'type': (nodeConfig.fieldTypes[field]?.toString() ?? 'dynamic')
          .toLowerCase(),
      'constraints': [],
    };
    final constraints = nodeConfig.validationConstraints[field] ?? [];
    for (final constraint in constraints) {
      if (constraint is RangeConstraint) {
        metadata['constraints'].add({
          'type': 'range',
          'min': constraint.min,
          'max': constraint.max,
        });
      } else if (constraint is LengthConstraint) {
        metadata['constraints'].add({
          'type': 'length',
          'min': constraint.min,
          'max': constraint.max,
        });
      } else if (constraint is EnumConstraint) {
        metadata['constraints'].add({
          'type': 'enum',
          'values': constraint.validValues,
        });
      } else if (constraint is UrlConstraint) {
        metadata['constraints'].add({'type': 'url'});
      }
    }
    if (nodeConfig.defaultValues.containsKey(field)) {
      metadata['default'] = nodeConfig.defaultValues[field];
    }
    return metadata;
  }

  static Map<String, dynamic> getNodeSchema(String nodeType) {
    final nodeConfig = NodeConfigRegistry.getConfig(nodeType);
    if (nodeConfig == null) {
      return {};
    }
    final schema = <String, dynamic>{
      'type': nodeType,
      'requiredFields': nodeConfig.requiredFields,
      'optionalFields': nodeConfig.optionalFields,
      'defaultValues': nodeConfig.defaultValues,
      'fields': {},
    };
    for (final field in nodeConfig.allFields) {
      schema['fields'][field] = getFieldMetadata(nodeType, field);
    }
    return schema;
  }

  static const Set<String> activeSuggestionStatuses = {
    'proposed',
    'pending',
    'materialized',
  };

  // ── Type alignment validation ───────────────────────────────────────────

  static TypeValidationResult validateTypeAlignment() {
    final errors = <String>[];
    final warnings = <String>[];

    for (final type in typeOptions) {
      if (type.contains('_')) {
        errors.add(
          'Type "$type" uses underscore format but should be camelCase',
        );
      }
      if (type != type.trim()) {
        errors.add('Type "$type" has leading/trailing whitespace');
      }
      if (type.isEmpty) {
        errors.add('Empty type found in typeOptions');
      }
    }

    const expectedTypes = NodeTypeIds.all;

    final missingTypes = expectedTypes.toSet().difference(typeOptions.toSet());
    if (missingTypes.isNotEmpty) {
      errors.add('Missing expected types: ${missingTypes.join(', ')}');
    }

    final extraTypes = typeOptions.toSet().difference(expectedTypes.toSet());
    if (extraTypes.isNotEmpty) {
      warnings.add(
        'Extra types not in backend schema: ${extraTypes.join(', ')}',
      );
    }

    return TypeValidationResult(
      isValid: errors.isEmpty,
      errors: errors,
      warnings: warnings,
    );
  }

  static String getTypeSystemReport() {
    final validation = validateTypeAlignment();
    final buffer = StringBuffer();
    buffer.writeln('=== Type System Alignment Report ===');
    buffer.writeln('Status: ${validation.isValid ? 'VALID' : 'INVALID'}');
    buffer.writeln(
      'Canonical Types (${typeOptions.length}): ${typeOptions.join(', ')}',
    );
    if (validation.errors.isNotEmpty) {
      buffer.writeln('\nERRORS:');
      for (final error in validation.errors) {
        buffer.writeln('  ❌ $error');
      }
    }
    if (validation.warnings.isNotEmpty) {
      buffer.writeln('\nWARNINGS:');
      for (final warning in validation.warnings) {
        buffer.writeln('  ⚠️  $warning');
      }
    }
    if (validation.isValid) {
      buffer.writeln('\n✅ Type system is properly aligned!');
    }
    return buffer.toString();
  }
}

/// Result of type-system validation (also contains field normalization helpers).
class TypeValidationResult {
  final bool isValid;
  final List<String> errors;
  final List<String> warnings;

  const TypeValidationResult({
    required this.isValid,
    required this.errors,
    required this.warnings,
  });

  Map<String, dynamic> toJson() => {
    'isValid': isValid,
    'errors': errors,
    'warnings': warnings,
  };

  static (String, dynamic) normalizeField(
    String type,
    String key,
    dynamic value,
  ) {
    final t = type.toLowerCase();
    switch (t) {
      case 'aitext':
        if (key == 'prompt') {
          return ('userPrompt', value);
        }
        return (key, value);
      case 'httpapi':
        if (key == 'timeout') {
          if (value is num) {
            return ('timeoutMs', (value * 1000).round());
          }
        }
        if (key == 'headers' && value is Map) {
          return (
            'headers',
            Map<String, String>.from(
              value.map((k, v) => MapEntry(k.toString(), v.toString())),
            ),
          );
        }
        if (key == 'method' && value is String) {
          return ('method', value.toUpperCase());
        }
        return (key, value);
      case 'devicecontrol':
        return (key, value);
      default:
        return (key, value);
    }
  }
}
