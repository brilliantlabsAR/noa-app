/// Barrel file — re-exports all program constant sub-modules.
///
/// All call-sites that import this file continue to work without changes.
///
/// Sub-modules:
///   • [node_type_ids.dart]            — [StoreTags], [NodeTypeIds]
///   • [node_field_keys.dart]          — [NodeFieldKeys]
///   • [node_config_values.dart]       — [NodeConfigValues], [SuggestionType], [SuggestionPriority]
///   • [node_enums.dart]               — all domain enums
///   • [node_config_classes.dart]      — [NodeConfig] + subclasses, [NodeConfigRegistry],
///                                       [NodeValidationResult], [NodeConfigFactory],
///                                       [ValidationConstraint] + subclasses
///   • [program_config_constants.dart] — [ProgramConstants], [TypeValidationResult]
library;

export 'package:noa/core/constants/legacy_node_type_ids.dart';
export 'package:noa/core/constants/removed_program_node_types.dart';
export 'package:noa/core/constants/node_config_classes.dart';
export 'package:noa/core/constants/node_config_values.dart';
export 'package:noa/core/constants/node_enums.dart';
export 'package:noa/core/constants/node_field_keys.dart';
export 'package:noa/core/constants/node_port_ids.dart';
export 'package:noa/core/constants/node_type_ids.dart';
export 'package:noa/core/constants/program_config_constants.dart';
