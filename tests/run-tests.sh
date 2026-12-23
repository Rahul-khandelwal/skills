#!/bin/sh
set -eu

REPO_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SKILL_DIR="$REPO_ROOT/skills/modern-java"
SKILL_FILE="$SKILL_DIR/SKILL.md"
DETECTOR="$SKILL_DIR/scripts/detect-jdk.sh"

. "$REPO_ROOT/tests/lib.sh"
init_test_env

assert_file_exists() {
    if [ -f "$1" ]; then
        return 0
    fi
    return 1
}

make_no_java_bin() {
    no_java="$TMP_ROOT/no-java-bin"
    if [ ! -d "$no_java" ]; then
        mkdir -p "$no_java"
        for d in /bin /usr/bin; do
            if [ -d "$d" ]; then
                for f in "$d"/*; do
                    b=$(basename -- "$f")
                    if [ "$b" != "java" ] && [ -e "$f" ] && [ ! -e "$no_java/$b" ]; then
                        ln -s "$f" "$no_java/$b" 2>/dev/null || true
                    fi
                done
            fi
        done
    fi
    printf '%s\n' "$no_java"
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

    if ! fm_err=$(validate_skill_frontmatter "$SKILL_FILE" "modern-java"); then
        fail "$test_name ($fm_err)"
        return
    fi

    links=$(extract_markdown_links "$SKILL_FILE")
    if [ -z "$links" ]; then
        fail "$test_name (expected relative links in SKILL.md)"
        return
    fi

    if ! broken=$(check_relative_links_in_file "$SKILL_FILE"); then
        fail "$test_name (broken relative link: $broken)"
        return
    fi

    if [ ! -x "$DETECTOR" ]; then
        fail "$test_name (detector script is not executable: $DETECTOR)"
        return
    fi

    pass "$test_name"
}

test_skill_windows_and_monorepo_docs() {
    test_name="skill package: Windows fallback, platform wrappers, and monorepo guidance"
    for needle in "PowerShell" "CMD" "mvnw.cmd" "gradlew.bat" "./mvnw" "./gradlew" "mvn" "gradle" "monorepo" "standalone" "switching to a different Java"; do
        if ! grep -qiF "$needle" "$SKILL_FILE"; then
            fail "$test_name (missing '$needle' in SKILL.md)"
            return
        fi
    done
    pass "$test_name"
}

test_skill_cross_version_idiom_index() {
    test_name="skill package: SKILL.md includes cross-version legacy-to-modern idiom index (Java 11, 17, 21, 25)"
    for needle in "11" "17" "21" "25" "List.of" "HttpClient" "record" "toList()" "getLast()" "Thread.ofVirtual()" "Gatherers" "ScopedValue"; do
        if ! grep -Fq -- "$needle" "$SKILL_FILE"; then
            fail "$test_name (missing '$needle' in SKILL.md)"
            return
        fi
    done
    pass "$test_name"
}

test_skill_modernization_boundaries_and_contracts() {
    test_name="skill package: SKILL.md documents modernization boundaries, contracts, and framework neutrality"
    for needle in "JPA" "Hibernate" "Jackson" "gRPC" "Protobuf" "JNI" "FFI" "ABI" "Spring Boot" "Quarkus" "Micronaut" "Jakarta EE" "untouched"; do
        if ! grep -qiF -- "$needle" "$SKILL_FILE"; then
            fail "$test_name (missing '$needle' in SKILL.md)"
            return
        fi
    done
    pass "$test_name"
}

test_skill_ci_quality_gates() {
    test_name="skill package: SKILL.md documents all 6 CI quality gates and verification tasks"
    for needle in "Spotless" "SpotBugs" "Checkstyle" "ErrorProne" "PMD" "ArchUnit" "spotlessCheck" "checkstyleMain" "spotbugsMain" "pmdMain" "verify"; do
        if ! grep -Fq -- "$needle" "$SKILL_FILE"; then
            fail "$test_name (missing '$needle' in SKILL.md)"
            return
        fi
    done
    pass "$test_name"
}

test_skill_package_scripts_and_sh_syntax() {
    test_name="skill package: all shell scripts are executable and pass POSIX sh -n syntax check"
    for script in "$DETECTOR" "$REPO_ROOT/tests/run-tests.sh" "$REPO_ROOT/tests/test-tiers-preview.sh" "$REPO_ROOT/tests/test-security.sh" "$REPO_ROOT/tests/test-package-release.sh" "$REPO_ROOT/tests/test-build-regressions.sh"; do
        if [ ! -x "$script" ]; then
            fail "$test_name (not executable: $script)"
            return
        fi
    done
    for script in "$DETECTOR" "$REPO_ROOT/tests/lib.sh" "$REPO_ROOT/tests/run-tests.sh" "$REPO_ROOT/tests/test-tiers-preview.sh" "$REPO_ROOT/tests/test-security.sh" "$REPO_ROOT/tests/test-package-release.sh" "$REPO_ROOT/tests/test-build-regressions.sh"; do
        if ! sh -n "$script" 2>/dev/null; then
            fail "$test_name (sh -n failed: $script)"
            return
        fi
    done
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
    no_java=$(make_no_java_bin)
    if env -i PATH="$no_java" HOME="${HOME:-}" "$DETECTOR" "$dir" >/dev/null 2>&1; then
        fail "detector: empty directory without java should exit non-zero"
        return
    fi
    pass "detector: empty directory without java exits non-zero"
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

# Slice 1 (Ticket 02): Upward walk from .java file & polyglot monorepo
test_polyglot_monorepo_upward_walk() {
    mono="$TMP_ROOT/polyglot-mono"
    mkdir -p "$mono/.git"
    mkdir -p "$mono/frontend/src"
    mkdir -p "$mono/services/billing/src/main/java/com/acme"
    mkdir -p "$mono/services/orders/src/main/java/com/acme"
    mkdir -p "$mono/mock-jdk-25/bin"

    cat >"$mono/mock-jdk-25/bin/java" <<'EOF'
#!/bin/sh
echo 'openjdk version "25" 2025-09-16 LTS' >&2
EOF
    chmod +x "$mono/mock-jdk-25/bin/java"

    cat >"$mono/frontend/package.json" <<'EOF'
{"name": "frontend"}
EOF
    cat >"$mono/services/billing/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>11</maven.compiler.release>
  </properties>
</project>
EOF
    cat >"$mono/services/billing/src/main/java/com/acme/Billing.java" <<'EOF'
package com.acme;
public class Billing {}
EOF

    cat >"$mono/services/orders/build.gradle.kts" <<'EOF'
java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(21))
    }
}
EOF
    cat >"$mono/services/orders/src/main/java/com/acme/Orders.java" <<'EOF'
package com.acme;
public class Orders {}
EOF

    billing_dir=$(CDPATH= cd -- "$mono/services/billing" && pwd)
    orders_dir=$(CDPATH= cd -- "$mono/services/orders" && pwd)

    JAVA_HOME="$mono/mock-jdk-25" assert_detector_output \
        "detector: polyglot monorepo walks up from Billing.java to Java 11 module" \
        "$mono/services/billing/src/main/java/com/acme/Billing.java" \
        "11" \
        "11" \
        "pom.xml:maven.compiler.release" \
        "$billing_dir"

    JAVA_HOME="$mono/mock-jdk-25" assert_detector_output \
        "detector: polyglot monorepo walks up from Orders.java to Java 21 module" \
        "$mono/services/orders/src/main/java/com/acme/Orders.java" \
        "21" \
        "21" \
        "build.gradle.kts:JavaLanguageVersion.of" \
        "$orders_dir"
}

test_crlf_maven_and_gradle() {
    dir_m="$TMP_ROOT/crlf-maven"
    mkdir -p "$dir_m"
    printf '<project>\r\n  <properties>\r\n    <maven.compiler.release>17</maven.compiler.release>\r\n  </properties>\r\n</project>\r\n' >"$dir_m/pom.xml"
    resolved_m=$(CDPATH= cd -- "$dir_m" && pwd)
    assert_detector_output \
        "detector: CRLF pom.xml strips CR cleanly" \
        "$dir_m/pom.xml" \
        "17" \
        "17" \
        "pom.xml:maven.compiler.release" \
        "$resolved_m"

    dir_g="$TMP_ROOT/crlf-gradle"
    mkdir -p "$dir_g"
    printf 'java {\r\n    sourceCompatibility = JavaVersion.VERSION_17\r\n}\r\n' >"$dir_g/build.gradle"
    resolved_g=$(CDPATH= cd -- "$dir_g" && pwd)
    assert_detector_output \
        "detector: CRLF build.gradle strips CR cleanly" \
        "$dir_g" \
        "17" \
        "17" \
        "build.gradle:sourceCompatibility" \
        "$resolved_g"
}

# Slice 2 (Ticket 02): Maven parent POM inheritance & property resolution
test_maven_parent_pom_inheritance() {
    root="$TMP_ROOT/maven-parent-default"
    mkdir -p "$root/child/src/main/java/com/acme"
    printf '<project>\r\n  <modelVersion>4.0.0</modelVersion>\r\n  <properties>\r\n    <maven.compiler.release>17</maven.compiler.release>\r\n  </properties>\r\n</project>\r\n' >"$root/pom.xml"
    printf '<project>\r\n  <parent>\r\n    <groupId>com.acme</groupId>\r\n    <artifactId>root</artifactId>\r\n    <version>1.0.0</version>\r\n  </parent>\r\n  <artifactId>child</artifactId>\r\n</project>\r\n' >"$root/child/pom.xml"
    cat >"$root/child/src/main/java/com/acme/App.java" <<'EOF'
package com.acme;
public class App {}
EOF
    child_dir=$(CDPATH= cd -- "$root/child" && pwd)
    assert_detector_output \
        "detector: Maven child inherits parent POM via default ../pom.xml (CRLF)" \
        "$root/child/src/main/java/com/acme/App.java" \
        "17" \
        "17" \
        "../pom.xml:maven.compiler.release" \
        "$child_dir"
}

test_maven_parent_pom_custom_relpath_and_props() {
    root="$TMP_ROOT/maven-parent-props"
    mkdir -p "$root/parent-pom" "$root/services/svc-a" "$root/services/svc-b" "$root/services/svc-c"
    cat >"$root/parent-pom/pom.xml" <<'EOF'
<project>
  <properties>
    <jdk.version>21</jdk.version>
  </properties>
  <build>
    <pluginManagement>
      <plugins>
        <plugin>
          <artifactId>maven-compiler-plugin</artifactId>
          <configuration>
            <release>${jdk.version}</release>
          </configuration>
        </plugin>
      </plugins>
    </pluginManagement>
  </build>
</project>
EOF
    cat >"$root/services/svc-a/pom.xml" <<'EOF'
<project>
  <parent>
    <groupId>com.acme</groupId>
    <artifactId>parent</artifactId>
    <version>1.0.0</version>
    <relativePath>../../parent-pom/pom.xml</relativePath>
  </parent>
  <artifactId>svc-a</artifactId>
</project>
EOF
    cat >"$root/services/svc-b/pom.xml" <<'EOF'
<project>
  <parent>
    <groupId>com.acme</groupId>
    <artifactId>parent</artifactId>
    <version>1.0.0</version>
    <relativePath>../../parent-pom</relativePath>
  </parent>
  <properties>
    <jdk.version>11</jdk.version>
  </properties>
</project>
EOF
    cat >"$root/services/svc-c/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>${java.version}</maven.compiler.release>
    <java.version>17</java.version>
  </properties>
</project>
EOF

    dir_a=$(CDPATH= cd -- "$root/services/svc-a" && pwd)
    dir_b=$(CDPATH= cd -- "$root/services/svc-b" && pwd)
    dir_c=$(CDPATH= cd -- "$root/services/svc-c" && pwd)

    assert_detector_output \
        "detector: Maven parent POM custom relativePath resolves \${jdk.version}" \
        "$root/services/svc-a" \
        "21" \
        "21" \
        "../../parent-pom/pom.xml:maven-compiler-plugin.release" \
        "$dir_a"

    assert_detector_output \
        "detector: Maven child property overrides parent \${jdk.version}" \
        "$root/services/svc-b" \
        "11" \
        "11" \
        "../../parent-pom/pom.xml:maven-compiler-plugin.release" \
        "$dir_b"

    assert_detector_output \
        "detector: Maven local property reference \${java.version} resolves" \
        "$root/services/svc-c" \
        "17" \
        "17" \
        "pom.xml:maven.compiler.release" \
        "$dir_c"
}

test_maven_empty_relative_path_stops_parent() {
    root="$TMP_ROOT/maven-empty-relpath"
    mkdir -p "$root/child"
    cat >"$root/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>17</maven.compiler.release>
  </properties>
</project>
EOF
    cat >"$root/child/pom.xml" <<'EOF'
<project>
  <parent>
    <groupId>com.acme</groupId>
    <artifactId>external-parent</artifactId>
    <version>1.0.0</version>
    <relativePath/>
  </parent>
</project>
EOF
    no_java=$(make_no_java_bin)
    if env -i PATH="$no_java" HOME="${HOME:-}" "$DETECTOR" "$root/child" >/dev/null 2>&1; then
        fail "detector: Maven <relativePath/> should not inherit ../pom.xml"
        return
    fi
    pass "detector: Maven <relativePath/> stops local parent inheritance"
}

# Slice 3 (Ticket 02): Gradle libs.versions.toml version catalog lookup
test_gradle_version_catalog_refs() {
    root="$TMP_ROOT/gradle-catalog-refs"
    mkdir -p "$root/.git" "$root/gradle" "$root/services/orders" "$root/services/billing"
    printf '[versions]\r\njava = "21"\r\njdk = "17"\r\nspringBoot = "3.2.0"\r\n\r\n[libraries]\r\nguava = "com.google.guava:guava:33.0.0-jre"\r\n' >"$root/gradle/libs.versions.toml"

    cat >"$root/services/orders/build.gradle.kts" <<'EOF'
plugins {
    java
}

java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(libs.versions.java.get()))
    }
}
EOF
    cat >"$root/services/billing/build.gradle" <<'EOF'
plugins {
    id 'org.jetbrains.kotlin.jvm'
}

kotlin {
    jvmToolchain(libs.versions.jdk.get().toInteger())
}
EOF

    orders_dir=$(CDPATH= cd -- "$root/services/orders" && pwd)
    billing_dir=$(CDPATH= cd -- "$root/services/billing" && pwd)

    assert_detector_output \
        "detector: Gradle Kotlin resolves libs.versions.java from ancestor libs.versions.toml (CRLF)" \
        "$root/services/orders" \
        "21" \
        "21" \
        "gradle/libs.versions.toml:versions.java" \
        "$orders_dir"

    assert_detector_output \
        "detector: Gradle Groovy resolves libs.versions.jdk from ancestor libs.versions.toml (CRLF)" \
        "$root/services/billing" \
        "17" \
        "17" \
        "gradle/libs.versions.toml:versions.jdk" \
        "$billing_dir"
}

test_gradle_version_catalog_implicit_fallback() {
    root="$TMP_ROOT/gradle-catalog-implicit"
    mkdir -p "$root/.git" "$root/gradle" "$root/services/api"
    cat >"$root/gradle/libs.versions.toml" <<'EOF'
[versions]
jvmToolchain = "17"

[libraries]
java = "com.example:java:9.0.0"
EOF
    cat >"$root/services/api/build.gradle.kts" <<'EOF'
plugins {
    java
}
EOF
    api_dir=$(CDPATH= cd -- "$root/services/api" && pwd)
    assert_detector_output \
        "detector: Gradle module without explicit version falls back to libs.versions.toml [versions]" \
        "$root/services/api" \
        "17" \
        "17" \
        "gradle/libs.versions.toml:versions.jvmToolchain" \
        "$api_dir"
}

test_gradle_version_catalog_scoped_to_versions_and_escaped() {
    root="$TMP_ROOT/gradle-catalog-scoped"
    mkdir -p "$root/.git" "$root/gradle" "$root/services/svc"
    cat >"$root/gradle/libs.versions.toml" <<'EOF'
[libraries]
javaXversion = "com.example:x:9.0.0"
java.version = "com.example:dot:9.0.0"

[versions]
java-version = "17"
EOF
    cat >"$root/services/svc/build.gradle.kts" <<'EOF'
java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(libs.versions.java.version.get()))
    }
}
EOF
    svc_dir=$(CDPATH= cd -- "$root/services/svc" && pwd)
    assert_detector_output \
        "detector: TOML lookup scopes to [versions] and escapes dots in alias_key" \
        "$root/services/svc" \
        "17" \
        "17" \
        "gradle/libs.versions.toml:versions.java-version" \
        "$svc_dir"

    libs_only="$TMP_ROOT/gradle-catalog-libs-only"
    mkdir -p "$libs_only/.git" "$libs_only/gradle" "$libs_only/app"
    cat >"$libs_only/gradle/libs.versions.toml" <<'EOF'
[libraries]
java = "9"
java.version = "9"
onlyInLibs = "9"

[versions]
spring = "3.2.0"
EOF
    cat >"$libs_only/app/build.gradle.kts" <<'EOF'
java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(libs.versions.java.version.get()))
    }
}
EOF
    no_java=$(make_no_java_bin)
    if env -i PATH="$no_java" HOME="${HOME:-}" "$DETECTOR" "$libs_only/app" >/dev/null 2>&1; then
        fail "detector: TOML lookup must not match keys from [libraries]"
        return
    fi
    pass "detector: TOML lookup ignores keys defined only in [libraries]"
}

# Slice 4 (Ticket 02): Gradle buildSrc / build-logic convention plugins
test_gradle_buildsrc_convention_plugin() {
    root="$TMP_ROOT/gradle-buildsrc"
    mkdir -p "$root/.git" "$root/buildSrc/src/main/kotlin" "$root/services/orders"
    cat >"$root/settings.gradle.kts" <<'EOF'
rootProject.name = "acme"
include("services:orders")
EOF
    printf 'plugins {\r\n    java\r\n}\r\n\r\njava {\r\n    toolchain {\r\n        languageVersion.set(JavaLanguageVersion.of(17))\r\n    }\r\n}\r\n' >"$root/buildSrc/src/main/kotlin/acme.java-conventions.gradle.kts"
    cat >"$root/services/orders/build.gradle.kts" <<'EOF'
plugins {
    id("acme.java-conventions")
}
EOF
    orders_dir=$(CDPATH= cd -- "$root/services/orders" && pwd)
    assert_detector_output \
        "detector: Gradle resolves buildSrc convention plugin (CRLF)" \
        "$root/services/orders" \
        "17" \
        "17" \
        "buildSrc/src/main/kotlin/acme.java-conventions.gradle.kts:JavaLanguageVersion.of" \
        "$orders_dir"
}

test_gradle_build_logic_multiple_conventions() {
    root="$TMP_ROOT/gradle-build-logic"
    mkdir -p "$root/.git" "$root/build-logic/convention/src/main/kotlin" "$root/services/legacy" "$root/services/modern"
    cat >"$root/settings.gradle.kts" <<'EOF'
include("services:legacy", "services:modern")
EOF
    cat >"$root/build-logic/convention/src/main/kotlin/java-11.gradle.kts" <<'EOF'
kotlin {
    jvmToolchain(11)
}
EOF
    cat >"$root/build-logic/convention/src/main/kotlin/java-21.gradle.kts" <<'EOF'
java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(21))
    }
}
EOF
    cat >"$root/services/legacy/build.gradle.kts" <<'EOF'
plugins {
    id("java-11")
}
EOF
    cat >"$root/services/modern/build.gradle.kts" <<'EOF'
plugins {
    id("java-21")
}
EOF
    legacy_dir=$(CDPATH= cd -- "$root/services/legacy" && pwd)
    modern_dir=$(CDPATH= cd -- "$root/services/modern" && pwd)

    assert_detector_output \
        "detector: Gradle build-logic matches applied java-11 convention plugin" \
        "$root/services/legacy" \
        "11" \
        "11" \
        "build-logic/convention/src/main/kotlin/java-11.gradle.kts:jvmToolchain" \
        "$legacy_dir"

    assert_detector_output \
        "detector: Gradle build-logic matches applied java-21 convention plugin" \
        "$root/services/modern" \
        "21" \
        "21" \
        "build-logic/convention/src/main/kotlin/java-21.gradle.kts:JavaLanguageVersion.of" \
        "$modern_dir"
}

test_gradle_ancestor_subprojects_fallback() {
    root="$TMP_ROOT/gradle-subprojects"
    mkdir -p "$root/.git" "$root/lib"
    cat >"$root/settings.gradle" <<'EOF'
include 'lib'
EOF
    cat >"$root/build.gradle" <<'EOF'
subprojects {
    apply plugin: 'java'
    sourceCompatibility = JavaVersion.VERSION_17
}
EOF
    cat >"$root/lib/build.gradle" <<'EOF'
dependencies {
}
EOF
    lib_dir=$(CDPATH= cd -- "$root/lib" && pwd)
    assert_detector_output \
        "detector: Gradle subproject falls back to root build.gradle subprojects config" \
        "$root/lib" \
        "17" \
        "17" \
        "build.gradle:sourceCompatibility" \
        "$lib_dir"
}

test_gradle_conventions_ignore_block_commented_plugin_id() {
    root="$TMP_ROOT/gradle-block-comment-plugin"
    mkdir -p "$root/.git" "$root/build-logic/src/main/kotlin" "$root/services/app"
    cat >"$root/build-logic/src/main/kotlin/a-legacy.gradle.kts" <<'EOF'
java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(8))
    }
}
EOF
    cat >"$root/build-logic/src/main/kotlin/z-modern.gradle.kts" <<'EOF'
java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(21))
    }
}
EOF
    cat >"$root/services/app/build.gradle.kts" <<'EOF'
plugins {
    /*
       id("a-legacy")
    */
    id("z-modern")
}
EOF
    app_dir=$(CDPATH= cd -- "$root/services/app" && pwd)
    assert_detector_output \
        "detector: Gradle convention matching ignores block-commented plugin IDs" \
        "$root/services/app" \
        "21" \
        "21" \
        "build-logic/src/main/kotlin/z-modern.gradle.kts:JavaLanguageVersion.of" \
        "$app_dir"
}

