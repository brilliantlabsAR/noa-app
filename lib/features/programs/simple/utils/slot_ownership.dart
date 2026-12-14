import 'package:noa/features/programs/constants/guided_editor_keys.dart';

/// Who owns an input slot: the user, or auto-wire.
///
/// The editor records a slot the user emptied in `__userCleared__`, and a slot
/// auto-wire filled in `__autoSlots__`. Run-time wiring and fallbacks must use
/// this so a user's choice holds at run time too, not only in the editor.
abstract final class SlotOwnership {
  /// True when the user emptied [field] on purpose.
  static bool userCleared(Map<String, dynamic> config, String field) {
    final list = config[GuidedEditorKeys.userClearedKey];
    return list is List && list.contains(field);
  }

  /// True when run-time wiring may fill [field]: the user did not clear it,
  /// and it is empty or was filled by auto-wire (not picked by the user).
  static bool runtimeMayFill(Map<String, dynamic> config, String field) {
    if (userCleared(config, field)) {
      return false;
    }
    final value = config[field]?.toString().trim() ?? '';
    if (value.isEmpty) {
      return true;
    }
    final auto = config[GuidedEditorKeys.autoSlotsKey];
    return auto is List && auto.contains(field);
  }
}
