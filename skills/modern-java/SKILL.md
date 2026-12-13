---
name: modern-java
description: Detects the target JDK version of a Maven or Gradle Java project and guides the agent to write idiomatic modern Java code and verify builds with wrappers. Use when reading, writing, or modifying Java code in Maven or Gradle projects.
---

# Modern Java

Write idiomatic Java tailored to the project's configured JDK version rather than defaulting to legacy Java 8 patterns or assuming the local `JAVA_HOME` matches the build target.

## 1. Detect the Target JDK

Run the zero-dependency POSIX shell detector against the target `.java` file or module directory before writing or reviewing Java code (works on Linux, macOS, containers, WSL, and Windows Git Bash):

```sh
sh skills/modern-java/scripts/detect-jdk.sh <target-path>
```

See [scripts/detect-jdk.sh](scripts/detect-jdk.sh).

The detector walks upward from `<target-path>` to the nearest enclosing build module and prints `key=value` output:
- `major_version`: Configured Java major version (for example, `11`).
- `tier`: Resolved LTS reference tier (`11`).
- `source`: Build descriptor, toolchain pin file, or runtime used for detection.
- `module_path`: Resolved path to the enclosing module directory.

Precedence order (build configuration always overrides `JAVA_HOME` and `java -version`):
1. Nearest enclosing `pom.xml` (including `<parent>` POM inheritance and `${...}` properties) or `build.gradle` / `build.gradle.kts` (including `gradle/libs.versions.toml` and `buildSrc` / `build-logic` conventions).
2. Toolchain pin files in precedence order: `.sdkmanrc`, `.tool-versions`, `mise.toml`, `.java-version`.
3. Active runtime `java -version` (`JAVA_HOME`, then `PATH`).

### Native Windows Fallback (PowerShell / CMD)

When POSIX `sh` is unavailable (native Windows PowerShell or CMD without Git Bash or WSL), inspect files manually in the same precedence order from the target file upward:

1. **Maven (`pom.xml`)**: Walk upward to the nearest `pom.xml` (and follow `<parent><relativePath>` or `../pom.xml`). Check `<maven.compiler.release>`, `<maven-compiler-plugin>` `<release>`/`<source>`/`<target>`, `<maven.compiler.source>`, `<maven.compiler.target>`, and `<java.version>`, resolving any `${...}` property values.
2. **Gradle (`build.gradle` / `build.gradle.kts`)**: Walk upward to the nearest build script. Check `JavaLanguageVersion.of(...)`, `jvmToolchain(...)`, `options.release`, `sourceCompatibility`, and `targetCompatibility`, plus `gradle/libs.versions.toml` (`[versions]`) and `buildSrc` / `build-logic` convention plugins if not specified inline.
3. **Toolchain pin files**: If the build file omits a Java version, check `.sdkmanrc`, then `.tool-versions`, then `mise.toml`, then `.java-version`.
4. **Runtime fallback**: Only if none of the above specifies a version, run `java -version`.

## 2. Load Cumulative Reference Guidance

Load the reference file corresponding to the resolved `tier` so you use the latest finalized idioms supported by the build:

- **Java 11 (`tier=11`)**: Read [references/java-11.md](references/java-11.md) for finalized JDK 9–11 language features and standard-library APIs.

Do not emit features from newer Java releases than the detected `major_version`.

## 3. Verify with Wrapper-First Builds

After making edits, compile and run tests using the project's platform-appropriate wrapper when present, falling back to `mvn` or `gradle` directly when wrappers are absent:

- **Unix / macOS / WSL / Git Bash**:
  - Maven: `./mvnw` if `mvnw` exists; otherwise `mvn`.
  - Gradle: `./gradlew` if `gradlew` exists; otherwise `gradle`.
- **Native Windows (PowerShell / CMD)**:
  - Maven: `mvnw.cmd` (or `.\mvnw.cmd` in PowerShell) if `mvnw.cmd` exists; otherwise `mvn`.
  - Gradle: `gradlew.bat` (or `.\gradlew.bat` in PowerShell) if `gradlew.bat` exists; otherwise `gradle`.

Match verification scope to the repository topology:
- **Standalone microservices**: Run the full service test suite from `module_path` (for example, `./mvnw test` / `mvnw.cmd test` or `./gradlew test` / `gradlew.bat test`).
- **Multi-module / polyglot monorepos**: Run targeted builds and tests for the active module from the wrapper root rather than rebuilding the entire monorepo (for example, `./mvnw -pl <module-relative-path> -am test` or `./gradlew :<module-gradle-path>:test`, using `mvnw.cmd` / `gradlew.bat` on Windows).
