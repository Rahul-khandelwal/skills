#!/bin/sh
set -eu

REPO_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SKILL_DIR="$REPO_ROOT/skills/modern-java"
SKILL_FILE="$SKILL_DIR/SKILL.md"
DETECTOR="$SKILL_DIR/scripts/detect-jdk.sh"

PASS_COUNT=0
FAIL_COUNT=0
TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' EXIT

pass() {
    PASS_COUNT=$((PASS_COUNT + 1))
    printf 'PASS: %s\n' "$1"
}

fail() {
    FAIL_COUNT=$((FAIL_COUNT + 1))
    printf 'FAIL: %s\n' "$1" >&2
}

assert_file_exists() {
    if [ -f "$1" ]; then
        return 0
    fi
    return 1
}

get_kv() {
    key=$1
    output=$2
    printf '%s\n' "$output" | awk -F= -v k="$key" '$1 == k { sub(/^[^=]*=/, ""); print; exit }'
}

assert_detector_output() {
    test_name=$1
    target_path=$2
    expected_major=$3
    expected_tier=$4
    expected_source=$5
    expected_module=$6

    if ! output=$("$DETECTOR" "$target_path" 2>&1); then
        fail "$test_name (detector exited non-zero: $output)"
        return
    fi

    actual_major=$(get_kv "major_version" "$output")
    actual_tier=$(get_kv "tier" "$output")
    actual_source=$(get_kv "source" "$output")
    actual_module=$(get_kv "module_path" "$output")

    if [ "$actual_major" != "$expected_major" ] || \
       [ "$actual_tier" != "$expected_tier" ] || \
       [ "$actual_source" != "$expected_source" ] || \
       [ "$actual_module" != "$expected_module" ]; then
        fail "$test_name (got major='$actual_major' tier='$actual_tier' source='$actual_source' module='$actual_module'; expected major='$expected_major' tier='$expected_tier' source='$expected_source' module='$expected_module')"
        return
    fi

    pass "$test_name"
}

# Slice 1: Skill package validation seam
test_skill_package_structure() {
    test_name="skill package: SKILL.md frontmatter and relative links"

    if ! assert_file_exists "$SKILL_FILE"; then
        fail "$test_name (missing $SKILL_FILE)"
        return
    fi

    first_line=$(sed -n '1p' "$SKILL_FILE")
    if [ "$first_line" != "---" ]; then
        fail "$test_name (missing opening --- frontmatter delimiter)"
        return
    fi

    closing_line=$(awk 'NR > 1 && $0 == "---" { print NR; exit }' "$SKILL_FILE")
    if [ -z "$closing_line" ]; then
        fail "$test_name (missing closing --- frontmatter delimiter)"
        return
    fi

    frontmatter=$(sed -n "2,$((closing_line - 1))p" "$SKILL_FILE")
    name_val=$(printf '%s\n' "$frontmatter" | sed -n 's/^name:[[:space:]]*//p' | head -n 1)
    desc_val=$(printf '%s\n' "$frontmatter" | sed -n 's/^description:[[:space:]]*//p' | head -n 1)

    if [ "$name_val" != "modern-java" ]; then
        fail "$test_name (expected frontmatter name: modern-java, got '$name_val')"
        return
    fi

    if [ -z "$desc_val" ]; then
        fail "$test_name (missing non-empty frontmatter description)"
        return
    fi

    links=$(awk '
        {
            line = $0
            while (match(line, /\]\([^)]+\)/)) {
                target = substr(line, RSTART + 2, RLENGTH - 3)
                print target
                line = substr(line, RSTART + RLENGTH)
            }
        }
    ' "$SKILL_FILE")

    if [ -z "$links" ]; then
        fail "$test_name (expected relative links in SKILL.md)"
        return
    fi

    for link in $links; do
        case "$link" in
            http://*|https://*|mailto:*|\#*)
                continue
                ;;
        esac
        clean_link=${link%%#*}
        if [ ! -e "$SKILL_DIR/$clean_link" ]; then
            fail "$test_name (broken relative link: $clean_link)"
            return
        fi
    done

    if [ ! -x "$DETECTOR" ]; then
        fail "$test_name (detector script is not executable: $DETECTOR)"
        return
    fi

    pass "$test_name"
}

