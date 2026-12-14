import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'program_chat_provider.g.dart';

@riverpod
class ProgramChatContext extends _$ProgramChatContext {
  @override
  String? build() => null; // selected program ID or null
  void setSelected(String? programId) => state = programId;
}
