#!/bin/sh
set -eu

REPO_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SKILL_DIR="$REPO_ROOT/skills/modern-java"
SKILL_FILE="$SKILL_DIR/SKILL.md"
DETECTOR="$SKILL_DIR/scripts/detect-jdk.sh"

. "$REPO_ROOT/tests/lib.sh"
init_test_env

assert_tier_output() {
    test_name=$1
    target_path=$2
    expected_major=$3
    expected_tier=$4

    if ! output=$("$DETECTOR" "$target_path" 2>&1); then
        fail "$test_name (detector exited non-zero: $output)"
        return
    fi

    actual_major=$(get_kv "major_version" "$output")
    actual_tier=$(get_kv "tier" "$output")

    if [ "$actual_major" != "$expected_major" ] || [ "$actual_tier" != "$expected_tier" ]; then
        fail "$test_name (got major='$actual_major' tier='$actual_tier'; expected major='$expected_major' tier='$expected_tier')"
        return
    fi

    pass "$test_name"
}

assert_tier_preview_output() {
    test_name=$1
    target_path=$2
    expected_major=$3
    expected_tier=$4
    expected_preview=$5

    if ! output=$("$DETECTOR" "$target_path" 2>&1); then
        fail "$test_name (detector exited non-zero: $output)"
        return
    fi

    actual_major=$(get_kv "major_version" "$output")
    actual_tier=$(get_kv "tier" "$output")
    actual_preview=$(get_kv "preview" "$output")

    if [ "$actual_major" != "$expected_major" ] || \
       [ "$actual_tier" != "$expected_tier" ] || \
       [ "$actual_preview" != "$expected_preview" ]; then
        fail "$test_name (got major='$actual_major' tier='$actual_tier' preview='$actual_preview'; expected major='$expected_major' tier='$expected_tier' preview='$expected_preview')"
        return
    fi

    pass "$test_name"
}

test_maven_java_7_floor_8() {
    dir="$TMP_ROOT/maven-java-7"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.source>1.7</maven.compiler.source>
  </properties>
</project>
EOF
    assert_tier_output "tiers: Maven 1.7 maps to major=7 tier=8 (floor)" "$dir" "7" "8"
}

test_maven_java_8_numeric() {
    dir="$TMP_ROOT/maven-java-8-num"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>8</maven.compiler.release>
  </properties>
</project>
EOF
    assert_tier_output "tiers: Maven 8 maps to major=8 tier=8" "$dir" "8" "8"
}

test_maven_java_9_maps_to_8() {
    dir="$TMP_ROOT/maven-java-9"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>9</maven.compiler.release>
  </properties>
</project>
EOF
    assert_tier_output "tiers: Maven 9 maps to major=9 tier=8 (safe floor)" "$dir" "9" "8"
}

test_gradle_java_10_maps_to_8() {
    dir="$TMP_ROOT/gradle-java-10"
    mkdir -p "$dir"
    cat >"$dir/build.gradle.kts" <<'EOF'
java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(10))
    }
}
EOF
    assert_tier_output "tiers: Gradle 10 maps to major=10 tier=8 (safe floor)" "$dir" "10" "8"
}

test_maven_preview_compiler_args_arg() {
    dir="$TMP_ROOT/maven-preview-args"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>25</maven.compiler.release>
  </properties>
  <build>
    <plugins>
      <plugin>
        <groupId>org.apache.maven.plugins</groupId>
        <artifactId>maven-compiler-plugin</artifactId>
        <configuration>
          <compilerArgs>
            <arg>--enable-preview</arg>
          </compilerArgs>
        </configuration>
      </plugin>
    </plugins>
  </build>
</project>
EOF
    assert_tier_preview_output "preview: Maven <compilerArgs><arg>--enable-preview</arg>" "$dir" "25" "25" "true"
}

