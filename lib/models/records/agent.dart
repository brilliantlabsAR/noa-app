// ignore_for_file: invalid_annotation_target
import 'package:freezed_annotation/freezed_annotation.dart';

part 'agent.freezed.dart';
part 'agent.g.dart';

@freezed
sealed class AgentRecord with _$AgentRecord {
  const AgentRecord._();

  const factory AgentRecord({
    @JsonKey(name: '\$id') required String id,
    required String name,
    String? description,
    @Default(false) bool isDefault,
    @Default(true) bool isActive,
    @JsonKey(name: '\$createdAt') required String createdAt,
    @JsonKey(name: '\$updatedAt') required String updatedAt,
  }) = _AgentRecord;

  factory AgentRecord.fromJson(Map<String, dynamic> json) =>
      _$AgentRecordFromJson(json);
}
