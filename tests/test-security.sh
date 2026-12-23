#!/bin/sh
set -eu

REPO_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SKILL_DIR="$REPO_ROOT/skills/modern-java"
DETECTOR="$SKILL_DIR/scripts/detect-jdk.sh"

. "$REPO_ROOT/tests/lib.sh"
init_test_env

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

# Slice 1: $JAVA_HOME/release provides JAVA_VERSION without executing $JAVA_HOME/bin/java
test_java_home_release_avoids_executing_java() {
    root="$TMP_ROOT/java-home-release"
    mkdir -p "$root/project" "$root/ext-jdk/bin"
    no_java=$(make_no_java_bin)
    marker="$root/java-executed.marker"

    printf 'IMPLEMENTOR="Eclipse Adoptium"\r\nJAVA_VERSION="21.0.3"\r\n' >"$root/ext-jdk/release"
    cat >"$root/ext-jdk/bin/java" <<EOF
#!/bin/sh
: >"$marker"
echo 'openjdk version "11.0.1" 2018-10-16' >&2
EOF
    chmod +x "$root/ext-jdk/bin/java"

    if ! output=$(env -i JAVA_HOME="$root/ext-jdk" PATH="$no_java" HOME="${HOME:-}" "$DETECTOR" "$root/project" 2>&1); then
        fail "security: JAVA_HOME/release should succeed without executing bin/java (got: $output)"
        return
    fi

    if [ -e "$marker" ]; then
        fail "security: JAVA_HOME/release executed bin/java unexpectedly"
        return
    fi

    if [ "$(get_kv major_version "$output")" != "21" ] || \
       [ "$(get_kv tier "$output")" != "21" ] || \
       [ "$(get_kv source "$output")" != "JAVA_HOME:release" ]; then
        fail "security: JAVA_HOME/release emitted unexpected output: $output"
        return
    fi

    pass "security: JAVA_HOME/release reads JAVA_VERSION without executing bin/java"
}

# Slice 2: Reject repo-local and relative JAVA_HOME / PATH java binaries; allow valid external JAVA_HOME/bin/java
test_reject_repo_local_and_relative_java_home() {
    root="$TMP_ROOT/unsafe-java-home"
    mkdir -p "$root/repo/.git" "$root/repo/sub" "$root/repo/fake-jdk/bin"
    no_java=$(make_no_java_bin)
    marker="$root/repo-java-home.marker"

    printf 'JAVA_VERSION="21"\n' >"$root/repo/fake-jdk/release"
    cat >"$root/repo/fake-jdk/bin/java" <<EOF
#!/bin/sh
: >"$marker"
echo 'openjdk version "21.0.1"' >&2
EOF
    chmod +x "$root/repo/fake-jdk/bin/java"

    if env -i JAVA_HOME="$root/repo/fake-jdk" PATH="$no_java" HOME="${HOME:-}" "$DETECTOR" "$root/repo/sub" >/dev/null 2>&1; then
        fail "security: repo-local JAVA_HOME inside .git repo should be rejected"
        return
    fi
    if [ -e "$marker" ]; then
        fail "security: repo-local JAVA_HOME/bin/java was executed"
        return
    fi

    if (cd "$root/repo" && env -i JAVA_HOME="./fake-jdk" PATH="$no_java" HOME="${HOME:-}" "$DETECTOR" "$root/repo/sub" >/dev/null 2>&1); then
        fail "security: relative JAVA_HOME should be rejected"
        return
    fi
    if [ -e "$marker" ]; then
        fail "security: relative JAVA_HOME/bin/java was executed"
        return
    fi

    pass "security: repo-local and relative JAVA_HOME are rejected without execution"
}

