# Local patch of `mic_stream` 0.7.2

This is a copy of [`mic_stream` 0.7.2](https://pub.dev/packages/mic_stream)
with a patched `android/build.gradle`. It replaces the pub.dev package through
`dependency_overrides` in the project `pubspec.yaml`.

## Why

Flutter 3.50 requires Gradle 9 / Android Gradle Plugin 9. The published
package (0.7.2 and 0.7.3-dev) does not build with them:

- `jcenter()` was removed in Gradle 9.
- `buildscript { classpath 'com.android.tools.build:gradle:3.5.0' }` conflicts
  with the AGP applied by the app.
- `lintOptions` is no longer available (now `lint`).

## What changed

`android/build.gradle`: removed `buildscript`/`jcenter()`, `lintOptions`
→ `lint`, `compileSdk 36`, `minSdk 24` (same as the app), Java 17.
Removed `android/src/main/kotlin/.../MicStreamPlugin.kt`: a legacy duplicate
(Flutter v1 embedding, `Registrar`) that was never compiled because the original
`build.gradle` did not apply the Kotlin plugin. Flutter 3.50 applies Kotlin to
every plugin, so it started failing to compile. The registered plugin class is
the Java one (`com.code.aaron.micstream.MicStreamPlugin`).
Removed from `MicStreamPlugin.java` the `registerWith(Registrar)` method and its
import: the legacy v1 plugin registration API no longer exists in current
Flutter engines. Registration still works through `onAttachedToEngine`.
Dart and iOS sources are untouched. Also removed from the copy: the
example app, tests, the macOS platform and the Gradle wrapper.

## License

`mic_stream` is **GPL-3.0** (see `LICENSE`). The project owner decided this is
acceptable because the app is not meant for app stores. **If that changes
(Google Play / App Store), this dependency must be replaced** (for example by
the `record` package) before distributing the app.

## Removing this patch

When `mic_stream` publishes a Gradle 9 compatible version, or the package is
replaced, delete this folder and the `mic_stream` entry in
`dependency_overrides`.
