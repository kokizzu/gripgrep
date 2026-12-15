#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
action="${1:-}"
plan="${2:-}"

if [[ -z "$plan" ]]; then
    printf 'Usage: make plan-source-prune PLAN=/tmp/private-plan\n' >&2
    printf '       make apply-source-prune PLAN=/tmp/private-plan\n' >&2
    exit 2
fi

is_rust_path() {
    case "$1" in
        .cargo/*|.github/*|benchsuite/*|ci/*|crates/*|fuzz/*|pkg/*|tests/*|scripts/copy-examples|\
        .ignore|.nvim.lua|AI_POLICY.md|CHANGELOG.md|CONTRIBUTING.md|Cargo.lock|Cargo.toml|FAQ.md|GUIDE.md|\
        HomebrewFormula|RELEASE-CHECKLIST.md|build.rs|cliff.toml|rustfmt.toml)
            return 0
            ;;
        *) return 1 ;;
    esac
}

case "$action" in
    plan)
        if [[ -e "$plan" ]]; then
            printf 'Refusing to overwrite existing plan: %s\n' "$plan" >&2
            exit 1
        fi
        mkdir -p "$(dirname "$plan")"
        : > "$plan"
        while IFS= read -r -d '' path; do
            if is_rust_path "$path"; then printf '%s\0' "$path" >> "$plan"; fi
        done < <(git ls-files -z)
        if [[ ! -s "$plan" ]]; then
            rm -f -- "$plan"
            printf 'No tracked upstream ripgrep files matched the removal plan.\n' >&2
            exit 1
        fi
        printf 'Exact tracked files selected for removal (%s):\n' "$plan"
        while IFS= read -r -d '' path; do printf '  %s\n' "$path"; done < "$plan"
        ;;
    apply)
        if [[ ! -f "$plan" || -L "$plan" ]]; then
            printf 'Refusing to apply missing or non-regular plan: %s\n' "$plan" >&2
            exit 1
        fi
        while IFS= read -r -d '' path; do
            if ! is_rust_path "$path"; then
                printf 'Plan contains a path outside the reviewed Rust-source selection: %s\n' "$path" >&2
                exit 1
            fi
        done < "$plan"
        if [[ -n "$(git status --porcelain --untracked-files=all -- .cargo .github benchsuite ci crates fuzz pkg tests scripts/copy-examples AI_POLICY.md CHANGELOG.md CONTRIBUTING.md Cargo.lock Cargo.toml FAQ.md GUIDE.md HomebrewFormula RELEASE-CHECKLIST.md build.rs cliff.toml rustfmt.toml .ignore .nvim.lua)" ]]; then
            printf 'Refusing to delete paths with staged, modified, or untracked work. Inspect git status first.\n' >&2
            git status --short --untracked-files=all -- .cargo .github benchsuite ci crates fuzz pkg tests scripts/copy-examples AI_POLICY.md CHANGELOG.md CONTRIBUTING.md Cargo.lock Cargo.toml FAQ.md GUIDE.md HomebrewFormula RELEASE-CHECKLIST.md build.rs cliff.toml rustfmt.toml .ignore .nvim.lua
            exit 1
        fi
        git --literal-pathspecs rm --pathspec-from-file="$plan" --pathspec-file-nul
        rm -f -- "$plan"
        printf 'Removed the exact reviewed upstream ripgrep source selection.\n'
        ;;
    clean)
        scratch="$plan"
        case "$scratch" in /tmp/gripgrep-prune.*) ;; *) printf 'Refusing unexpected task scratch path: %s\n' "$scratch" >&2; exit 1 ;; esac
        if [[ ! -d "$scratch" || -L "$scratch" ]]; then
            printf 'Task scratch directory is already absent or is not a directory: %s\n' "$scratch"
            exit 0
        fi
        for path in "$scratch"/*; do
            [[ -e "$path" ]] || continue
            case "$(basename "$path")" in
                preview.txt|paths.nul) printf 'Task-owned temporary file: %s\n' "$path" ;;
                *) printf 'Refusing to remove unreviewed scratch entry: %s\n' "$path" >&2; exit 1 ;;
            esac
        done
        rm -f -- "$scratch/preview.txt" "$scratch/paths.nul"
        rmdir "$scratch"
        printf 'Removed reviewed task scratch directory: %s\n' "$scratch"
        ;;
    *)
        printf 'Usage: %s {plan|apply} /tmp/private-plan\n' "$0" >&2
        printf '       %s clean /tmp/gripgrep-prune.task-id\n' "$0" >&2
        exit 2
        ;;
esac