# Slice 5 (Ticket 02): Toolchain pin files precedence & build override
test_toolchain_pin_precedence() {
    dir="$TMP_ROOT/toolchain-precedence"
    mkdir -p "$dir/.git"
    printf '# comment\r\njava=21.0.2-tem\r\n' >"$dir/.sdkmanrc"
    printf 'nodejs 20.0.0\r\njava temurin-17.0.9+9\r\n' >"$dir/.tool-versions"
    printf '[env]\r\nFOO = "bar"\r\n[tools]\r\njava = "11"\r\n' >"$dir/mise.toml"
    printf '# jenv pin\r\nopenjdk64-1.8.0_392\r\n' >"$dir/.java-version"

    resolved_dir=$(CDPATH= cd -- "$dir" && pwd)

    assert_detector_output \
        "detector: toolchain precedence prefers .sdkmanrc over .tool-versions/mise.toml/.java-version (CRLF)" \
        "$dir" \
        "21" \
        "21" \
        ".sdkmanrc" \
        "$resolved_dir"

    rm -f "$dir/.sdkmanrc"
    assert_detector_output \
        "detector: toolchain precedence falls back to .tool-versions (CRLF)" \
        "$dir" \
        "17" \
        "17" \
        ".tool-versions" \
        "$resolved_dir"

    rm -f "$dir/.tool-versions"
    assert_detector_output \
        "detector: toolchain precedence falls back to mise.toml (CRLF)" \
        "$dir" \
        "11" \
        "11" \
        "mise.toml" \
        "$resolved_dir"

    rm -f "$dir/mise.toml"
    assert_detector_output \
        "detector: toolchain precedence falls back to .java-version (CRLF)" \
        "$dir" \
        "8" \
        "8" \
        ".java-version" \
        "$resolved_dir"
}

