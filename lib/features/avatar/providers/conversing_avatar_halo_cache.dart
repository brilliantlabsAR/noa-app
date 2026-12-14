import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/state/user_info_provider.dart';
import 'package:noa/features/avatar/current_user_avatar_provider.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';

/// Feeds the wake-word avatar card: the home-screen avatar (base, already on
/// disk) goes to [DisplayController.setConversingAvatar], which rasterizes it
/// once and fills Lua's avatar slot at the next idle moment. A Halo connect
/// re-checks the slot. State is the key the controller was last given.
class ConversingAvatarHaloCache extends Notifier<String?> {
  @override
  String? build() {
    ref.listen<AsyncValue<Uint8List?>>(cachedAvatarBytesProvider, (_, next) {
      if (next.isLoading || next.hasError) {
        return;
      }
      final bytes = next.value;
      _push(bytes);
    });
    ref.listen<BluetoothConnectionState>(
      bluetoothControllerProvider.select((s) => s.connectionState),
      (previous, next) {
        if (next == BluetoothConnectionState.connected &&
            previous != BluetoothConnectionState.connected) {
          ref
              .read(displayControllerProvider.notifier)
              .syncConversingAvatarCache();
        }
      },
    );
    final initial = ref.read(cachedAvatarBytesProvider).value;
    if (initial != null) {
      Future<void>.microtask(() => _push(initial));
    }
    return null;
  }

  void _push(Uint8List? bytes) {
    final key = bytes == null
        ? null
        : (ref.read(currentUserAvatarCacheKeyProvider) ??
              'len:${bytes.length}');
    state = key;
    ref
        .read(displayControllerProvider.notifier)
        .setConversingAvatar(bytes, key: key)
        .ignore();
  }
}

final conversingAvatarHaloCacheProvider =
    NotifierProvider<ConversingAvatarHaloCache, String?>(
      ConversingAvatarHaloCache.new,
    );
