#!/bin/sh
set -eu

target=${1:-.}

if [ -f "$target" ]; then
    module_dir=$(CDPATH= cd -- "$(dirname -- "$target")" && pwd)
elif [ -d "$target" ]; then
    module_dir=$(CDPATH= cd -- "$target" && pwd)
else
    printf 'Error: target path does not exist: %s\n' "$target" >&2
    exit 1
fi

normalize_major() {
    raw=$(printf '%s' "$1" | tr -d ' \t\r\n"'\''')
    case "$raw" in
        1.*)
            raw=${raw#1.}
            ;;
    esac
    # Extract leading integer component (e.g., 11, 11.0.2 -> 11)
    printf '%s' "$raw" | sed -n 's/^\([0-9][0-9]*\).*/\1/p'
}

extract_xml_tag() {
    file=$1
    tag=$2
    tr -d '\r' <"$file" | awk -v tag="$tag" '
        {
            # Strip single-line XML comments
            gsub(/<!--[^>]*-->/, "")
            line = $0
            open_tag = "<" tag ">"
            close_tag = "</" tag ">"
            pos = index(line, open_tag)
            if (pos > 0) {
                rest = substr(line, pos + length(open_tag))
                endpos = index(rest, close_tag)
                if (endpos > 0) {
                    val = substr(rest, 1, endpos - 1)
                    gsub(/^[ \t]+|[ \t]+$/, "", val)
                    if (val != "") {
                        print val
                        exit
                    }
                }
            }
        }
    '
}

extract_compiler_plugin_tag() {
    file=$1
    tag=$2
    tr -d '\r' <"$file" | awk -v tag="$tag" '
        BEGIN { in_plugin = 0; is_compiler = 0; in_config = 0 }
        {
            gsub(/<!--[^>]*-->/, "")
            if (index($0, "<plugin>") > 0) {
                in_plugin = 1
                is_compiler = 0
                in_config = 0
            }
            if (in_plugin && index($0, "maven-compiler-plugin") > 0) {
                is_compiler = 1
            }
            if (in_plugin && is_compiler && index($0, "<configuration>") > 0) {
                in_config = 1
            }
            if (in_plugin && is_compiler && in_config) {
                open_tag = "<" tag ">"
                close_tag = "</" tag ">"
                pos = index($0, open_tag)
                if (pos > 0) {
                    rest = substr($0, pos + length(open_tag))
                    endpos = index(rest, close_tag)
                    if (endpos > 0) {
                        val = substr(rest, 1, endpos - 1)
                        gsub(/^[ \t]+|[ \t]+$/, "", val)
                        if (val != "") {
                            print val
                            exit
                        }
                    }
                }
            }
            if (index($0, "</configuration>") > 0) {
                in_config = 0
            }
            if (index($0, "</plugin>") > 0) {
                in_plugin = 0
                is_compiler = 0
                in_config = 0
            }
        }
    '
}

resolve_tier() {
    major=$1
    if [ "$major" -ge 25 ] 2>/dev/null; then
        printf '25\n'
    elif [ "$major" -ge 21 ] 2>/dev/null; then
        printf '21\n'
    elif [ "$major" -ge 17 ] 2>/dev/null; then
        printf '17\n'
    elif [ "$major" -ge 9 ] 2>/dev/null; then
        printf '11\n'
    else
        printf '8\n'
    fi
}

print_result() {
    printf 'major_version=%s\n' "$1"
    printf 'tier=%s\n' "$2"
    printf 'preview=%s\n' "$3"
    printf 'source=%s\n' "$4"
    printf 'module_path=%s\n' "$5"
}

emit_if_valid() {
    raw_ver=$1
    source_label=$2
    preview_flag=${3:-false}
    major=$(normalize_major "$raw_ver")
    if [ -n "$major" ]; then
        tier=$(resolve_tier "$major")
        print_result "$major" "$tier" "$preview_flag" "$source_label" "$module_dir"
        return 0
    fi
    return 1
}

strip_xml_comments() {
    tr -d '\r' <"$1" | awk '
        BEGIN { in_comment = 0 }
        {
            line = $0
            out = ""
            while (length(line) > 0) {
                if (in_comment) {
                    c_end = index(line, "-->")
                    if (c_end > 0) {
                        line = substr(line, c_end + 3)
                        in_comment = 0
                    } else {
                        line = ""
                    }
                } else {
                    c_start = index(line, "<!--")
                    if (c_start > 0) {
                        out = out substr(line, 1, c_start - 1)
                        line = substr(line, c_start + 4)
                        in_comment = 1
                    } else {
                        out = out line
                        line = ""
                    }
                }
            }
            print out
        }
    '
}

detect_maven_preview() {
    pom=$1
    strip_xml_comments "$pom" | awk '
        BEGIN { in_args = 0; in_plugin = 0; is_compiler = 0; in_config = 0; found = 0 }
        {
            if (index($0, "<compilerArgs") > 0 || index($0, "<compilerArg>") > 0 || index($0, "<compilerArgument") > 0) {
                in_args = 1
            }
            if (index($0, "<plugin") > 0) {
                in_plugin = 1
                is_compiler = 0
                in_config = 0
            }
            if (in_plugin && index($0, "maven-compiler-plugin") > 0) {
                is_compiler = 1
            }
            if (in_plugin && is_compiler && index($0, "<configuration") > 0) {
                in_config = 1
            }
            if ((in_args || (in_plugin && is_compiler && in_config)) && index($0, "--enable-preview") > 0) {
                found = 1
                exit
            }
            if (index($0, "</compilerArgs>") > 0 || index($0, "</compilerArg>") > 0 || index($0, "</compilerArgument>") > 0) {
                in_args = 0
            }
            if (index($0, "</configuration>") > 0) {
                in_config = 0
            }
            if (index($0, "</plugin>") > 0) {
                in_plugin = 0
                is_compiler = 0
                in_config = 0
            }
        }
        END { print (found ? "true" : "false") }
    '
}

detect_maven() {
    pom=$1
    preview=$(detect_maven_preview "$pom")

    raw_ver=$(extract_xml_tag "$pom" "maven.compiler.release")
    if emit_if_valid "$raw_ver" "pom.xml:maven.compiler.release" "$preview"; then
        return 0
    fi

    for tag in release source target; do
        raw_ver=$(extract_compiler_plugin_tag "$pom" "$tag")
        if emit_if_valid "$raw_ver" "pom.xml:maven-compiler-plugin.$tag" "$preview"; then
            return 0
        fi
    done

    for tag in maven.compiler.source maven.compiler.target java.version; do
        raw_ver=$(extract_xml_tag "$pom" "$tag")
        if emit_if_valid "$raw_ver" "pom.xml:$tag" "$preview"; then
            return 0
        fi
    done

    return 1
}

normalize_gradle_value() {
    val=$(printf '%s' "$1" | sed -e 's/[[:space:]]*\/\/.*$//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
    case "$val" in
        *JavaVersion.VERSION_*)
            ver=${val#*JavaVersion.VERSION_}
            ver=$(printf '%s' "$ver" | sed -n 's/^\([0-9_][0-9_]*\).*/\1/p' | tr '_' '.')
            normalize_major "$ver"
            ;;
        *JavaVersion.toVersion*)
            ver=$(printf '%s' "$val" | sed -n 's/.*JavaVersion\.toVersion([[:space:]]*["'\'']\{0,1\}\([0-9.][0-9.]*\)["'\'']\{0,1\}[[:space:]]*).*/\1/p')
            normalize_major "$ver"
            ;;
        *)
            normalize_major "$val"
            ;;
    esac
}

strip_gradle_comments() {
    tr -d '\r' <"$1" | awk '
        BEGIN { in_block = 0 }
        {
            line = $0
            out = ""
            while (length(line) > 0) {
                if (in_block) {
                    b_end = index(line, "*/")
                    if (b_end > 0) {
                        line = substr(line, b_end + 2)
                        in_block = 0
                    } else {
                        line = ""
                    }
                } else {
                    b_start = index(line, "/*")
                    s_start = index(line, "//")
                    if (b_start > 0 && (s_start == 0 || b_start < s_start)) {
                        out = out substr(line, 1, b_start - 1)
                        line = substr(line, b_start + 2)
                        in_block = 1
                    } else if (s_start > 0) {
                        out = out substr(line, 1, s_start - 1)
                        line = ""
                    } else {
                        out = out line
                        line = ""
                    }
                }
            }
            print out
        }
    '
}

detect_gradle_file() {
    gradle_file=$1
    gradle_name=$2
    clean_content=$(strip_gradle_comments "$gradle_file")
    case "$clean_content" in
        *--enable-preview*)
            preview=true
            ;;
        *)
            preview=false
            ;;
    esac

    # 1. JavaLanguageVersion.of(...)
    raw_ver=$(printf '%s\n' "$clean_content" | sed -n 's/.*JavaLanguageVersion\.of([[:space:]]*["'\'']\{0,1\}\([0-9.][0-9.]*\)["'\'']\{0,1\}[[:space:]]*).*/\1/p' | head -n 1)
    if emit_if_valid "$raw_ver" "$gradle_name:JavaLanguageVersion.of" "$preview"; then
        return 0
    fi

    # 2. jvmToolchain(...)
    raw_ver=$(printf '%s\n' "$clean_content" | sed -n 's/.*jvmToolchain([[:space:]]*["'\'']\{0,1\}\([0-9.][0-9.]*\)["'\'']\{0,1\}[[:space:]]*).*/\1/p' | head -n 1)
    if emit_if_valid "$raw_ver" "$gradle_name:jvmToolchain" "$preview"; then
        return 0
    fi

    # 3. options.release (= N or .set(N))
    raw_ver=$(printf '%s\n' "$clean_content" | sed -n 's/.*options\.release[[:space:]]*\(\.set(\|=\)[[:space:]]*\([0-9][0-9]*\).*/\2/p' | head -n 1)
    if emit_if_valid "$raw_ver" "$gradle_name:options.release" "$preview"; then
        return 0
    fi

    # 4. sourceCompatibility / targetCompatibility
    for prop in sourceCompatibility targetCompatibility; do
        rhs=$(printf '%s\n' "$clean_content" | sed -n "s/.*${prop}[[:space:]]*=[[:space:]]*//p" | head -n 1)
        if [ -n "$rhs" ]; then
            major=$(normalize_gradle_value "$rhs")
            if emit_if_valid "$major" "$gradle_name:$prop" "$preview"; then
                return 0
            fi
        fi
    done

    return 1
}

if [ -f "$module_dir/pom.xml" ]; then
    if detect_maven "$module_dir/pom.xml"; then
        exit 0
    fi
fi

for gradle_name in build.gradle build.gradle.kts; do
    if [ -f "$module_dir/$gradle_name" ]; then
        if detect_gradle_file "$module_dir/$gradle_name" "$gradle_name"; then
            exit 0
        fi
    fi
done

printf 'Error: could not detect Java version in %s\n' "$module_dir" >&2
exit 1
