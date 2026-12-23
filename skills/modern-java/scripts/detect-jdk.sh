#!/bin/sh
set -eu

target=${1:-.}

if [ -f "$target" ]; then
    start_dir=$(CDPATH= cd -- "$(dirname -- "$target")" && pwd)
elif [ -d "$target" ]; then
    start_dir=$(CDPATH= cd -- "$target" && pwd)
else
    printf 'Error: target path does not exist: %s\n' "$(printf '%s' "$target" | LC_ALL=C tr -d '\000-\037\177')" >&2
    exit 1
fi
module_dir=$start_dir
NL='
'
TAB=$(printf '\t')
REC_SEP=$(printf '\036')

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

strip_xml_comments() {
    tr -d '\r' <"$1" | awk '
        BEGIN { in_comment = 0 }
        {
            line = $0
            out = ""
            while (length(line) > 0) {
                if (in_comment) {
                    end_idx = index(line, "-->")
                    if (end_idx > 0) {
                        line = substr(line, end_idx + 3)
                        in_comment = 0
                    } else {
                        line = ""
                    }
                } else {
                    start_idx = index(line, "<!--")
                    if (start_idx > 0) {
                        out = out substr(line, 1, start_idx - 1)
                        rest = substr(line, start_idx + 4)
                        end_idx = index(rest, "-->")
                        if (end_idx > 0) {
                            line = substr(rest, end_idx + 3)
                        } else {
                            line = ""
                            in_comment = 1
                        }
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

extract_xml_tag() {
    file=$1
    tag=$2
    strip_xml_comments "$file" | awk -v tag="$tag" '
        {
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
    strip_xml_comments "$file" | awk -v tag="$tag" '
        BEGIN { in_plugin = 0; is_compiler = 0; in_config = 0 }
        {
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

extract_parent_relpath() {
    file=$1
    strip_xml_comments "$file" | awk '
        BEGIN { in_parent = 0; has_parent = 0; has_rel = 0; empty_rel = 0; rel = "" }
        {
            if (index($0, "<parent>") > 0) {
                in_parent = 1
                has_parent = 1
            }
            if (in_parent) {
                if ($0 ~ /<relativePath[ \t]*\/>/) {
                    has_rel = 1
                    empty_rel = 1
                } else if (index($0, "<relativePath>") > 0) {
                    has_rel = 1
                    pos = index($0, "<relativePath>")
                    rest = substr($0, pos + length("<relativePath>"))
                    endpos = index(rest, "</relativePath>")
                    if (endpos > 0) {
                        val = substr(rest, 1, endpos - 1)
                        gsub(/^[ \t]+|[ \t]+$/, "", val)
                        if (val == "") {
                            empty_rel = 1
                        } else {
                            rel = val
                        }
                    }
                }
            }
            if (in_parent && index($0, "</parent>") > 0) {
                in_parent = 0
                exit
            }
        }
        END {
            if (!has_parent) {
                print "__NO_PARENT__"
            } else if (empty_rel) {
                print "__EMPTY_RELPATH__"
            } else if (has_rel && rel != "") {
                print rel
            } else {
                print "../pom.xml"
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
    elif [ "$major" -ge 11 ] 2>/dev/null; then
        printf '11\n'
    else
        printf '8\n'
    fi
}

sanitize_cli_value() {
    printf '%s' "$1" | LC_ALL=C tr -d '\000-\037\177'
}

print_result() {
    printf 'major_version=%s\n' "$(sanitize_cli_value "$1")"
    printf 'tier=%s\n' "$(sanitize_cli_value "$2")"
    printf 'preview=%s\n' "$(sanitize_cli_value "$3")"
    printf 'source=%s\n' "$(sanitize_cli_value "$4")"
    printf 'module_path=%s\n' "$(sanitize_cli_value "$5")"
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

detect_maven_preview() {
    pom=$1
    strip_xml_comments "$pom" | awk '
        BEGIN { in_args = 0; in_plugin = 0; is_compiler = 0; in_config = 0; found = 0 }
        {
            if (index($0, "<plugin") > 0) {
                in_plugin = 1
                is_compiler = 0
                in_config = 0
                in_args = 0
            }
            if (in_plugin && index($0, "maven-compiler-plugin") > 0) {
                is_compiler = 1
            }
            if (in_plugin && is_compiler && index($0, "<configuration") > 0) {
                in_config = 1
            }
            if (in_plugin && is_compiler && (index($0, "<compilerArgs") > 0 || index($0, "<compilerArg>") > 0 || index($0, "<compilerArgument") > 0)) {
                in_args = 1
            }
            if (in_plugin && is_compiler && (in_config || in_args) && index($0, "--enable-preview") > 0) {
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
                in_args = 0
            }
        }
        END { print (found ? "true" : "false") }
    '
}

trim_outer_ws() {
    s=$(printf '%s' "$1" | tr -d '\r')
    while :; do
        case "$s" in
            ' '*|"$TAB"*|"$NL"*) s=${s#?} ;;
            *) break ;;
        esac
    done
    while :; do
        case "$s" in
            *' '|*"$TAB"|*"$NL") s=${s%?} ;;
            *) break ;;
        esac
    done
    printf '%s' "$s"
}

is_valid_maven_prop_name() {
    [ -n "$1" ] || return 1
    case "$1" in
        *[!abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.-]*)
            return 1
            ;;
    esac
    return 0
}

for_each_pom_entry() {
    while [ -n "$1" ]; do
        case "$1" in
            *"$REC_SEP"*)
                if [ -n "${1%%"$REC_SEP"*}" ]; then
                    if "$2" "${1%%"$REC_SEP"*}" "${3:-}" "${4:-}"; then
                        return 0
                    fi
                fi
                set -- "${1#*"$REC_SEP"}" "$2" "${3:-}" "${4:-}"
                ;;
            *)
                if "$2" "$1" "${3:-}" "${4:-}"; then
                    return 0
                fi
                set -- "" "$2" "${3:-}" "${4:-}"
                ;;
        esac
    done
    return 1
}

lookup_maven_prop_in_entry() {
    pom_file=${1%%|*}
    found=$(extract_xml_tag "$pom_file" "$2")
    if [ -n "$found" ]; then
        resolved=$found
        return 0
    fi
    return 1
}

resolve_maven_value() {
    val=$(trim_outer_ws "$1")
    pom_chain=$2
    depth=0
    while [ "$depth" -lt 5 ]; do
        case "$val" in
            '${'*'}')
                prop_name=${val#\$\{}
                prop_name=${prop_name%\}}
                if ! is_valid_maven_prop_name "$prop_name"; then
                    val=""
                    break
                fi
                resolved=""
                for_each_pom_entry "$pom_chain" lookup_maven_prop_in_entry "$prop_name" || true
                if [ -z "$resolved" ]; then
                    break
                fi
                resolved=$(trim_outer_ws "$resolved")
                if [ -z "$resolved" ] || [ "$resolved" = "$val" ]; then
                    break
                fi
                val=$resolved
                depth=$((depth + 1))
                ;;
            *)
                break
                ;;
        esac
    done
    printf '%s' "$val"
}

is_blocked_parent_pom_ceiling() {
    dir_canon=$1
    for ceiling in / /Users /home /tmp /private/tmp /var /private/var /var/tmp /etc /usr; do
        if [ "$dir_canon" = "$ceiling" ]; then
            return 0
        fi
        ceiling_canon=$(canon_dir "$ceiling" 2>/dev/null || true)
        if [ -n "$ceiling_canon" ] && [ "$dir_canon" = "$ceiling_canon" ]; then
            return 0
        fi
    done
    if [ -n "${HOME:-}" ]; then
        home_ceiling=$(canon_dir "${HOME:-}" 2>/dev/null || printf '%s' "${HOME%/}")
        if [ -n "$home_ceiling" ] && [ "$dir_canon" = "$home_ceiling" ]; then
            return 0
        fi
    fi
    if [ -n "${TMPDIR:-}" ]; then
        tmpdir_ceiling=$(canon_dir "${TMPDIR:-}" 2>/dev/null || printf '%s' "${TMPDIR%/}")
        if [ -n "$tmpdir_ceiling" ] && [ "$dir_canon" = "$tmpdir_ceiling" ]; then
            return 0
        fi
    fi
    return 1
}

is_allowed_parent_pom_dir() {
    cand_dir_canon=$1
    repo_root=$(find_repo_root "$start_dir" || true)
    if [ -n "$repo_root" ]; then
        is_path_within "$cand_dir_canon" "$repo_root"
        return $?
    fi
    if is_blocked_parent_pom_ceiling "$cand_dir_canon"; then
        return 1
    fi
    home_canon=$(canon_dir "${HOME:-}" 2>/dev/null || printf '%s' "${HOME%/}")
    start_canon=$(canon_dir "$start_dir" 2>/dev/null || printf '%s' "$start_dir")
    if [ -n "$home_canon" ] && is_path_within "$start_canon" "$home_canon"; then
        is_path_within "$cand_dir_canon" "$home_canon" || return 1
    elif [ -n "$home_canon" ] && is_path_within "$cand_dir_canon" "$home_canon"; then
        return 1
    fi
    if [ -n "${TMPDIR:-}" ]; then
        tmpdir_canon=$(canon_dir "${TMPDIR:-}" 2>/dev/null || printf '%s' "${TMPDIR%/}")
        if [ -n "$tmpdir_canon" ] && is_path_within "$start_canon" "$tmpdir_canon"; then
            is_path_within "$cand_dir_canon" "$tmpdir_canon" || return 1
        fi
    fi
    for tmp_root in /tmp /var/tmp; do
        tmp_root_canon=$(canon_dir "$tmp_root" 2>/dev/null || true)
        if [ -n "$tmp_root_canon" ] && is_path_within "$start_canon" "$tmp_root_canon"; then
            is_path_within "$cand_dir_canon" "$tmp_root_canon" || return 1
        fi
    done
    return 0
}

is_allowed_parent_pom_relpath() {
    step_dir=$1
    dir_rel=$2
    rest_rel=$dir_rel
    while [ -n "$rest_rel" ]; do
        case "$rest_rel" in
            */*)
                seg=${rest_rel%%/*}
                rest_rel=${rest_rel#*/}
                ;;
            *)
                seg=$rest_rel
                rest_rel=""
                ;;
        esac
        case "$seg" in
            ""|.) continue ;;
        esac
        step_dir=$(canon_dir "$step_dir/$seg") || return 1
        is_allowed_parent_pom_dir "$step_dir" || return 1
    done
    is_allowed_parent_pom_dir "$step_dir" || return 1
    return 0
}