test_toolchain_pin_module_fallback_and_build_override() {
    root="$TMP_ROOT/toolchain-override"
    mkdir -p "$root/.git" "$root/services/unconfigured/src/main/java" "$root/services/configured/src/main/java"
    printf 'java=21.0.2-tem\r\n' >"$root/.sdkmanrc"
    cat >"$root/services/unconfigured/pom.xml" <<'EOF'
<project>
  <artifactId>unconfigured</artifactId>
</project>
EOF
    cat >"$root/services/unconfigured/src/main/java/App.java" <<'EOF'
public class App {}
EOF
    cat >"$root/services/configured/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>11</maven.compiler.release>
  </properties>
</project>
EOF
    cat >"$root/services/configured/src/main/java/App.java" <<'EOF'
public class App {}
EOF

    unconf_dir=$(CDPATH= cd -- "$root/services/unconfigured" && pwd)
    conf_dir=$(CDPATH= cd -- "$root/services/configured" && pwd)

    assert_detector_output \
        "detector: unconfigured Maven module falls back to repo .sdkmanrc keeping module_path" \
        "$root/services/unconfigured/src/main/java/App.java" \
        "21" \
        "21" \
        ".sdkmanrc" \
        "$unconf_dir"

    assert_detector_output \
        "detector: configured Maven module overrides repo .sdkmanrc" \
        "$root/services/configured/src/main/java/App.java" \
        "11" \
        "11" \
        "pom.xml:maven.compiler.release" \
        "$conf_dir"
}

