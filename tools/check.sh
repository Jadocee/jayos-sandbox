#!/usr/bin/env bash
#
# Everything this repository checks, in one run.
#
#   tools/check.sh
#
# Exit 0: everything that ran passed; the cases a step ran past without
# exercising -- its counted skips, `  skip ...` lines -- are named in the
# summary, and the last line says how many. 1: something failed. 2: nothing
# failed but a whole step could not run -- no JayOS checkout for the suite to
# read, no python3 -- which is a different answer from "clean" and is
# reported as one. A check that examined nothing must not be counted as a
# check that found nothing, and a run that skipped a case must not end on the
# line a full run prints.
#
# The same three statuses as JayOS's suites, and the shape of the package
# repositories' tools/check.sh.
#
# What runs: every shell script's syntax, ShellCheck's verdict where
# ShellCheck is installed, and every tests/test-*.sh. The suite reads a JayOS
# checkout, found by sandbox/jayos.sh's rule (README.md), and runs no Podman,
# QEMU or compositor: stand-ins take their place. It is run from wherever
# this script was, so a JayOS checkout it was run inside is the one it reads,
# as sandbox.sh would.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

FAILED=()
SKIPPED=()
PARTIAL=()

# Each step's output, kept for the skip count below while it streams.
LOG=$(mktemp "${TMPDIR:-/tmp}/jayos-sandbox-check.XXXXXX") || {
    echo "could not make a scratch file; nothing was examined"
    exit 2
}
trap 'rm -f "$LOG"' EXIT

step() { printf '\n\033[1m%s\033[0m\n' "$1"; }

# run <name> <command...>: 0 passes, 2 is "could not run", anything else fails.
#
# A 0 is not the whole answer: a suite that runs past a case the machine
# cannot ask says so with a counted `  skip ...` line while exiting 0, since
# a machine without podman-compose is not a machine with findings. Looking at
# the status alone, this would end on "ok, nothing to fix", byte for byte
# what a run that asked everything prints. So the skips of a step that passed
# are collected and named in the summary, and the status is left alone. The
# skips of a step that failed or could not run are not: FAILED and "not
# exercised" already say more.
run() {
    local name="$1" status line
    shift
    "$@" | tee "$LOG"
    status=${PIPESTATUS[0]}
    case $status in
        0)  while IFS= read -r line; do
                PARTIAL+=("$name: ${line#  skip }")
            done < <(grep -E '^  skip ' "$LOG")
            ;;
        2) SKIPPED+=("$name") ;;
        *) FAILED+=("$name") ;;
    esac
}

# The shell scripts git knows of, tracked or not yet added, or every one in
# the tree outside a git checkout, where `git ls-files` lists nothing and a
# step over nothing would report clean having examined nothing. Untracked as
# well as tracked, minus what .gitignore names: tracked alone would pass a
# new script with a syntax error until it was added. The stand-ins under
# sandbox/standins/ are scripts with no .sh name, since each takes the name
# of the program it stands in for. A tracked file deleted from the work tree
# is listed too, and is skipped below rather than reported.
scripts() {
    # "true", not merely exit 0: inside a .git directory it exits 0 and
    # prints "false", and ls-files there lists nothing.
    if [[ "$(git -C "$ROOT" rev-parse --is-inside-work-tree 2>/dev/null)" == true ]]; then
        git -C "$ROOT" ls-files --cached --others --exclude-standard -- '*.sh' 'sandbox/standins/*' \
            | sed "s|^|$ROOT/|"
    else
        find "$ROOT" -name .git -prune -o -type f \( -name '*.sh' -o -path "$ROOT/sandbox/standins/*" \) -print
    fi
}

step "shell syntax"
syntax() {
    local f bad=0 n=0
    while IFS= read -r f; do
        [[ -f "$f" ]] || continue
        n=$((n + 1))
        bash -n "$f" || { echo "  syntax error in ${f#"$ROOT"/}"; bad=1; }
    done < <(scripts)
    if (( n == 0 )); then
        echo "  no scripts found; this step examined nothing"
        return 2
    fi
    echo "  $n files parse"
    return "$bad"
}
run "shell syntax" syntax

# ShellCheck at its error severity: the scripts came here without having been
# through it, so its warnings and style notes are findings nobody has weighed
# yet, while an error is a defect whatever else stands. Each script is read
# from its own directory, as its `source=` directives are written.
step "ShellCheck"
lint() {
    if ! command -v shellcheck >/dev/null 2>&1; then
        echo "  skip ShellCheck not exercised: shellcheck is not installed (pacman -S shellcheck)"
        return 0
    fi
    local files=() f
    while IFS= read -r f; do
        [[ -f "$f" ]] && files+=("$f")
    done < <(scripts)
    if (( ${#files[@]} == 0 )); then
        echo "  no scripts found; this step examined nothing"
        return 2
    fi
    shellcheck -x -P SCRIPTDIR -S error "${files[@]}" || return 1
    echo "  ${#files[@]} files, nothing at error severity"
}
run "ShellCheck" lint

# nullglob, so a tree with no suites runs none rather than one named by the
# unexpanded pattern, and the count says so: no suites is "examined
# nothing", not "nothing failed".
shopt -s nullglob
suites=("$ROOT"/tests/test-*.sh)
shopt -u nullglob
if (( ${#suites[@]} == 0 )); then
    echo "  no suites under tests/; nothing was examined there"
    SKIPPED+=("tests")
fi
for suite in ${suites[@]+"${suites[@]}"}; do
    step "${suite#"$ROOT"/}"
    run "${suite#"$ROOT"/}" bash "$suite"
done

echo
if (( ${#FAILED[@]} )); then
    printf 'FAILED: %s\n' "${FAILED[@]}"
fi
if (( ${#SKIPPED[@]} )); then
    printf 'not exercised: %s\n' "${SKIPPED[@]}"
fi
if (( ${#PARTIAL[@]} )); then
    echo "ran, but not every case:"
    printf '  %s\n' "${PARTIAL[@]}"
fi
if (( ${#FAILED[@]} )); then
    exit 1
elif (( ${#SKIPPED[@]} )); then
    exit 2
fi
if (( ${#PARTIAL[@]} )); then
    echo "ok, nothing to fix; ${#PARTIAL[@]} case(s) not exercised, listed above"
else
    echo "ok, nothing to fix"
fi
