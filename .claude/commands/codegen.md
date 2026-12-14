---
description: Run build_runner after Riverpod / Freezed / JSON annotation edits.
---

From the repository root:

```bash
fvm dart run build_runner build --delete-conflicting-outputs
```

Use this after changing `@riverpod`, `@freezed` or `@JsonSerializable` sources. Never edit `*.g.dart` or `*.freezed.dart` by hand. If code generation fails, fix the annotated source, not the generated file.
