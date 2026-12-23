#!/bin/sh
set -eu

REPO_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SKILL_DIR="$REPO_ROOT/skills/modern-java"
SKILL_FILE="$SKILL_DIR/SKILL.md"
CODEX_META="$SKILL_DIR/agents/openai.yaml"

. "$REPO_ROOT/tests/lib.sh"
init_test_env

test_root_dual_licenses() {
    test_name="package: root LICENSE-MIT and LICENSE-APACHE exist with canonical text"

    mit_file="$REPO_ROOT/LICENSE-MIT"
    apache_file="$REPO_ROOT/LICENSE-APACHE"

    if [ ! -s "$mit_file" ]; then
        fail "$test_name (missing or empty LICENSE-MIT)"
        return
    fi

    for needle in "MIT License" "Copyright (c) 2026 Rahul Khandelwal" "Permission is hereby granted, free of charge" "THE SOFTWARE IS PROVIDED \"AS IS\""; do
        if ! grep -Fq -- "$needle" "$mit_file"; then
            fail "$test_name (LICENSE-MIT missing '$needle')"
            return
        fi
    done

    if [ ! -s "$apache_file" ]; then
        fail "$test_name (missing or empty LICENSE-APACHE)"
        return
    fi

    for needle in "Apache License" "Version 2.0, January 2004" "http://www.apache.org/licenses/" "END OF TERMS AND CONDITIONS"; do
        if ! grep -Fq -- "$needle" "$apache_file"; then
            fail "$test_name (LICENSE-APACHE missing '$needle')"
            return
        fi
    done

    pass "$test_name"
}

test_license_checksum_and_skill_copies() {
    test_name="package: LICENSE-APACHE matches apache.org and the skill ships both licenses"
    if command -v sha256sum >/dev/null 2>&1; then
        apache_sum=$(sha256sum <"$REPO_ROOT/LICENSE-APACHE")
    else
        apache_sum=$(shasum -a 256 <"$REPO_ROOT/LICENSE-APACHE")
    fi
    if [ "${apache_sum%% *}" != "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30" ]; then
        fail "$test_name (LICENSE-APACHE is not the official text)"
        return
    fi
    for license_name in LICENSE-MIT LICENSE-APACHE; do
        if ! cmp -s "$REPO_ROOT/$license_name" "$SKILL_DIR/$license_name"; then
            fail "$test_name (skill copy of $license_name is missing or differs)"
            return
        fi
    done
    pass "$test_name"
}

test_installed_skill_is_self_contained() {
    test_name="package: installed copy runs and docs do not use a repo-only detector path"
    if grep -n 'sh skills/modern-java/' "$SKILL_FILE" "$REPO_ROOT/README.md" >/dev/null; then
        fail "$test_name (docs run the detector from a path that only exists in this repository)"
        return
    fi
    app="$TMP_ROOT/installed app"
    mkdir -p "$app/.git" "$app/.claude/skills"
    cp -R "$SKILL_DIR" "$app/.claude/skills/"
    printf '17\n' >"$app/.java-version"
    output=$(cd "$app" && sh .claude/skills/modern-java/scripts/detect-jdk.sh . 2>&1) || true
    if [ "$(get_kv major_version "$output")" != "17" ]; then
        fail "$test_name (installed detector failed: $output)"
        return
    fi
    pass "$test_name"
}

test_java_25_reference_claims() {
    test_name="package: Java 25 reference limits KDF to HKDF and scopes previews to JDK 25"
    ref="$SKILL_DIR/references/java-25.md"
    if grep -Fq 'HKDF, Argon2' "$ref" || ! grep -Fq 'ships HKDF only' "$ref" || ! grep -Fq '`major_version=25` only' "$ref"; then
        fail "$test_name"
        return
    fi
    pass "$test_name"
}

