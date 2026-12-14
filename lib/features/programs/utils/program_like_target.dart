import 'package:noa/features/programs/models/program_models.dart';

/// Program id used for like/unlike API calls.
///
/// Downloaded/remixed copies like the original store program.
String programLikeTargetId(Program program) {
  final forkedId = program.forkedFromId;
  if (forkedId != null && forkedId.isNotEmpty) {
    return forkedId;
  }
  return program.id;
}