test_maven_preview_compiler_argument() {
    dir="$TMP_ROOT/maven-preview-argument"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>21</maven.compiler.release>
  </properties>
  <build>
    <plugins>
      <plugin>
        <artifactId>maven-compiler-plugin</artifactId>
        <configuration>
          <compilerArgument>--enable-preview</compilerArgument>
        </configuration>
      </plugin>
    </plugins>
  </build>
</project>
EOF
    assert_tier_preview_output "preview: Maven <compilerArgument>--enable-preview</compilerArgument>" "$dir" "21" "21" "true"
}

test_maven_preview_omitted_and_commented() {
    dir="$TMP_ROOT/maven-preview-false"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>25</maven.compiler.release>
  </properties>
  <build>
    <plugins>
      <plugin>
        <artifactId>maven-compiler-plugin</artifactId>
        <configuration>
          <!--
          <compilerArgs>
            <arg>--enable-preview</arg>
          </compilerArgs>
          -->
          <compilerArgs>
            <arg>-Xlint:all</arg>
          </compilerArgs>
        </configuration>
      </plugin>
    </plugins>
  </build>
</project>
EOF
    assert_tier_preview_output "preview: Maven omitted/commented emits preview=false" "$dir" "25" "25" "false"
}

test_maven_preview_ignores_other_plugins() {
    dir="$TMP_ROOT/maven-preview-other-plugin"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>25</maven.compiler.release>
  </properties>
  <build>
    <plugins>
      <plugin>
        <groupId>org.codehaus.mojo</groupId>
        <artifactId>exec-maven-plugin</artifactId>
        <configuration>
          <compilerArgs>
            <arg>--enable-preview</arg>
          </compilerArgs>
        </configuration>
      </plugin>
      <plugin>
        <artifactId>maven-compiler-plugin</artifactId>
        <configuration>
          <compilerArgs>
            <arg>-Xlint:all</arg>
          </compilerArgs>
        </configuration>
      </plugin>
    </plugins>
  </build>
</project>
EOF
    assert_tier_preview_output "preview: Maven ignores --enable-preview in non-compiler plugin" "$dir" "25" "25" "false"
}

test_gradle_groovy_preview_compiler_args() {
    dir="$TMP_ROOT/gradle-groovy-preview"
    mkdir -p "$dir"
    cat >"$dir/build.gradle" <<'EOF'
plugins {
    id 'java'
}

java {
    toolchain {
        languageVersion = JavaLanguageVersion.of(25)
    }
}

tasks.withType(JavaCompile).configureEach {
    options.compilerArgs += ['--enable-preview']
}
EOF
    assert_tier_preview_output "preview: Gradle Groovy compilerArgs --enable-preview" "$dir" "25" "25" "true"
}

test_gradle_groovy_preview_jvm_args() {
    dir="$TMP_ROOT/gradle-groovy-jvm-preview"
    mkdir -p "$dir"
    cat >"$dir/build.gradle" <<'EOF'
java {
    toolchain {
        languageVersion = JavaLanguageVersion.of(21)
    }
}

test {
    jvmArgs '--enable-preview'
}
EOF
    assert_tier_preview_output "preview: Gradle Groovy jvmArgs --enable-preview" "$dir" "21" "21" "true"
}

test_gradle_kotlin_preview_multiline() {
    dir="$TMP_ROOT/gradle-kts-preview"
    mkdir -p "$dir"
    cat >"$dir/build.gradle.kts" <<'EOF'
plugins {
    java
}

java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(25))
    }
}

tasks.withType<JavaCompile>().configureEach {
    options.compilerArgs.addAll(
        listOf(
            "--enable-preview",
            "-Xlint:preview"
        )
    )
}
EOF
    assert_tier_preview_output "preview: Gradle Kotlin multiline compilerArgs --enable-preview" "$dir" "25" "25" "true"
}

test_gradle_preview_omitted_and_commented() {
    dir="$TMP_ROOT/gradle-preview-false"
    mkdir -p "$dir"
    cat >"$dir/build.gradle.kts" <<'EOF'
java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(25))
    }
}

