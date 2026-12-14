import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';

/// Per-app "Show result on Halo" switch, stored on this phone only.
///
/// On by default: an app with no Show on Glasses step shows its final image
/// (generated or a camera photo), else its final text, on Halo after the
/// run. Only the "off" choice is stored.
abstract final class MiniAppHaloResultPref {
  static String _key(String programId) =>
      '${StorageKeys.miniAppHaloResultOffPrefix}$programId';

  static bool isOn(String programId) {
    return AppStorage.instance.getBool(_key(programId)) != true;
  }

  static Future<void> setOn(String programId, bool on) async {
    if (on) {
      await AppStorage.instance.delete(_key(programId));
    } else {
      await AppStorage.instance.setBool(_key(programId), true);
    }
  }
}
