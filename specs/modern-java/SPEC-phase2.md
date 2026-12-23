# Modern Java Skill (`modern-java`) — Phase 2 (Security, Licensing, Auto-Invocation & Release) Specification

## Problem Statement

While Phase 1 delivered the core `modern-java` skill, JDK detector, and cumulative LTS references, four gaps prevent a clean, safe public release:

1. **Untrusted-repository security risks**: The JDK detector currently executes `java -version` from `JAVA_HOME` or `PATH` (risking execution of a malicious repo-planted or relative `java` binary), follows Maven `<relativePath>` parent pointers beyond the repository root, passes unvalidated `${...}` XML property names into downstream lookups, and prints path/key strings without stripping control characters. Meanwhile, the skill instructions do not warn agents before running repo-supplied build wrappers in untrusted repositories.
2. **Missing open-source license**: The repository has no license files yet, leaving users and organizations without legal permission to install, copy, modify, or redistribute the skill.
3. **Incomplete cross-agent auto-invocation**: The current skill description only mentions Maven/Gradle code edits, which can miss natural Java implementation prompts across agents, and the skill lacks OpenAI Codex metadata (`allow_implicit_invocation`) and optional deterministic rule snippets for strict enforcement.
4. **Unfinished release & CI hygiene**: Repository documentation still lists `Modern-Java` as a ToDo with no install instructions, no ignore file is present for local IDE metadata, and no CI workflow automatically runs the test suite on pushes or pull requests.

## Solution

Harden and package the `modern-java` skill for public cross-agent release while keeping Phase 1's lightweight, single-POSIX-script architecture intact:

- **Hardened JDK detection & wrapper trust guidance**: Read JDK release metadata files before falling back to safe binary execution, block workspace-local or relative `java` binaries, confine parent POM traversal within repository boundaries, validate extracted property names, sanitize printed output fields, and warn agents against blindly running wrappers in untrusted repos.
- **Dual open-source licensing (`MIT OR Apache-2.0`)**: Provide standard root license files attributed to `Rahul Khandelwal`, add compatible license metadata to the skill, and document licensing in the repository overview.
- **Universal auto-invocation across AI coding agents**: Broaden the skill description to match all Java implementation, editing, refactoring, and review workflows, include OpenAI Codex implicit-invocation metadata, and publish copy-ready deterministic rule snippets for teams wanting guaranteed activation.
- **Release & CI readiness**: Update repository documentation with installation and usage guidance, add ignore rules for local editor/OS files, and add automated CI execution of the full test suite on Linux and macOS.

## User Stories

1. As a developer running the skill on an untrusted open-source repository, I want the JDK detector to read the JDK's `release` metadata file when `JAVA_HOME` is set instead of executing `java -version`, so that no external binary needs to run during detection.
2. As a developer running in an environment where `PATH` or `JAVA_HOME` could point to a relative path or a binary planted inside the inspected repository, I want the detector to reject relative and workspace-local `java` binaries before running `java -version`, so that a malicious repository cannot trigger arbitrary code execution during JDK detection.
3. As a developer inspecting a crafted Maven module, I want parent POM `<relativePath>` resolution to stop at the repository root (and `HOME` boundary) rather than traversing into parent OS directories, so that untrusted POMs cannot inspect files outside the project.
4. As a developer inspecting malformed or adversarial `pom.xml` files, I want extracted `${...}` property names to be validated against a strict safe character allowlist before lookup, so that special characters or escape sequences cannot disrupt XML parsing.
5. As an AI agent consuming CLI output from the JDK detector, I want printed fields such as detection source and module path stripped of newlines and control characters, so that crafted directory names or catalog keys cannot corrupt output parsing or inject multi-line instructions.
6. As a user reviewing code from an unfamiliar repository, I want the skill's build-verification instructions to include a brief caution before running repository-supplied Maven or Gradle wrappers in untrusted repositories, so that agents do not automatically execute untrusted build scripts without trust.
7. As a Windows user running Git Bash, WSL, or native PowerShell/CMD, I want Phase 2 to preserve Phase 1's CRLF-safe POSIX script, Windows wrapper commands, and manual inspection fallback without introducing a second PowerShell detector script to drift out of sync.
8. As an open-source adopter or enterprise team evaluating the skill, I want the repository to be dual-licensed under `MIT OR Apache-2.0` with clear copyright attribution to `Rahul Khandelwal`, so that I can adopt it under either permissive MIT terms or Apache-2.0's explicit patent grant.
9. As a skill registry or `skills` CLI consumer, I want the skill entrypoint frontmatter to declare its dual license in a standard compatible format, so that automated tooling and registries display accurate license metadata.
10. As a developer using Claude Code, Antigravity, Cursor, or Copilot, I want the skill's frontmatter description to cover general Java implementation, creation, editing, refactoring, debugging, testing, and review workflows (not only explicit Maven/Gradle mentions) with model invocation enabled, so that the skill auto-invokes reliably whenever Java code is involved.
11. As a developer using OpenAI Codex or ChatGPT skills, I want the skill package to include standard Codex interface and policy metadata with implicit invocation enabled, so that Codex recognizes the skill cleanly and triggers it automatically on Java tasks.
12. As a team lead wanting 100% deterministic enforcement across any coding agent, I want copy-ready rule snippets for common agent instruction files in the repository documentation, so that I can enforce mandatory `modern-java` activation on every Java file change.
13. As a new user visiting the repository, I want the README to show how to install and use `modern-java`, document auto-invocation options and dual licensing, and remove `Modern-Java` from the ToDo list while preserving separate planned items, so that the repository presents an accurate, release-ready front page.
14. As a contributor opening the repository in IntelliJ IDEA or on macOS/Windows, I want a repository ignore configuration covering local IDE and OS metadata files, so that `git status` stays clean.
15. As a maintainer accepting pull requests, I want a CI workflow that automatically runs the full shell test suite on Linux and macOS on every push and pull request, so that regressions and portability issues are caught before merge.

