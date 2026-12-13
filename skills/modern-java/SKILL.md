---
name: modern-java
description: Detects the target JDK version and preview status of a Maven or Gradle Java project and guides the agent to write idiomatic modern Java code and verify builds with wrappers. Use when reading, writing, or modifying Java code in Maven or Gradle projects.
---

# Modern Java

Write idiomatic Java tailored to the project's configured JDK version rather than defaulting to legacy Java 8 patterns or assuming the local `JAVA_HOME` matches the build target.

## 1. Detect the Target JDK

Run the zero-dependency detector script against the target module directory or file before writing or reviewing Java code:

```sh
sh skills/modern-java/scripts/detect-jdk.sh <target-path>
```

See [scripts/detect-jdk.sh](scripts/detect-jdk.sh).

The detector prints `key=value` output:
- `major_version`: Configured Java major version (for example, `8`, `11`, `17`, `21`, `25`, or an intermediate/newer release like `23` or `26`).
- `tier`: Resolved LTS reference tier (`8`, `11`, `17`, `21`, or `25`).
- `preview`: Whether `--enable-preview` is explicitly enabled in the active module (`true` or `false`).
- `source`: Build descriptor and property or DSL setting used for detection.
- `module_path`: Resolved path to the module directory.

## 2. Load Cumulative Reference Guidance

Follow these rules based on the detected `tier`, `major_version`, and `preview` status:

- **Java 8 Floor (`tier=8`)**: When `major_version <= 8` (`tier=8`), stop at the Java 8 floor. Write standard Java 8 code and do **not** load `references/java-11.md` or emit Java 11+ syntax or APIs.
- **Cumulative LTS Loading**: Load reference modules cumulatively from `references/java-11.md` up to the detected `tier` so you apply all finalized idioms up to the target release without duplication:
  - **`tier=11`**: Read [references/java-11.md](references/java-11.md) (JDK 9–11).
  - **`tier=17`**: Read [references/java-11.md](references/java-11.md) and [references/java-17.md](references/java-17.md) (JDK 12–17).
  - **`tier=21`**: Read [references/java-11.md](references/java-11.md), [references/java-17.md](references/java-17.md), and [references/java-21.md](references/java-21.md) (JDK 18–21).
  - **`tier=25`**: Read [references/java-11.md](references/java-11.md), [references/java-17.md](references/java-17.md), [references/java-21.md](references/java-21.md), and [references/java-25.md](references/java-25.md) (JDK 22–25).
- **Non-LTS & Post-25 Mapping**: Intermediate non-LTS versions (`9–16 -> 11`, `18–20 -> 17`, `22–24 -> 21`) and post-25 releases (`26+ -> 25`) map downward to the highest covered LTS `tier` up to `25`. Never emit features newer than `major_version` or unverified post-25 APIs.
- **Strict Preview & Incubator Gating**:
  - Never emit `--enable-preview` features (such as `StructuredTaskScope`, `StableValue`, or primitive patterns) unless `preview=true` is explicitly detected.
  - Never emit incubator features (such as `jdk.incubator.vector`) unless the incubator module flag is explicitly configured.
  - Never emit withdrawn features such as String Templates (`STR."..."`).

## 3. Verify with Wrapper-First Builds

After making edits, compile and run the test suite from the resolved `module_path` using the project's wrapper when present, or the system build tool when absent:

- **Maven**: Run `./mvnw test` if `mvnw` exists in the project; otherwise run `mvn test`.
- **Gradle**: Run `./gradlew test` if `gradlew` exists in the project; otherwise run `gradle test`.
