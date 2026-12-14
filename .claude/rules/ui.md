---
paths:
  - "lib/widgets/**"
  - "lib/core/theme/**"
  - "lib/core/constants/app_fonts.dart"
  - "lib/core/constants/app_constants.dart"
  - "lib/features/**/ui/**"
  - "lib/features/**/widgets/**"
  - "lib/features/overlay/**"
---

# UI

- Use `AppColors`, `AppTheme` and the existing text styles. No new hex colours unless they match a pattern already in that file.
- Look at the nearest similar screen before coding. Extend existing widgets; do not duplicate them.
- Keep the retro, pixel look. Layouts must work on small and large phones (`app_constants.dart` uses a base width of about 400 px).
- Motion: `lib/core/theme/retro_animations.dart`. Use implicit animations for simple show and hide.