## Implementation Decisions

- **JDK Detector Security Hardening**:
  - When falling back to `JAVA_HOME`, inspect the JDK's `release` metadata file (`JAVA_VERSION`) before considering binary execution; only execute a `java` binary if its resolved path is absolute, resides outside the inspected repository root and start directory, and is not inside a relative `PATH` entry (such as `.`).
  - Bound Maven parent POM `<relativePath>` traversal so canonicalized parent POM paths cannot escape above the enclosing repository root (determined by the nearest VCS root boundary or walking ceiling).
  - Validate Maven `${...}` property names with a strict alphanumeric/dot/dash/underscore allowlist prior to XML tag lookup.
  - Sanitize emitted CLI field values (`source`, `module_path`, and any extracted identifiers) by removing control characters, CR/LF, and escape characters so every key-value line remains single-line and safe.
  - Add an explicit untrusted-repository caution in the verification section of the skill instructions advising against automatic execution of repo-supplied wrappers in untrusted workspaces.
- **Dual Licensing (`MIT OR Apache-2.0`)**:
  - Add separate standard MIT and Apache-2.0 license texts at the repository root, using `Copyright (c) 2026 Rahul Khandelwal` for the MIT copyright line, and document the `MIT OR Apache-2.0` choice in the repository README and skill frontmatter metadata while keeping existing frontmatter validation compatible.
- **Cross-Agent Auto-Invocation**:
  - Refine the skill entrypoint's `description` to trigger broadly on Java development intents (creating, editing, refactoring, reviewing, testing, or debugging Java source files, microservices, monorepo modules, and Maven/Gradle build files), keeping `disable-model-invocation` omitted.
  - Add an OpenAI Codex skill metadata configuration with interface labels (`display_name`, `short_description`, `default_prompt`) and `allow_implicit_invocation: true`.
  - Document copy-ready deterministic rule snippets for major agent instruction conventions (`AGENTS.md`, `GEMINI.md`, `CLAUDE.md`, and Cursor rules) in the repository README.
- **Release & CI Hygiene**:
  - Update the repository README into a release-ready guide covering installation, supported LTS tiers, auto-invocation setup, Windows/POSIX behavior, and dual licensing, moving `Modern-Java` out of ToDo while keeping `Monolith multi language monorepo developer` in ToDo.
  - Add a standard ignore file excluding JetBrains `../../.idea` metadata, OS files (`.DS_Store`, `Thumbs.db`), and temporary scratch/log files.
  - Add a continuous integration workflow executing the existing test runner across Linux (`ubuntu-latest`) and macOS (`macos-latest`) runners on pushes and pull requests to `main`.
- **Windows Support Continuity**:
  - Retain Phase 1 Approach 2 (single CRLF-safe POSIX shell detector + Windows wrapper instructions + manual PowerShell/CMD fallback); no PowerShell detector script is introduced.

## Testing Decisions

- **Primary Seam 1 — Detector CLI Security & Regression Tests**: Extend the existing black-box CLI fixture test suite—invoking the detector against adversarial synthetic repositories and environments (such as a repo-local fake `java` executable in `JAVA_HOME` or `PATH`, a `$JAVA_HOME/release` fixture without a runnable `java` binary, a Maven `<relativePath>` attempting `../../../..` escape above `.git`, malformed `${...}` property values, and control characters/newlines in paths/keys) and asserting only on external exit codes and stdout/stderr output.
- **Primary Seam 2 — Skill Package & Release Contract Validation**: Extend the existing package validation seam to assert valid `SKILL.md` frontmatter (including `license` and broadened Java auto-invocation triggers), presence and non-empty structure of both root license files, valid Codex YAML metadata (`allow_implicit_invocation: true`), valid syntax of all shell scripts, and unbroken relative links across repository documentation.
- **Prior Art**: Reuse the existing black-box shell test runner and shared helper library established in Phase 1 (`../../tests`).

## Out of Scope

- Native PowerShell detector script (`detect-jdk.ps1`) and Windows runner matrix (retaining Phase 1 Approach 2).
- `Monolith multi language monorepo developer` skill implementation (separate future skill).
- Supporting unreleased Java LTS versions beyond Java 25 (such as Java 29).
- Automated installation scripts modifying a user's global `~/.gemini` or `~/.claude` configuration files during test runs.

## Further Notes

- For `LICENSE-MIT`, `Copyright (c) 2026 Rahul Khandelwal` is the standard format; optional links (such as the GitHub repository or LinkedIn profile) are best placed in the repository README rather than inside the MIT notice so the license text stays canonical.
- As in Phase 1, this specification was written directly to `SPEC-phase2.md` in the repository; run `/setup-matt-pocock-skills` if you want specs published to an external issue tracker.