test_skill_frontmatter_license_and_triggers() {
    test_name="package: SKILL.md frontmatter declares MIT OR Apache-2.0 license, auto-invocation, and broad Java triggers"

    if ! fm_err=$(validate_skill_frontmatter "$SKILL_FILE" "modern-java"); then
        fail "$test_name ($fm_err)"
        return
    fi

    closing_line=$(awk 'NR > 1 && $0 == "---" { print NR; exit }' "$SKILL_FILE")
    frontmatter=$(sed -n "2,$((closing_line - 1))p" "$SKILL_FILE")

    license_val=$(printf '%s\n' "$frontmatter" | sed -n 's/^license:[[:space:]]*//p' | head -n 1)
    if [ "$license_val" != "MIT OR Apache-2.0" ]; then
        fail "$test_name (expected frontmatter license: MIT OR Apache-2.0, got '$license_val')"
        return
    fi

    if printf '%s\n' "$frontmatter" | grep -Eiq '^disable-model-invocation:[[:space:]]*true[[:space:]]*$'; then
        fail "$test_name (frontmatter must not set disable-model-invocation: true)"
        return
    fi

    desc_val=$(printf '%s\n' "$frontmatter" | sed -n 's/^description:[[:space:]]*//p' | head -n 1)
    for kw in ".java" "creat" "writ" "edit" "refactor" "debug" "test" "review" "Maven" "pom.xml" "Gradle" "build.gradle" "build.gradle.kts"; do
        if ! printf '%s\n' "$desc_val" | grep -qiF -- "$kw"; then
            fail "$test_name (frontmatter description missing '$kw')"
            return
        fi
    done

    pass "$test_name"
}

test_codex_openai_yaml_metadata() {
    test_name="package: agents/openai.yaml defines Codex interface and allow_implicit_invocation: true"

    if [ ! -s "$CODEX_META" ]; then
        fail "$test_name (missing or empty $CODEX_META)"
        return
    fi

    for pat in '^interface:[[:space:]]*$' '^[[:space:]]+display_name:[[:space:]]*"Modern Java"[[:space:]]*$' '^[[:space:]]+short_description:[[:space:]]*"?[^[:space:]].+' '^[[:space:]]+default_prompt:[[:space:]]*"?[^[:space:]].+' '^policy:[[:space:]]*$' '^[[:space:]]+allow_implicit_invocation:[[:space:]]*true[[:space:]]*$'; do
        if ! grep -Eq -- "$pat" "$CODEX_META"; then
            fail "$test_name (openai.yaml missing pattern '$pat')"
            return
        fi
    done

    pass "$test_name"
}