tasks.withType<JavaCompile>().configureEach {
    // options.compilerArgs.add("--enable-preview")
    /*
       options.compilerArgs.addAll(listOf("--enable-preview"))
    */
    options.compilerArgs.add("-Xlint:all")
}
EOF
    assert_tier_preview_output "preview: Gradle omitted/commented emits preview=false" "$dir" "25" "25" "false"
}

test_gradle_module_preview_preserved_with_conventions() {
    root="$TMP_ROOT/gradle-conventions-mod-preview"
    mkdir -p "$root/.git" "$root/build-logic/src/main/kotlin" "$root/services/app"
    cat >"$root/build-logic/src/main/kotlin/java-21.gradle.kts" <<'EOF'
java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(21))
    }
}
EOF
    cat >"$root/services/app/build.gradle.kts" <<'EOF'
plugins {
    id("java-21")
}

tasks.withType<JavaCompile>().configureEach {
    options.compilerArgs.add("--enable-preview")
}
EOF
    assert_tier_preview_output "preview: Gradle module --enable-preview preserved with convention plugin" "$root/services/app" "21" "21" "true"
}

test_gradle_module_preview_preserved_with_ancestor_subprojects() {
    root="$TMP_ROOT/gradle-ancestor-mod-preview"
    mkdir -p "$root/.git" "$root/lib"
    cat >"$root/settings.gradle" <<'EOF'
include 'lib'
EOF
    cat >"$root/build.gradle" <<'EOF'
subprojects {
    apply plugin: 'java'
    sourceCompatibility = JavaVersion.VERSION_21
}
EOF
    cat >"$root/lib/build.gradle" <<'EOF'
tasks.withType(JavaCompile).configureEach {
    options.compilerArgs += ['--enable-preview']
}
EOF
    assert_tier_preview_output "preview: Gradle module --enable-preview preserved with ancestor subprojects" "$root/lib" "21" "21" "true"
}

test_gradle_preview_ignores_unrelated_string_literals() {
    dir="$TMP_ROOT/gradle-preview-literal"
    mkdir -p "$dir"
    cat >"$dir/build.gradle.kts" <<'EOF'
java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(25))
    }
}

description = "Note: do not enable --enable-preview in production"
val banner = "--enable-preview"

tasks.withType<JavaCompile>().configureEach {
    options.compilerArgs.add("-Xlint:all")
}
EOF
    assert_tier_preview_output "preview: Gradle ignores --enable-preview inside unrelated string literals" "$dir" "25" "25" "false"
}

test_crlf_maven_preview() {
    dir="$TMP_ROOT/maven-crlf-preview"
    mkdir -p "$dir"
    printf '<project>\r\n  <properties>\r\n    <maven.compiler.release>25</maven.compiler.release>\r\n  </properties>\r\n  <build>\r\n    <plugins>\r\n      <plugin>\r\n        <artifactId>maven-compiler-plugin</artifactId>\r\n        <configuration>\r\n          <compilerArgs>\r\n            <arg>--enable-preview</arg>\r\n          </compilerArgs>\r\n        </configuration>\r\n      </plugin>\r\n    </plugins>\r\n  </build>\r\n</project>\r\n' >"$dir/pom.xml"
    assert_tier_preview_output "preview: CRLF pom.xml --enable-preview" "$dir" "25" "25" "true"
}

test_skill_cumulative_links_and_yaml() {
    test_name="package: SKILL.md YAML frontmatter and all 4 cumulative reference links"

    if ! fm_err=$(validate_skill_frontmatter "$SKILL_FILE" "modern-java"); then
        fail "$test_name ($fm_err)"
        return
    fi

    for ref in references/java-11.md references/java-17.md references/java-21.md references/java-25.md scripts/detect-jdk.sh; do
        if [ ! -f "$SKILL_DIR/$ref" ]; then
            fail "$test_name (missing file: $ref)"
            return
        fi
        if ! grep -Fq "($ref)" "$SKILL_FILE"; then
            fail "$test_name (SKILL.md missing relative link to $ref)"
            return
        fi
    done

    for doc in "$SKILL_FILE" \
        "$SKILL_DIR/references/java-11.md" \
        "$SKILL_DIR/references/java-17.md" \
        "$SKILL_DIR/references/java-21.md" \
        "$SKILL_DIR/references/java-25.md"; do
        if ! broken=$(check_relative_links_in_file "$doc"); then
            fail "$test_name (broken relative link '$broken' in $doc)"
            return
        fi
    done

    pass "$test_name"
}

