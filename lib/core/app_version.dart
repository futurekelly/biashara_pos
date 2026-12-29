/// The app version shown in Settings → About.
///
/// Kept in one place so a release build can never display a stale version.
/// MUST match `version:` in pubspec.yaml (name+build). Bump both together:
///
/// - bug fixes / migrations only  → +build
/// - new user-facing features     → minor
const String appVersion = '1.0.5+11';

/// The database schema this build expects; shown nowhere in the UI, but the
/// pair lets a tester confirm which build is installed.
const int appSchemaVersion = 8;