# Slice 2: Standalone Maven maven.compiler.release
test_maven_release_11() {
    dir="$TMP_ROOT/maven-release-11"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <groupId>com.example</groupId>
  <artifactId>orders-service</artifactId>
  <version>1.0.0</version>
  <properties>
    <maven.compiler.release>11</maven.compiler.release>
  </properties>
</project>
EOF
    resolved_dir=$(CDPATH= cd -- "$dir" && pwd)
    assert_detector_output \
        "detector: standalone Maven pom.xml maven.compiler.release=11" \
        "$dir" \
        "11" \
        "11" \
        "pom.xml:maven.compiler.release" \
        "$resolved_dir"
}

test_maven_java_version_11() {
    dir="$TMP_ROOT/maven-java-version-11"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <properties>
    <java.version>11</java.version>
  </properties>
</project>
EOF
    resolved_dir=$(CDPATH= cd -- "$dir" && pwd)
    assert_detector_output \
        "detector: standalone Maven pom.xml java.version=11" \
        "$dir" \
        "11" \
        "11" \
        "pom.xml:java.version" \
        "$resolved_dir"
}

test_maven_source_target_11() {
    dir="$TMP_ROOT/maven-source-target-11"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <properties>
    <maven.compiler.source>11</maven.compiler.source>
    <maven.compiler.target>11</maven.compiler.target>
  </properties>
</project>
EOF
    resolved_dir=$(CDPATH= cd -- "$dir" && pwd)
    assert_detector_output \
        "detector: standalone Maven pom.xml maven.compiler.source=11" \
        "$dir" \
        "11" \
        "11" \
        "pom.xml:maven.compiler.source" \
        "$resolved_dir"
}

test_maven_compiler_plugin_release_11() {
    dir="$TMP_ROOT/maven-plugin-release-11"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <build>
    <plugins>
      <plugin>
        <groupId>org.apache.maven.plugins</groupId>
        <artifactId>maven-compiler-plugin</artifactId>
        <version>3.11.0</version>
        <configuration>
          <release>11</release>
        </configuration>
      </plugin>
    </plugins>
  </build>
</project>
EOF
    resolved_dir=$(CDPATH= cd -- "$dir" && pwd)
    assert_detector_output \
        "detector: standalone Maven maven-compiler-plugin release=11" \
        "$dir" \
        "11" \
        "11" \
        "pom.xml:maven-compiler-plugin.release" \
        "$resolved_dir"
}

test_maven_compiler_plugin_source_11() {
    dir="$TMP_ROOT/maven-plugin-source-11"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project xmlns="http://maven.apache.org/POM/4.0.0">
  <modelVersion>4.0.0</modelVersion>
  <build>
    <plugins>
      <plugin>
        <groupId>org.apache.maven.plugins</groupId>
        <artifactId>maven-compiler-plugin</artifactId>
        <version>3.11.0</version>
        <configuration>
          <source>11</source>
          <target>11</target>
        </configuration>
      </plugin>
    </plugins>
  </build>
</project>
EOF
    resolved_dir=$(CDPATH= cd -- "$dir" && pwd)
    assert_detector_output \
        "detector: standalone Maven maven-compiler-plugin source=11" \
        "$dir" \
        "11" \
        "11" \
        "pom.xml:maven-compiler-plugin.source" \
        "$resolved_dir"
}

test_gradle_groovy_toolchain_11() {
    dir="$TMP_ROOT/gradle-groovy-toolchain-11"
    mkdir -p "$dir"
    cat >"$dir/build.gradle" <<'EOF'
plugins {
    id 'java'
}

java {
    toolchain {
        languageVersion = JavaLanguageVersion.of(11)
    }
}
EOF
    resolved_dir=$(CDPATH= cd -- "$dir" && pwd)
    assert_detector_output \
        "detector: standalone Gradle Groovy build.gradle JavaLanguageVersion.of(11)" \
        "$dir" \
        "11" \
        "11" \
        "build.gradle:JavaLanguageVersion.of" \
        "$resolved_dir"
}

test_gradle_groovy_source_compat_enum_11() {
    dir="$TMP_ROOT/gradle-groovy-compat-enum-11"
    mkdir -p "$dir"
    cat >"$dir/build.gradle" <<'EOF'
plugins {
    id 'java'
}

java {
    sourceCompatibility = JavaVersion.VERSION_11
    targetCompatibility = JavaVersion.VERSION_11
}
EOF
    resolved_dir=$(CDPATH= cd -- "$dir" && pwd)
    assert_detector_output \
        "detector: standalone Gradle Groovy build.gradle JavaVersion.VERSION_11" \
        "$dir" \
        "11" \
        "11" \
        "build.gradle:sourceCompatibility" \
        "$resolved_dir"
}

