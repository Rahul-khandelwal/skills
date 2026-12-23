#!/bin/sh
# Regression fixtures for build files that previously resolved to the wrong JDK.
set -eu

REPO_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
DETECTOR="$REPO_ROOT/skills/modern-java/scripts/detect-jdk.sh"

. "$REPO_ROOT/tests/lib.sh"
init_test_env

# A fake local JDK 25 makes any silent fallback to the runtime visible.
JAVA_HOME="$TMP_ROOT/jdk"
export JAVA_HOME
mkdir -p "$JAVA_HOME"
echo 'JAVA_VERSION="25.0.1"' >"$JAVA_HOME/release"

new_repo() {
    dir="$TMP_ROOT/$1"
    mkdir -p "$dir/.git" "$dir/gradle"
}

write_pom() {
    mkdir -p "$1"
    { echo '<project>'; cat; echo '</project>'; } >"$1/pom.xml"
}

# check <name> <target> <major> <preview> <source>
check() {
    if ! output=$("$DETECTOR" "$2" 2>&1); then
        fail "$1 (detector exited non-zero: $output)"
        return
    fi
    actual="$(get_kv major_version "$output") $(get_kv preview "$output") $(get_kv source "$output")"
    if [ "$actual" = "$3 $4 $5" ]; then
        pass "$1"
    else
        fail "$1 (got '$actual'; expected '$3 $4 $5')"
    fi
}

# gradle_case <name> <build file> <major> <source suffix>; build script on stdin
case_no=0
gradle_case() {
    case_no=$((case_no + 1))
    new_repo "gradle-$case_no"
    cat >"$dir/$2"
    printf 'javaVersion=17\n' >"$dir/gradle.properties"
    printf '[versions]\njackson = "2.17.0"\njava = "21"\n' >"$dir/gradle/libs.versions.toml"
    check "gradle: $1" "$dir" "$3" false "$4"
}

gradle_case "options.release assignment" build.gradle 17 build.gradle:options.release <<'EOT'
tasks.withType(JavaCompile) { options.release = 17 }
EOT
gradle_case "options.release.set" build.gradle.kts 17 build.gradle.kts:options.release <<'EOT'
tasks.withType<JavaCompile>().configureEach { options.release.set(17) }
EOT
gradle_case "nested options block release" build.gradle 17 build.gradle:options.release <<'EOT'
compileJava {
    options {
        release = 17
    }
}
EOT
gradle_case "sourceCompatibility without equals" build.gradle 11 build.gradle:sourceCompatibility <<'EOT'
sourceCompatibility JavaVersion.VERSION_11
EOT
gradle_case "quoted 1.8 without equals" build.gradle 8 build.gradle:sourceCompatibility <<'EOT'
sourceCompatibility '1.8'
EOT
gradle_case "options.release beats toolchain" build.gradle 11 build.gradle:options.release <<'EOT'
java { toolchain { languageVersion = JavaLanguageVersion.of(21) } }
tasks.withType(JavaCompile).configureEach { options.release = 11 }
EOT
gradle_case "sourceCompatibility beats toolchain" build.gradle 11 build.gradle:sourceCompatibility <<'EOT'
java {
    toolchain { languageVersion = JavaLanguageVersion.of(21) }
    sourceCompatibility = JavaVersion.VERSION_11
}
EOT
gradle_case "test-only release does not override main" build.gradle 17 build.gradle:JavaLanguageVersion.of <<'EOT'
tasks.named("compileTestJava") { options.release = 21 }
compileTestJava.options.release = 21
java { toolchain { languageVersion = JavaLanguageVersion.of(17) } }
EOT
gradle_case "test launcher does not override main" build.gradle 17 build.gradle:JavaLanguageVersion.of <<'EOT'
test { javaLauncher = javaToolchains.launcherFor { languageVersion = JavaLanguageVersion.of(21) } }
java { toolchain { languageVersion = JavaLanguageVersion.of(17) } }
EOT
gradle_case "version comparison is not a declaration" build.gradle 17 build.gradle:JavaLanguageVersion.of <<'EOT'
if (sourceCompatibility < JavaVersion.VERSION_11) { println 'old' }
if (sourceCompatibility == JavaVersion.VERSION_11) { println 'old' }
java { toolchain { languageVersion = JavaLanguageVersion.of(17) } }
EOT
gradle_case "gradle.properties variable" build.gradle 17 build.gradle:JavaLanguageVersion.of <<'EOT'
java { toolchain { languageVersion = JavaLanguageVersion.of(javaVersion as int) } }
EOT
gradle_case "property accessor" build.gradle.kts 17 build.gradle.kts:JavaLanguageVersion.of <<'EOT'
java { toolchain { languageVersion.set(JavaLanguageVersion.of(providers.gradleProperty("javaVersion").get().toInt())) } }
EOT
gradle_case "Kotlin val" build.gradle.kts 11 build.gradle.kts:jvmToolchain <<'EOT'
val jdk: Int = 11
kotlin { jvmToolchain(jdk) }
EOT
gradle_case "Groovy ext variable" build.gradle 11 build.gradle:sourceCompatibility <<'EOT'
ext.jdk = '11'
sourceCompatibility = "$jdk"
EOT
gradle_case "self-referencing variable terminates" build.gradle 21 gradle/libs.versions.toml:versions.java <<'EOT'
def jdk = jdk
sourceCompatibility = jdk
EOT
gradle_case "unrelated catalog alias ignored" build.gradle.kts 21 gradle/libs.versions.toml:versions.java <<'EOT'
dependencies { implementation("com.x:y:${libs.versions.jackson.get()}") }
java { toolchain { languageVersion.set(JavaLanguageVersion.of(libs.versions.java.get().toInt())) } }
EOT
gradle_case "catalog alias mapped to a language version" build.gradle.kts 21 gradle/libs.versions.toml:versions.java <<'EOT'
java { toolchain { languageVersion = libs.versions.java.map { JavaLanguageVersion.of(it) } } }
EOT
gradle_case "comment markers inside strings" build.gradle 17 build.gradle:JavaLanguageVersion.of <<'EOT'
spotless { java { target '**/*.java' } }
repositories { maven { url "https://repo.example.com" } }
java { toolchain { languageVersion = JavaLanguageVersion.of(17) } } // not 21
/* sourceCompatibility = 11 */
EOT

