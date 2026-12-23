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

test_root_dual_licenses
test_skill_frontmatter_license_and_triggers
test_codex_openai_yaml_metadata
test_skill_untrusted_repo_wrapper_caution

printf '\nPackage & Release Summary: %d passed, %d failed\n' "$PASS_COUNT" "$FAIL_COUNT"
if [ "$FAIL_COUNT" -ne 0 ]; then
    exit 1
fi