test_reject_repo_local_and_relative_path_java() {
    root="$TMP_ROOT/unsafe-path-java"
    mkdir -p "$root/repo/.git" "$root/repo/sub" "$root/repo/bin"
    no_java=$(make_no_java_bin)
    marker="$root/path-java.marker"

    cat >"$root/repo/bin/java" <<EOF
#!/bin/sh
: >"$marker"
echo 'openjdk version "21.0.1"' >&2
EOF
    chmod +x "$root/repo/bin/java"

    cat >"$root/repo/sub/java" <<EOF
#!/bin/sh
: >"$marker"
echo 'openjdk version "21.0.1"' >&2
EOF
    chmod +x "$root/repo/sub/java"

    if env -i PATH="$root/repo/bin:$no_java" HOME="${HOME:-}" "$DETECTOR" "$root/repo/sub" >/dev/null 2>&1; then
        fail "security: repo-local PATH java inside .git repo should be rejected"
        return
    fi
    if [ -e "$marker" ]; then
        fail "security: repo-local PATH java was executed"
        return
    fi

    if (cd "$root/repo/sub" && env -i PATH=".:$no_java" HOME="${HOME:-}" "$DETECTOR" "$root/repo/sub" >/dev/null 2>&1); then
        fail "security: relative PATH=. java should be rejected"
        return
    fi
    if [ -e "$marker" ]; then
        fail "security: relative PATH=. java was executed"
        return
    fi

    if (cd "$root/repo" && env -i PATH="bin:$no_java" HOME="${HOME:-}" "$DETECTOR" "$root/repo/sub" >/dev/null 2>&1); then
        fail "security: relative PATH=bin java should be rejected"
        return
    fi
    if [ -e "$marker" ]; then
        fail "security: relative PATH=bin java was executed"
        return
    fi

    pass "security: repo-local and relative PATH java binaries are rejected without execution"
}

test_valid_external_java_home_without_release() {
    root="$TMP_ROOT/valid-ext-jdk"
    mkdir -p "$root/repo/.git" "$root/repo/app" "$root/external-jdk/bin"
    no_java=$(make_no_java_bin)

    cat >"$root/external-jdk/bin/java" <<'EOF'
#!/bin/sh
echo 'openjdk version "17.0.11" 2024-04-16' >&2
EOF
    chmod +x "$root/external-jdk/bin/java"

    if ! output=$(env -i JAVA_HOME="$root/external-jdk" PATH="$no_java" HOME="${HOME:-}" "$DETECTOR" "$root/repo/app" 2>&1); then
        fail "security: valid external JAVA_HOME/bin/java without release should succeed (got: $output)"
        return
    fi

    if [ "$(get_kv major_version "$output")" != "17" ] || \
       [ "$(get_kv tier "$output")" != "17" ] || \
       [ "$(get_kv source "$output")" != "JAVA_HOME:java -version" ]; then
        fail "security: valid external JAVA_HOME/bin/java emitted unexpected output: $output"
        return
    fi

    pass "security: valid external absolute JAVA_HOME/bin/java without release still works"
}

test_java_runtime_rejects_excessive_symlink_chain() {
    root="$TMP_ROOT/java-symlink-chain"
    mkdir -p "$root/repo/.git" "$root/repo/app" "$root/external-jdk/bin" "$root/links" "$root/path-bin"
    no_java=$(make_no_java_bin)
    marker="$root/symlink-java.marker"

    cat >"$root/links/real-java" <<EOF
#!/bin/sh
: >"$marker"
echo 'openjdk version "17.0.11" 2024-04-16' >&2
EOF
    chmod +x "$root/links/real-java"

    ln -s "$root/links/real-java" "$root/links/j1"
    i=1
    while [ "$i" -lt 8 ]; do
        next=$((i + 1))
        ln -s "$root/links/j${i}" "$root/links/j${next}"
        i=$next
    done
    ln -s "$root/links/j8" "$root/external-jdk/bin/java"
    ln -s "$root/links/j8" "$root/path-bin/java"

    if env -i JAVA_HOME="$root/external-jdk" PATH="$no_java" HOME="${HOME:-}" "$DETECTOR" "$root/repo/app" >/dev/null 2>&1; then
        fail "security: JAVA_HOME/bin/java with >8 symlink hops should be rejected"
        return
    fi
    if [ -e "$marker" ]; then
        fail "security: JAVA_HOME/bin/java with >8 symlink hops was executed"
        return
    fi

    if env -i PATH="$root/path-bin:$no_java" HOME="${HOME:-}" "$DETECTOR" "$root/repo/app" >/dev/null 2>&1; then
        fail "security: PATH java with >8 symlink hops should be rejected"
        return
    fi
    if [ -e "$marker" ]; then
        fail "security: PATH java with >8 symlink hops was executed"
        return
    fi

    pass "security: java binary >8-hop symlink chain fails closed without execution"
}

