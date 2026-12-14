# Noa app: notes for AI coding assistants

Flutter companion app for the Brilliant Labs Halo glasses (package `noa`). The backend is a separate REST + JWT server that is not in this repository. On-device AI goes through TheStage AI's SDK; see [`docs/THESTAGE_SDK.md`](docs/THESTAGE_SDK.md). Start with the [README](README.md) and [`docs/README.md`](docs/README.md).

## Commands

Use the Flutter version pinned in `.fvmrc` through fvm:

```bash
fvm flutter analyze
fvm flutter test
fvm dart format lib test
fvm dart run build_runner build --delete-conflicting-outputs
```

Run code generation after changing anything annotated with `@riverpod`, `@freezed` or `@JsonSerializable`.

## Rules

- Make the smallest correct change and match the code around it. No unrelated refactors.
- Use braces on every `if`, `else` and loop.
- Import across features with `package:noa/...`, not relative paths.
- A feature may import `core/`, `models/`, `services/`, `widgets/`, `controllers/` and other features' `providers/`, but not another feature's `ui/`, `widgets/` or `services/`.
- Log with `package:logging` (`Logger('ClassName')`), not `print`.
- Never edit `*.g.dart` or `*.freezed.dart` by hand; regenerate them.
- Halo Bluetooth writes go only through `HaloDeviceBus` (`lib/services/halo_device_bus.dart`), serialised by `BleSendQueue`. See [`docs/HALO_BLE_PROTOCOL.md`](docs/HALO_BLE_PROTOCOL.md).
- Halo Lua: edit `assets/lua/src/`, then run `fvm dart run tool/strip_lua.dart` to rebuild `assets/lua/min/`.
- Never put a token, key or password in `.env`: it is bundled into the app. Debug-only tokens go in the gitignored `secrets*.json` files.
- Do not regenerate `ios/` or `android/` with `flutter create`; both hold the app's own native code.
- With Riverpod, watch the narrowest value (`ref.watch(provider.select(...))`) and use `ref.read` for one-off actions. Check `mounted` before using `context` after an `await`.

## Where things go

```
lib/main.dart           entry point only
lib/controllers/        device, display and voice session lifecycle
lib/core/               constants, router, theme, utils
lib/features/<name>/    one feature: providers, services, models, ui/, widgets/
lib/models/             shared API models (used by 3+ features)
lib/providers/          truly global providers only
lib/services/           runtime services shared across features
lib/widgets/            shared widgets (used by 2+ features)
```

Screens go in `features/<name>/ui/pages/`. Route paths live only in `lib/core/router/route_constants.dart`. Details: [`docs/CODEBASE_STRUCTURE.md`](docs/CODEBASE_STRUCTURE.md).