test_skill_untrusted_repo_wrapper_caution() {
    test_name="package: SKILL.md section 4 warns against auto-executing wrappers in untrusted repositories"

    sec4=$(awk '
        /^## 4\. Verify with Wrapper-First Builds & CI Quality Gates/ { in_sec=1 }
        /^## [^4]/ && in_sec { exit }
        in_sec { print }
    ' "$SKILL_FILE")

    if [ -z "$sec4" ]; then
        fail "$test_name (missing section 4 in SKILL.md)"
        return
    fi

    for kw in "untrusted" "wrapper" "approval" "./mvnw" "./gradlew" "mvnw.cmd" "gradlew.bat"; do
        if ! printf '%s\n' "$sec4" | grep -qiF -- "$kw"; then
            fail "$test_name (section 4 missing '$kw')"
            return
        fi
    done

    pass "$test_name"
}

test_readme_relative_links() {
    test_name="package: README.md exists and all relative Markdown links resolve"
    readme_file="$REPO_ROOT/README.md"

    if [ ! -s "$readme_file" ]; then
        fail "$test_name (missing or empty README.md)"
        return
    fi

    links=$(extract_markdown_links "$readme_file")
    if [ -z "$links" ]; then
        fail "$test_name (expected Markdown links in README.md)"
        return
    fi

    if ! broken=$(check_relative_links_in_file "$readme_file"); then
        fail "$test_name (broken relative link: $broken)"
        return
    fi

    pass "$test_name"
}

test_readme_release_docs_and_todo() {
    test_name="package: README.md documents install, LTS tiers, Windows, auto-invocation rules, licensing, and ToDo"
    readme_file="$REPO_ROOT/README.md"

    if [ ! -s "$readme_file" ]; then
        fail "$test_name (missing or empty README.md)"
        return
    fi

    for needle in \
        "npx skills add Rahul-khandelwal/skills --skill modern-java" \
        ".agents/skills/" \
        "~/.gemini/config/skills/" \
        ".claude/skills/" \
        ".codex/skills/" \
        "11" \
        "17" \
        "21" \
        "25" \
        "Java 8" \
        "--enable-preview" \
        "detect-jdk.sh" \
        "Git Bash" \
        "WSL" \
        "mvnw.cmd" \
        "gradlew.bat" \
        "PowerShell" \
        "CMD" \
        "allow_implicit_invocation: true" \
        "AGENTS.md" \
        "GEMINI.md" \
        "CLAUDE.md" \
        ".cursor/rules/" \
        "**/*.java" \
        "MIT OR Apache-2.0" \
        "./LICENSE-MIT" \
        "./LICENSE-APACHE"; do
        if ! grep -Fq -- "$needle" "$readme_file"; then
            fail "$test_name (README.md missing '$needle')"
            return
        fi
    done

    todo_sec=$(awk '
        /^# ToDo/ { in_todo=1; next }
        /^# / && in_todo { exit }
        in_todo { print }
    ' "$readme_file")

    if [ -z "$todo_sec" ]; then
        fail "$test_name (missing # ToDo section in README.md)"
        return
    fi

    if printf '%s\n' "$todo_sec" | grep -qiF "Modern-Java"; then
        fail "$test_name (# ToDo section still contains Modern-Java)"
        return
    fi

    for needle in \
        "Monolith multi language monorepo developer" \
        "https://github.com/mattpocock/skills" \
        "https://github.com/addyosmani/agent-skills" \
        "https://github.com/cursor/plugins/tree/main/pstack"; do
        if ! printf '%s\n' "$todo_sec" | grep -Fq -- "$needle"; then
            fail "$test_name (# ToDo section missing '$needle')"
            return
        fi
    done

    pass "$test_name"
}

test_gitignore_rules() {
    test_name="package: .gitignore excludes IDE, OS, scratch, log, and tmp files"
    gitignore_file="$REPO_ROOT/.gitignore"

    if [ ! -s "$gitignore_file" ]; then
        fail "$test_name (missing or empty .gitignore)"
        return
    fi

    for pattern in ".idea/" "*.iml" ".DS_Store" "Thumbs.db" ".scratch/" "*.log" "tmp/"; do
        if ! grep -Fqx -- "$pattern" "$gitignore_file"; then
            fail "$test_name (.gitignore missing line '$pattern')"
            return
        fi
    done

    if command -v git >/dev/null 2>&1; then
        for sample in ".idea/workspace.xml" "module.iml" ".DS_Store" "Thumbs.db" ".scratch/notes.md" "build.log" "tmp/cache.txt"; do
            if ! git -C "$REPO_ROOT" check-ignore -q --no-index -- "$sample"; then
                fail "$test_name (git check-ignore did not ignore '$sample')"
                return
            fi
        done
    fi

    pass "$test_name"
}

test_github_ci_workflow() {
    test_name="package: .github/workflows/ci.yml runs ./tests/run-tests.sh on Linux and macOS for main"
    ci_file="$REPO_ROOT/.github/workflows/ci.yml"

    if [ ! -s "$ci_file" ]; then
        fail "$test_name (missing or empty $ci_file)"
        return
    fi

    for pat in \
        '^[[:space:]]*push:[[:space:]]*$' \
        '^[[:space:]]*pull_request:[[:space:]]*$' \
        'branches:[[:space:]]*\[[[:space:]]*main[[:space:]]*\]' \
        'ubuntu-latest' \
        'macos-latest' \
        'actions/checkout@v4' \
        '\./tests/run-tests\.sh'; do
        if ! grep -Eq -- "$pat" "$ci_file"; then
            fail "$test_name (ci.yml missing pattern '$pat')"
            return
        fi
    done

    pass "$test_name"
}

test_root_dual_licenses
test_license_checksum_and_skill_copies
test_installed_skill_is_self_contained
test_java_25_reference_claims
test_skill_frontmatter_license_and_triggers
test_codex_openai_yaml_metadata
test_skill_untrusted_repo_wrapper_caution
test_readme_relative_links
test_readme_release_docs_and_todo
test_gitignore_rules
test_github_ci_workflow

printf '\nPackage & Release Summary: %d passed, %d failed\n' "$PASS_COUNT" "$FAIL_COUNT"
if [ "$FAIL_COUNT" -ne 0 ]; then
    exit 1
fi
