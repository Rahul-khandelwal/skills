# skills

Agentic Skills by [Rahul Khandelwal](https://github.com/Rahul-khandelwal/skills).

## Available Skills

### `modern-java`

A lightweight, zero-dependency skill ([skills/modern-java/SKILL.md](./skills/modern-java/SKILL.md)) that detects the target JDK version and `--enable-preview` status of any standalone service or polyglot monorepo module, guides idiomatic Java development up to that configured LTS tier, preserves framework/wire/ABI boundaries, and verifies changes with wrapper-first builds and CI quality gates.

## Installation

Install with the `skills` CLI:

```sh
npx skills add Rahul-khandelwal/skills --skill modern-java
```

Or copy `skills/modern-java/` manually into your agent's skill directory:

- **Universal / Project-local**: `.agents/skills/modern-java`
- **Antigravity / Gemini**: `~/.gemini/config/skills/modern-java`
- **Claude Code**: `.claude/skills/modern-java` (or `~/.claude/skills/modern-java`)
- **OpenAI Codex**: `.codex/skills/modern-java` (or `~/.codex/skills/modern-java`)

## Supported Java Tiers & Version Mapping

`modern-java` inspects Maven (`pom.xml`, parent POMs, `${...}` properties), Gradle (`build.gradle`, `build.gradle.kts`, `gradle/libs.versions.toml`, `buildSrc`/`build-logic` conventions), toolchain pin files (`.sdkmanrc`, `.tool-versions`, `mise.toml`, `.java-version`), and runtime JDK metadata (`JAVA_HOME/release` before safe binary fallback) via [skills/modern-java/scripts/detect-jdk.sh](./skills/modern-java/scripts/detect-jdk.sh).

| Detected `major_version` | Resolved LTS `tier` | Cumulative References Loaded |
| :--- | :--- | :--- |
| `<= 10` (Java 8, 9, 10) | `8` (Java 8 safe floor) | None — stop at Java 8 APIs; do not emit Java 11+ idioms |
| `11`–`16` | `11` | [java-11.md](./skills/modern-java/references/java-11.md) |
| `17`–`20` | `17` | [java-11.md](./skills/modern-java/references/java-11.md), [java-17.md](./skills/modern-java/references/java-17.md) |
| `21`–`24` | `21` | `java-11.md`, `java-17.md`, [java-21.md](./skills/modern-java/references/java-21.md) |
| `25` and `26+` | `25` | `java-11.md`, `java-17.md`, `java-21.md`, [java-25.md](./skills/modern-java/references/java-25.md) |

- **Downward non-LTS mapping**: Intermediate non-LTS releases map downward to the highest covered LTS tier (`9–10 -> 8`, `12–16 -> 11`, `18–20 -> 17`, `22–24 -> 21`, `26+ -> 25`), while never emitting APIs newer than `major_version`.
- **`--enable-preview` gating**: Preview features (such as `StructuredTaskScope` or `StableValue`) are strictly gated on `preview=true` being explicitly detected in the module's compiler/JVM configuration. Incubator modules require explicit module flags, and withdrawn features (such as String Templates) are never emitted.
- **Runtime fallback warning**: When a build file exists but its Java version cannot be resolved, the detector falls back to the local JDK and prints a `warning=` line so the agent inspects the build instead of trusting the local runtime.
- **Untrusted repository safety**: The detector inspects `JAVA_HOME/release` without running `java`, rejects relative or workspace-local `java` binaries, bounds Maven `<relativePath>` traversal within the repository root, allowlists `${...}` property names, sanitizes CLI output, and instructs agents never to auto-run build wrappers in untrusted repositories without explicit user approval.

## Windows Behavior

`modern-java` keeps a single CRLF-safe POSIX shell detector ([skills/modern-java/scripts/detect-jdk.sh](./skills/modern-java/scripts/detect-jdk.sh)) with no separate PowerShell script to drift out of sync:

- **Git Bash / WSL**: Run `sh <skill-dir>/scripts/detect-jdk.sh <target-path>` directly, where `<skill-dir>` is the installed skill directory (for example, `.claude/skills/modern-java`). Both CRLF build files and POSIX paths work out of the box.
- **Native PowerShell / CMD (without Git Bash or WSL)**: Follow the manual inspection fallback documented in [skills/modern-java/SKILL.md](./skills/modern-java/SKILL.md) (walk upward to `pom.xml` or `build.gradle`/`build.gradle.kts`, then `.sdkmanrc`, `.tool-versions`, `mise.toml`, `.java-version`, then `java -version`).
- **Build & test verification on Windows**: Use `mvnw.cmd` (or `.\mvnw.cmd` in PowerShell) for Maven and `gradlew.bat` (or `.\gradlew.bat` in PowerShell) for Gradle when wrappers are present, or `mvn` / `gradle` otherwise (after confirming repository trust).

## Auto-Invocation & Deterministic Rule Snippets

`modern-java` supports implicit model invocation out of the box:

- [skills/modern-java/SKILL.md](./skills/modern-java/SKILL.md) omits `disable-model-invocation` and triggers on Java creation, editing, refactoring, debugging, testing, reviewing, `.java` files, microservices, monorepos, Maven, and Gradle.
- [skills/modern-java/agents/openai.yaml](./skills/modern-java/agents/openai.yaml) sets `allow_implicit_invocation: true` for OpenAI Codex.

For teams that want **100% deterministic enforcement** on every Java change, copy one of the rule snippets below into your repository:

### `AGENTS.md` (Codex / OpenAI / Universal Agents)

```markdown
## Java Development Rule
Before creating, editing, refactoring, or reviewing any `.java` file, `pom.xml`, `build.gradle`, or `build.gradle.kts`, you MUST load and follow the installed `modern-java` skill and run its `scripts/detect-jdk.sh <target-path>` (relative to the directory containing the skill's `SKILL.md`) for the active module.
```

### `GEMINI.md` (Gemini CLI / Antigravity)

```markdown
## Java Rules
Whenever working with Java source files (`**/*.java`) or Maven/Gradle build files, activate the `modern-java` skill first, detect the active module's target JDK and `--enable-preview` status, and obey its Java 8 floor, preview gating, and wrapper verification rules.
```

### `CLAUDE.md` (Claude Code)

```markdown
## Java Standards
For any task involving `.java` files, `pom.xml`, `build.gradle`, or `build.gradle.kts`, invoke the `modern-java` skill before making edits. Always re-run JDK detection when switching modules in a monorepo and verify with the module's wrapper (`./mvnw` / `./gradlew` or `mvnw.cmd` / `gradlew.bat`) when in a trusted repository.
```

### Cursor (`.cursor/rules/modern-java.mdc`)

```markdown
---
description: Enforce modern-java JDK detection and release-appropriate idioms on all Java files
globs: ["**/*.java", "**/pom.xml", "**/build.gradle", "**/build.gradle.kts"]
alwaysApply: false
---

Before editing or reviewing any file matched by `**/*.java` or Maven/Gradle build descriptors, follow the `modern-java` skill:
1. Run the installed skill's `scripts/detect-jdk.sh <target-path>`, relative to the directory containing its `SKILL.md` (or follow the Windows fallback).
2. Load only cumulative references up to the detected LTS `tier` (stop at Java 8 if `tier=8`; gate preview features on `preview=true`).
3. Verify edits with the project wrapper and configured CI quality gates in trusted repositories.
```

## License

Dual-licensed under `MIT OR Apache-2.0`:

- [MIT License](./LICENSE-MIT) — `Copyright (c) 2026 Rahul Khandelwal`
- [Apache License, Version 2.0](./LICENSE-APACHE)

Repository: https://github.com/Rahul-khandelwal/skills

# ToDo

## Monolith multi language monorepo developer
A skill that uses combination of the skills from the following repos to develop and ship end to end features for legacy monolith code
 - https://github.com/mattpocock/skills
 - https://github.com/addyosmani/agent-skills
 - https://github.com/cursor/plugins/tree/main/pstack