test_skill_entrypoint_rules() {
    test_name="package: SKILL.md documents preview, cumulative tiers, Java 8 floor, non-LTS mapping"

    for pattern in "preview" "tier=8" "references/java-11.md" "references/java-17.md" "references/java-21.md" "references/java-25.md" "--enable-preview"; do
        if ! grep -Fq -- "$pattern" "$SKILL_FILE"; then
            fail "$test_name (missing required guidance '$pattern' in SKILL.md)"
            return
        fi
    done

    pass "$test_name"
}

test_reference_deltas_and_gating() {
    test_name="package: reference modules cover deltas without duplication and gate preview in Java 25"

    ref17="$SKILL_DIR/references/java-17.md"
    ref21="$SKILL_DIR/references/java-21.md"
    ref25="$SKILL_DIR/references/java-25.md"

    for f in "$ref17" "$ref21" "$ref25"; do
        if [ ! -s "$f" ]; then
            fail "$test_name (missing or empty $f)"
            return
        fi
    done

    for kw in "Stream.toList()" "sealed" "record" "instanceof" "JEP 406"; do
        if ! grep -Fq -- "$kw" "$ref17"; then
            fail "$test_name (java-17.md missing '$kw')"
            return
        fi
    done

    for kw in "SequencedCollection" "getLast()" "Thread.ofVirtual()" "JEP 440" "JEP 441"; do
        if ! grep -Fq -- "$kw" "$ref21"; then
            fail "$test_name (java-21.md missing '$kw')"
            return
        fi
    done

    for kw in "Gatherers" "ScopedValue" "import module" "JEP 512" "JEP 513" "javax.crypto.KDF" "java.lang.classfile" "StructuredTaskScope" "StableValue" "JEP 507" "jdk.incubator.vector" "String Templates"; do
        if ! grep -Fq -- "$kw" "$ref25"; then
            fail "$test_name (java-25.md missing '$kw')"
            return
        fi
    done

    # Zero duplication sanity checks across cumulative tiers
    for old_kw in "HttpURLConnection" "Files.readString" "isBlank()"; do
        if grep -Fq -- "$old_kw" "$ref17" || grep -Fq -- "$old_kw" "$ref21" || grep -Fq -- "$old_kw" "$ref25"; then
            fail "$test_name (earlier Java 11 item '$old_kw' duplicated in later tier)"
            return
        fi
    done

    for old_kw in "Collectors.teeing" "HexFormat"; do
        if grep -Fq -- "$old_kw" "$ref21" || grep -Fq -- "$old_kw" "$ref25"; then
            fail "$test_name (earlier Java 17 item '$old_kw' duplicated in later tier)"
            return
        fi
    done

    pass "$test_name"
}

test_maven_java_8_legacy_1_8() {
    dir="$TMP_ROOT/maven-java-1-8"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.source>1.8</maven.compiler.source>
    <maven.compiler.target>1.8</maven.compiler.target>
  </properties>
</project>
EOF
    assert_tier_output "tiers: Maven 1.8 maps to major=8 tier=8" "$dir" "8" "8"
}

test_gradle_java_8_enum() {
    dir="$TMP_ROOT/gradle-java-8"
    mkdir -p "$dir"
    cat >"$dir/build.gradle" <<'EOF'
java {
    sourceCompatibility = JavaVersion.VERSION_1_8
}
EOF
    assert_tier_output "tiers: Gradle VERSION_1_8 maps to major=8 tier=8" "$dir" "8" "8"
}

