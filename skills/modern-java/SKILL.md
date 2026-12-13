---
name: modern-java
description: Detects the target JDK version of a Maven or Gradle Java project and guides the agent to write idiomatic modern Java code and verify builds with wrappers. Use when reading, writing, or modifying Java code in Maven or Gradle projects.
---

# Modern Java

Write idiomatic Java tailored to the project's configured JDK version rather than defaulting to legacy Java 8 patterns or assuming the local `JAVA_HOME` matches the build target.

## 1. Detect the Target JDK

Run the zero-dependency detector script against the target module directory before writing or reviewing Java code:

```sh
sh skills/modern-java/scripts/detect-jdk.sh <target-path>
```

See [scripts/detect-jdk.sh](scripts/detect-jdk.sh).

The detector prints `key=value` output:
- `major_version`: Configured Java major version (for example, `11`).
- `tier`: Resolved LTS reference tier (`11`).
- `source`: Build descriptor and property or DSL setting used for detection.
- `module_path`: Resolved path to the module directory.

## 2. Load Cumulative Reference Guidance

Load the reference file corresponding to the resolved `tier` so you use the latest finalized idioms supported by the build:

- **Java 11 (`tier=11`)**: Read [references/java-11.md](references/java-11.md) for finalized JDK 9–11 language features and standard-library APIs.

Do not emit features from newer Java releases than the detected `major_version`.

## 3. Verify with Wrapper-First Builds

After making edits, compile and run the test suite from the resolved `module_path` using the project's wrapper when present, or the system build tool when absent:

- **Maven**: Run `./mvnw test` if `mvnw` exists in the project; otherwise run `mvn test`.
- **Gradle**: Run `./gradlew test` if `gradlew` exists in the project; otherwise run `gradle test`.
