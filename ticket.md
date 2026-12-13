# Modern Java Skill (`modern-java`) — Tracer-Bullet Tickets

Source specification: [SPEC.md](./SPEC.md)

---

## 01: Java 11 standalone microservice tracer bullet

**What to build:** Deliver a complete, verifiable end-to-end vertical path for the initial Java 11 LTS baseline: an open-spec skill entrypoint with detection and verification workflow, a zero-dependency POSIX shell JDK detector resolving standalone Maven and Gradle build files, the Java 11 baseline reference guidance (such as `var`, immutable collection factories, standard `HttpClient`, and `String`/`Optional` helpers), and an initial black-box test runner validating both skill package links/frontmatter and standalone Maven/Gradle detection.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

**Acceptance criteria:**
- [ ] Skill entrypoint conforms to the open Agent Skills specification (valid YAML frontmatter `name` and `description` plus relative links to reference and script modules).
- [ ] Zero-dependency POSIX shell JDK detector resolves Java 11 from standalone Maven (`pom.xml` release/source/target/java.version properties and compiler plugin config) and Gradle (Groovy and Kotlin DSL toolchain/compatibility declarations) builds and reports detected major version, resolved tier, and detection source via CLI output.
- [ ] Java 11 reference module documents idiomatic Java 11 syntax and standard library replacements cleanly without duplicating general coding advice.
- [ ] Black-box test runner executes successfully, verifying valid frontmatter, resolving all relative links from the entrypoint, and asserting detector CLI outputs on standalone Maven and Gradle Java 11 fixtures.

---

## 02: Multi-module, polyglot monorepo, and Windows-fallback detection & build verification

**What to build:** Extend module-first JDK detection to walk upward from any target file to handle multi-module Maven inheritance (parent POMs), Gradle Groovy/Kotlin DSL toolchains, version catalogs (`libs.versions.toml`), `buildSrc`/`build-logic` conventions, toolchain pin files (`.sdkmanrc`, `.tool-versions`, `mise.toml`, `.java-version`), and `java -version` fallback—with build configuration always taking precedence over local runtime and CRLF-safe parsing for Windows-authored files. Add native Windows manual inspection fallback, platform-aware wrapper verification (`./mvnw`, `./gradlew`, `mvnw.cmd`, `gradlew.bat`) with automatic `mvn`/`gradle` fallback when wrappers are absent, and targeted monorepo build/test guidance.

**Blocked by:** 01 (Java 11 standalone microservice tracer bullet)

**Status:** ready-for-agent

**Acceptance criteria:**
- [ ] Detector walks upward from a target file or module directory to resolve the nearest enclosing Maven or Gradle module before falling back to repository toolchain files and `java -version`, ensuring build configuration always overrides `JAVA_HOME`/`java -version`.
- [ ] Detector resolves parent POM inheritance, Gradle version catalogs, and `buildSrc`/`build-logic` convention plugins, and strips `\r` cleanly from CRLF (`\r\n`) files.
- [ ] Skill entrypoint documents native Windows PowerShell/CMD manual build-file inspection fallback, platform-appropriate wrapper execution (`./mvnw`, `./gradlew`, `mvnw.cmd`, `gradlew.bat`) with `mvn`/`gradle` fallback when absent, and module-scoped execution in monorepos vs. full-suite execution in standalone microservices.
- [ ] Black-box test suite verifies polyglot multi-version monorepos, parent POM inheritance, Gradle catalog/convention builds, fallback precedence chains, and CRLF fixtures.

---

## 03: Cumulative LTS progression (Java 17, 21, 25), Java 8 floor, non-LTS mapping, and preview gating

**What to build:** Build cleanly on top of the Java 11 baseline by adding cumulative delta reference modules for Java 17, Java 21 (such as `List.getLast()`, switch pattern matching, and virtual threads), and Java 25, along with cumulative loading instructions in the skill entrypoint so earlier features are never duplicated. Add `--enable-preview` compiler flag detection and strict preview-gating rules, explicit Java 8 safety floor handling, and downward mapping for intermediate non-LTS and post-25 releases.

**Blocked by:** 01 (Java 11 standalone microservice tracer bullet)

**Status:** ready-for-agent

**Acceptance criteria:**
- [ ] Cumulative reference modules exist for Java 17, Java 21, and Java 25, each covering only the delta introduced up to that LTS tier without repeating earlier LTS guidance.
- [ ] Skill entrypoint instructs the agent to load references cumulatively from Java 11 up to the detected LTS tier, stop at the Java 8 safety floor without emitting Java 11+ features when Java 8 is detected, and map intermediate non-LTS or post-25 releases downward to the highest covered LTS tier up to Java 25.
- [ ] Detector explicitly detects `--enable-preview` in Maven and Gradle compiler configurations and exposes preview status; skill entrypoint forbids emitting preview or incubator features unless preview mode is explicitly enabled.
- [ ] Black-box fixture suite and package validation checks verify Java 8, 11, 17, 21, 25, non-LTS, and `--enable-preview` (enabled vs. omitted) scenarios plus all relative reference links.

---

## 04: Legacy modernization boundaries, contract preservation, and CI quality-gate verification

**What to build:** Complete the cross-version legacy-to-modern idiom quick-reference index, conservative editing rules for legacy monoliths (apply target-JDK idioms to newly written and touched lines only; leave unrelated legacy code intact; preserve JPA, Jackson, gRPC/Protobuf, and cross-module/cross-language ABI contracts), and explicit guidance for respecting and executing configured CI quality gates (Spotless, SpotBugs, Checkstyle, ErrorProne, PMD, and ArchUnit). Perform a full end-to-end verification pass across the complete skill package and fixture test suite.

**Blocked by:** 02 (Multi-module, polyglot monorepo, and Windows-fallback detection & build verification), 03 (Cumulative LTS progression (Java 17, 21, 25), Java 8 floor, non-LTS mapping, and preview gating)

**Status:** ready-for-agent

**Acceptance criteria:**
- [ ] Skill entrypoint includes a concise cross-version legacy-to-modern idiom index spanning Java 11, 17, 21, and 25 for fast lookup before loading reference modules.
- [ ] Modernization policy explicitly guards framework, serialization, and ABI contracts (JPA entities, Jackson DTOs, gRPC/Protobuf types, JNI/FFI) and prohibits unrequested rewrites of untouched legacy files.
- [ ] Verification workflow explicitly covers respecting and running Spotless, SpotBugs, Checkstyle, ErrorProne, PMD, and ArchUnit checks alongside wrapper-first or CLI fallback compilation and tests.
- [ ] Full package validation and black-box detector fixture suite pass end-to-end with zero errors.
