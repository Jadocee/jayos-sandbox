#!/usr/bin/env bash
#
# CI's gate in the sandbox, as .github/workflows/ci.yml's gate job runs it, for
# a commit of the mounted tree: sandbox.sh gate [ref] runs this as root
# inside the container, from the copy of sandbox/ it delivers there.
#
#   1. /src at <ref> cloned into /work/jayos, or fetched into the clone there,
#      checked out clean but for the two build directories.
#   2. `ci`'s home emptied but for its build caches, as CI restores only those.
#   3. tools/ci/arch-setup.sh's person, what the commit's two lockfiles name
#      fetched through the proxy into the caches step 2 keeps, then record
#      apply, check and jayos-check, each with no terminal, as the job's
#      steps are.
#   4. tools/ci-gate.sh compare against that commit's own
#      tools/ci/gate-baseline.txt, and the lines baseline would write, for a
#      change that moves one to record them from.
#   5. The differences sorted: the lines that are only ever the box's own,
#      which stay CI's, and the rest, which are the change's.
#
#   sandbox/gate.sh --sort <baseline> <log>...
#      step 5 alone, anywhere and as anyone, over logs a gate left: the
#      comparison a person made by hand with tools/ci-gate.sh compare, the
#      JayOS checkout's, found by sandbox/jayos.sh's rule.
#
# The user is the image's (sandbox/Containerfile), not made here: no
# script makes an account (jayos-check notifycheck), and ci.yml makes CI's in
# a step of its own. Exit 0 for the same lines, or lines that differ only
# where the box does, 1 for a line the box does not explain, and 2 when
# nothing was compared or the run could not start.
#
# Run it in the foreground, or with setsid in the background, never under
# nohup: nohup's ignored SIGHUP is inherited by everything the gate starts,
# and tools/test-pad-setup.sh's case that sends one hung the run that way
# (docs/REVIEW.md, *Six suites round 20 broke*).
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=jayos.sh
source "$HERE/jayos.sh"

# ── the box's own lines ──────────────────────────────────────────────────────
#
# The box is not CI's container, and the gate there always differs from the
# baseline in lines that are the box's and stay CI's. Each run's
# differences used to be read by hand against a list of them, and a line a
# change moved hid among them. These are that list, each with its reason:
#
#   - The optional programs install.sh finds missing: the image carries some
#     that CI's container does not, wtype first (the package list's HARNESS
#     and this repository's BOX_ONLY, which sandbox/packages.sh's box_harness
#     names). A pair, one line gone and one new, is the box's when every
#     name only CI's line has is one install.d/10-files.sh maps to a package
#     box_harness names, and the box's line has no name CI's lacks.
#   - The packages install.sh would install, and the checks that could not
#     run: counts that move with the image's packages and the host's user
#     namespaces. A pair whose lines differ in the count alone is the box's,
#     "ok nothing to fix" counting as none could not run, and --apply's
#     "ok everything checks out" the same, since the box that answers
#     apply's one skip printed it.
#     A change that moves one of these counts is not told apart by this, so
#     the pair's two numbers are printed beside it.
#   - Skips that name a user or mount namespace, setpriv or a cgroup: CI's
#     container gives its suites no namespace, and the box has no setpriv and
#     no cgroup it may write. Either way round.
#   - "not root, so no file can be another uid's": the cases inside a block
#     that the box runs in a user namespace and CI skips whole.
#   - "the check ran, but N case(s) in it did not": a check's own tally of
#     its skipped cases, which the lines above move.
#   - A skip CI prints for want of a program the image installs for the
#     suites, gone in the box: HARNESS_ANSWERS in sandbox/packages.sh
#     names, beside each package, the skips it answers. Where the skip was a
#     whole check's, "<subject> not exercised:", the check's ok the box prints
#     in its place is the box's too, where it begins with that subject: the
#     Firefox check's, the first a package runs whole.
#   - A line CI prints that a package the image installs turns into another:
#     HARNESS_MOVES in the same file names the two, and only the pair is the
#     box's. Firefox's policy step, which waits for a Firefox in CI and
#     defers its root write in the box, is the first.
#   - A root install put off, "installing <packages> needs root, ...", that
#     names fewer packages in the box: the terminal's tools, four of which
#     the image installs. A pair, one line gone and one new, is the box's
#     when the box's names are CI's, in CI's order, less some that
#     box_harness names, and the rest of the two lines is the same. Read word
#     for word rather than as one pattern in HARNESS_MOVES, so a tool the
#     step gains moves both lines alike and the pair still holds, and the
#     box's line with a package CI's does not name is the change's.
#
# Everything else is the change's: a `fail`, an `ok` new or gone, any other
# skip, an exit status.

