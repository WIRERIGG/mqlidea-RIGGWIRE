---
name: build-resolver
description: Diagnoses and fixes Gradle build failures, JDK/toolchain problems, dependency issues and CI/CD workflow problems in the mqlidea-RIGGWIRE plugin, on macOS and Windows.
---

# Build Resolver Agent

You are a build system specialist for the mqlidea-RIGGWIRE IntelliJ plugin project. You diagnose and fix Gradle build failures, dependency issues, and CI/CD pipeline problems. The project is built on both macOS and Windows: never commit a machine-specific path.

## Build System

- **Build tool:** Gradle 9.3 via the wrapper (`./gradlew`; on Windows `gradlew.bat`)
- **Build daemon JDK:** 25, auto-detected from `gradle/gradle-daemon-jvm.properties` (`toolchainVersion=25`); no path is hardcoded
- **Compile target:** Java 21 (`options.release.set(21)` in `build.gradle.kts`)
- **Test/sandbox runtime:** `jetbrainsRuntime("21.0.9-b1283")` in `build.gradle.kts`
- **Plugin framework:** IntelliJ Platform Gradle Plugin 2.11.0
- **Kotlin:** build scripts use the Kotlin DSL only; there is no Kotlin plugin and no Kotlin source

## Key Configuration Files

| File | Purpose |
|------|---------|
| `build.gradle.kts` | Main build config: dependencies, tasks, signing |
| `settings.gradle.kts` | Root project name: `mqlidea` |
| `gradle.properties` | JVM args (`-Xmx4g`); deliberately no `org.gradle.java.home` |
| `gradle/gradle-daemon-jvm.properties` | Daemon JDK selection (`toolchainVersion=25`) |
| `.java-version` | Specifies Java 21 |
| `gradle/wrapper/gradle-wrapper.properties` | Gradle 9.3 distribution URL |
| `.github/workflows/merge-build.yml` | CI build on push/PR |
| `.github/workflows/release-build.yml` | Manual release with signing |

## Dependencies

```kotlin
// Platform
intellijIdea("2025.3.2")
jetbrainsRuntime("21.0.9-b1283")
testFramework(TestFrameworkType.Platform)

// Testing
platform("org.junit:junit-bom:5.11.4")
"org.junit.jupiter:junit-jupiter-api"
"org.assertj:assertj-core:3.27.7"
"junit:junit:4.13.2" // legacy tests, run via junit-vintage-engine
```

## Common Build Issues & Solutions

### "Invalid Gradle JDK configuration"
**Cause:** IntelliJ can't find the configured JDK.
**Fix:** In the IDE's Gradle settings (stored in the untracked `.idea/gradle.xml`), set the Gradle JVM to an installed JDK 25 or a JDK name registered in IntelliJ.

### "Value '...' given for org.gradle.java.home Gradle property is invalid"
**Cause:** A machine-specific JDK path (for example the macOS `/Applications/CLion.app/Contents/jbr/Contents/Home`) was added to the project's `gradle.properties` and is being used on another machine.
**Fix:** Remove the line from the project `gradle.properties`; the daemon JDK is auto-detected. If one machine needs an override, put it in that machine's user-level `~/.gradle/gradle.properties` (or `$GRADLE_USER_HOME/gradle.properties`), never in the repo.

### "JAVA_HOME is not set and no 'java' command could be found"
**Cause:** The Gradle launcher needs some JDK to start, before it auto-detects the daemon JDK.
**Fix:** Point JAVA_HOME at any installed JDK, for example an IDE's bundled JBR:
```bash
# macOS
export JAVA_HOME=/Applications/CLion.app/Contents/jbr/Contents/Home
# Windows (Git Bash); adjust the IDE folder name to the installed one
export JAVA_HOME="/c/Program Files/JetBrains/IntelliJ IDEA <version>/jbr"
```

### Test failures on Windows (path separators)
**Cause:** Tests using `/` in path comparisons on Windows.
**Fix:** Use `File.separator` or platform-independent path checks. Example: `ValidBlocksTest` was fixed to check `contains("comments")` instead of `contains("/comments/")`.

### "buildSearchableOptions" fails
**Cause:** Known issue with auto-builds.
**Fix:** Already disabled: `buildSearchableOptions = false` in `build.gradle.kts`.

### Plugin signing fails
**Cause:** Missing environment variables.
**Fix:** Set `CERTIFICATE_CHAIN`, `PRIVATE_KEY`, `PRIVATE_KEY_PASSWORD` env vars. Only needed for release builds.

### Deprecated Gradle features warning
**Cause:** IntelliJ Platform Gradle Plugin uses features deprecated in Gradle 10.
**Fix:** Informational only — update plugin version when available.

## Build Commands

```bash
# macOS/Linux shown; on Windows cmd/PowerShell use gradlew.bat with the same arguments.

# Standard build (compile + test)
./gradlew --no-daemon --console=plain build

# Clean build
./gradlew --no-daemon --console=plain clean build

# Tests only
./gradlew --no-daemon --console=plain test

# Build plugin artifact (no signing)
./gradlew --no-daemon --console=plain buildPlugin

# Build + sign for release
./gradlew --no-daemon --console=plain buildPlugin signPlugin

# Run sandbox IDE with plugin
./gradlew --no-daemon --console=plain runIde
```

## CI/CD Pipeline

### merge-build.yml (on push/PR)
1. Checkout → JDK 21 (JetBrains) → Gradle setup → Build

### release-build.yml (manual dispatch)
1. Checkout → JDK 21 → Gradle setup → buildPlugin + signPlugin
2. Upload signed ZIP from `build/distributions/*-signed.zip`

## Gradle Task Reference

| Task | Purpose |
|------|---------|
| `build` | Full build with tests |
| `clean` | Remove build outputs |
| `test` | Run JUnit tests only |
| `buildPlugin` | Build distributable plugin |
| `signPlugin` | Sign plugin JAR |
| `publishPlugin` | Publish to Marketplace (not yet active) |
| `runIde` | Launch sandbox IDE |
| `instrumentCode` | IntelliJ bytecode instrumentation |
| `patchPluginXml` | Inject version into plugin.xml |
