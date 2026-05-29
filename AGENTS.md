# Repository Guidelines

## Project Structure & Module Organization
This repository is a Flutter app with Firebase Functions support.

- `lib/`: Main Flutter application code.
- `test/`: Widget and unit tests (`*_test.dart`).
- `assets/`: Static assets referenced by `pubspec.yaml`.
- `functions/`: Firebase Cloud Functions (Node.js).
- Platform folders: `android/`, `ios/`, `web/`, `macos/`, `windows/`.

Do not commit generated artifacts such as `build/`, `.dart_tool/`, or `functions/node_modules/`.

## Build, Test, and Development Commands
Run commands from the repo root unless noted.

- `flutter pub get`: Install Flutter dependencies.
- `flutter run`: Launch on a connected device/emulator.
- `flutter analyze`: Run static analysis with `flutter_lints`.
- `flutter test`: Execute all Dart tests in `test/`.
- `flutter build apk` / `flutter build ios` / `flutter build web`: Build release artifacts.
- `cd functions && npm install`: Install Cloud Functions dependencies.
- `cd functions && npm run serve`: Start local Firebase emulators.
- `cd functions && npm run deploy`: Deploy Cloud Functions.

## Coding Style & Naming Conventions
- Use Dart formatting: `dart format .` before opening a PR.
- Follow lint rules in `analysis_options.yaml`.
- Dart naming:
  - Files: `snake_case.dart`
  - Classes/Widgets: `UpperCamelCase`
  - Methods/variables: `lowerCamelCase`
- Keep UI components small and composable; prefer clear widget extraction over deeply nested build methods.

## Testing Guidelines
- Place tests under `test/` and suffix files with `*_test.dart`.
- Prefer focused `testWidgets(...)` cases that validate one behavior per test.
- Run `flutter test` locally before submitting changes.
- For Functions changes, verify with `npm run serve` and confirm expected emulator behavior.

## Commit & Pull Request Guidelines
Git history is not established yet, so use Conventional Commits (for example: `feat: add meal reminder flow`, `fix: handle null auth state`).

For each PR include:
- A short summary of what changed.
- Affected areas (for example `lib/features/auth`, `functions/src`).
- Manual verification steps and command output where relevant.
- Screenshots/GIFs for UI updates.
- Linked issue/task when available.

Never commit secrets (Firebase credentials, `.env` values, API keys).
