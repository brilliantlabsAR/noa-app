# Contributing to Noa Flutter App

Welcome to the Noa Flutter project! This guide will help you set up your development environment and understand our coding standards.

## Development Environment

### 1. Flutter version (fvm)
The repo pins Flutter in `.fvmrc`. Install [fvm](https://fvm.app), then run `fvm use` in the repo root. Use `fvm flutter ...` and `fvm dart ...` for every command. Full setup steps are in [README.md](README.md).

### 2. VS Code (Recommended)
We recommend **Visual Studio Code**. The `.vscode/` folder is gitignored, so a fresh clone has no workspace settings; set these up yourself.

#### Extensions
- **Flutter** (`Dart-Code.flutter`)
- **Dart** (`Dart-Code.dart-code`)
- **Error Lens** (`usernamehw.errorlens`) - Improves visibility of errors and warnings.

#### Suggested settings
- **Format on Save**: Ensures all code follows the standard Dart formatting.
- **Organize Imports on Save**: Keeps your imports clean and sorted.
- **Fix lints on Save**: Automatically applies fixes for common linting issues.
- **`dart.flutterSdkPath`**: point it at `.fvm/flutter_sdk` so the editor uses the pinned SDK.

## Coding Standards

### Linting (ESLint equivalent)
We use `analysis_options.yaml` to enforce strict linting rules. This is our equivalent to **ESLint** in the JavaScript world.
- **Goal**: Catch distinct errors and enforce style consistencies.
- **Action**: Run `fvm flutter analyze` to check your code against these rules.
- **Rule**: Do not ignore lint warnings. Fix them.

### Formatting (Prettier equivalent)
We use the standard `dart format` tool. This is our equivalent to **Prettier**.
- **Goal**: Enforce a consistent code style (indentation, spacing, line breaks).
- **Action**: Format on save in your editor, or run `fvm dart format .` in the terminal.

### Control Flow
- **Rule**: All control flow structures (if, else, for, while, do) **must** use curly braces `{}`, even for single-line statements.
  ```dart
  // Good
  if (condition) {
    return;
  }

  // Bad
  if (condition) return;
  ```

### Automation

#### Pre-commit Hooks (Lefthook)
We use `lefthook` to format staged Dart files before every commit (`lefthook.yml`).
1.  **Install Lefthook**: Follow instructions [here](https://github.com/evilmartians/lefthook#installation) (e.g., `brew install lefthook` on macOS).
2.  **Enable Hooks**: Run `lefthook install` in the project root.
    *   Now, whenever you run `git commit`, it runs `fvm dart format` on the staged `.dart` files. It does not run the analyzer.

#### Checks before you push
CI (`.github/workflows/ci.yml`) runs these on every pull request. Run them locally before pushing too:
1.  `fvm dart format --set-exit-if-changed .`
2.  `fvm flutter analyze`
3.  `fvm flutter test`

## Architecture & State Management
- **State Management**: We use [Riverpod](https://riverpod.dev/) for state management.
- **Code Generation**: We use `freezed`, `json_serializable` and `riverpod_generator`.
  - Run `fvm dart run build_runner watch -d` during development to automatically generate code.
  - Never edit `*.g.dart` or `*.freezed.dart` by hand.
- Folder layout: [docs/CODEBASE_STRUCTURE.md](docs/CODEBASE_STRUCTURE.md).

## Pull requests
- One change per pull request, saying what it changes and why; fill in the template.
- Follow the [Code of Conduct](CODE_OF_CONDUCT.md). Security problems go through [SECURITY.md](SECURITY.md), not public issues.

## Getting Started
1. Clone the repo.
2. Install fvm and run `fvm use` in the repo root (installs the Flutter version in `.fvmrc`).
3. Copy `.env.template` to `.env` and fill it in (see [docs/SETUP.md](docs/SETUP.md)).
4. Run `./scripts/setup_dev.sh` (links the on-device AI SDK, runs `pub get` and the iOS package fix; see [scripts/README.md](scripts/README.md)).
5. Run `fvm dart run build_runner build -d` to generate required files.
6. Run `fvm flutter run` (the `dev` flavour is the default).

Happy Coding!
