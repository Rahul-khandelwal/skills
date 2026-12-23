# Modern Java Skill (`modern-java`) Specification

## Problem Statement

Developers using AI coding agents on Java codebases run into four recurring problems:

1. **Outdated idiom generation**: Agents frequently default to legacy Java 8 patterns (such as index-based `list.get(list.size() - 1)`, verbose POJOs, `Collections.unmodifiableList(...)`, or legacy concurrency primitives) even when the project targets Java 11, 17, 21, or 25.
2. **Broken assumptions in multi-module and polyglot monorepos**: Legacy monorepos often mix multiple languages alongside Java modules targeting different JDK versions (for example, a legacy Java 11 billing module beside a Java 21 service). Repo-root checks or global `JAVA_HOME` assumptions cause agents to emit APIs that fail to compile in the target module.
3. **Unsafe preview features and aggressive refactoring**: Without explicit build checks, agents either emit preview/incubator APIs when `--enable-preview` is not enabled or rewrite large swaths of untouched legacy code—breaking JPA/Hibernate proxies, Jackson serialization contracts, gRPC/Protobuf boundaries, or formatting/lint rules.
4. **Wasteful or failing build verification**: Agents often ignore Maven/Gradle wrappers, fail when wrappers are absent, or trigger slow full-monorepo builds instead of targeted module builds and configured static analysis checks.

## Solution

Provide a lightweight, cross-agent `modern-java` skill built around progressive disclosure and deterministic module-level JDK detection:

- **Lightweight entrypoint**: Guides the agent to detect the effective JDK version of the active module before reading or writing Java code, then load only the relevant version guidance.
- **Deterministic zero-dependency detector**: Resolves the active module's JDK version and `--enable-preview` status by walking upward from the target file to the nearest Maven or Gradle build configuration before falling back to toolchain files and the system runtime.
- **Cumulative LTS reference modules**: Covers Java 11, 17, 21, and 25 cleanly without duplicating earlier guidance, while mapping intermediate non-LTS versions and legacy Java 8 modules to safe floors.
- **Conservative modernization & wrapper-first verification**: Enforces the latest finalized idioms of the detected JDK for all new and modified code while preserving legacy contracts and running targeted module builds, tests, and configured linters/formatters (using wrappers when present and `mvn`/`gradle` directly when absent).

## User Stories