# Slice 6 (Ticket 02): java -version fallback (JAVA_HOME / PATH) & precedence
test_java_version_fallback_and_precedence() {
    root="$TMP_ROOT/java-version-fallback"
    mkdir -p "$root/empty" "$root/with-pin" "$root/with-pom" "$root/jdk17/bin" "$root/path-jdk8/bin"
    no_java=$(make_no_java_bin)

    cat >"$root/jdk17/bin/java" <<'EOF'
#!/bin/sh
printf 'openjdk version "17.0.9" 2023-10-17 LTS\r\n' >&2
EOF
    chmod +x "$root/jdk17/bin/java"

    cat >"$root/path-jdk8/bin/java" <<'EOF'
#!/bin/sh
printf 'openjdk version "1.8.0_392"\r\n' >&2
EOF
    chmod +x "$root/path-jdk8/bin/java"

    cat >"$root/with-pin/.java-version" <<'EOF'
11
EOF
    cat >"$root/with-pom/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>11</maven.compiler.release>
  </properties>
</project>
EOF

    empty_dir=$(CDPATH= cd -- "$root/empty" && pwd)
    pin_dir=$(CDPATH= cd -- "$root/with-pin" && pwd)
    pom_dir=$(CDPATH= cd -- "$root/with-pom" && pwd)

    # 1. JAVA_HOME fallback when no build or toolchain file exists
    JAVA_HOME="$root/jdk17" PATH="$root/path-jdk8/bin:$no_java" assert_detector_output \
        "detector: falls back to JAVA_HOME java -version when no build or toolchain pin exists" \
        "$root/empty" \
        "17" \
        "17" \
        "JAVA_HOME:java -version" \
        "$empty_dir"

    # 2. PATH java -version fallback when JAVA_HOME is unset
    output=$(env -i PATH="$root/path-jdk8/bin:$no_java" HOME="${HOME:-}" "$DETECTOR" "$root/empty" 2>&1) || {
        fail "detector: falls back to PATH java -version (exited non-zero: $output)"
        return
    }
    if [ "$(get_kv major_version "$output")" != "8" ] || \
       [ "$(get_kv tier "$output")" != "8" ] || \
       [ "$(get_kv source "$output")" != "java -version" ] || \
       [ "$(get_kv module_path "$output")" != "$empty_dir" ]; then
        fail "detector: falls back to PATH java -version (got: $output)"
    else
        pass "detector: falls back to PATH java -version (1.8 -> 8)"
    fi

    # 3. Toolchain file overrides JAVA_HOME / PATH
    JAVA_HOME="$root/jdk17" PATH="$root/path-jdk8/bin:$no_java" assert_detector_output \
        "detector: toolchain pin overrides JAVA_HOME and PATH java -version" \
        "$root/with-pin" \
        "11" \
        "11" \
        ".java-version" \
        "$pin_dir"

    # 4. Build config overrides JAVA_HOME / PATH
    JAVA_HOME="$root/jdk17" PATH="$root/path-jdk8/bin:$no_java" assert_detector_output \
        "detector: build config overrides JAVA_HOME and PATH java -version" \
        "$root/with-pom" \
        "11" \
        "11" \
        "pom.xml:maven.compiler.release" \
        "$pom_dir"
}