check_symlink_chain_with_dir_cb() {
    cur=$1
    dir_cb=$2
    hop=0
    while [ -L "$cur" ] && [ "$hop" -lt 8 ]; do
        command -v readlink >/dev/null 2>&1 || return 1
        link_target=$(readlink "$cur" 2>/dev/null || true)
        [ -n "$link_target" ] || return 1
        case "$link_target" in
            /*) cur=$link_target ;;
            *) cur="$(dirname -- "$cur")/$link_target" ;;
        esac
        "$dir_cb" "$(dirname -- "$cur")" || return 1
        hop=$((hop + 1))
    done
    [ -L "$cur" ] && return 1
    return 0
}

is_allowed_parent_pom_dir_path() {
    dir_canon=$(canon_dir "$1" 2>/dev/null) || return 1
    is_allowed_parent_pom_dir "$dir_canon"
}

is_allowed_parent_pom_file() {
    pom_cand=$1
    is_allowed_parent_pom_dir_path "$(dirname -- "$pom_cand")" || return 1
    check_symlink_chain_with_dir_cb "$pom_cand" is_allowed_parent_pom_dir_path
}

build_pom_chain() {
    cur_pom=$1
    cur_label="pom.xml"
    chain=""
    seen="|"
    depth=0
    while [ "$depth" -lt 10 ] && [ -f "$cur_pom" ]; do
        cur_dir_canon=$(canon_dir "$(dirname -- "$cur_pom")") || break
        cur_canon="$cur_dir_canon/$(basename -- "$cur_pom")"
        case "$seen" in
            *"|$cur_canon|"*)
                break
                ;;
        esac
        seen="${seen}${cur_canon}|"
        if [ -z "$chain" ]; then
            chain="${cur_canon}|${cur_label}"
        else
            chain="${chain}${REC_SEP}${cur_canon}|${cur_label}"
        fi

        rel=$(extract_parent_relpath "$cur_canon")
        case "$rel" in
            __NO_PARENT__|__EMPTY_RELPATH__|"")
                break
                ;;
            /*)
                break
                ;;
        esac

        cand="$cur_dir_canon/$rel"
        rel_label=$rel
        if [ -d "$cand" ]; then
            dir_rel=$rel
            cand="$cand/pom.xml"
            rel_label="${rel%/}/pom.xml"
        else
            dir_rel=$(dirname -- "$rel")
        fi
        if [ ! -f "$cand" ]; then
            break
        fi
        if ! is_allowed_parent_pom_relpath "$cur_dir_canon" "$dir_rel" || ! is_allowed_parent_pom_file "$cand"; then
            break
        fi
        if [ "$cur_label" = "pom.xml" ]; then
            cur_label=$rel_label
        else
            cur_label="$(dirname -- "$cur_label")/$rel_label"
        fi
        cur_pom=$cand
        depth=$((depth + 1))
    done
    printf '%s\n' "$chain"
}

check_maven_preview_in_entry() {
    [ "$(detect_maven_preview "${1%%|*}")" = "true" ]
}

detect_maven_in_entry() {
    pom=${1%%|*}
    pom_label=${1#*|}
    pom_chain_arg=$2
    preview_arg=$3

    raw_ver=$(extract_xml_tag "$pom" "maven.compiler.release")
    if [ -n "$raw_ver" ]; then
        raw_ver=$(resolve_maven_value "$raw_ver" "$pom_chain_arg")
        if emit_if_valid "$raw_ver" "$pom_label:maven.compiler.release" "$preview_arg"; then
            return 0
        fi
    fi

    for tag in release source target; do
        raw_ver=$(extract_compiler_plugin_tag "$pom" "$tag")
        if [ -n "$raw_ver" ]; then
            raw_ver=$(resolve_maven_value "$raw_ver" "$pom_chain_arg")
            if emit_if_valid "$raw_ver" "$pom_label:maven-compiler-plugin.$tag" "$preview_arg"; then
                return 0
            fi
        fi
    done

    for tag in maven.compiler.source maven.compiler.target java.version; do
        raw_ver=$(extract_xml_tag "$pom" "$tag")
        if [ -n "$raw_ver" ]; then
            raw_ver=$(resolve_maven_value "$raw_ver" "$pom_chain_arg")
            if emit_if_valid "$raw_ver" "$pom_label:$tag" "$preview_arg"; then
                return 0
            fi
        fi
    done

    return 1
}

detect_maven() {
    root_pom=$1
    pom_chain=$(build_pom_chain "$root_pom")

    preview=false
    if for_each_pom_entry "$pom_chain" check_maven_preview_in_entry; then
        preview=true
    fi

    for_each_pom_entry "$pom_chain" detect_maven_in_entry "$pom_chain" "$preview"
}

normalize_gradle_value() {
    val=$(printf '%s' "$1" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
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

canon_dir() {
    [ -d "$1" ] || return 1
    CDPATH= cd -P -- "$1" 2>/dev/null && pwd -P
}

is_path_within() {
    cand_path=$1
    bound_dir=$2
    [ -n "$bound_dir" ] || return 1
    if [ "$bound_dir" = "/" ]; then
        case "$cand_path" in
            /*) return 0 ;;
            *) return 1 ;;
        esac
    fi
    case "$cand_path" in
        "$bound_dir"|"$bound_dir"/*) return 0 ;;
    esac
    return 1
}

at_walk_boundary() {
    dir=$1
    if [ -e "$dir/.git" ]; then
        return 0
    fi
    if [ "$dir" = "/" ]; then
        return 0
    fi
    return 1
}

should_skip_dir() {
    dir=$1
    if [ -n "${HOME:-}" ] && [ "$dir" = "$HOME" ] && [ "$start_dir" != "$HOME" ]; then
        return 0
    fi
    return 1
}

find_repo_root() {
    walk_dir=$(canon_dir "$1" 2>/dev/null || printf '%s' "$1")
    home_canon=$(canon_dir "${HOME:-}" 2>/dev/null || printf '%s' "${HOME:-}")
    start_canon=$(canon_dir "$start_dir" 2>/dev/null || printf '%s' "$start_dir")
    while :; do
        if [ -n "$home_canon" ] && [ "$walk_dir" = "$home_canon" ] && [ "$start_canon" != "$home_canon" ]; then
            break
        fi
        if [ -e "$walk_dir/.git" ]; then
            printf '%s\n' "$walk_dir"
            return 0
        fi
        if [ "$walk_dir" = "/" ]; then
            break
        fi
        walk_parent=$(dirname -- "$walk_dir")
        if [ "$walk_parent" = "$walk_dir" ]; then
            break
        fi
        walk_dir=$walk_parent
    done
    return 1
}

walk_up() {
    walk_dir=$1
    walk_cb=$2
    shift 2
    while :; do
        if should_skip_dir "$walk_dir"; then
            break
        fi
        if "$walk_cb" "$walk_dir" "$@"; then
            return 0
        else
            walk_rc=$?
            if [ "$walk_rc" -eq 2 ]; then
                return 2
            fi
        fi
        if at_walk_boundary "$walk_dir"; then
            break
        fi
        walk_parent=$(dirname -- "$walk_dir")
        if [ "$walk_parent" = "$walk_dir" ]; then
            break
        fi
        walk_dir=$walk_parent
    done
    return 1
}

check_libs_versions_toml_dir() {
    if [ -f "$1/gradle/libs.versions.toml" ]; then
        printf '%s\n' "$1/gradle/libs.versions.toml"
        return 0
    fi
    return 1
}

find_libs_versions_toml() {
    walk_up "$1" check_libs_versions_toml_dir
}

toml_key_variants() {
    printf '%s|%s|%s\n' \
        "$1" \
        "$(printf '%s' "$1" | tr '.' '-')" \
        "$(printf '%s' "$1" | tr '.' '_')"
}

lookup_toml_version() {
    toml_file=$1
    alias_key=$2
    variants=$(toml_key_variants "$alias_key")
    k1=${variants%%|*}
    k_rest=${variants#*|}
    k2=${k_rest%%|*}
    k3=${k_rest#*|}

    tr -d '\r' <"$toml_file" | awk -v k1="$k1" -v k2="$k2" -v k3="$k3" -v sq="'" '
        BEGIN { in_versions = 0 }
        {
            line = $0
            sub(/^[ \t]+/, "", line)
            if (line ~ /^#/ || line == "") {
                next
            }
            if (line ~ /^\[/) {
                if (line ~ /^\[versions\][ \t]*(#.*)?$/) {
                    in_versions = 1
                } else {
                    in_versions = 0
                }
                next
            }
            if (!in_versions) {
                next
            }
            eq = index(line, "=")
            if (eq == 0) {
                next
            }
            key = substr(line, 1, eq - 1)
            gsub(/^[ \t]+|[ \t]+$/, "", key)
            if ((substr(key, 1, 1) == "\"" && substr(key, length(key), 1) == "\"") || \
                (substr(key, 1, 1) == sq && substr(key, length(key), 1) == sq)) {
                key = substr(key, 2, length(key) - 2)
            }
            if (key == k1 || key == k2 || key == k3) {
                val = substr(line, eq + 1)
                gsub(/^[ \t]+/, "", val)
                if (substr(val, 1, 1) == "\"") {
                    rest = substr(val, 2)
                    q = index(rest, "\"")
                    if (q > 0) {
                        print key "|" substr(rest, 1, q - 1)
                        exit
                    }
                } else if (substr(val, 1, 1) == sq) {
                    rest = substr(val, 2)
                    q = index(rest, sq)
                    if (q > 0) {
                        print key "|" substr(rest, 1, q - 1)
                        exit
                    }
                } else {
                    sub(/[ \t]*#.*$/, "", val)
                    gsub(/[ \t]+$/, "", val)
                    print key "|" val
                    exit
                }
            }
        }
    '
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

extract_catalog_aliases_from_gradle() {
    clean_content=$1
    {
        printf '%s\n' "$clean_content" | awk '
            {
                line = $0
                while (match(line, /libs\.versions\.[a-zA-Z0-9_.]+/)) {
                    ref = substr(line, RSTART + 14, RLENGTH - 14)
                    sub(/\.(get|asProvider|toInt|toInteger|orNull).*$/, "", ref)
                    if (ref != "") {
                        print ref
                    }
                    line = substr(line, RSTART + RLENGTH)
                }
            }
        '
        printf '%s\n' "$clean_content" | awk -v sq="'" '
            BEGIN {
                q = "[\"" sq "]"
                pat = "findVersion\\([ \t]*" q "[a-zA-Z0-9_.-]+" q "[ \t]*\\)"
                lead = "^findVersion\\([ \t]*" q
                trail = q "[ \t]*\\)$"
            }
            {
                line = $0
                while (match(line, pat)) {
                    seg = substr(line, RSTART, RLENGTH)
                    sub(lead, "", seg)
                    sub(trail, "", seg)
                    if (seg != "") {
                        print seg
                    }
                    line = substr(line, RSTART + RLENGTH)
                }
            }
        '
    }
}

detect_gradle_preview() {
    clean_content=$1
    printf '%s\n' "$clean_content" | awk '
        BEGIN { in_ctx = 0; depth = 0; found = 0 }
        {
            line = $0
            is_ctx_line = (line ~ /(compilerArgs|jvmArgs|applicationDefaultJvmArgs|allJvmArgs|compilerArgumentProviders)/) || \
                          (line ~ /options\./ && line ~ /(add|addAll|\+=|<<|=)/)
            if (is_ctx_line) {
                in_ctx = 1
            }
            if (in_ctx) {
                if (line ~ /(^|[^a-zA-Z0-9_-])--enable-preview([^a-zA-Z0-9_-]|$)/) {
                    found = 1
                    exit
                }
                n = length(line)
                for (i = 1; i <= n; i++) {
                    ch = substr(line, i, 1)
                    if (ch == "(" || ch == "[") {
                        depth++
                    } else if (ch == ")" || ch == "]") {
                        if (depth > 0) {
                            depth--
                        }
                    }
                }
                if (depth == 0 && line !~ /[(=+\[,<][ \t]*$/) {
                    in_ctx = 0
                }
            }
        }
        END { print (found ? "true" : "false") }
    '
}

detect_gradle_file() {
    gradle_file=$1
    gradle_name=$2
    preview_override=${3:-false}
    clean_content=$(strip_gradle_comments "$gradle_file")
    preview=$preview_override
    if [ "$preview" != "true" ]; then
        preview=$(detect_gradle_preview "$clean_content")
    fi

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

    # 5. Version catalog references (libs.versions.<alias> or findVersion("<alias>"))
    aliases=$(extract_catalog_aliases_from_gradle "$clean_content")
    if [ -n "$aliases" ]; then
        toml_file=$(find_libs_versions_toml "$(dirname -- "$gradle_file")" || true)
        if [ -n "$toml_file" ]; then
            for alias_key in $aliases; do
                entry=$(lookup_toml_version "$toml_file" "$alias_key")
                if [ -n "$entry" ]; then
                    matched_key=${entry%%|*}
                    raw_ver=${entry#*|}
                    if emit_if_valid "$raw_ver" "gradle/libs.versions.toml:versions.$matched_key" "$preview"; then
                        return 0
                    fi
                fi
            done
        fi
    fi

    return 1
}

detect_gradle_catalog_fallback() {
    from_dir=$1
    preview_flag=${2:-false}
    toml_file=$(find_libs_versions_toml "$from_dir" || true)
    if [ -z "$toml_file" ]; then
        return 1
    fi
    for key in java jdk jvmToolchain jvm-toolchain jvm_toolchain javaVersion java-version java_version jdkVersion jdk-version jdk_version; do
        entry=$(lookup_toml_version "$toml_file" "$key")
        if [ -n "$entry" ]; then
            matched_key=${entry%%|*}
            raw_ver=${entry#*|}
            if emit_if_valid "$raw_ver" "gradle/libs.versions.toml:versions.$matched_key" "$preview_flag"; then
                return 0
            fi
        fi
    done
    return 1
}

extract_applied_plugin_ids() {
    gradle_file=$1
    strip_gradle_comments "$gradle_file" | awk -v sq="'" '
        BEGIN {
            q = "[\"" sq "]"
            pat = "id[ \t]*(\\([ \t]*)?" q "[a-zA-Z0-9_.-]+" q
            lead = "^id[ \t]*(\\([ \t]*)?" q
            trail = q "$"
        }
        {
            line = $0
            while (match(line, pat)) {
                seg = substr(line, RSTART, RLENGTH)
                sub(lead, "", seg)
                sub(trail, "", seg)
                if (seg != "") {
                    print seg
                }
                line = substr(line, RSTART + RLENGTH)
            }
        }
    '
}

file_matches_plugin_id() {
    cand_file=$1
    plugin_ids=$2
    base_name=$(basename -- "$cand_file")
    base_stem=${base_name%.gradle.kts}
    base_stem=${base_stem%.gradle}
    base_stem=${base_stem%.kt}
    base_stem=${base_stem%.groovy}
    base_stem=${base_stem%.java}

    for pid in $plugin_ids; do
        short_pid=${pid##*.}
        if [ "$base_stem" = "$pid" ] || [ "$base_stem" = "$short_pid" ]; then
            return 0
        fi
        if tr -d '\r' <"$cand_file" | grep -qF -- "$pid"; then
            return 0
        fi
    done
    return 1
}

scan_convention_dir() {
    root_dir=$1
    plugin_ids=$2
    mod_preview=${3:-false}
    files=""
    for sub in "$root_dir/buildSrc/src" "$root_dir/build-logic"; do
        if [ -d "$sub" ]; then
            found=$(find "$sub" -type f \
                \( -name '*.gradle' -o -name '*.gradle.kts' -o -name '*.kt' -o -name '*.groovy' -o -name '*.java' \) \
                ! -path '*/build/*' ! -path '*/.gradle/*' 2>/dev/null | LC_ALL=C sort)
            if [ -n "$found" ]; then
                if [ -z "$files" ]; then
                    files=$found
                else
                    files="${files}${NL}${found}"
                fi
            fi
        fi
    done

    if [ -z "$files" ]; then
        return 1
    fi

    if [ -n "$plugin_ids" ]; then
        rest_files=$files
        while [ -n "$rest_files" ]; do
            case "$rest_files" in
                *"$NL"*)
                    cf=${rest_files%%"$NL"*}
                    rest_files=${rest_files#*"$NL"}
                    ;;
                *)
                    cf=$rest_files
                    rest_files=""
                    ;;
            esac
            [ -n "$cf" ] || continue
            if file_matches_plugin_id "$cf" "$plugin_ids"; then
                rel_label=${cf#"$root_dir"/}
                if detect_gradle_file "$cf" "$rel_label" "$mod_preview"; then
                    return 0
                fi
            fi
        done
    fi

    rest_files=$files
    while [ -n "$rest_files" ]; do
        case "$rest_files" in
            *"$NL"*)
                cf=${rest_files%%"$NL"*}
                rest_files=${rest_files#*"$NL"}
                ;;
            *)
                cf=$rest_files
                rest_files=""
                ;;
        esac
        [ -n "$cf" ] || continue
        rel_label=${cf#"$root_dir"/}
        if detect_gradle_file "$cf" "$rel_label" "$mod_preview"; then
            return 0
        fi
    done
    return 1
}

check_gradle_convention_dir() {
    if [ -d "$1/buildSrc/src" ] || [ -d "$1/build-logic" ]; then
        if scan_convention_dir "$1" "$2" "$3"; then
            return 0
        fi
    fi
    return 1
}

detect_gradle_conventions() {
    from_dir=$1
    mod_gradle_file=$2
    mod_preview=${3:-false}
    plugin_ids=$(extract_applied_plugin_ids "$mod_gradle_file")
    walk_up "$from_dir" check_gradle_convention_dir "$plugin_ids" "$mod_preview"
}

check_gradle_ancestor_dir() {
    d=$1
    mod_preview=$2
    if [ -f "$d/settings.gradle" ] || [ -f "$d/settings.gradle.kts" ]; then
        for gname in build.gradle build.gradle.kts; do
            if [ -f "$d/$gname" ]; then
                if detect_gradle_file "$d/$gname" "$gname" "$mod_preview"; then
                    return 0
                fi
            fi
        done
    fi
    return 1
}

detect_gradle_ancestor_build() {
    from_dir=$1
    mod_preview=${2:-false}
    if at_walk_boundary "$from_dir"; then
        return 1
    fi
    parent=$(dirname -- "$from_dir")
    if [ "$parent" = "$from_dir" ]; then
        return 1
    fi
    walk_up "$parent" check_gradle_ancestor_dir "$mod_preview"
}

detect_gradle_module() {
    mod_dir=$1
    gradle_file=$2
    gradle_name=$3

    if detect_gradle_file "$gradle_file" "$gradle_name"; then
        return 0
    fi

    mod_clean=$(strip_gradle_comments "$gradle_file")
    mod_preview=$(detect_gradle_preview "$mod_clean")

    if detect_gradle_conventions "$mod_dir" "$gradle_file" "$mod_preview"; then
        return 0
    fi

    if detect_gradle_catalog_fallback "$mod_dir" "$mod_preview"; then
        return 0
    fi

    if detect_gradle_ancestor_build "$mod_dir" "$mod_preview"; then
        return 0
    fi

    return 1
}

normalize_toolchain_version() {
    tv=$(printf '%s' "$1" | tr -d ' \t\r\n"'\''')
    while [ -n "$tv" ]; do
        case "$tv" in
            [0-9]*)
                break
                ;;
            *-*)
                tv=${tv#*-}
                ;;
            *)
                break
                ;;
        esac
    done
    normalize_major "$tv"
}

detect_sdkmanrc() {
    file=$1
    raw=$(tr -d '\r' <"$file" | awk '
        {
            line = $0
            sub(/^[ \t]+/, "", line)
            if (line ~ /^#/ || line == "") next
            sub(/[ \t]*#.*$/, "", line)
            if (line ~ /^java[ \t]*=/) {
                sub(/^java[ \t]*=[ \t]*/, "", line)
                gsub(/[ \t]+$/, "", line)
                print line
                exit
            }
        }
    ')
    if [ -n "$raw" ]; then
        major=$(normalize_toolchain_version "$raw")
        if emit_if_valid "$major" ".sdkmanrc"; then
            return 0
        fi
    fi
    return 1
}

