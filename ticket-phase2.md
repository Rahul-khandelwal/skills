# Modern Java Skill (`modern-java`) — Phase 2 Tracer-Bullet Tickets

Source specification: [SPEC-phase2.md](./SPEC-phase2.md)

---

## 01: Harden JDK detector runtime execution, parent traversal, and CLI output

**What to build:** Eliminate untrusted-repository security risks in the JDK detector end-to-end: prefer reading `JAVA_HOME` release metadata over executing `java`, reject relative or workspace-local `java` binaries when falling back to `java -version`, bound Maven `<relativePath>` parent POM traversal to the enclosing repository root, allowlist-validate `${...}` property names prior to lookup, sanitize control and newline characters from emitted CLI fields, and verify every protection with black-box adversarial fixture tests.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

**Acceptance criteria:**
- [ ] Detector reads `JAVA_HOME` release metadata (`JAVA_VERSION`) without executing `java` when available, and refuses to execute relative or workspace-local `java` binaries in `JAVA_HOME` or `PATH`.
- [ ] Maven parent POM `<relativePath>` resolution stops at the repository root (or walk ceiling) and rejects traversal escaping outside the project boundary.
- [ ] Extracted `${...}` property names are validated against a safe character allowlist (`[a-zA-Z0-9_.-]+`) before XML lookup.
- [ ] Printed CLI fields (`source`, `module_path`, and derived keys) are stripped of newlines, carriage returns, and control/escape characters so every emitted record remains single-line.
- [ ] Black-box adversarial fixture tests verify each security guardrail using only external CLI outputs and exit codes, while preserving all existing Phase 1 tests.

---

## 02: Dual licensing (`MIT OR Apache-2.0`), cross-agent auto-invocation metadata, and wrapper caution

**What to build:** Make the skill package legally redistributable and reliably auto-invoked across AI coding agents: add canonical MIT (`Copyright (c) 2026 Rahul Khandelwal`) and Apache-2.0 root license files, declare `MIT OR Apache-2.0` license metadata and broadened Java implementation triggers in the skill frontmatter (with model invocation enabled), add OpenAI Codex metadata with implicit invocation enabled, add an untrusted-repository wrapper caution to build verification instructions, and extend the package validation test seam.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

**Acceptance criteria:**
- [ ] Canonical MIT (`Copyright (c) 2026 Rahul Khandelwal`) and Apache-2.0 license files exist at the repository root.
- [ ] Skill frontmatter includes compatible dual-license metadata (`MIT OR Apache-2.0`), omits `disable-model-invocation` (or keeps it false), and broadens the description to cover general Java implementation, creation, editing, refactoring, debugging, testing, and review workflows alongside Maven/Gradle.
- [ ] OpenAI Codex skill metadata defines interface labels (`display_name`, `short_description`, `default_prompt`) and sets `allow_implicit_invocation: true`.
- [ ] Skill verification instructions warn agents against automatically executing repository-supplied wrappers in untrusted repositories.
- [ ] Skill package validation tests assert valid frontmatter, root license files, valid Codex YAML metadata, and presence of the untrusted-repo wrapper warning.

---

## 03: Release documentation, deterministic rule snippets, ignore rules, and cross-OS CI

**What to build:** Complete public release and contributor readiness on top of the hardened, licensed skill: update the repository README into an installation and usage guide (removing `Modern-Java` from ToDo while keeping `Monolith multi language monorepo developer`, documenting supported LTS tiers, Windows fallback, dual licensing, and copy-ready deterministic auto-invocation rule snippets for `AGENTS.md`, `GEMINI.md`, `CLAUDE.md`, and Cursor), add ignore rules for local IDE and OS files, add a Linux and macOS CI workflow running the full test suite, and verify all documentation links and tests end-to-end.

**Blocked by:** 01 (Harden JDK detector runtime execution, parent traversal, and CLI output), 02 (Dual licensing (`MIT OR Apache-2.0`), cross-agent auto-invocation metadata, and wrapper caution)

**Status:** ready-for-agent

**Acceptance criteria:**
- [ ] Repository README documents installation, supported Java LTS tiers (11, 17, 21, 25), Windows behavior, dual licensing (`MIT OR Apache-2.0`), and copy-ready deterministic rule snippets (`AGENTS.md`, `GEMINI.md`, `CLAUDE.md`, Cursor), and removes `Modern-Java` from ToDo without removing `Monolith multi language monorepo developer`.
- [ ] Repository ignore rules exclude local IDE metadata (such as `.idea/`), OS files (`.DS_Store`, `Thumbs.db`), and temporary scratch/log files.
- [ ] Continuous integration workflow runs the full shell test suite on Linux and macOS on pushes and pull requests to `main`.
- [ ] End-to-end package validation (including relative links in README) and the complete black-box test suite pass with zero failures.