# Slice 3: Maven parent POM <relativePath> bounded by .git repo root and HOME ceiling
test_maven_parent_pom_cannot_escape_git_root() {
    root="$TMP_ROOT/pom-escape-git"
    mkdir -p "$root/outside" "$root/repo/.git" "$root/repo/app"
    no_java=$(make_no_java_bin)

    cat >"$root/outside/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>17</maven.compiler.release>
  </properties>
</project>
EOF
    cat >"$root/repo/app/pom.xml" <<'EOF'
<project>
  <parent>
    <groupId>com.acme</groupId>
    <artifactId>outside</artifactId>
    <version>1.0.0</version>
    <relativePath>../../outside/pom.xml</relativePath>
  </parent>
  <artifactId>app</artifactId>
</project>
EOF

    if output=$(env -i PATH="$no_java" HOME="${HOME:-}" "$DETECTOR" "$root/repo/app" 2>&1); then
        fail "security: parent POM escaping .git root should be blocked (got: $output)"
        return
    fi

    pass "security: Maven parent POM relativePath escaping .git root is blocked"
}

test_maven_parent_pom_cannot_escape_home_boundary() {
    root="$TMP_ROOT/pom-escape-home"
    fake_home="$root/home"
    mkdir -p "$root/outside" "$fake_home/proj/app" "$fake_home/proj/app2"
    no_java=$(make_no_java_bin)

    cat >"$root/outside/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>17</maven.compiler.release>
  </properties>
</project>
EOF
    cat >"$fake_home/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>11</maven.compiler.release>
  </properties>
</project>
EOF
    cat >"$fake_home/proj/app/pom.xml" <<'EOF'
<project>
  <parent>
    <groupId>com.acme</groupId>
    <artifactId>outside</artifactId>
    <version>1.0.0</version>
    <relativePath>../../../outside/pom.xml</relativePath>
  </parent>
</project>
EOF
    cat >"$fake_home/proj/app2/pom.xml" <<'EOF'
<project>
  <parent>
    <groupId>com.acme</groupId>
    <artifactId>home</artifactId>
    <version>1.0.0</version>
    <relativePath>../../pom.xml</relativePath>
  </parent>
</project>
EOF

    if output=$(env -i PATH="$no_java" HOME="$fake_home" "$DETECTOR" "$fake_home/proj/app" 2>&1); then
        fail "security: parent POM escaping HOME boundary should be blocked (got: $output)"
        return
    fi

    if output=$(env -i PATH="$no_java" HOME="$fake_home" "$DETECTOR" "$fake_home/proj/app2" 2>&1); then
        fail "security: parent POM reading HOME/pom.xml from subdir should be blocked (got: $output)"
        return
    fi

    pass "security: Maven parent POM relativePath respects HOME boundary"
}

test_maven_parent_pom_rejects_excessive_symlink_chain() {
    root="$TMP_ROOT/pom-symlink-chain"
    mkdir -p "$root/repo/.git" "$root/repo/app" "$root/repo/parent" "$root/repo/links"
    no_java=$(make_no_java_bin)

    cat >"$root/repo/parent/target-pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>17</maven.compiler.release>
  </properties>
</project>
EOF
    ln -s "$root/repo/parent/target-pom.xml" "$root/repo/links/l1.xml"
    i=1
    while [ "$i" -lt 9 ]; do
        next=$((i + 1))
        ln -s "$root/repo/links/l${i}.xml" "$root/repo/links/l${next}.xml"
        i=$next
    done

    cat >"$root/repo/app/pom.xml" <<'EOF'
<project>
  <parent>
    <groupId>com.acme</groupId>
    <artifactId>parent</artifactId>
    <version>1.0.0</version>
    <relativePath>../links/l9.xml</relativePath>
  </parent>
  <artifactId>app</artifactId>
</project>
EOF

    if output=$(env -i PATH="$no_java" HOME="${HOME:-}" "$DETECTOR" "$root/repo/app" 2>&1); then
        fail "security: parent POM with >8 symlink hops should be blocked (got: $output)"
        return
    fi

    pass "security: Maven parent POM >8-hop symlink chain fails closed"
}

test_maven_parent_pom_cannot_traverse_through_home_to_sibling() {
    root="$TMP_ROOT/pom-home-sibling"
    fake_home="$root/home"
    mkdir -p "$fake_home/untrusted/app" "$fake_home/sibling"
    no_java=$(make_no_java_bin)

    cat >"$fake_home/sibling/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>17</maven.compiler.release>
  </properties>
</project>
EOF
    cat >"$fake_home/untrusted/app/pom.xml" <<'EOF'
<project>
  <parent>
    <groupId>com.acme</groupId>
    <artifactId>sibling</artifactId>
    <version>1.0.0</version>
    <relativePath>../../sibling/pom.xml</relativePath>
  </parent>
</project>
EOF

    if output=$(env -i PATH="$no_java" HOME="$fake_home" "$DETECTOR" "$fake_home/untrusted/app" 2>&1); then
        fail "security: non-git parent POM traversing through HOME to sibling should be blocked (got: $output)"
        return
    fi

    pass "security: non-git Maven parent POM cannot traverse through HOME into sibling"
}