detect_tool_versions() {
    file=$1
    raw=$(tr -d '\r' <"$file" | awk '
        {
            line = $0
            sub(/^[ \t]+/, "", line)
            if (line ~ /^#/ || line == "") next
            sub(/[ \t]*#.*$/, "", line)
            n = split(line, f, /[ \t]+/)
            if (n >= 2 && f[1] == "java") {
                print f[2]
                exit
            }
        }
    ')
    if [ -n "$raw" ]; then
        major=$(normalize_toolchain_version "$raw")
        if emit_if_valid "$major" ".tool-versions"; then
            return 0
        fi
    fi
    return 1
}

detect_mise_toml() {
    file=$1
    raw=$(tr -d '\r' <"$file" | awk -v sq="'" '
        BEGIN {
            in_tools = 0
            q_pat = "[\"" sq "][^\"" sq "]+[\"" sq "]"
        }
        {
            line = $0
            sub(/^[ \t]+/, "", line)
            if (line ~ /^#/ || line == "") next
            if (line ~ /^\[/) {
                if (line ~ /^\[tools\][ \t]*(#.*)?$/) {
                    in_tools = 1
                } else {
                    in_tools = 0
                }
                next
            }
            if (!in_tools) next
            if (line ~ /^java[ \t]*=/) {
                sub(/^java[ \t]*=[ \t]*/, "", line)
                if (match(line, q_pat)) {
                    val = substr(line, RSTART + 1, RLENGTH - 2)
                    print val
                    exit
                }
                sub(/[ \t]*#.*$/, "", line)
                gsub(/[ \t]+$/, "", line)
                print line
                exit
            }
        }
    ')
    if [ -n "$raw" ]; then
        major=$(normalize_toolchain_version "$raw")
        if emit_if_valid "$major" "mise.toml"; then
            return 0
        fi
    fi
    return 1
}

detect_java_version_file() {
    file=$1
    raw=$(tr -d '\r' <"$file" | awk '
        {
            line = $0
            sub(/^[ \t]+/, "", line)
            if (line ~ /^#/ || line == "") next
            sub(/[ \t]*#.*$/, "", line)
            gsub(/[ \t]+$/, "", line)
            print line
            exit
        }
    ')
    if [ -n "$raw" ]; then
        major=$(normalize_toolchain_version "$raw")
        if emit_if_valid "$major" ".java-version"; then
            return 0
        fi
    fi
    return 1
}

check_toolchain_dir() {
    d=$1
    if [ -f "$d/.sdkmanrc" ] && detect_sdkmanrc "$d/.sdkmanrc"; then
        return 0
    fi
    if [ -f "$d/.tool-versions" ] && detect_tool_versions "$d/.tool-versions"; then
        return 0
    fi
    if [ -f "$d/mise.toml" ] && detect_mise_toml "$d/mise.toml"; then
        return 0
    fi
    if [ -f "$d/.java-version" ] && detect_java_version_file "$d/.java-version"; then
        return 0
    fi
    return 1
}

detect_toolchain_files() {
    walk_up "$1" check_toolchain_dir
}

parse_java_release_file() {
    release_file=$1
    raw_ver=$(tr -d '\r' <"$release_file" | awk '
        {
            line = $0
            sub(/^[ \t]+/, "", line)
            if (line ~ /^JAVA_VERSION[ \t]*=/) {
                sub(/^JAVA_VERSION[ \t]*=[ \t]*/, "", line)
                gsub(/[ \t]+$/, "", line)
                print line
                exit
            }
        }
    ')
    if [ -n "$raw_ver" ]; then
        normalize_major "$raw_ver"
    fi
}

parse_java_version_output() {
    ver_str=$(tr -d '\r' | sed -n 's/.*version[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
    if [ -n "$ver_str" ]; then
        normalize_major "$ver_str"
    fi
}

is_safe_runtime_dir() {
    dir_arg=$1
    case "$dir_arg" in
        /*) ;;
        *) return 1 ;;
    esac
    dir_canon=$(canon_dir "$dir_arg") || return 1
    repo_root=$(find_repo_root "$start_dir" || true)
    if [ -n "$repo_root" ] && is_path_within "$dir_canon" "$repo_root"; then
        return 1
    fi
    start_canon=$(canon_dir "$start_dir" 2>/dev/null || printf '%s' "$start_dir")
    if is_path_within "$dir_canon" "$start_canon"; then
        return 1
    fi
    module_canon=$(canon_dir "$module_dir" 2>/dev/null || printf '%s' "$module_dir")
    if is_path_within "$dir_canon" "$module_canon"; then
        return 1
    fi
    return 0
}

is_safe_runtime_bin() {
    bin_path=$1
    [ -f "$bin_path" ] && [ -x "$bin_path" ] || return 1
    is_safe_runtime_dir "$(dirname -- "$bin_path")" || return 1
    check_symlink_chain_with_dir_cb "$bin_path" is_safe_runtime_dir
}

detect_java_runtime() {
    if [ -n "${JAVA_HOME:-}" ] && is_safe_runtime_dir "$JAVA_HOME"; then
        if [ -f "$JAVA_HOME/release" ]; then
            major=$(parse_java_release_file "$JAVA_HOME/release")
            if emit_if_valid "$major" "JAVA_HOME:release"; then
                return 0
            fi
        fi
        if is_safe_runtime_bin "$JAVA_HOME/bin/java"; then
            if ver_out=$("$JAVA_HOME/bin/java" -version 2>&1); then
                major=$(printf '%s\n' "$ver_out" | parse_java_version_output)
                if emit_if_valid "$major" "JAVA_HOME:java -version"; then
                    return 0
                fi
            fi
        fi
    fi

    if [ -n "${PATH:-}" ]; then
        rest_path=$PATH
        while :; do
            case "$rest_path" in
                *:*)
                    p_entry=${rest_path%%:*}
                    rest_path=${rest_path#*:}
                    has_more=1
                    ;;
                *)
                    p_entry=$rest_path
                    rest_path=""
                    has_more=0
                    ;;
            esac
            cand_dir=${p_entry:-.}
            cand_bin="$cand_dir/java"
            if [ -f "$cand_bin" ] && [ -x "$cand_bin" ]; then
                case "$p_entry" in
                    /*) ;;
                    *) return 1 ;;
                esac
                if ! is_safe_runtime_bin "$cand_bin"; then
                    return 1
                fi
                if ver_out=$("$cand_bin" -version 2>&1); then
                    major=$(printf '%s\n' "$ver_out" | parse_java_version_output)
                    if emit_if_valid "$major" "java -version"; then
                        return 0
                    fi
                fi
                return 1
            fi
            [ "$has_more" -eq 1 ] || break
        done
    fi

    return 1
}

check_module_dir() {
    d=$1
    if [ -f "$d/pom.xml" ]; then
        module_dir=$d
        if detect_maven "$module_dir/pom.xml"; then
            return 0
        fi
        return 2
    fi

    for gradle_name in build.gradle build.gradle.kts; do
        if [ -f "$d/$gradle_name" ]; then
            module_dir=$d
            if detect_gradle_module "$module_dir" "$module_dir/$gradle_name" "$gradle_name"; then
                return 0
            fi
            return 2
        fi
    done

    return 1
}

# Walk upward to find the nearest enclosing Maven or Gradle module
if walk_up "$start_dir" check_module_dir; then
    exit 0
fi

# Fallback 1: toolchain pin files (.sdkmanrc > .tool-versions > mise.toml > .java-version)
if detect_toolchain_files "$module_dir"; then
    exit 0
fi

# Fallback 2: active Java runtime (JAVA_HOME, then PATH java -version)
if detect_java_runtime; then
    exit 0
fi

printf 'Error: could not detect Java version in %s\n' "$(sanitize_cli_value "$start_dir")" >&2
exit 1