test_skill_package_structure
test_skill_windows_and_monorepo_docs
test_skill_cross_version_idiom_index
test_skill_modernization_boundaries_and_contracts
test_skill_ci_quality_gates
test_skill_package_scripts_and_sh_syntax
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
test_polyglot_monorepo_upward_walk
test_crlf_maven_and_gradle
test_maven_parent_pom_inheritance
test_maven_parent_pom_custom_relpath_and_props
test_maven_empty_relative_path_stops_parent
test_gradle_version_catalog_refs
test_gradle_version_catalog_implicit_fallback
test_gradle_version_catalog_scoped_to_versions_and_escaped
test_gradle_buildsrc_convention_plugin
test_gradle_build_logic_multiple_conventions
test_gradle_ancestor_subprojects_fallback
test_gradle_conventions_ignore_block_commented_plugin_id
test_toolchain_pin_precedence
test_toolchain_pin_module_fallback_and_build_override
test_java_version_fallback_and_precedence

if [ -x "$REPO_ROOT/tests/test-tiers-preview.sh" ]; then
    if ! "$REPO_ROOT/tests/test-tiers-preview.sh"; then
        FAIL_COUNT=$((FAIL_COUNT + 1))
    fi
fi

if [ -x "$REPO_ROOT/tests/test-security.sh" ]; then
    if ! "$REPO_ROOT/tests/test-security.sh"; then
        FAIL_COUNT=$((FAIL_COUNT + 1))
    fi
fi

if [ -x "$REPO_ROOT/tests/test-package-release.sh" ]; then
    if ! "$REPO_ROOT/tests/test-package-release.sh"; then
        FAIL_COUNT=$((FAIL_COUNT + 1))
    fi
fi

if [ -x "$REPO_ROOT/tests/test-build-regressions.sh" ]; then
    if ! "$REPO_ROOT/tests/test-build-regressions.sh"; then
        FAIL_COUNT=$((FAIL_COUNT + 1))
    fi
fi

printf '\nSummary: %d passed, %d failed\n' "$PASS_COUNT" "$FAIL_COUNT"
if [ "$FAIL_COUNT" -ne 0 ]; then
    exit 1
fi
