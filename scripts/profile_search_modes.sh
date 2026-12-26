#!/usr/bin/env bash

profile_modes_valid() {
    local modes="$1" mode seen='|'
    local -a requested=()
    read -r -a requested <<< "$modes"
    ((${#requested[@]} > 0)) || return 1
    for mode in "${requested[@]}"; do
        case "$mode" in
            fixed|regex|context|pcre2|traversal) ;;
            *) return 1 ;;
        esac
        [[ "$seen" != *"|$mode|"* ]] || return 1
        seen+="$mode|"
    done
}

profile_mode_selected() {
    local modes="$1" wanted="$2" mode
    local -a requested=()
    read -r -a requested <<< "$modes"
    for mode in "${requested[@]}"; do
        [[ "$mode" == "$wanted" ]] && return 0
    done
    return 1
}

profile_prepare_pcre2_source() {
    local input="$1" output="$2"
    sed 's/^const PCRE2_HELPER = false;$/const PCRE2_HELPER = true;/' "$input" > "$output"
    rg -q '^const PCRE2_HELPER = true;$' "$output"
}