1. As a Java developer working in a standalone Java based microservice, I want the AI agent to automatically detect the Java version from my build file and use idioms respective the identified Java version such as `List.getLast()`, pattern matching for `switch`, and virtual threads for Java 21, so that newly generated code is idiomatic without manual prompting.
2. As a Java developer working in a multi-language legacy monorepo, I want the agent to resolve the JDK version from the nearest enclosing Maven or Gradle module rather than the repository root, so that a Java 11 module never receives Java 21 syntax or APIs.
3. As a developer maintaining a monorepo with Java 11, Java 17, and Java 21 services side by side, I want the agent to re-evaluate the target JDK when switching between modules, so that each service gets code tailored to its own configured Java release.
4. As a developer whose local `JAVA_HOME` is Java 25 while the project build targets Java 17, I want the build configuration's target/release version to ALWAYS take precedence over the local runtime, so that generated code compiles in CI and on teammates' machines.
5. As a Maven user, I want the detector to recognize `<maven.compiler.release>`, `<maven.compiler.source>`, `<maven.compiler.target>`, `<java.version>`, `maven-compiler-plugin` configuration, and inherited parent POM properties, so that any standard Maven version declaration is detected accurately.
6. As a Gradle user (Groovy or Kotlin DSL), I want the detector to recognize `JavaLanguageVersion.of(...)`, `jvmToolchain(...)`, `sourceCompatibility`, `targetCompatibility`, `gradle/libs.versions.toml`, and convention plugins in `buildSrc` or `build-logic`, so that modern and legacy Gradle builds are both supported.
7. As a developer working in a module without explicit compiler release flags in its local build file, I want detection to fall back cleanly to toolchain version files (`.sdkmanrc`, `.tool-versions`, `mise.toml`, `.java-version`) and finally `java -version`, so that the skill still infers a sensible JDK tier.
8. As a developer on a Java project (Java 11 to Java 25) without `--enable-preview` configured, I want the agent to avoid generating preview or incubator features by default, so that compilation never fails due to disabled preview flags.
9. As a developer on a project that explicitly enables `--enable-preview` in Maven or Gradle compiler arguments, I want the agent to detect that flag and allow preview features applicable to that JDK when appropriate, so that intentional preview adoption is supported.
10. As a developer maintaining a module on an intermediate non-LTS version (such as Java 19, 22, 23, 24, or post-25 non-LTS releases), I want the skill to map safely to the highest covered LTS tier up to Java 25 (or verify exact APIs), so that no unavailable or unverified APIs are emitted.
11. As a developer touching a legacy Java 8 module inside an older monorepo, I want the skill to recognize the Java 8 floor and refrain from emitting Java 11+ features there, so that legacy modules remain compilable.
12. As an agent operator concerned about context window budget, I want the skill entrypoint to stay concise and load only the cumulative LTS reference files up to the detected JDK tier, so that token overhead stays minimal in polyglot repositories.
13. As a developer using multiple AI coding tools (Antigravity, Claude Code, Cursor, Codex, or the `skills` CLI), I want the skill to adhere to the open Agent Skills specification without harness-specific lock-in, so that our team can share one skill across tools.
14. As a developer running in minimal Linux/macOS environments, containers, WSL, or Windows Git Bash, I want the JDK detection script to rely only on zero-dependency POSIX shell utilities and handle CRLF line endings cleanly, so that it runs reliably without requiring extra runtimes or packages.
15. As a developer running in a native Windows PowerShell or CMD environment without Git Bash or WSL, I want the skill to provide clear manual build-file inspection steps as a fallback when the POSIX shell script cannot run, so that JDK detection still succeeds on Windows without maintaining a duplicate script.
16. As a developer editing a legacy class in a monolith, I want the agent to apply modern JDK idioms to newly written and modified lines without rewriting unrelated surrounding legacy code, so that pull requests stay focused and reviewable.
17. As a developer with framework, serialization, and ABI contracts (JPA entities, Jackson DTOs, gRPC/Protobuf types, public module boundaries), I want the agent to preserve those contracts instead of blindly converting them into records or breaking binary/framework assumptions, so that runtime behavior stays intact.
18. As a developer building a greenfield microservice with Spring Boot, Quarkus, Micronaut, or plain JDK libraries, I want the skill to respect my existing framework stack without forcing a different framework choice, so that core Java improvements integrate seamlessly.
19. As a developer working in a repo with Maven/Gradle wrappers (`./mvnw` or `./gradlew` on Unix/Git Bash/WSL, and `mvnw.cmd` or `gradlew.bat` on Windows), I want the agent to prefer those platform-appropriate wrappers when compiling and testing changes, so that builds use the project's pinned build tool version.
20. As a developer working in a repo or module without Maven/Gradle wrappers checked in, I want the agent to fall back to `mvn` or `gradle` commands directly to compile, build, and test, so that verification still succeeds when wrappers are absent.
21. As a monorepo developer, I want the agent to run targeted module builds and tests (such as module-scoped Maven or Gradle tasks) rather than triggering an entire monorepo build after every edit, so that feedback loops remain fast.
22. As a microservice developer, I want the agent to run the full service build and test suite after edits, so that cross-package regressions are caught immediately.
23. As a developer whose project enforces Spotless, SpotBugs, Checkstyle, ErrorProne, PMD, or ArchUnit, I want the skill to instruct the agent to respect those rules and run the configured verification checks, so that generated code passes CI quality gates on the first try.

## Implementation Decisions

- **Open Agent Skills Package Architecture**: Package the skill under the repository's standard skills collection using the open Agent Skills specification (YAML frontmatter `name` and `description` plus progressive-disclosure subdirectories for version references and helper scripts), ensuring compatibility across Antigravity, Claude Code, Cursor, Codex, and the `skills` CLI.
- **Progressive Disclosure & Cumulative Reference Model**: Keep the main skill instruction document focused on workflow, detection orchestration, quick legacy-to-modern replacement mappings, editing boundaries, and build verification. Store version-specific language and standard-library idioms in cumulative delta reference modules for Java 11, Java 17, Java 21, and Java 25 so earlier features are never duplicated across files; instruct the agent to read references cumulatively up to the detected tier.
- **Module-First JDK & Preview Detection**: Implement a zero-dependency POSIX shell detector (supporting Linux, macOS, containers, WSL, and Windows Git Bash, with CRLF-safe parsing for Windows-authored files) with strict upward-walking module precedence:
  1. Nearest enclosing Maven or Gradle build descriptor (inspecting compiler release/source/target properties, toolchain blocks, parent POMs, Gradle version catalogs, and `buildSrc`/`build-logic` convention definitions).
  2. Repository-level toolchain pin files (`.sdkmanrc`, `.tool-versions`, `mise.toml`, `.java-version`).
  3. Active system `java -version` runtime as final fallback.
  4. Explicit detection of `--enable-preview` compiler arguments in the active module; preview features remain disabled unless explicitly configured.
  Include documented manual build-file inspection steps in the main skill instructions so native Windows PowerShell/CMD environments (without Git Bash/WSL) and constrained sandboxes fall back reliably without duplicating script logic.