new_repo gradle-root-variable
echo "include 'a'" >"$dir/settings.gradle"
echo "ext { jdk = 11 }" >"$dir/build.gradle"
mkdir "$dir/a"
echo 'sourceCompatibility = rootProject.ext.jdk' >"$dir/a/build.gradle"
check "gradle: variable declared in the root build" "$dir/a" 11 false build.gradle:sourceCompatibility

new_repo gradle-root-preview
echo "include 'a'" >"$dir/settings.gradle"
cat >"$dir/build.gradle" <<'EOT'
subprojects {
    tasks.withType(JavaCompile) { options.compilerArgs.add('--enable-preview') }
}
EOT
mkdir "$dir/a"
echo 'java { toolchain { languageVersion = JavaLanguageVersion.of(25) } }' >"$dir/a/build.gradle"
check "gradle: preview inherited from root subprojects block" "$dir/a" 25 true build.gradle:JavaLanguageVersion.of
echo "tasks.withType(JavaCompile) { options.compilerArgs.add('--enable-preview') }" >"$dir/build.gradle"
check "gradle: root-only preview is not inherited" "$dir/a" 25 false build.gradle:JavaLanguageVersion.of

new_repo gradle-convention-preview
mkdir -p "$dir/buildSrc/src/main/groovy"
echo "tasks.withType(JavaCompile) { options.compilerArgs.add('--enable-preview') }" >"$dir/buildSrc/src/main/groovy/acme.java.gradle"
echo "plugins { id 'acme.java' }
sourceCompatibility = 25" >"$dir/build.gradle"
check "gradle: preview inherited from applied convention" "$dir" 25 true build.gradle:sourceCompatibility
echo "plugins { id 'java' }
sourceCompatibility = 25" >"$dir/build.gradle"
check "gradle: unapplied convention does not enable preview" "$dir" 25 false build.gradle:sourceCompatibility

