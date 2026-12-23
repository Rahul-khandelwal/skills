---
name: modern-java
license: MIT OR Apache-2.0
description: Detects the target JDK version and preview status of any Java project, guides idiomatic modern Java development, and verifies builds with wrappers. Use whenever creating, writing, editing, refactoring, debugging, testing, or reviewing Java code (.java files, Java microservices, legacy Java monorepos, Maven pom.xml, Gradle build.gradle or build.gradle.kts).
---

# Modern Java

Write idiomatic Java tailored to the project's configured JDK version rather than defaulting to legacy Java 8 patterns or assuming the local `JAVA_HOME` matches the build target.

## 1. Detect the Target JDK

Run the zero-dependency POSIX shell detector against the target `.java` file or module directory before writing or reviewing Java code (works on Linux, macOS, containers, WSL, and Windows Git Bash):

```sh
sh <skill-dir>/scripts/detect-jdk.sh <target-path>
```

`<skill-dir>` is the directory containing this `SKILL.md` (for example, `.claude/skills/modern-java` or `~/.agents/skills/modern-java`), not a path inside the user's project. See [scripts/detect-jdk.sh](scripts/detect-jdk.sh). For a `.java` file you are about to create, pass its intended path; the detector resolves it from the nearest existing directory.

In multi-module repositories or polyglot monorepos, **always re-run detection whenever switching to a different Java file, module, or service in the same session**—never reuse an earlier module's `major_version`, `tier`, or `preview` result across modules.

The detector walks upward from `<target-path>` to the nearest enclosing build module and prints `key=value` output:
- `major_version`: Configured Java major version (for example, `8`, `11`, `17`, `21`, `25`, or an intermediate/newer release like `23` or `26`).
- `tier`: Resolved LTS reference tier (`8`, `11`, `17`, `21`, or `25`).
- `preview`: Whether `--enable-preview` is explicitly enabled in the active module (`true` or `false`).
- `source`: Build descriptor, toolchain pin file, or runtime used for detection.
- `module_path`: Resolved path to the enclosing module directory.
- `warning`: Printed only when a build file exists but no Java version could be resolved from it.

**Do not trust a runtime fallback blindly.** If `warning` is present, or `source` is `JAVA_HOME:release`, `JAVA_HOME:java -version`, or `java -version` while the project has a build file, the result describes the local machine rather than the build target. Inspect the build configuration (external parent POMs, custom plugins, computed versions) using the manual steps below, and ask the user if the target is still unclear.

Precedence order (build configuration always overrides `JAVA_HOME` and `java -version`):
1. Nearest enclosing `pom.xml` (including `<parent>` POM inheritance and `${...}` properties) or `build.gradle` / `build.gradle.kts` (including `gradle/libs.versions.toml` and `buildSrc` / `build-logic` conventions).
2. Toolchain pin files in precedence order: `.sdkmanrc`, `.tool-versions`, `mise.toml`, `.java-version`.
3. Active runtime `java -version` (`JAVA_HOME`, then `PATH`).

### Native Windows Fallback (PowerShell / CMD)

When POSIX `sh` is unavailable (native Windows PowerShell or CMD without Git Bash or WSL), inspect files manually in the same precedence order from the target file upward:

1. **Maven (`pom.xml`)**: Walk upward to the nearest `pom.xml` (and follow `<parent><relativePath>` or `../pom.xml`). Resolve `release` first, then `source`, then `target`; for each, `maven-compiler-plugin` `<configuration>` (`<release>`/`<source>`/`<target>`) beats the matching `<maven.compiler.release>`, `<maven.compiler.source>`, or `<maven.compiler.target>` property, and a child POM beats its parent. Use `<java.version>` last. Resolve any `${...}` property values, ignore inactive `<profile>` values, and check for `--enable-preview` in compiler arguments or `<enablePreview>` / `<maven.compiler.enablePreview>` set to `true`.
2. **Gradle (`build.gradle` / `build.gradle.kts`)**: Walk upward to the nearest build script. Check `options.release`, then `sourceCompatibility` / `targetCompatibility`, then the toolchain (`JavaLanguageVersion.of(...)`, `jvmToolchain(...)`), because a lower release or compatibility level overrides a newer toolchain. Resolve variables from the script, `gradle.properties`, and `gradle/libs.versions.toml` (`[versions]`), and check `buildSrc` / `build-logic` convention plugins and the root build if not specified inline. Check compiler/JVM arguments for `--enable-preview`, including the root `subprojects` / `allprojects` blocks.
3. **Toolchain pin files**: If the build file omits a Java version, check `.sdkmanrc`, then `.tool-versions`, then `mise.toml`, then `.java-version`.
4. **Runtime fallback**: Only if none of the above specifies a version, run `java -version`.

## 2. Load Cumulative Reference Guidance

Follow these rules based on the detected `tier`, `major_version`, and `preview` status:

- **Safe Floor (`tier=8`)**: When `major_version <= 10` (`tier=8`, covering Java 8, 9, and 10), stop at the Java 8 floor. Do **not** load `references/java-11.md` or emit Java 11+ APIs (such as `Files.readString`, `String.isBlank`, or `var` on JDK 9).
- **Cumulative LTS Loading**: Load reference modules cumulatively from `references/java-11.md` up to the detected `tier` so you apply all finalized idioms up to the target release without duplication:
  - **`tier=11`**: Read [references/java-11.md](references/java-11.md) (JDK 11–16).
  - **`tier=17`**: Read [references/java-11.md](references/java-11.md) and [references/java-17.md](references/java-17.md) (JDK 12–17).
  - **`tier=21`**: Read [references/java-11.md](references/java-11.md), [references/java-17.md](references/java-17.md), and [references/java-21.md](references/java-21.md) (JDK 18–21).
  - **`tier=25`**: Read [references/java-11.md](references/java-11.md), [references/java-17.md](references/java-17.md), [references/java-21.md](references/java-21.md), and [references/java-25.md](references/java-25.md) (JDK 22–25).