test_gradle_java_8_numeric() {
    dir="$TMP_ROOT/gradle-java-8-num"
    mkdir -p "$dir"
    cat >"$dir/build.gradle.kts" <<'EOF'
java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(8))
    }
}
EOF
    assert_tier_output "tiers: Gradle JavaLanguageVersion.of(8) maps to major=8 tier=8" "$dir" "8" "8"
}

test_maven_lts_17() {
    dir="$TMP_ROOT/maven-17"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>17</maven.compiler.release>
  </properties>
</project>
EOF
    assert_tier_output "tiers: Maven 17 maps to major=17 tier=17" "$dir" "17" "17"
}

test_gradle_lts_21() {
    dir="$TMP_ROOT/gradle-21"
    mkdir -p "$dir"
    cat >"$dir/build.gradle.kts" <<'EOF'
java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(21))
    }
}
EOF
    assert_tier_output "tiers: Gradle 21 maps to major=21 tier=21" "$dir" "21" "21"
}

test_maven_lts_25() {
    dir="$TMP_ROOT/maven-25"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project>
  <properties>
    <java.version>25</java.version>
  </properties>
</project>
EOF
    assert_tier_output "tiers: Maven 25 maps to major=25 tier=25" "$dir" "25" "25"
}

test_non_lts_14_maps_to_11() {
    dir="$TMP_ROOT/maven-14"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>14</maven.compiler.release>
  </properties>
</project>
EOF
    assert_tier_output "tiers: non-LTS 14 maps to major=14 tier=11" "$dir" "14" "11"
}

test_non_lts_19_maps_to_17() {
    dir="$TMP_ROOT/gradle-19"
    mkdir -p "$dir"
    cat >"$dir/build.gradle" <<'EOF'
java {
    toolchain {
        languageVersion = JavaLanguageVersion.of(19)
    }
}
EOF
    assert_tier_output "tiers: non-LTS 19 maps to major=19 tier=17" "$dir" "19" "17"
}

test_non_lts_23_maps_to_21() {
    dir="$TMP_ROOT/maven-23"
    mkdir -p "$dir"
    cat >"$dir/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>23</maven.compiler.release>
  </properties>
</project>
EOF
    assert_tier_output "tiers: non-LTS 23 maps to major=23 tier=21" "$dir" "23" "21"
}

test_post_25_maps_to_25() {
    dir="$TMP_ROOT/gradle-26"
    mkdir -p "$dir"
    cat >"$dir/build.gradle.kts" <<'EOF'
kotlin {
    jvmToolchain(26)
}
EOF
    assert_tier_output "tiers: post-25 release 26 maps to major=26 tier=25" "$dir" "26" "25"
}

test_maven_java_8_legacy_1_8
test_gradle_java_8_enum
test_gradle_java_8_numeric
test_maven_lts_17
test_gradle_lts_21
test_maven_lts_25
test_non_lts_14_maps_to_11
test_non_lts_19_maps_to_17
test_non_lts_23_maps_to_21
test_post_25_maps_to_25
test_maven_java_7_floor_8
test_maven_java_8_numeric
test_maven_java_9_maps_to_8
test_gradle_java_10_maps_to_8
test_maven_preview_compiler_args_arg
test_maven_preview_compiler_argument
test_maven_preview_omitted_and_commented
test_maven_preview_ignores_other_plugins
test_gradle_groovy_preview_compiler_args
test_gradle_groovy_preview_jvm_args
test_gradle_kotlin_preview_multiline
test_gradle_preview_omitted_and_commented
test_gradle_module_preview_preserved_with_conventions
test_gradle_module_preview_preserved_with_ancestor_subprojects
test_gradle_preview_ignores_unrelated_string_literals
test_crlf_maven_preview
test_skill_cumulative_links_and_yaml
test_skill_entrypoint_rules
test_reference_deltas_and_gating

printf '\nTiers & Preview Summary: %d passed, %d failed\n' "$PASS_COUNT" "$FAIL_COUNT"
if [ "$FAIL_COUNT" -ne 0 ]; then
    exit 1
fi