- **Version Tier Mapping & Legacy Floor**: Support explicit LTS tiers for 11, 17, 21, and 25 (the latest released LTS). Map intermediate non-LTS releases—and any post-25 releases until future LTS support is added—downward to the highest covered LTS tier as a safe baseline, and enforce a conservative Java 8 floor when legacy Java 8 is detected.
- **Core Java + Repo Topology Scope**: Restrict guidance to Java language features, `java.*` standard library APIs, concurrency idioms, and build/repository topology awareness (greenfield microservices vs. polyglot legacy monorepos). Explicitly avoid prescribing application frameworks or duplicating multi-language monolith feature workflows.
- **Modernization & Legacy Boundary Policy**: Require the target JDK's newest available idioms for all newly created files and modified lines, while forbidding unrequested refactors of untouched legacy code and requiring preservation of framework, serialization, and cross-module/cross-language ABI contracts (JPA entities, Jackson DTOs, gRPC/Protobuf schemas, JNI/FFI).
- **Wrapper-First Verification & Quality Gates**: Standardize verification on platform-appropriate wrapper-first execution (`mvnw` / `gradlew` on Unix/Git Bash/WSL and `mvnw.cmd` / `gradlew.bat` on Windows) with automatic fallback to `mvn` / `gradle` when wrappers are absent; require module-targeted execution in monorepos and full-suite execution in standalone microservices; require running and satisfying configured Spotless, SpotBugs, Checkstyle, ErrorProne, PMD, and ArchUnit checks.

## Testing Decisions

- **Primary Testing Seam (Detector CLI External Behavior)**: Test the JDK detector script at its highest public seam—invoking it as a black-box CLI executable against temporary synthetic repository fixtures and asserting only on external outputs (detected Java major version, resolved tier, preview flag state, detection source/scope, and exit code), rather than testing internal shell helper functions.
- **Fixture Matrix Coverage**: Exercise the detector seam across:
  - Standalone Maven and Gradle microservices (Groovy and Kotlin DSL).
  - Multi-module Maven projects inheriting Java versions from a parent POM.
  - Gradle projects using `libs.versions.toml` and `buildSrc`/`build-logic` toolchains.
  - Polyglot legacy monorepos containing multiple services targeting different Java versions alongside non-Java directories.
  - Modules with `--enable-preview` enabled vs. omitted.
  - Fallback precedence when build descriptors omit Java versions and toolchain files (`.sdkmanrc`, `.tool-versions`, `mise.toml`, `.java-version`) or `java -version` apply.
  - Windows-authored build and toolchain files with CRLF (`\r\n`) line endings.
- **Skill Package Validation Seam**: Validate structural integrity of the skill entrypoint and references (valid YAML frontmatter, existence of every relative reference/script link, and no broken links) as an external contract check.
- **Prior Art**: This repository currently contains only a README and has no existing test suite or prior test art; adding a self-contained shell fixture test runner establishes the initial verification seam.

## Out of Scope

- Prescribing or teaching opinionated application frameworks (Spring Boot, Quarkus, Micronaut, Hibernate) beyond respecting their existing constraints.
- Multi-language end-to-end monolith feature delivery workflows (planned separately in the repository README).
- Automated repo-wide migration campaigns or OpenRewrite recipe generation unless explicitly requested by a user.
- Emitting preview or incubator Java features when `--enable-preview` is not explicitly configured in the target module.
- Upgrading a project's configured JDK version or modifying build toolchains when the user only asked for feature/bug-fix code changes.
- Supporting unreleased or future Java versions beyond Java 25 (such as Java 29), which will be added only once released.

## Further Notes

- Java 25 is the latest LTS release supported by this specification; support for Java 29 can be added as an additional cumulative reference module and tier update once it reaches GA.
- Per the `/to-spec` skill workflow, this specification was written directly to `SPEC-phase1.md` in the repository before implementation; if you also want specs published automatically to an issue tracker with triage labels, run `/setup-matt-pocock-skills` to configure the project's tracker vocabulary.