test_gradle_groovy_target_compat_string_11() {
    dir="$TMP_ROOT/gradle-groovy-compat-str-11"
    mkdir -p "$dir"
    cat >"$dir/build.gradle" <<'EOF'
apply plugin: 'java'

targetCompatibility = '11'
EOF
    resolved_dir=$(CDPATH= cd -- "$dir" && pwd)
    assert_detector_output \
        "detector: standalone Gradle Groovy build.gradle targetCompatibility='11'" \
        "$dir" \
        "11" \
        "11" \
        "build.gradle:targetCompatibility" \
        "$resolved_dir"
}

test_gradle_kotlin_toolchain_11() {
    dir="$TMP_ROOT/gradle-kts-toolchain-11"
    mkdir -p "$dir"
    cat >"$dir/build.gradle.kts" <<'EOF'
plugins {
    java
}

java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(11))
    }
}
EOF
    resolved_dir=$(CDPATH= cd -- "$dir" && pwd)
    assert_detector_output \
        "detector: standalone Gradle Kotlin build.gradle.kts JavaLanguageVersion.of(11)" \
        "$dir" \
        "11" \
        "11" \
        "build.gradle.kts:JavaLanguageVersion.of" \
        "$resolved_dir"
}

test_gradle_kotlin_jvm_toolchain_11() {
    dir="$TMP_ROOT/gradle-kts-jvmtoolchain-11"
    mkdir -p "$dir"
    cat >"$dir/build.gradle.kts" <<'EOF'
plugins {
    kotlin("jvm") version "1.9.22"
}

kotlin {
    jvmToolchain(11)
}
EOF
    resolved_dir=$(CDPATH= cd -- "$dir" && pwd)
    assert_detector_output \
        "detector: standalone Gradle Kotlin build.gradle.kts jvmToolchain(11)" \
        "$dir" \
        "11" \
        "11" \
        "build.gradle.kts:jvmToolchain" \
        "$resolved_dir"
}

test_gradle_kotlin_compat_11() {
    dir="$TMP_ROOT/gradle-kts-compat-11"
    mkdir -p "$dir"
    cat >"$dir/build.gradle.kts" <<'EOF'
plugins {
    java
}

java {
    sourceCompatibility = JavaVersion.VERSION_11
    targetCompatibility = JavaVersion.VERSION_11
}
EOF
    resolved_dir=$(CDPATH= cd -- "$dir" && pwd)
    assert_detector_output \
        "detector: standalone Gradle Kotlin build.gradle.kts JavaVersion.VERSION_11" \
        "$dir" \
        "11" \
        "11" \
        "build.gradle.kts:sourceCompatibility" \
        "$resolved_dir"
}

test_detector_missing_build_exits_nonzero() {
    dir="$TMP_ROOT/empty-dir"
    mkdir -p "$dir"
    if "$DETECTOR" "$dir" >/dev/null 2>&1; then
        fail "detector: empty directory should exit non-zero"
        return
    fi
    pass "detector: empty directory exits non-zero"
}

test_detector_accepts_build_file_path() {
    dir="$TMP_ROOT/maven-file-arg"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>11</maven.compiler.release>
  </properties>
</project>
EOF
    resolved_dir=$(CDPATH= cd -- "$dir" && pwd)
    assert_detector_output \
        "detector: accepts pom.xml file path argument" \
        "$dir/pom.xml" \
        "11" \
        "11" \
        "pom.xml:maven.compiler.release" \
        "$resolved_dir"
}

test_skill_package_structure
test_maven_release_11
test_maven_java_version_11
test_maven_source_target_11
test_maven_compiler_plugin_release_11
test_maven_compiler_plugin_source_11
test_gradle_groovy_toolchain_11
test_gradle_groovy_source_compat_enum_11
test_gradle_groovy_target_compat_string_11
test_gradle_kotlin_toolchain_11
test_gradle_kotlin_jvm_toolchain_11
test_gradle_kotlin_compat_11
test_detector_missing_build_exits_nonzero
test_detector_accepts_build_file_path

if [ -x "$REPO_ROOT/tests/test-tiers-preview.sh" ]; then
    if ! "$REPO_ROOT/tests/test-tiers-preview.sh"; then
        FAIL_COUNT=$((FAIL_COUNT + 1))
    fi
fi

printf '\nSummary: %d passed, %d failed\n' "$PASS_COUNT" "$FAIL_COUNT"
if [ "$FAIL_COUNT" -ne 0 ]; then
    exit 1
fi