new_repo maven-plugin-wins
write_pom "$dir" <<'EOT'
<properties><maven.compiler.release>11</maven.compiler.release></properties>
<build><plugins><plugin><configuration><release>17</release></configuration>
<artifactId>maven-compiler-plugin</artifactId></plugin></plugins></build>
EOT
check "maven: plugin release beats property" "$dir" 17 false pom.xml:maven-compiler-plugin.release

new_repo maven-parent-release
write_pom "$dir" <<'EOT'
<properties><maven.compiler.release>11</maven.compiler.release></properties>
EOT
write_pom "$dir/child" <<'EOT'
<parent><artifactId>p</artifactId></parent>
<properties><maven.compiler.source>17</maven.compiler.source></properties>
EOT
check "maven: inherited release beats child source" "$dir/child" 11 false ../pom.xml:maven.compiler.release

new_repo maven-profile
write_pom "$dir" <<'EOT'
<profiles><profile><id>next</id>
<properties><maven.compiler.release>25</maven.compiler.release></properties>
</profile></profiles>
<properties><maven.compiler.release>17</maven.compiler.release></properties>
EOT
check "maven: profile properties are ignored" "$dir" 17 false pom.xml:maven.compiler.release

new_repo maven-multiline
write_pom "$dir" <<'EOT'
<properties>
  <maven.compiler.release>
    17
  </maven.compiler.release>
</properties>
EOT
check "maven: value on its own line" "$dir" 17 false pom.xml:maven.compiler.release

new_repo maven-other-plugin
write_pom "$dir" <<'EOT'
<build><plugins>
<plugin><artifactId>maven-javadoc-plugin</artifactId><configuration><source>21</source></configuration></plugin>
<plugin><artifactId>maven-compiler-plugin</artifactId><configuration><source>17</source></configuration></plugin>
</plugins></build>
EOT
check "maven: other plugins' source is ignored" "$dir" 17 false pom.xml:maven-compiler-plugin.source

new_repo maven-enable-preview
write_pom "$dir" <<'EOT'
<build><plugins><plugin><artifactId>maven-compiler-plugin</artifactId>
<configuration><release>25</release><enablePreview>true</enablePreview></configuration></plugin></plugins></build>
EOT
check "maven: enablePreview plugin parameter" "$dir" 25 true pom.xml:maven-compiler-plugin.release

new_repo maven-enable-preview-property
write_pom "$dir" <<'EOT'
<properties><maven.compiler.release>25</maven.compiler.release>
<maven.compiler.enablePreview>true</maven.compiler.enablePreview></properties>
EOT
check "maven: enablePreview property" "$dir" 25 true pom.xml:maven.compiler.release

new_repo graal
for pin in graalvm-ce-java17-22.3.0:17 22.3.r17-grl:17 temurin-21.0.2+13:21 corretto-8.392.08.1:8; do
    printf 'java %s\n' "${pin%:*}" >"$dir/.tool-versions"
    check "toolchain: ${pin%:*}" "$dir" "${pin##*:}" false .tool-versions
done
check "target: .java file not created yet" "$dir/src/main/java/acme/New.java" 8 false .tool-versions
if "$DETECTOR" "$dir/missing-dir" >/dev/null 2>&1; then
    fail "target: missing directory still fails"
else
    pass "target: missing directory still fails"
fi

new_repo unresolved
echo 'java { toolchain { languageVersion = JavaLanguageVersion.of(computeJdk()) } }' >"$dir/build.gradle"
check "fallback: unresolvable build uses runtime" "$dir" 25 false JAVA_HOME:release
output=$("$DETECTOR" "$dir")
case "$(get_kv warning "$output")" in
    *build.gradle*) pass "fallback: runtime result warns about the unresolved build file" ;;
    *) fail "fallback: runtime result warns about the unresolved build file (got: $output)" ;;
esac
new_repo no-build
output=$("$DETECTOR" "$dir")
if [ -z "$(get_kv warning "$output")" ]; then
    pass "fallback: no warning without a build file"
else
    fail "fallback: no warning without a build file (got: $output)"
fi

printf '\nBuild Regression Summary: %d passed, %d failed\n' "$PASS_COUNT" "$FAIL_COUNT"
if [ "$FAIL_COUNT" -ne 0 ]; then
    exit 1
fi