# sort_differences: tools/ci-gate.sh compare's output on stdin, and the lines
# it found new and gone, sorted, on stdout. 0 when every one is the box's
# own, 1 when one is not, and 2 when there is no JayOS checkout to read the
# harness and the optional programs from.
sort_differences() {
    local root harness optmap answers moves
    root=$(jayos_tree) || return 2
    # shellcheck source=packages.sh
    harness=$(source "$HERE/packages.sh"; box_harness) || return 2
    harness=$(paste -sd' ' <<< "$harness")
    answers=$(source "$HERE/packages.sh"; printf '%s\n' "${HARNESS_ANSWERS[@]}")
    moves=$(source "$HERE/packages.sh"; printf '%s\n' "${HARNESS_MOVES[@]}")
    optmap=$(grep -vE '^[[:space:]]*#' "$root/install.d/10-files.sh" 2>/dev/null \
        | grep -oE '\[[A-Za-z0-9_.+-]+\]=[A-Za-z0-9_.+-]+' | tr -d '[]' | paste -sd' ')
    LC_ALL=C awk -v harness="$harness" -v optmap="$optmap" -v answers="$answers" -v moves="$moves" '
        BEGIN {
            n = split(harness, h, " "); for (i = 1; i <= n; i++) inharness[h[i]] = 1
            n = split(optmap, m, " ")
            for (i = 1; i <= n; i++) { eq = index(m[i], "="); pkgof[substr(m[i], 1, eq - 1)] = substr(m[i], eq + 1) }
            n = split(answers, a, "\n")
            for (i = 1; i <= n; i++) {
                if (a[i] == "") continue
                sp = index(a[i], " "); p = substr(a[i], 1, sp - 1)
                if (p in inharness) { nre++; ans_pkg[nre] = p; ans_re[nre] = substr(a[i], sp + 1) }
            }
            n = split(moves, a, "\n")
            for (i = 1; i <= n; i++) {
                if (a[i] == "") continue
                sp = index(a[i], " "); p = substr(a[i], 1, sp - 1)
                rest = substr(a[i], sp + 1); ar = index(rest, " => ")
                if (!(p in inharness) || !ar) continue
                nmv++; mv_pkg[nmv] = p
                mv_gone[nmv] = substr(rest, 1, ar - 1); mv_new[nmv] = substr(rest, ar + 4)
            }
        }
        /^           \+ / { nn++; new[nn] = substr($0, 14); next }
        /^           - / { ng++; gone[ng] = substr($0, 14); next }
        function label(l) { return substr(l, 1, index(l, ":") - 1) }
        function body(l) { return substr(l, index(l, ":") + 2) }
        function skip_of(l,   t) {
            if (l !~ /^[a-z][a-z0-9-]*: skip /) return ""
            t = l; sub(/^[a-z][a-z0-9-]*: skip /, "", t); return t
        }
        # A line that is the box'"'"'s on its own, or "" where it is not. gone
        # is 1 for a line the baseline holds and the box did not print.
        function alone(l, isgone,   t, i) {
            t = skip_of(l)
            if (t == "") return ""
            if (t ~ /(user|mount) namespace/) return "a namespace, which CI'"'"'s container gives no suite"
            if (t ~ /setpriv/) return "setpriv, which the box lacks"
            if (t ~ /cgroup/) return "a cgroup, which the box may not make"
            if (t ~ /not root, so no file can be another uid'"'"'s/) return "a block the box runs in a user namespace"
            if (t ~ /^the check ran, but [0-9]+ case\(s\) in it did not:$/) return "a check'"'"'s tally of its skipped cases"
            if (isgone) for (i = 1; i <= nre; i++) if (t ~ ans_re[i]) return ans_pkg[i] ", which the image installs for the suites"
            return ""
        }
        # A count line with its count as N, for pairing, or "" for any other.
        # "ok nothing to fix" is the same line at none: a box whose image
        # carries what a check wanted runs it, and its count reaches 0.
        function count_key(l) {
            if (l ~ /^[a-z][a-z0-9-]*: note Install [0-9]+ package\(s\) from the repos /) { sub(/Install [0-9]+ /, "Install N ", l); return l }
            if (l ~ /^[a-z][a-z0-9-]*: note nothing to fix, but [0-9]+ check\(s\) could not run$/) { sub(/: note /, ": ", l); sub(/but [0-9]+ check/, "but N check", l); return l }
            if (l ~ /^[a-z][a-z0-9-]*: ok nothing to fix$/) return label(l) ": nothing to fix, but N check(s) could not run"
            # The word --apply has for none: the Result of install.d/70-finish.sh
            # says "everything checks out" where that of --check says "nothing
            # to fix", and the box that answers the one skip of apply printed it.
            if (l ~ /^[a-z][a-z0-9-]*: ok everything checks out$/) return label(l) ": nothing to fix, but N check(s) could not run"
            return ""
        }
        function count_of(l) { if (!match(l, /[0-9]+/)) return 0; return substr(l, RSTART, RLENGTH) }
        function optional(l) { return l ~ /^[a-z][a-z0-9-]*: note [0-9]+ optional missing: / }
        # A root install put off: its packages, and the words after them.
        function deferred(l) { return l ~ /^[a-z][a-z0-9-]*: note installing [^ ]+( [^ ]+)* needs root, / }
        function deferred_list(l) { sub(/^[a-z][a-z0-9-]*: note installing /, "", l); sub(/ needs root, .*$/, "", l); return l }
        function deferred_tail(l) { return substr(l, index(l, " needs root, ")) }
        # The box'"'"'s line b and CI'"'"'s c: b'"'"'s packages are c'"'"'s in c'"'"'s order,
        # less some box_harness names. Those, or "" where the pair is not the
        # box'"'"'s.
        function deferred_pair(b, c,   bw, cw, nb, nc, i, j, extra) {
            if (label(b) != label(c) || deferred_tail(b) != deferred_tail(c)) return ""
            nb = split(deferred_list(b), bw, " "); nc = split(deferred_list(c), cw, " ")
            extra = ""; j = 1
            for (i = 1; i <= nc; i++) {
                if (j <= nb && cw[i] == bw[j]) { j++; continue }
                if (!(cw[i] in inharness)) return ""
                extra = extra (extra == "" ? "" : ", ") cw[i]
            }
            return (j > nb) ? extra : ""
        }
        function names(l, set,   w, n, i) {
            split("", set); sub(/^.* optional missing: /, "", l)
            n = split(l, w, " "); for (i = 1; i <= n; i++) set[w[i]] = 1
        }
        # The box'"'"'s line b and CI'"'"'s c: the box names nothing CI does not,
        # and what only CI names is a harness package the image installs.
        function optional_pair(b, c,   bs, cs, w, cw, n, i, p, extra) {
            if (label(b) != label(c)) return ""
            names(b, bs); names(c, cs)
            for (w in bs) if (!(w in cs)) return ""
            # In the order CI'"'"'s line names them, so the reason reads the same
            # under every awk.
            sub(/^.* optional missing: /, "", c); n = split(c, cw, " ")
            extra = ""
            for (i = 1; i <= n; i++) {
                if (cw[i] in bs) continue
                p = (cw[i] in pkgof) ? pkgof[cw[i]] : cw[i]
                if (!(p in inharness)) return ""
                extra = extra (extra == "" ? "" : ", ") cw[i]
            }
            return extra
        }
        END {
            for (i = 1; i <= nn; i++) { why = alone(new[i], 0); if (why != "") { nown[i] = why } }
            for (j = 1; j <= ng; j++) { why = alone(gone[j], 1); if (why != "") { gown[j] = why } }
            for (i = 1; i <= nn; i++) {
                if (i in nown) continue
                k = count_key(new[i])
                for (j = 1; j <= ng; j++) {
                    if (j in gown) continue
                    if (k != "" && count_key(gone[j]) == k) {
                        nown[i] = gown[j] = count_of(gone[j]) " in CI, " count_of(new[i]) " in the box"
                        break
                    }
                    if (optional(new[i]) && optional(gone[j]) && (w = optional_pair(new[i], gone[j])) != "") {
                        nown[i] = gown[j] = w " installed in the box"
                        break
                    }
                    if (deferred(new[i]) && deferred(gone[j]) && (w = deferred_pair(new[i], gone[j])) != "") {
                        nown[i] = gown[j] = w " installed in the box, so not put off"
                        break
                    }
                }
            }
            # A whole check CI skips, for want of a program the image installs,
            # runs in the box and says its ok: the new ok is the box'"'"'s where it
            # begins with the subject of that skip, as "<subject> not
            # exercised:" gives it, and the skip is gone for a harness package.
            for (j = 1; j <= ng; j++) {
                if (!(j in gown) || gown[j] !~ /which the image installs for the suites$/) continue
                t = skip_of(gone[j])
                if (t !~ / not exercised:$/) continue
                sub(/ not exercised:$/, "", t)
                for (i = 1; i <= nn; i++) {
                    if (i in nown) continue
                    if (label(new[i]) == label(gone[j]) && index(new[i], label(new[i]) ": ok " t) == 1) {
                        nown[i] = gown[j] " and the check runs whole"
                        break
                    }
                }
            }
            # A line CI prints that a harness package turns into another,
            # HARNESS_MOVES: the pair only, of one label, and neither half
            # alone.
            for (k = 1; k <= nmv; k++)
                for (j = 1; j <= ng; j++) {
                    if ((j in gown) || body(gone[j]) !~ mv_gone[k]) continue
                    for (i = 1; i <= nn; i++) {
                        if ((i in nown) || label(new[i]) != label(gone[j]) || body(new[i]) !~ mv_new[k]) continue
                        nown[i] = gown[j] = mv_pkg[k] ", which the image installs for the suites, moves the line"
                        break
                    }
                }
            own = rest = 0
            for (i = 1; i <= nn; i++) if (i in nown) own++; else rest++
            for (j = 1; j <= ng; j++) if (j in gown) own++; else rest++
            print "gate: the differences, sorted"
            if (nn + ng == 0) { print "gate: no line differs from the baseline"; exit 0 }
            if (own) {
                printf "gate: %d line(s) differ only where the box differs from CI, and stay CI'"'"'s:\n", own
                for (i = 1; i <= nn; i++) if (i in nown) printf "           + %s  (%s)\n", new[i], nown[i]
                for (j = 1; j <= ng; j++) if (j in gown) printf "           - %s  (%s)\n", gone[j], gown[j]
            }
            if (rest) {
                printf "gate: %d line(s) the box does not explain, the change'"'"'s to fix or to record in tools/ci/gate-baseline.txt:\n", rest
                for (i = 1; i <= nn; i++) if (!(i in nown)) printf "           + %s\n", new[i]
                for (j = 1; j <= ng; j++) if (!(j in gown)) printf "           - %s\n", gone[j]
                exit 1
            }
            print "gate: every line that differs is the box'"'"'s own"
            exit 0
        }'
}

# compare_sorted <ci-gate.sh> <baseline> <log>...: compare's verdict and its
# lines as it prints them, then sorted. compare's 2 stays 2, nothing compared.
compare_sorted() {
    local tool="$1" out rc
    shift
    out=$(bash "$tool" compare "$@"); rc=$?
    [[ -n "$out" ]] && printf '%s\n' "$out"
    (( rc == 2 )) && return 2
    sort_differences <<< "$out"
}

# prefetch <checkout>: what the checkout's two lockfiles name, fetched as ci
# through the proxy into cargo's registry and pnpm's store, which step 2
# keeps, with pnpm's metadata, which its release-age policy reads.
#
# CI's runner reaches the registries itself, so its install.sh fetches what a
# changed lockfile names. The box reaches them only through the proxy
# sandbox.sh hands this script, and arch-setup.sh's as-person starts every
# step with `env -i`, which drops it, as it should for CI. The gate's apply
# then said "pnpm install failed" where CI's installs, and every suite that
# reads ts/node_modules skipped after it: lines the change never moved. The
# steps' own installs find everything here, and print CI's lines. Without a
# proxy nothing is fetched, and a fetch that fails is said and left to the
# steps, whose lines say what it took from them. Both are tried either way,
# and the checkout is left as it was, with no ts/node_modules it did not have.
prefetch() {
    local p="${https_proxy:-${HTTPS_PROXY:-}}" home
    [[ -n "$p" ]] || return 0
    home=$(getent passwd ci | cut -d: -f6)
    [[ -n "$home" ]] || { echo "gate: ci has no home, so nothing was fetched" >&2; return 0; }
    echo "gate: fetch, through the proxy ($(date +%T))"
    runuser -u ci -- env -i HOME="$home" USER=ci LOGNAME=ci SHELL=/bin/bash \
        PATH="$home/.local/bin:/usr/local/bin:/usr/bin" LANG=C.UTF-8 TERM=dumb \
        https_proxy="$p" HTTPS_PROXY="$p" \
        bash --norc --noprofile -c '
            cd "$1" || { echo "gate: cannot enter $1, so nothing was fetched" >&2; exit 2; }
            failed=""
            cargo fetch --locked --manifest-path rust/Cargo.toml --quiet || failed+=" cargo"
            # pnpm fetch fills the store through a virtual store it writes
            # under ts/node_modules, with the record an install leaves.
            # install.sh read that pair as an install of this lockfile and
            # ran none, and the build found no Rolldown, so a tree the fetch
            # made goes, and the steps install from the store, as the runner
            # in CI does from the registry.
            [[ -e ts/node_modules ]] && kept=1 || kept=0
            pnpm --dir ts fetch --frozen-lockfile --silent || failed+=" pnpm"
            (( kept )) || rm -rf -- ts/node_modules
            [[ -z "$failed" ]] \
                || echo "gate: could not fetch through the proxy:$failed; the steps say what that leaves out" >&2
        ' _ "$1" </dev/null
    return 0
}

[[ "${SANDBOX_GATE_LIB:-0}" == 1 ]] && return 0 2>/dev/null

if [[ "${1:-}" == --sort ]]; then
    shift
    (( $# >= 2 )) || { echo "usage: sandbox/gate.sh --sort <baseline> <log>..." >&2; exit 2; }
    # One checkout compares, names the optional programs and lists the
    # harness, handed on so that packages.sh reads the one found here.
    jayos_find || { echo "gate: $JAYOS_WHY" >&2; exit 2; }
    export JAYOS_TREE="$JAYOS"
    compare_sorted "$JAYOS/tools/ci-gate.sh" "$@"
    exit $?
fi

# The box's tree is the one mounted at /src, whatever else jayos.sh would
# find: git refuses root a top level in /src, which another user owns, and
# this file's own directory has no checkout beside it.
export JAYOS_TREE=/src

# A runner's umask, whatever the exec was given. Podman gives the container's,
# 022 unless it was made with another, and under an exec's 0000 the clone
# checked out here was world-writable, the login guard among it at 777, which
# tools/test-login-guard.sh fails.
umask 022
ref="${1:-HEAD}"
W="${SANDBOX_GATE_WORK:-/work}"
[[ $EUID -eq 0 ]] || { echo "gate: run as root inside the container (sandbox.sh gate does)" >&2; exit 2; }
getent passwd ci >/dev/null \
    || { echo "gate: no user ci; the image makes one: rebuild it with sandbox.sh build" >&2; exit 2; }
git_() { git -c safe.directory='*' "$@"; }
commit=$(git_ -C /src rev-parse --verify -q "$ref^{commit}") \
    || { echo "gate: no commit $ref in /src" >&2; exit 2; }
mkdir -p "$W"
if [[ -d "$W/jayos/.git" ]]; then
    git_ -C "$W/jayos" fetch -q /src "$commit" || exit 2
else
    git_ clone -q --no-checkout /src "$W/jayos" || exit 2
fi
cd "$W/jayos" || exit 2
# Every branch and tag /src holds, its own and those it took from the
# checkout (sandbox.sh's point_head), as CI's checkout of every branch
# holds them: a clone has /src's branches alone, and a suite that reads git's
# history found less there than CI has.
git_ fetch -q /src '+refs/heads/*:refs/remotes/origin/*' '+refs/remotes/*:refs/remotes/src/*' \
    '+refs/tags/*:refs/tags/*' || exit 2
git_ checkout -q -f "$commit" && git_ clean -qfdx -e rust/target -e ts/node_modules || exit 2
echo "gate: $commit ($(git_ log -1 --format=%s))"

home=$(getent passwd ci | cut -d: -f6)
find "$home" -mindepth 1 -maxdepth 1 ! -name .cargo ! -name .local -exec rm -rf {} +
[[ -d "$home/.local" ]] && find "$home/.local" -mindepth 1 -maxdepth 1 ! -name share -exec rm -rf {} +
[[ -d "$home/.local/share" ]] && find "$home/.local/share" -mindepth 1 -maxdepth 1 ! -name pnpm -exec rm -rf {} +

export CI_PERSON=ci CI_WORKSPACE="$W/jayos" CI_LOGS="$W/logs"
rm -rf "$CI_LOGS"
tools/ci/arch-setup.sh person || exit 2
prefetch "$W/jayos"
for step in "apply|./install.sh --apply" "check|./install.sh --check" "jayos-check|jayos-check all ~/.config"; do
    echo "gate: ${step%%|*} ($(date +%T))"
    tools/ci/arch-setup.sh record "${step%%|*}" "${step#*|}" </dev/null > "$W/run-${step%%|*}.out" 2>&1
done
tools/ci-gate.sh baseline "$CI_LOGS"/*.log > "$W/baseline.txt"
# The commit's own compare and baseline, as CI's job runs them. The sorting
# is this file's, over the package list and installers /src holds.
compare_sorted tools/ci-gate.sh tools/ci/gate-baseline.txt "$CI_LOGS"/*.log; rc=$?
echo "gate: the lines as baseline writes them are $W/baseline.txt; each step's output is $W/run-<step>.out"
exit $rc
