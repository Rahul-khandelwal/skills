#!/bin/sh
set -eu

target=${1:-.}

# A .java file that is about to be created resolves from its nearest existing directory
case "$target" in
    *.java)
        while [ ! -e "$target" ]; do
            target=$(dirname -- "$target")
        done
        ;;
esac

if [ -f "$target" ]; then
    start_dir=$(CDPATH= cd -- "$(dirname -- "$target")" && pwd)
elif [ -d "$target" ]; then
    start_dir=$(CDPATH= cd -- "$target" && pwd)
else
    printf 'Error: target path does not exist: %s\n' "$(printf '%s' "$target" | LC_ALL=C tr -d '\000-\037\177')" >&2
    exit 1
fi
module_dir=$start_dir
module_preview=false
build_file=""
result_warning=""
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

# Emit one tab-separated fact per line for the settings that affect compilation:
#   P <property> <value>            project-level <properties>
#   C <path-in-plugin> <value>      maven-compiler-plugin in <build><plugins>
#   M <path-in-plugin> <value>      maven-compiler-plugin in <pluginManagement>
# <profile> content is ignored because its activation cannot be determined statically.
extract_pom_facts() {
    strip_xml_comments "$1" | awk '
        function record(p, v,    name, kind, sub_path) {
            gsub(/[ \t\n]+/, " ", v)
            sub(/^ /, "", v)
            sub(/ $/, "", v)
            if (v == "" || p ~ /\/profile\//) return
            if (p ~ /^(\/project)?\/properties\/[^\/]+$/) {
                name = p
                sub(/^.*\//, "", name)
                print "P\t" name "\t" v
            } else if (match(p, /^(\/project)?\/build\/(pluginManagement\/)?plugins\/plugin\//)) {
                sub_path = substr(p, RLENGTH + 1)
                kind = (index(substr(p, 1, RLENGTH), "/pluginManagement/") > 0) ? "M" : "C"
                if (sub_path == "artifactId") {
                    artifact = v
                } else {
                    pending = pending kind "\t" sub_path "\t" v "\n"
                }
            }
        }
        { doc = doc $0 "\n" }
        END {
            # Regex separator: older BSD awk also splits on newlines for a plain "<"
            n = split(doc, seg, /[<]/)
            path = ""
            is_leaf = 0
            for (i = 2; i <= n; i++) {
                gt = index(seg[i], ">")
                if (gt == 0) continue
                tag = substr(seg[i], 1, gt - 1)
                if (tag ~ /^[?!]/) continue
                if (tag ~ /^\//) {
                    tag = substr(tag, 2)
                    gsub(/[ \t\n]/, "", tag)
                    if (is_leaf) record(path, text)
                    is_leaf = 0
                    if (index(path "/", "/" tag "/") == 0) continue
                    do {
                        last = path
                        sub(/^.*\//, "", last)
                        sub(/\/[^\/]*$/, "", path)
                    } while (last != tag && path != "")
                    if (tag == "plugin") {
                        if (artifact == "maven-compiler-plugin") printf "%s", pending
                        artifact = ""
                        pending = ""
                    }
                    continue
                }
                if (tag ~ /\/$/) {
                    is_leaf = 0
                    continue
                }
                sub(/[ \t\n].*$/, "", tag)
                path = path "/" tag
                text = substr(seg[i], gt + 1)
                is_leaf = 1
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
    if [ -n "$result_warning" ]; then
        printf 'warning=%s\n' "$(sanitize_cli_value "$result_warning")"
    fi
}

emit_if_valid() {
    raw_ver=$1
    source_label=$2
    preview_flag=${3:-$module_preview}
    major=$(normalize_major "$raw_ver")
    # Anything outside 5-99 is not a Java feature release (a library version, a year, ...)
    if [ -n "$major" ] && [ "${#major}" -le 2 ] && [ "$major" -ge 5 ]; then
        tier=$(resolve_tier "$major")
        print_result "$major" "$tier" "$preview_flag" "$source_label" "$module_dir"
        return 0
    fi
    return 1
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

resolve_maven_value() {
    val=$(trim_outer_ws "$1")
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
                resolved=$(lookup_maven_fact P "$prop_name")
                resolved=${resolved%%"$TAB"*}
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

# Append "<kind> <key> <value> <pom label>" facts for one POM in the parent chain.
collect_pom_facts_cb() {
    entry_facts=$(extract_pom_facts "${1%%|*}" | awk -v label="$(sanitize_cli_value "${1#*|}" | tr '\\' '/')" '{ print $0 "\t" label }')
    if [ -n "$entry_facts" ]; then
        maven_facts="${maven_facts}${entry_facts}${NL}"
    fi
    return 1
}

# Print "<value><TAB><pom label>" for the nearest POM declaring this fact.
lookup_maven_fact() {
    printf '%s' "$maven_facts" | awk -F'\t' -v kind="$1" -v key="$2" '
        !done && $1 == kind && $2 == key { print $3 "\t" $4; done = 1 }
    '
}

emit_maven_fact() {
    fact=$(lookup_maven_fact "$1" "$2")
    [ -n "$fact" ] || return 1
    raw_ver=$(resolve_maven_value "${fact%%"$TAB"*}")
    emit_if_valid "$raw_ver" "${fact#*"$TAB"}:$3" "$4"
}

detect_maven_preview() {
    if printf '%s' "$maven_facts" | awk -F'\t' '
        ($1 == "C" || $1 == "M") && $2 ~ /(^|\/)configuration\// && index($3, "--enable-preview") > 0 { found = 1 }
        END { exit(found ? 0 : 1) }
    '; then
        printf 'true'
        return 0
    fi
    for spec in C:configuration/enablePreview M:configuration/enablePreview P:maven.compiler.enablePreview; do
        fact=$(lookup_maven_fact "${spec%%:*}" "${spec#*:}")
        if [ -n "$fact" ]; then
            if [ "$(resolve_maven_value "${fact%%"$TAB"*}")" = "true" ]; then
                printf 'true'
            else
                printf 'false'
            fi
            return 0
        fi
    done
    printf 'false'
}

# Mirrors Maven: <release> beats <source>/<target>; for each parameter, explicit plugin
# configuration beats the maven.compiler.* property; nearer POMs beat their parents.
detect_maven() {
    maven_facts=""
    for_each_pom_entry "$(build_pom_chain "$1")" collect_pom_facts_cb || true
    module_preview=$(detect_maven_preview)

    for param in release source target; do
        for kind in C M; do
            if emit_maven_fact "$kind" "configuration/$param" "maven-compiler-plugin.$param" "$module_preview"; then
                return 0
            fi
        done
        if emit_maven_fact P "maven.compiler.$param" "maven.compiler.$param" "$module_preview"; then
            return 0
        fi
    done
    emit_maven_fact P java.version java.version "$module_preview"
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

# Remove comments while leaving string literals (URLs, '**/*.java' globs) untouched.
strip_gradle_comments() {
    tr -d '\r' <"$1" | awk -v sq="'" '
        BEGIN { in_block = 0; quote = "" }
        {
            line = $0
            n = length(line)
            out = ""
            i = 1
            while (i <= n) {
                ch = substr(line, i, 1)
                two = substr(line, i, 2)
                three = substr(line, i, 3)
                if (in_block) {
                    if (two == "*/") {
                        in_block = 0
                        i += 2
                    } else {
                        i++
                    }
                } else if (quote != "") {
                    if (ch == "\\") {
                        out = out two
                        i += 2
                    } else if (substr(line, i, length(quote)) == quote) {
                        out = out quote
                        i += length(quote)
                        quote = ""
                    } else {
                        out = out ch
                        i++
                    }
                } else if (two == "/*") {
                    in_block = 1
                    i += 2
                } else if (two == "//") {
                    break
                } else if (three == "\"\"\"" || three == sq sq sq) {
                    quote = three
                    out = out three
                    i += 3
                } else {
                    if (ch == "\"" || ch == sq) {
                        quote = ch
                    }
                    out = out ch
                    i++
                }
            }
            if (length(quote) == 1) {
                quote = ""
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

# Print, one per line, the expression following each match of a pattern that ends in
# "=", ",", whitespace, or an opening bracket. Matches inside a block opened by
# skip_pat (for example compileTestJava { ... }) are ignored.
extract_gradle_exprs() {
    printf '%s\n' "$1" | awk -v pat="$2" -v skip_pat="${3:-}" '
        function in_skipped_block(before,    rest, level, k, c) {
            rest = before
            while (match(rest, skip_pat)) {
                rest = substr(rest, RSTART + RLENGTH - 1)
                if (rest ~ /^[.][^\n]*$/) return 1
                level = 0
                for (k = 1; k <= length(rest); k++) {
                    c = substr(rest, k, 1)
                    if (c == "{") {
                        level++
                    } else if (c == "}") {
                        level--
                        if (level <= 0) break
                    } else if (c == "\n" && level == 0) {
                        break
                    }
                }
                if (level > 0) return 1
                rest = substr(rest, 2)
            }
            return 0
        }
        { doc = doc $0 "\n" }
        END {
            pos = 1
            total = length(doc)
            while (pos <= total && match(substr(doc, pos), pat)) {
                start = pos + RSTART - 1
                pos = start + RLENGTH
                opener = substr(doc, pos - 1, 1)
                if (opener == "=" && substr(doc, pos, 1) == "=") continue
                if (opener ~ /[ \t]/ && substr(doc, pos, 1) !~ /[A-Za-z0-9_"\047]/) continue
                if (skip_pat != "" && in_skipped_block(substr(doc, 1, start - 1))) continue
                depth = 0
                expr = ""
                for (i = pos; i <= total; i++) {
                    ch = substr(doc, i, 1)
                    if (ch ~ /[({[]/) {
                        depth++
                    } else if (ch == ")" || ch == "}" || ch == "]") {
                        if (depth == 0) break
                        depth--
                    } else if (depth == 0 && opener !~ /[({]/ && (ch == "\n" || ch == ";")) {
                        break
                    }
                    expr = expr ch
                }
                gsub(/[ \t\n]+/, " ", expr)
                if (expr !~ /^ ?$/) print expr
            }
        }
    '
}

check_gradle_property_dir() {
    [ -f "$1/gradle.properties" ] || return 1
    prop_val=$(tr -d '\r' <"$1/gradle.properties" | awk -v key="$2" '
        {
            line = $0
            sub(/^[ \t]+/, "", line)
            if (line ~ /^[#!]/ || !match(line, /[ \t]*[=:][ \t]*/)) next
            if (substr(line, 1, RSTART - 1) == key) val = substr(line, RSTART + RLENGTH)
        }
        END { print val }
    ')
    [ -n "$prop_val" ] || return 1
    printf '%s\n' "$prop_val"
}

resolve_gradle_var_in_content() {
    var_re=$(printf '%s' "$1" | sed 's/\./[.]/g')
    var_exprs=$(extract_gradle_exprs "$2" "(^|[^A-Za-z0-9_])${var_re}[ \\t]*(:[ \\t]*[A-Za-z]+[?]?[ \\t]*)?=|${var_re}[\"\\047][ \\t]*([]][ \\t]*=|,)|${var_re}[ \\t]+by[ \\t]+extra[ \\t]*[(]")
    [ -n "$var_exprs" ] || return 1
    while IFS= read -r var_expr; do
        if var_hit=$(resolve_gradle_expr "$var_expr" "$2" "$3" "$4"); then
            printf '%s\n' "$var_hit"
            return 0
        fi
    done <<EOF_EXPRS
$var_exprs
EOF_EXPRS
    return 1
}

check_gradle_var_dir() {
    for var_file in "$1/build.gradle" "$1/build.gradle.kts"; do
        if [ -f "$var_file" ]; then
            if var_found=$(resolve_gradle_var_in_content "$2" "$(strip_gradle_comments "$var_file")" "$1" "$3"); then
                printf '%s\n' "$var_found"
                return 0
            fi
        fi
    done
    return 1
}

# Statically resolve a Java version expression: literals, JavaVersion constants, version
# catalog references, local/ext variables, and gradle.properties entries.
# Prints "<major>|<source override>". Always call in a command substitution: the
# function recurses, and POSIX sh has no local variables.
resolve_gradle_expr() {
    expr=$(trim_outer_ws "$1")
    expr_content=$2
    expr_dir=$3
    expr_depth=$4
    [ "$expr_depth" -lt 5 ] || return 1
    expr_next=$((expr_depth + 1))

    case "$expr" in
        *JavaVersion.VERSION_[0-9]*)
            expr_major=$(normalize_gradle_value "$expr")
            [ -n "$expr_major" ] || return 1
            printf '%s|\n' "$expr_major"
            return 0
            ;;
    esac

    expr=$(printf '%s' "$expr" | sed \
        -e 's/^JavaVersion\.toVersion[[:space:]]*(\(.*\))[^)]*$/\1/' \
        -e 's/^JavaLanguageVersion\.of[[:space:]]*(\(.*\))[^)]*$/\1/' \
        -e 's/^Integer\.parseInt[[:space:]]*(\(.*\))[^)]*$/\1/' \
        -e 's/^Integer\.valueOf[[:space:]]*(\(.*\))[^)]*$/\1/' \
        -e 's/^[[:space:]]*//')

    expr_aliases=$(extract_catalog_aliases_from_gradle "$expr")
    if [ -n "$expr_aliases" ]; then
        expr_toml=$(find_libs_versions_toml "$expr_dir") || return 1
        for expr_alias in $expr_aliases; do
            expr_entry=$(lookup_toml_version "$expr_toml" "$expr_alias")
            expr_major=$(normalize_major "${expr_entry#*|}")
            if [ -n "$expr_major" ]; then
                printf '%s|gradle/libs.versions.toml:versions.%s\n' "$expr_major" "${expr_entry%%|*}"
                return 0
            fi
        done
        return 1
    fi

    case "${expr#[\"\']}" in
        [0-9]*)
            printf '%s|\n' "$(normalize_major "$expr")"
            return 0
            ;;
    esac

    # "$name" / "${name}", then accessor("name") / accessor["name"], then a bare identifier
    expr_name=$(printf '%s\n' "$expr" | sed -n 's/^"\${\{0,1\}\([A-Za-z_][A-Za-z0-9_.]*\).*/\1/p')
    if [ -z "$expr_name" ]; then
        expr_name=$(printf '%s\n' "$expr" | sed -n 's/^(*[A-Za-z_.]*[[:space:]]*[([][[:space:]]*["'\'']\([A-Za-z0-9_.-][A-Za-z0-9_.-]*\)["'\''].*/\1/p')
    fi
    if [ -z "$expr_name" ]; then
        expr_name=$(printf '%s\n' "$expr" | sed -n 's/^(*\([A-Za-z_][A-Za-z0-9_.]*\).*/\1/p')
        for expr_prefix in rootProject. project. ext. extra.; do
            expr_name=${expr_name#"$expr_prefix"}
        done
        for expr_suffix in .get .toInt .toInteger .toString .asInt; do
            expr_name=${expr_name%"$expr_suffix"}
        done
    fi
    [ -n "$expr_name" ] || return 1

    if resolve_gradle_var_in_content "$expr_name" "$expr_content" "$expr_dir" "$expr_next"; then
        return 0
    fi
    if expr_prop=$(walk_up "$expr_dir" check_gradle_property_dir "$expr_name"); then
        expr_major=$(normalize_major "$expr_prop")
        if [ -n "$expr_major" ]; then
            printf '%s|\n' "$expr_major"
            return 0
        fi
    fi
    if ! at_walk_boundary "$expr_dir"; then
        if walk_up "$(dirname -- "$expr_dir")" check_gradle_var_dir "$expr_name" "$expr_next"; then
            return 0
        fi
    fi
    case "$expr" in
        *'?:'*)
            resolve_gradle_expr "${expr#*\?:}" "$expr_content" "$expr_dir" "$expr_next"
            return $?
            ;;
    esac
    return 1
}

emit_gradle_setting() {
    setting_exprs=$(extract_gradle_exprs "$clean_content" "$1" 'compile[A-Z][A-Za-z0-9]*Java[^A-Za-z0-9]|launcherFor[^A-Za-z0-9]')
    [ -n "$setting_exprs" ] || return 1
    while IFS= read -r setting_expr; do
        if setting_hit=$(resolve_gradle_expr "$setting_expr" "$clean_content" "$(dirname -- "$gradle_file")" 0); then
            setting_label=${setting_hit#*|}
            if emit_if_valid "${setting_hit%%|*}" "${setting_label:-$gradle_name:$2}" "$preview"; then
                return 0
            fi
        fi
    done <<EOF_EXPRS
$setting_exprs
EOF_EXPRS
    return 1
}

# The lowest effective level wins in Gradle: options.release overrides
# source/targetCompatibility, which override the toolchain's language version.
detect_gradle_file() {
    gradle_file=$1
    gradle_name=$2
    preview=${3:-false}
    clean_content=$(strip_gradle_comments "$gradle_file")
    if [ "$preview" != "true" ]; then
        preview=$(detect_gradle_preview "$clean_content")
    fi

    assign='([ \t]*(=|[.]set[ \t]*[(]|[(])|[ \t]+)'
    emit_gradle_setting "ptions([(][)])?([.]|([.]apply)?[ \\t\\n]*[{][ \\t\\n]*)(release|getRelease[(][)])$assign" options.release && return 0
    emit_gradle_setting "[sS]ourceCompatibility$assign" sourceCompatibility && return 0
    emit_gradle_setting "[tT]argetCompatibility$assign" targetCompatibility && return 0
    emit_gradle_setting 'JavaLanguageVersion[.]of[ \t]*[(]' JavaLanguageVersion.of && return 0
    emit_gradle_setting 'jvmToolchain[ \t]*[(]' jvmToolchain && return 0
    emit_gradle_setting '(languageVersion|getLanguageVersion[(][)])[ \t]*(=|[.]set[ \t]*[(])' languageVersion && return 0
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

check_gradle_ancestor_preview_dir() {
    [ -f "$1/settings.gradle" ] || [ -f "$1/settings.gradle.kts" ] || return 1
    for shared_file in "$1/build.gradle" "$1/build.gradle.kts"; do
        if [ -f "$shared_file" ]; then
            shared_blocks=$(extract_gradle_exprs "$(strip_gradle_comments "$shared_file")" '(subprojects|allprojects)[)]?[ \t]*([.]configureEach|[.]forEach)?[ \t]*[{]')
            [ "$(detect_gradle_preview "$shared_blocks")" = "true" ] && return 0
        fi
    done
    return 1
}

# Precompiled convention plugins are matched by file name only, so a generic id such
# as "java" cannot pull preview mode in from an unrelated convention.
check_gradle_convention_preview_dir() {
    for conv_root in "$1/buildSrc/src" "$1/build-logic"; do
        [ -d "$conv_root" ] || continue
        for conv_id in $2; do
            conv_files=$(find "$conv_root" -type f \( -name "$conv_id.gradle" -o -name "$conv_id.gradle.kts" \) \
                ! -path '*/build/*' ! -path '*/.gradle/*' 2>/dev/null)
            [ -n "$conv_files" ] || continue
            while IFS= read -r conv_file; do
                [ "$(detect_gradle_preview "$(strip_gradle_comments "$conv_file")")" = "true" ] && return 0
            done <<EOF_FILES
$conv_files
EOF_FILES
        done
    done
    return 1
}

detect_gradle_module_preview() {
    if [ "$(detect_gradle_preview "$(strip_gradle_comments "$2")")" = "true" ] ||
        walk_up "$1" check_gradle_convention_preview_dir "$(extract_applied_plugin_ids "$2")"; then
        printf 'true'
    elif ! at_walk_boundary "$1" && walk_up "$(dirname -- "$1")" check_gradle_ancestor_preview_dir; then
        printf 'true'
    else
        printf 'false'
    fi
}

detect_gradle_module() {
    mod_dir=$1
    gradle_file=$2
    gradle_name=$3

    mod_preview=$(detect_gradle_module_preview "$mod_dir" "$gradle_file")
    module_preview=$mod_preview

    if detect_gradle_file "$gradle_file" "$gradle_name" "$mod_preview"; then
        return 0
    fi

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
    # Older GraalVM ids carry both versions: graalvm-ce-java17-22.3.0, 22.3.r17-grl
    graal_java=$(printf '%s\n' "$tv" | sed -n \
        -e 's/^.*java\([0-9][0-9]*\)-.*$/\1/p' \
        -e 's/^[0-9.]*\.r\([0-9][0-9]*\)-.*$/\1/p' | head -n 1)
    if [ -n "$graal_java" ]; then
        printf '%s' "$graal_java"
        return 0
    fi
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
        build_file=pom.xml
        if detect_maven "$module_dir/pom.xml"; then
            return 0
        fi
        return 2
    fi

    for gradle_name in build.gradle build.gradle.kts; do
        if [ -f "$d/$gradle_name" ]; then
            module_dir=$d
            build_file=$gradle_name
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
if [ -n "$build_file" ]; then
    result_warning="no Java version could be resolved from $build_file; the local runtime may not match the build target, so inspect the build configuration manually"
fi
if detect_java_runtime; then
    exit 0
fi

printf 'Error: could not detect Java version in %s\n' "$(sanitize_cli_value "$start_dir")" >&2
exit 1