test_maven_parent_pom_cannot_traverse_through_tmp_or_system_ceiling() {
    root="$TMP_ROOT/pom-tmp-ceiling"
    fake_home="$root/home"
    fake_tmpdir="$root/sys-tmp"
    mkdir -p "$fake_home" "$fake_tmpdir/untrusted/app" "$fake_tmpdir/sibling"
    mkdir -p "$root/repo/.git" "$root/repo/app" "$root/repo/sibling"
    no_java=$(make_no_java_bin)

    cat >"$fake_tmpdir/sibling/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>17</maven.compiler.release>
  </properties>
</project>
EOF
    cat >"$fake_tmpdir/untrusted/app/pom.xml" <<'EOF'
<project>
  <parent>
    <groupId>com.acme</groupId>
    <artifactId>sibling</artifactId>
    <version>1.0.0</version>
    <relativePath>../../sibling/pom.xml</relativePath>
  </parent>
</project>
EOF

    if output=$(env -i PATH="$no_java" HOME="$fake_home" TMPDIR="$fake_tmpdir" "$DETECTOR" "$fake_tmpdir/untrusted/app" 2>&1); then
        fail "security: non-git parent POM traversing through TMPDIR to sibling should be blocked (got: $output)"
        return
    fi

    # Also test traversing through /tmp directly (with TMPDIR unset)
    tmp_a=$(mktemp -d /tmp/mj-sec-a-XXXXXX 2>/dev/null || true)
    tmp_b=$(mktemp -d /tmp/mj-sec-b-XXXXXX 2>/dev/null || true)
    if [ -n "$tmp_a" ] && [ -n "$tmp_b" ]; then
        mkdir -p "$tmp_a/app"
        cat >"$tmp_b/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>17</maven.compiler.release>
  </properties>
</project>
EOF
        cat >"$tmp_a/app/pom.xml" <<EOF
<project>
  <parent>
    <groupId>com.acme</groupId>
    <artifactId>sibling</artifactId>
    <version>1.0.0</version>
    <relativePath>../../$(basename -- "$tmp_b")/pom.xml</relativePath>
  </parent>
</project>
EOF
        tmp_blocked=1
        if tmp_out=$(env -i PATH="$no_java" HOME="$fake_home" "$DETECTOR" "$tmp_a/app" 2>&1); then
            tmp_blocked=0
        fi
        rm -rf "$tmp_a" "$tmp_b"
        if [ "$tmp_blocked" -ne 1 ]; then
            fail "security: non-git parent POM traversing through /tmp to sibling should be blocked (got: $tmp_out)"
            return
        fi
    fi

    # Also test .git repo parent POM temporarily stepping outside repo_root and back in
    cat >"$root/repo/sibling/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>17</maven.compiler.release>
  </properties>
</project>
EOF
    cat >"$root/repo/app/pom.xml" <<'EOF'
<project>
  <parent>
    <groupId>com.acme</groupId>
    <artifactId>sibling</artifactId>
    <version>1.0.0</version>
    <relativePath>../../repo/sibling/pom.xml</relativePath>
  </parent>
</project>
EOF
    if output=$(env -i PATH="$no_java" HOME="$fake_home" "$DETECTOR" "$root/repo/app" 2>&1); then
        fail "security: .git parent POM stepping outside repo root and back in should be blocked (got: $output)"
        return
    fi

    pass "security: Maven parent POM cannot traverse through /tmp, TMPDIR, or outside .git root"
}

