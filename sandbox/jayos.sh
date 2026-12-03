# shellcheck shell=bash
#
# Which JayOS checkout the sandbox works on, by one rule wherever one is
# needed: sandbox.sh, packages.sh, gate.sh and tests/test-sandbox.sh each
# source this file rather than each looking in a place of its own, so they
# cannot find two different checkouts.
#
#   1. JAYOS_TREE, where it is set. One that is not a checkout is refused,
#      not passed over for the next rule: set, it says which checkout is
#      meant, and another taken in its place would be worked on with nothing
#      said.
#   2. The top of the git checkout the command is run from, where that is a
#      JayOS checkout: run from a worktree, the sandbox works on that one.
#   3. jayos beside this repository, the layout a clone of both makes.
#   4. None, and a sentence that says how to name one.
#
# A JayOS checkout is a directory that holds install.sh and bootstrap.sh, the
# two installers, which every checkout has and nothing else here does.

jayos_is() { [[ -f "$1/install.sh" && -f "$1/bootstrap.sh" ]]; }

# jayos_find: JAYOS set to the checkout and 0, or JAYOS empty, JAYOS_WHY
# saying why there is none, and 1. Globals, so that a caller can look once
# and refuse later, in the verbs that need a checkout alone.
jayos_find() {
    local top beside
    # This file is sandbox/jayos.sh, so the repository's parent is three
    # names up from it.
    beside="$(dirname "$(dirname "$(dirname "$(realpath "${BASH_SOURCE[0]}")")")")/jayos"
    JAYOS="" JAYOS_WHY=""
    if [[ -n "${JAYOS_TREE:-}" ]]; then
        if jayos_is "$JAYOS_TREE"; then
            JAYOS=$(realpath -- "$JAYOS_TREE")
            return 0
        fi
        JAYOS_WHY="JAYOS_TREE is $JAYOS_TREE, which holds no install.sh and bootstrap.sh, so it is not a JayOS checkout"
        return 1
    fi
    if top=$(git rev-parse --show-toplevel 2>/dev/null) && jayos_is "$top"; then
        JAYOS=$(realpath -- "$top")
        return 0
    fi
    if jayos_is "$beside"; then
        JAYOS=$(realpath -- "$beside")
        return 0
    fi
    JAYOS_WHY="no JayOS checkout: set JAYOS_TREE to one, run this from inside one, or clone one at $beside"
    return 1
}

# jayos_tree: the checkout on stdout, or why there is none on stderr and 1,
# for a caller that wants the path alone.
jayos_tree() {
    jayos_find || { printf 'sandbox: %s\n' "$JAYOS_WHY" >&2; return 1; }
    printf '%s\n' "$JAYOS"
}