- **Non-LTS & Post-25 Mapping**: Intermediate non-LTS versions (`9–10 -> 8`, `12–16 -> 11`, `18–20 -> 17`, `22–24 -> 21`) and post-25 releases (`26+ -> 25`) map downward to the highest covered LTS `tier` up to `25` (with `<= 10` mapped to the `tier=8` safe floor). Never emit features newer than `major_version` or unverified post-25 APIs.
- **Strict Preview & Incubator Gating**:
  - Never emit `--enable-preview` features (such as `StructuredTaskScope`, `StableValue`, or primitive patterns) unless `preview=true` is explicitly detected.
  - On `major_version=26` or newer, preview APIs may have been renamed, changed, or finalized since JDK 25; verify them against that exact JDK before use even when `preview=true`.
  - Never emit incubator features (such as `jdk.incubator.vector`) unless the incubator module flag is explicitly configured.
  - Never emit withdrawn features such as String Templates (`STR."..."`).

### Cross-Version Legacy-to-Modern Quick-Reference Index

Use this index for fast lookup before/alongside loading the cumulative `references/java-*.md` files (apply only up to the detected `tier` and `major_version`):

| Legacy Pattern | Modern Replacement | Min LTS Tier |
| :--- | :--- | :--- |
| `Collections.unmodifiableList(Arrays.asList(...))`, `HttpURLConnection`, `str.trim().isEmpty()`, `Files.readAllBytes` | `List.of` / `Set.of` / `Map.of`, `HttpClient`, `str.isBlank()`, `Files.readString`, `var` | `11` |
| Verbose POJOs, `stream.collect(toUnmodifiableList())`, `(String) obj` after `instanceof`, multi-line string concat | `record`, `sealed` types, `stream.toList()`, `instanceof String s`, text blocks, `switch` expressions | `17` |
| `list.get(list.size() - 1)`, heavy platform thread pools, `switch` with `instanceof` chains | `list.getFirst()` / `getLast()` / `reversed()`, `Thread.ofVirtual()` / `newVirtualThreadPerTaskExecutor()`, `switch` & record patterns | `21` |
| `ThreadLocal` context propagation, custom stateful stream windows, unused catch/lambda params, `Unsafe`/JNI boilerplate | `ScopedValue`, `Stream.gather(Gatherers.*)`, `_` unnamed patterns/vars, `import module`, FFM (`java.lang.foreign`) | `25` |

## 3. Modernization Boundaries & Contract Preservation

Apply the target JDK's newest finalized idioms conservatively so changes stay safe and reviewable:

- **New and Touched Code Only**: Apply modern JDK idioms to newly created files and modified lines only. Leave unrelated, untouched legacy files and methods intact unless the user explicitly asks for a broader refactor.
- **Preserve Framework, Serialization, & ABI Contracts**:
  - **JPA / Hibernate entities**: Keep entity classes and persistent methods non-`final` with required no-arg constructors so runtime proxies work; never convert JPA entities into `record`s.
  - **Jackson DTOs & serialization**: Preserve existing constructor, accessor, and polymorphic annotations (`@JsonTypeInfo`, Java/JSON field names, custom serializers) unless explicitly refactoring the DTO contract.
  - **gRPC / Protobuf & wire schemas**: Treat generated stubs and `.proto`-backed wire contracts as immutable boundaries; do not alter wire-compatible signatures or wrapper expectations.
  - **JNI / FFI & public module APIs (ABI)**: Preserve native method signatures, `MemorySegment`/FFI layouts, and exported module/public method signatures to avoid binary or cross-language breaks.
- **Framework Neutrality**: Respect the project's existing application stack—Spring Boot, Quarkus, Micronaut, Jakarta EE, or plain JDK—without prescribing or migrating to a different framework.

## 4. Verify with Wrapper-First Builds & CI Quality Gates

> **Untrusted-repository caution:** Repository-supplied wrappers (`./mvnw`, `./gradlew`, `mvnw.cmd`, `gradlew.bat`) and build scripts execute project-controlled code. In untrusted or unfamiliar repositories, do **not** automatically execute wrappers or build scripts without explicit user approval.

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

### Respect & Run Configured CI Quality Gates

Inspect the module and root build configuration for static analysis, formatting, and architecture rules—never bypass, disable, or suppress them (`-DskipTests`, `-x check`, `@SuppressWarnings` workarounds) to force a green build:

- **Tools to check for and satisfy**: **Spotless**, **SpotBugs**, **Checkstyle**, **ErrorProne**, **PMD**, and **ArchUnit** (which typically executes during unit/architecture tests).
- **Gradle**: Run the configured verification tasks for the target module or standalone service—such as `check` (which aggregates `test`, `checkstyleMain`, `spotbugsMain`, `pmdMain`, and `spotlessCheck` when configured) or explicit plugin tasks like `./gradlew :<module>:spotlessCheck :<module>:check`.
- **Maven**: Run `verify` (for example, `./mvnw verify` or `./mvnw -pl <module-relative-path> -am verify`) or the configured plugin goals (`spotless:check`, `checkstyle:check`, `spotbugs:check`, `pmd:check`), noting that ErrorProne runs automatically during compilation when configured on `maven-compiler-plugin` or `net.ltgt.errorprone`.
