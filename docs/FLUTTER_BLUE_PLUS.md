# flutter_blue_plus in Noa

How Noa uses the `flutter_blue_plus` Bluetooth LE plugin, why it stays on 1.x, and what to check before moving to 2.x. For the Halo protocol itself (services, message framing, Lua, audio, OTA) see [HALO_BLE_PROTOCOL.md](HALO_BLE_PROTOCOL.md). For the plugin's own API, read its [pub.dev page](https://pub.dev/packages/flutter_blue_plus) for the pinned version.

## Version

| Package | Version | Where |
| --- | --- | --- |
| `flutter_blue_plus` | 1.36.8 | `pubspec.yaml`: `'>=1.36.8 <2.0.0'` |
| `flutter_blue_plus_android` | 7.0.4 (transitive) | `pubspec.lock` |
| `flutter_blue_plus_darwin` | 7.0.3 (transitive) | `pubspec.lock` |

**Why 1.x:** from 2.0 the plugin needs a paid licence for any for-profit company, also during development, and builds may send a licence check (package name, app name, app version). The 2.x API is the same as 1.x, so a later move is small if that licence is accepted. Upstream fixed a duplicate-connect bug in 2.3.13; move only if Noa's Android logs show that bug.

## Layers

Noa talks to the plugin through two layers:

1. **`brilliant_ble`** (git dependency, pure Dart, pinned in `pubspec.yaml`). `BrilliantBluetooth.scan()`, `stopScan()`, `connect()`, `reconnect()` and `enableServices()` wrap the plugin's scan, connect, MTU request, service discovery and notifications. Its `BrilliantDfuDevice` does the same for a device in DFU mode.
2. **The app** uses the plugin directly only for adapter state and for finding devices that are already connected:

| Plugin API | Used in | Why |
| --- | --- | --- |
| `FlutterBluePlus.adapterState`, `adapterStateNow` | `lib/features/bluetooth/` (scanner, controller and its `providers/bt/` mixins), `lib/features/onboarding/services/permission_checker.dart`, `lib/widgets/global/navigation_shell.dart` | Bluetooth on / off, scan gating, the "Bluetooth is turned off" notice |
| `FlutterBluePlus.turnOn()` | `widgets/device_selection_content.dart` (connect sheet), `providers/bt/bluetooth_scan_mixin.dart`, `providers/bt/bluetooth_reconnect_mixin.dart`, `lib/features/onboarding/tutorial_choice_handlers.dart` | Asks the system to turn Bluetooth on in place (the plugin supports this on Android only) |
| `FlutterBluePlus.connectedDevices`, `systemDevices([...])`, `bondedDevices` | `lib/features/bluetooth/services/bluetooth_device_manager.dart` | Finds a Halo that is already connected (by this app, by the system on iOS, or bonded on Android) and hands it to `BrilliantBluetooth.enableServices` |
| `FlutterBluePlus.stopScan()` | `lib/features/bluetooth/services/platform/android_bt_manager.dart`, `ios_bt_manager.dart` | Stops a scan before a platform-specific step |
| `BluetoothDevice`, `BluetoothAdapterState` types | `lib/core/constants/device_constants.dart`, `lib/features/bluetooth/services/platform/` | Types only |

App messages to Halo go through `HaloDeviceBus.sendMessage` (`lib/services/halo_device_bus.dart`), serialized by `BleSendQueue`. The few writes that skip the bus on purpose (REPL setup and script upload, the version probe, speaker audio) are listed in [HALO_BLE_PROTOCOL.md](HALO_BLE_PROTOCOL.md). Do not add new ones.

## Native code that depends on the plugin (Android)

`android/app/src/main/kotlin/xyz/brilliant/noa/HaloAudioTxPacer.kt` paces Halo speaker audio (LC3 frames every 10 ms) off the Flutter UI thread. It does not open a second connection: `resolveGatt()` finds the plugin's own `BluetoothGatt` by reflection:

- class `com.lib.flutter_blue_plus.FlutterBluePlusPlugin`, looked up with `Class.forName`;
- its private field `mConnectedDevices` (a map from remote id to `BluetoothGatt`).

If the lookup fails, `bind` returns `false` and `lib/services/halo_audio_tx_bridge.dart` falls back to the Dart pacer (log line `[HALO_TX] Native bind failed ... Dart pacer`).

Things that break this lookup:

- **R8 in release builds.** `android/app/proguard-rules.pro` has no keep rule for `com.lib.flutter_blue_plus.**`, and the release dex class lists show no class under that name, so in release builds the lookup is expected to fail and the Dart pacer is used.
- **flutter_blue_plus 2.x** renames the Android package (to `com.jmx`), so the class name in `resolveGatt()` must change with it.

## Platform setup

- **Android** (`android/app/src/main/AndroidManifest.xml`): `BLUETOOTH_SCAN` with `neverForLocation`, `BLUETOOTH_CONNECT`, the legacy `BLUETOOTH` / `BLUETOOTH_ADMIN` up to API 30, and `android.hardware.bluetooth_le` as not required. minSdk is 28.
- **iOS** (`ios/Runner/Info.plist`): `NSBluetoothAlwaysUsageDescription` and the `bluetooth-central` background mode. The plugin builds through Swift Package Manager.
- The plugin's Android module still uses the old Gradle DSL; it builds with `android.newDsl=true` without changes.

## Moving to 2.x (checklist)

1. Licence accepted for the company.
2. Change the constraint in `pubspec.yaml` and run `fvm flutter pub get`.
3. Update the class name in `HaloAudioTxPacer.resolveGatt()` and add an R8 keep rule for the plugin class and its `mConnectedDevices` field, so the native pacer also binds in release builds.
4. Run `fvm flutter analyze` and `fvm flutter test` (`test/services/halo_device_bus_*_test.dart` use the plugin types).
5. Device test: scan, pair, connect, reconnect after out of range and after an app kill, Bluetooth off and on, Halo speaker audio, Halo firmware update.
