#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

find_goose() {
    local candidate
    local -a candidates=()
    if [[ -n "${GOOSE_BIN:-}" ]]; then
        candidates=("$GOOSE_BIN")
    else
        candidates=(
            /tmp/multifx-goose-v2026.5/goose-v2026.5-linux-x64/goose
            /tmp/kokizzu-goose-v2026.4/goose-v2026.4-linux-x64/goose
        )
        if [[ -n "${PATH:-}" ]]; then
            local directory
            IFS=: read -r -a PATH_DIRS <<< "$PATH"
            for directory in "${PATH_DIRS[@]}"; do candidates+=("$directory/goose"); done
        fi
    fi

    for candidate in "${candidates[@]}"; do
        if [[ -x "$candidate" ]] && "$candidate" version 2>/dev/null | rg -q '^goose v'; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    printf 'Goose language compiler not found. Set GOOSE_BIN to its executable path.\n' >&2
    return 127
}

artifacts_current() {
    local output="$1"
    local artifact source
    local -a artifacts=("$output" "${output}-pcre2" "${output}-pcre2-unversioned")
    for artifact in "${artifacts[@]}"; do
        [[ -x "$artifact" ]] || return 1
    done
    for source in "$ROOT"/src/*.goose "$ROOT"/src/*.build "$ROOT"/src/*.c \
        "$ROOT/scripts/gripgrep.sh" "$ROOT/scripts/gcc-32.sh" \
        "$ROOT/scripts/gcc-context-count.sh" "$ROOT/scripts/gcc-context-count-32.sh"; do
        for artifact in "${artifacts[@]}"; do
            [[ "$source" -nt "$artifact" ]] && return 1
        done
    done
    return 0
}

main_artifact_current() {
    local output="$1" source
    [[ -x "$output" ]] || return 1
    for source in "$ROOT"/src/*.goose "$ROOT"/src/*.build "$ROOT"/src/*.c \
        "$ROOT/scripts/gripgrep.sh" "$ROOT/scripts/gcc-32.sh" \
        "$ROOT/scripts/gcc-context-count.sh" "$ROOT/scripts/gcc-context-count-32.sh"; do
        [[ "$source" -nt "$output" ]] && return 1
    done
    return 0
}

prepare_variant() {
    local task_tmp="$1" name="$2" helper="$3" target64="$4" soname="$5"
    local source namepart
    local source_dir="$task_tmp/$name/src"
    mkdir -p "$source_dir"
    for source in "$ROOT"/src/*.goose; do
        namepart=$(basename "$source")
        case "$namepart" in
            gripgrep.goose|pcre2.goose) ;;
            *) ln -s "$source" "$source_dir/$namepart" ;;
        esac
    done
    cp -- "$ROOT/src/gripgrep.goose" "$source_dir/gripgrep.goose"
    cp -- "$ROOT/src/pcre2.goose" "$source_dir/pcre2.goose"
    sed -i \
        -e "s/^const PCRE2_HELPER = false;$/const PCRE2_HELPER = $helper;/" \
        -e "s/^const PCRE2_TARGET_64 = true;$/const PCRE2_TARGET_64 = $target64;/" \
        "$source_dir/pcre2.goose"
    if [[ "$soname" == unversioned ]]; then
        sed -i 's/libpcre2-8\.so\.0/libpcre2-8.so/g' "$source_dir/pcre2.goose"
    fi
    printf '%s\n' "$source_dir/gripgrep.goose"
}

compile_variant() {
    local compiler="$1" source="$2" output="$3" target64="$4" stack_reserve="$5"
    local real_cc="${GOOSE_CC:-/usr/bin/cc}"
    mkdir -p "$(dirname "$output")"
    if [[ "$target64" == false ]]; then
        chmod 755 "$ROOT/scripts/gcc-context-count.sh" "$ROOT/scripts/gcc-context-count-32.sh"
        GOOSE_CC="$ROOT/scripts/gcc-context-count-32.sh" \
            "$compiler" build "$source" -o "$output" --stack-reserve "$stack_reserve"
    else
        chmod 755 "$ROOT/scripts/gcc-context-count.sh"
        GRIPGREP_REAL_CC="$real_cc" GOOSE_CC="$ROOT/scripts/gcc-context-count.sh" \
            "$compiler" build "$source" -o "$output"
    fi
}

build_artifacts() (
    set -euo pipefail
    local output="$1" target64="$2" stack_reserve="${3:-32M}"
    if artifacts_current "$output"; then
        printf 'Build outputs are current: %s (+ PCRE2 helpers)\n' "$output"
        exit 0
    fi

    local compiler task_tmp base_source versioned_source unversioned_source
    local output_dir
    compiler=$(find_goose)
    output_dir=$(dirname "$output")
    mkdir -p "$output_dir"
    task_tmp=$(mktemp -d "$output_dir/.pcre2-build.XXXXXX")
    trap 'rm -rf -- "$task_tmp"' EXIT

    base_source=$(prepare_variant "$task_tmp" base false "$target64" versioned)
    versioned_source=$(prepare_variant "$task_tmp" versioned true "$target64" versioned)
    unversioned_source=$(prepare_variant "$task_tmp" unversioned true "$target64" unversioned)

    compile_variant "$compiler" "$base_source" "$task_tmp/gg" "$target64" "$stack_reserve"
    compile_variant "$compiler" "$versioned_source" "$task_tmp/gg-pcre2" "$target64" "$stack_reserve"
    compile_variant "$compiler" "$unversioned_source" "$task_tmp/gg-pcre2-unversioned" "$target64" "$stack_reserve"

    mv -- "$task_tmp/gg" "$output"
    mv -- "$task_tmp/gg-pcre2" "${output}-pcre2"
    mv -- "$task_tmp/gg-pcre2-unversioned" "${output}-pcre2-unversioned"
    printf 'Built %s and its Goose PCRE2 helpers\n' "$output"
)

build_binary() {
    build_artifacts "$1" true
}

build_main_binary() (
    set -euo pipefail
    local output="$1" compiler task_tmp source
    if main_artifact_current "$output"; then
        printf 'Main build output is current: %s\n' "$output"
        exit 0
    fi

    compiler=$(find_goose)
    mkdir -p "$(dirname "$output")"
    task_tmp=$(mktemp -d "$(dirname "$output")/.main-build.XXXXXX")
    trap 'rm -rf -- "$task_tmp"' EXIT
    source=$(prepare_variant "$task_tmp" main false true versioned)
    compile_variant "$compiler" "$source" "$task_tmp/gg" true 32M
    mv -- "$task_tmp/gg" "$output"
    printf 'Built main binary %s (without PCRE2 helpers)\n' "$output"
)

case "${1:-}" in
    version)
        compiler=$(find_goose)
        exec "$compiler" version
        ;;
    help)
        compiler=$(find_goose)
        exec "$compiler" --help
        ;;
    goose)
        shift
        compiler=$(find_goose)
        exec "$compiler" "$@"
        ;;
    build)
        output="${2:-build/gg}"
        [[ -n "$output" ]] || output=build/gg
        [[ "$output" = /* ]] || output="$ROOT/$output"
        build_binary "$output"
        printf 'Built %s\n' "$output"
        ;;
    build-main)
        output="${2:-build/gg}"
        [[ -n "$output" ]] || output=build/gg
        [[ "$output" = /* ]] || output="$ROOT/$output"
        build_main_binary "$output"
        ;;
    build-32)
        output="${2:-build/gg-i686}"
        stack_reserve="${GOOSE_STACK_RESERVE_32:-32M}"
        [[ -n "$output" ]] || output=build/gg-i686
        [[ "$output" = /* ]] || output="$ROOT/$output"
        build_artifacts "$output" false "$stack_reserve"
        ;;
    run)
        shift
        if [[ "$#" -eq 0 ]]; then
            printf 'Usage: make run ARGS="PATTERN [PATH ...]"\n' >&2
            exit 2
        fi
        task_tmp=$(mktemp -d "${TMPDIR:-/tmp}/gripgrep-run.XXXXXX")
        trap 'rm -rf -- "$task_tmp"' EXIT
        build_artifacts "$task_tmp/gg" true
        "$task_tmp/gg" "$@"
        ;;
    clean)
        for output in "$ROOT/build/gg" "$ROOT/build/gg-pcre2" "$ROOT/build/gg-pcre2-unversioned" "$ROOT/build/gg-i686" "$ROOT/build/gg-i686-pcre2" "$ROOT/build/gg-i686-pcre2-unversioned"; do
            if [[ -e "$output" ]]; then
                printf 'Removing generated build output: %s\n' "$output"
                rm -f -- "$output"
            fi
        done
        ;;
    *)
        printf 'usage: %s {version|help|goose|build|run|clean}\n' "$0" >&2
        exit 2
        ;;
esac
