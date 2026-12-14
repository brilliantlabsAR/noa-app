// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'program_models.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_CapabilityFlags _$CapabilityFlagsFromJson(Map<String, dynamic> json) =>
    _CapabilityFlags(luaRichTextOnly: json['luaRichTextOnly'] as bool? ?? true);

Map<String, dynamic> _$CapabilityFlagsToJson(_CapabilityFlags instance) =>
    <String, dynamic>{'luaRichTextOnly': instance.luaRichTextOnly};

_ProgramNode _$ProgramNodeFromJson(Map<String, dynamic> json) => _ProgramNode(
  id: json['id'] as String,
  type: $enumDecode(_$ProgramNodeTypeEnumMap, json['type']),
  label: json['label'] as String?,
  config: json['config'] as Map<String, dynamic>? ?? const <String, dynamic>{},
  position: json['position'] == null
      ? const OffsetJson(0, 0)
      : OffsetJson.fromJson(json['position'] as Map<String, dynamic>),
);

Map<String, dynamic> _$ProgramNodeToJson(_ProgramNode instance) =>
    <String, dynamic>{
      'id': instance.id,
      'type': _$ProgramNodeTypeEnumMap[instance.type]!,
      'label': instance.label,
      'config': instance.config,
      'position': instance.position,
    };

const _$ProgramNodeTypeEnumMap = {
  ProgramNodeType.aiCommand: 'aiCommand',
  ProgramNodeType.frameDisplay: 'frameDisplay',
  ProgramNodeType.microphone: 'microphone',
  ProgramNodeType.camera: 'camera',
  ProgramNodeType.imu: 'imu',
  ProgramNodeType.externalApi: 'externalApi',
  ProgramNodeType.aiHandleText: 'aiHandleText',
  ProgramNodeType.aiHandleImage: 'aiHandleImage',
  ProgramNodeType.aiHandleTool: 'aiHandleTool',
  ProgramNodeType.aiTranslate: 'aiTranslate',
  ProgramNodeType.transcribe: 'transcribe',
  ProgramNodeType.deviceControl: 'deviceControl',
  ProgramNodeType.aiHandleMultimodal: 'aiHandleMultimodal',
  ProgramNodeType.playMedia: 'playMedia',
  ProgramNodeType.aiImageEdit: 'aiImageEdit',
};

_OffsetJson _$OffsetJsonFromJson(Map<String, dynamic> json) =>
    _OffsetJson((json['x'] as num).toDouble(), (json['y'] as num).toDouble());

Map<String, dynamic> _$OffsetJsonToJson(_OffsetJson instance) =>
    <String, dynamic>{'x': instance.x, 'y': instance.y};

_ProgramConnection _$ProgramConnectionFromJson(Map<String, dynamic> json) =>
    _ProgramConnection(
      fromNodeId: json['fromNodeId'] as String,
      toNodeId: json['toNodeId'] as String,
      fromPort: json['fromPort'] as String?,
      toPort: json['toPort'] as String?,
      passAs: json['passAs'] as String?,
      passFromKey: json['passFromKey'] as String?,
    );

Map<String, dynamic> _$ProgramConnectionToJson(_ProgramConnection instance) =>
    <String, dynamic>{
      'fromNodeId': instance.fromNodeId,
      'toNodeId': instance.toNodeId,
      'fromPort': instance.fromPort,
      'toPort': instance.toPort,
      'passAs': instance.passAs,
      'passFromKey': instance.passFromKey,
    };

