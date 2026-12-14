---
paths:
  - "lib/features/bluetooth/**"
  - "lib/controllers/**"
  - "lib/services/halo_device_bus.dart"
  - "assets/lua/**"
  - "assets/firmware/halo/**"
---

# Halo Bluetooth, Lua and display

- Protocol reference: `docs/HALO_BLE_PROTOCOL.md`.
- Every `sendMessage` goes through `HaloDeviceBus`, serialised by `BleSendQueue`. No parallel raw writes.
- LC3 audio timing beats heavy display updates. In the background, send only light layouts (the one exception is Noa's search pictures, `showImageWhenGlassFree(inBackground: true)`).
- Edit Lua in `assets/lua/src/`, then run `fvm dart run tool/strip_lua.dart` to rebuild the comment-free copies in `assets/lua/min/`. Bump `app_version.lua` and its `.min` copy, and keep the asset list in `pubspec.yaml` in sync. Halo's script budget is about 100 KB in total.
- Firmware code belongs in the [halo-firmware](https://github.com/brilliantlabsAR/halo-firmware) repository, not here.