# Slice 4: Malformed/adversarial ${...} property names are rejected safely
test_maven_malformed_property_names_ignored() {
    root="$TMP_ROOT/malformed-props"
    mkdir -p "$root/space-prop" "$root/newline-prop" "$root/traversal-prop"
    no_java=$(make_no_java_bin)

    cat >"$root/space-prop/pom.xml" <<'EOF'
<project>
  <properties>
    <badtag>17</badtag>
    <maven.compiler.release>${bad tag}</maven.compiler.release>
  </properties>
</project>
EOF

    printf '<project>\n  <properties>\n    <badtag>17</badtag>\n    <maven.compiler.release>${bad\ntag}</maven.compiler.release>\n  </properties>\n</project>\n' >"$root/newline-prop/pom.xml"

    cat >"$root/traversal-prop/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>${../x}</maven.compiler.release>
  </properties>
</project>
EOF

    for sub in space-prop newline-prop traversal-prop; do
        if output=$(env -i PATH="$no_java" HOME="${HOME:-}" "$DETECTOR" "$root/$sub" 2>&1); then
            fail "security: malformed property name in $sub should not resolve (got: $output)"
            return
        fi
    done

    # Valid property name with dot/dash/underscore still works
    mkdir -p "$root/valid-prop"
    cat >"$root/valid-prop/pom.xml" <<'EOF'
<project>
  <properties>
    <my_jdk-21.version>21</my_jdk-21.version>
    <maven.compiler.release>${my_jdk-21.version}</maven.compiler.release>
  </properties>
</project>
EOF
    if ! output=$(env -i PATH="$no_java" HOME="${HOME:-}" "$DETECTOR" "$root/valid-prop" 2>&1); then
        fail "security: valid property name with [a-zA-Z0-9_.-] should still resolve (got: $output)"
        return
    fi
    if [ "$(get_kv major_version "$output")" != "21" ]; then
        fail "security: valid property name resolved wrong version: $output"
        return
    fi

    pass "security: malformed Maven property names are safely rejected while valid names resolve"
}

# Slice 5: Control characters / ESC / newlines in paths and sources are stripped from CLI stdout
test_cli_output_sanitizes_control_chars_and_newlines() {
    root="$TMP_ROOT/cli-sanitize"
    esc=$(printf '\033')
    nl='
'
    evil_dir="$root/app${esc}[31m${nl}evil"
    evil_parent="$root/parent${esc}[32m"
    mkdir -p "$evil_dir" "$evil_parent"
    no_java=$(make_no_java_bin)

    cat >"$evil_parent/pom.xml" <<'EOF'
<project>
  <properties>
    <maven.compiler.release>21</maven.compiler.release>
  </properties>
</project>
EOF
    printf '<project>\n  <parent>\n    <groupId>com.acme</groupId>\n    <artifactId>p</artifactId>\n    <version>1.0</version>\n    <relativePath>../parent%s[32m/pom.xml</relativePath>\n  </parent>\n</project>\n' "$esc" >"$evil_dir/pom.xml"

    if ! output=$(env -i PATH="$no_java" HOME="${HOME:-}" "$DETECTOR" "$evil_dir"); then
        fail "security: detector failed on directory with control chars (got: $output)"
        return
    fi

    line_count=$(printf '%s\n' "$output" | wc -l | tr -d ' ')
    if [ "$line_count" -ne 5 ]; then
        fail "security: expected exactly 5 single-line records, got $line_count lines: $output"
        return
    fi

    # Strip legitimate line-ending LF and check no control bytes (0x00-0x1F, 0x7F) remain
    leftover_ctrl=$(printf '%s' "$output" | LC_ALL=C tr -d '\n' | LC_ALL=C tr -cd '\000-\037\177' | wc -c | tr -d ' ')
    if [ "$leftover_ctrl" -ne 0 ]; then
        fail "security: raw control bytes found in CLI stdout"
        return
    fi

    if [ "$(get_kv major_version "$output")" != "21" ]; then
        fail "security: unexpected major_version in sanitized output: $output"
        return
    fi

    pass "security: CLI stdout strips control chars, ESC, and embedded newlines"
}

test_java_home_release_avoids_executing_java
test_reject_repo_local_and_relative_java_home
test_reject_repo_local_and_relative_path_java
test_valid_external_java_home_without_release
test_java_runtime_rejects_excessive_symlink_chain
test_maven_parent_pom_cannot_escape_git_root
test_maven_parent_pom_cannot_escape_home_boundary
test_maven_parent_pom_rejects_excessive_symlink_chain
test_maven_parent_pom_cannot_traverse_through_home_to_sibling
test_maven_parent_pom_cannot_traverse_through_tmp_or_system_ceiling
test_maven_malformed_property_names_ignored
test_cli_output_sanitizes_control_chars_and_newlines

printf '\nSecurity Summary: %d passed, %d failed\n' "$PASS_COUNT" "$FAIL_COUNT"
if [ "$FAIL_COUNT" -ne 0 ]; then
    exit 1
fi
