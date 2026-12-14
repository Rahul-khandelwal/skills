#!/bin/sh

init_test_env() {
    PASS_COUNT=0
    FAIL_COUNT=0
    TMP_ROOT=$(mktemp -d)
    trap 'rm -rf "$TMP_ROOT"' EXIT
}

pass() {
    PASS_COUNT=$((PASS_COUNT + 1))
    printf 'PASS: %s\n' "$1"
}

fail() {
    FAIL_COUNT=$((FAIL_COUNT + 1))
    printf 'FAIL: %s\n' "$1" >&2
}

get_kv() {
    key=$1
    output=$2
    printf '%s\n' "$output" | awk -F= -v k="$key" '$1 == k { sub(/^[^=]*=/, ""); print; exit }'
}

extract_markdown_links() {
    awk '
        {
            line = $0
            while (match(line, /\]\([^)]+\)/)) {
                target = substr(line, RSTART + 2, RLENGTH - 3)
                print target
                line = substr(line, RSTART + RLENGTH)
            }
        }
    ' "$1"
}

check_relative_links_in_file() {
    md_file=$1
    base_dir=$(dirname -- "$md_file")
    links=$(extract_markdown_links "$md_file")

    for link in $links; do
        case "$link" in
            http://*|https://*|mailto:*|\#*)
                continue
                ;;
        esac
        clean_link=${link%%#*}
        if [ ! -e "$base_dir/$clean_link" ]; then
            printf '%s\n' "$clean_link"
            return 1
        fi
    done
    return 0
}

validate_skill_frontmatter() {
    skill_file=$1
    expected_name=$2

    first_line=$(sed -n '1p' "$skill_file")
    if [ "$first_line" != "---" ]; then
        printf 'missing opening --- frontmatter delimiter\n'
        return 1
    fi

    closing_line=$(awk 'NR > 1 && $0 == "---" { print NR; exit }' "$skill_file")
    if [ -z "$closing_line" ]; then
        printf 'missing closing --- frontmatter delimiter\n'
        return 1
    fi

    frontmatter=$(sed -n "2,$((closing_line - 1))p" "$skill_file")
    name_val=$(printf '%s\n' "$frontmatter" | sed -n 's/^name:[[:space:]]*//p' | head -n 1)
    desc_val=$(printf '%s\n' "$frontmatter" | sed -n 's/^description:[[:space:]]*//p' | head -n 1)

    if [ "$name_val" != "$expected_name" ]; then
        printf "expected frontmatter name: %s, got '%s'\n" "$expected_name" "$name_val"
        return 1
    fi

    if [ -z "$desc_val" ]; then
        printf 'missing non-empty frontmatter description\n'
        return 1
    fi

    return 0
}