_Program _$ProgramFromJson(Map<String, dynamic> json) => _Program(
  id: json['id'] as String,
  name: json['name'] as String,
  description: json['description'] as String? ?? '',
  icon: json['icon'] as String? ?? '✨',
  color: (json['color'] as num?)?.toInt() ?? 0xFF4eaef9,
  favorite: json['favorite'] as bool? ?? false,
  active: json['active'] as bool? ?? true,
  voiceCommand: json['voiceCommand'] as String?,
  nodes:
      (json['nodes'] as List<dynamic>?)
          ?.map((e) => ProgramNode.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <ProgramNode>[],
  connections:
      (json['connections'] as List<dynamic>?)
          ?.map((e) => ProgramConnection.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <ProgramConnection>[],
  flnodesProject:
      json['flnodesProject'] as Map<String, dynamic>? ??
      const <String, dynamic>{},
  version: json['version'] as String? ?? '1.0.0',
  createdAt: json['createdAt'] == null
      ? null
      : DateTime.parse(json['createdAt'] as String),
  updatedAt: json['updatedAt'] == null
      ? null
      : DateTime.parse(json['updatedAt'] as String),
  zoom: (json['zoom'] as num?)?.toDouble() ?? 1.0,
  viewportOffset: json['viewportOffset'] == null
      ? const OffsetJson(0, 0)
      : OffsetJson.fromJson(json['viewportOffset'] as Map<String, dynamic>),
  tags:
      (json['tags'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const <String>[],
  forkedFromId: json['forkedFromId'] as String?,
  forkedFromVersion: json['forkedFromVersion'] as String?,
  parentUnpublished: json['parentUnpublished'] as bool? ?? false,
  autoUpdate: json['autoUpdate'] as bool? ?? false,
  published: json['published'] as bool? ?? false,
  publishStatus: json['publishStatus'] as String? ?? '',
  publishRemark: json['publishRemark'] as String?,
  isLiked: json['isLiked'] as bool? ?? false,
  likeCount: (json['likeCount'] as num?)?.toInt() ?? 0,
  authorName: json['authorName'] as String? ?? '',
  authorAvatar: json['authorAvatar'] as String? ?? '',
  authorAvatarId: json['authorAvatarId'] as String?,
  authorAvatarVersion: (json['authorAvatarVersion'] as num?)?.toInt(),
  authorAvatarCacheKey: json['authorAvatarCacheKey'] as String?,
  authorGenesisState: json['authorGenesisState'] as String? ?? '',
  authorGenesisOnboardingStep:
      (json['authorGenesisOnboardingStep'] as num?)?.toInt() ?? 0,
  authorIsGenesisCompleted: json['authorIsGenesisCompleted'] as bool? ?? false,
  forkedFromName: json['forkedFromName'] as String? ?? '',
  versionHistory:
      (json['versionHistory'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const <String>[],
);

Map<String, dynamic> _$ProgramToJson(_Program instance) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'description': instance.description,
  'icon': instance.icon,
  'color': instance.color,
  'favorite': instance.favorite,
  'active': instance.active,
  'voiceCommand': instance.voiceCommand,
  'nodes': instance.nodes,
  'connections': instance.connections,
  'flnodesProject': instance.flnodesProject,
  'version': instance.version,
  'createdAt': instance.createdAt?.toIso8601String(),
  'updatedAt': instance.updatedAt?.toIso8601String(),
  'zoom': instance.zoom,
  'viewportOffset': instance.viewportOffset,
  'tags': instance.tags,
  'forkedFromId': instance.forkedFromId,
  'forkedFromVersion': instance.forkedFromVersion,
  'parentUnpublished': instance.parentUnpublished,
  'autoUpdate': instance.autoUpdate,
  'published': instance.published,
  'publishStatus': instance.publishStatus,
  'publishRemark': instance.publishRemark,
  'isLiked': instance.isLiked,
  'likeCount': instance.likeCount,
  'authorName': instance.authorName,
  'authorAvatar': instance.authorAvatar,
  'authorAvatarId': instance.authorAvatarId,
  'authorAvatarVersion': instance.authorAvatarVersion,
  'authorAvatarCacheKey': instance.authorAvatarCacheKey,
  'authorGenesisState': instance.authorGenesisState,
  'authorGenesisOnboardingStep': instance.authorGenesisOnboardingStep,
  'authorIsGenesisCompleted': instance.authorIsGenesisCompleted,
  'forkedFromName': instance.forkedFromName,
  'versionHistory': instance.versionHistory,
};

_TriggerMapping _$TriggerMappingFromJson(Map<String, dynamic> json) =>
    _TriggerMapping(
      doubleTapProgramId: json['doubleTapProgramId'] as String?,
      longPressProgramId: json['longPressProgramId'] as String?,
      holdProgramId: json['holdProgramId'] as String?,
      patternMaxIntervalMs:
          (json['patternMaxIntervalMs'] as num?)?.toInt() ?? 400,
      patterns:
          (json['patterns'] as List<dynamic>?)
              ?.map((e) => PatternBinding.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const <PatternBinding>[],
    );

Map<String, dynamic> _$TriggerMappingToJson(_TriggerMapping instance) =>
    <String, dynamic>{
      'doubleTapProgramId': instance.doubleTapProgramId,
      'longPressProgramId': instance.longPressProgramId,
      'holdProgramId': instance.holdProgramId,
      'patternMaxIntervalMs': instance.patternMaxIntervalMs,
      'patterns': instance.patterns,
    };

_VoiceCommand _$VoiceCommandFromJson(Map<String, dynamic> json) =>
    _VoiceCommand(
      phrase: json['phrase'] as String,
      programId: json['programId'] as String,
      enabled: json['enabled'] as bool? ?? true,
    );

Map<String, dynamic> _$VoiceCommandToJson(_VoiceCommand instance) =>
    <String, dynamic>{
      'phrase': instance.phrase,
      'programId': instance.programId,
      'enabled': instance.enabled,
    };

_NodeParamSchema _$NodeParamSchemaFromJson(Map<String, dynamic> json) =>
    _NodeParamSchema(
      label: json['label'] as String,
      type: json['type'] as String,
      description: json['description'] as String?,
      defaultValue: json['defaultValue'],
      enumValues: json['enumValues'] as List<dynamic>?,
      showInBasicMode: json['showInBasicMode'] as bool? ?? true,
      required: json['required'] as bool? ?? false,
    );

Map<String, dynamic> _$NodeParamSchemaToJson(_NodeParamSchema instance) =>
    <String, dynamic>{
      'label': instance.label,
      'type': instance.type,
      'description': instance.description,
      'defaultValue': instance.defaultValue,
      'enumValues': instance.enumValues,
      'showInBasicMode': instance.showInBasicMode,
      'required': instance.required,
    };

_NodeSchema _$NodeSchemaFromJson(Map<String, dynamic> json) => _NodeSchema(
  type: json['type'] as String,
  title: json['title'] as String,
  description: json['description'] as String? ?? '',
  icon: json['icon'] as String? ?? '',
  params:
      (json['params'] as Map<String, dynamic>?)?.map(
        (k, e) =>
            MapEntry(k, NodeParamSchema.fromJson(e as Map<String, dynamic>)),
      ) ??
      const <String, NodeParamSchema>{},
  executorKey: json['executorKey'] as String?,
  ports:
      (json['ports'] as List<dynamic>?)
          ?.map((e) => NodePort.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <NodePort>[],
);

Map<String, dynamic> _$NodeSchemaToJson(_NodeSchema instance) =>
    <String, dynamic>{
      'type': instance.type,
      'title': instance.title,
      'description': instance.description,
      'icon': instance.icon,
      'params': instance.params,
      'executorKey': instance.executorKey,
      'ports': instance.ports,
    };

_NodePort _$NodePortFromJson(Map<String, dynamic> json) => _NodePort(
  name: json['name'] as String,
  label: json['label'] as String? ?? '',
  description: json['description'] as String? ?? '',
  color: json['color'] as String? ?? '',
);

Map<String, dynamic> _$NodePortToJson(_NodePort instance) => <String, dynamic>{
  'name': instance.name,
  'label': instance.label,
  'description': instance.description,
  'color': instance.color,
};

_NodePreset _$NodePresetFromJson(Map<String, dynamic> json) => _NodePreset(
  id: json['id'] as String,
  nodeType: $enumDecode(_$ProgramNodeTypeEnumMap, json['nodeType']),
  name: json['name'] as String,
  description: json['description'] as String? ?? '',
  config: json['config'] as Map<String, dynamic>? ?? const <String, dynamic>{},
);

Map<String, dynamic> _$NodePresetToJson(_NodePreset instance) =>
    <String, dynamic>{
      'id': instance.id,
      'nodeType': _$ProgramNodeTypeEnumMap[instance.nodeType]!,
      'name': instance.name,
      'description': instance.description,
      'config': instance.config,
    };

_PatternBinding _$PatternBindingFromJson(Map<String, dynamic> json) =>
    _PatternBinding(
      pattern:
          (json['pattern'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const <int>[],
      programId: json['programId'] as String,
    );

Map<String, dynamic> _$PatternBindingToJson(_PatternBinding instance) =>
    <String, dynamic>{
      'pattern': instance.pattern,
      'programId': instance.programId,
    };
