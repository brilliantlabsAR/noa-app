---
paths:
  - "lib/**/*.dart"
---

# Dart architecture

- Put new files where the folder table in `CLAUDE.md` says. Do not invent a parallel tree.
- Feature import boundary: never import another feature's `ui/`, `widgets/` or `services/`.
- A widget used by 2+ features goes in `lib/widgets/`; a feature-only widget goes in `features/<name>/widgets/`.
- Riverpod: watch the narrowest value with `.select`, not a whole controller for one field.
- Widgets: `ConsumerWidget` / `ConsumerStatefulWidget` (or an existing `HookConsumerWidget`).
- `build.yaml` keeps full provider names: do not rename `*NotifierProvider`s casually.
- If a file or `build()` is past about 300 lines or deeply nested, split it before adding more.
