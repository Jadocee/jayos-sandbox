#!/usr/bin/env bash
#
# The gate's lines of a run of JayOS's CI on GitHub, from the run's own log:
# held to the checkout's tools/ci/gate-baseline.txt, and written as a whole
# baseline for a change that records them.
#
#   sandbox/ci-lines.sh <run or job id> <JayOS checkout> [outdir]
#
# Run on the host, with gh logged in. The id is the gate job's, or a run's,
# whose job named "gate" or "ci / gate" is taken. The job's log is fetched
# (`gh api .../actions/jobs/<id>/logs`), each line's timestamp and colour
# taken off, and the output of the three steps tools/ci/arch-setup.sh
# records -- apply, check and jayos-check -- cut back out of it into
# apply.log, check.log and jayos-check.log, as the job wrote them, each ending
# in its `exit N`. Those are what the checkout's tools/ci-gate.sh reads:
# `compare` against the baseline, printed, and `baseline`, written to
# outdir/gate-baseline.txt with the run's image, mirror and commit in its
# header, read from the log and the job.
#
# Why: GitHub keeps a job summary but serves no API for it, so the block the
# gate job writes there could only be copied out of a browser. The logs
# rebuilt from the job's log give the job's own comparison back, line for
# line, which is how a release refused by its gate and a run by hand on a
# branch were read and recorded (JayOS's docs/development/RELEASES.md, *The
# baseline*).
#
# Exit status: 0 the lines are the baseline's, 1 a line moved, 2 could not
# run -- no gh, no such job, a log with no recorded step.

set -uo pipefail

die() { echo "ci-lines: $*" >&2; exit 2; }

ID="${1:-}"
JAYOS="${2:-}"
OUT="${3:-}"
REPO="${SANDBOX_CI_REPO:-Jadocee/jayos}"
[[ "$ID" =~ ^[0-9]+$ ]] || die "usage: ci-lines.sh <run or job id> <JayOS checkout> [outdir]"
[[ -r "$JAYOS/tools/ci-gate.sh" && -r "$JAYOS/tools/ci/gate-baseline.txt" ]] \
    || die "no tools/ci-gate.sh and tools/ci/gate-baseline.txt in ${JAYOS:-the checkout}"
command -v gh >/dev/null 2>&1 || die "no gh to ask GitHub with"
OUT="${OUT:-$(mktemp -d "${TMPDIR:-/tmp}/ci-lines.XXXXXX")}" || die "no directory to write to"
mkdir -p "$OUT/logs" || die "cannot make $OUT/logs"

# A job's id, or a run's: a run's gate job is the one named so.
JOB="$ID"
if ! gh api "repos/$REPO/actions/jobs/$ID" --jq .id >/dev/null 2>&1; then
    JOB=$(gh api "repos/$REPO/actions/runs/$ID/jobs?per_page=50" \
          --jq '.jobs[] | select(.name == "gate" or .name == "ci / gate") | .id' 2>/dev/null | head -n 1)
    [[ -n "$JOB" ]] || die "$ID is neither a job of $REPO nor a run with a gate job"
fi
SHA=$(gh api "repos/$REPO/actions/jobs/$JOB" --jq .head_sha 2>/dev/null) || SHA=""
gh api "repos/$REPO/actions/jobs/$JOB/logs" > "$OUT/job.log" 2>/dev/null \
    || die "could not fetch job $JOB's log; GitHub keeps one for 90 days"

# Each line's timestamp, as the runner writes it, and colour, off.
sed -E 's/^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z //; s/\x1b\[[0-9;]*m//g' "$OUT/job.log" > "$OUT/job.txt"

# One recorded step's output: from the end of its group's header to its
# `exit N`, the line record writes last.
cut_step() { # cut_step <name>
    awk -v name="$1" '
        /^##\[group\]Run / && index($0, "tools/ci/arch-setup.sh record " name " ") { on = 1; grab = 0; next }
        on && /^##\[endgroup\]/ { grab = 1; next }
        on && grab { print; if ($0 ~ /^exit [0-9]+$/) exit }' "$OUT/job.txt" > "$OUT/logs/$1.log"
    [[ -s "$OUT/logs/$1.log" ]] && tail -n 1 "$OUT/logs/$1.log" | grep -qE '^exit [0-9]+$'
}
for step in apply check jayos-check; do
    cut_step "$step" || die "the log holds no whole recorded '$step' step: a job that is not the gate, or one that stopped"
done

# The header's pins, from the env block the runner prints under each step.
IMAGE=$(sed -nE 's/^  CI_IMAGE: (.+)$/\1/p' "$OUT/job.txt" | head -n 1)
MIRROR=$(sed -nE 's/^  ARCH_MIRROR: (.+)$/\1/p' "$OUT/job.txt" | head -n 1)

CI_IMAGE="$IMAGE" ARCH_MIRROR="$MIRROR" GITHUB_SHA="$SHA" \
    bash "$JAYOS/tools/ci-gate.sh" baseline "$OUT"/logs/*.log > "$OUT/gate-baseline.txt" \
    || die "tools/ci-gate.sh could not read the logs"
echo "job $JOB of $REPO${SHA:+, at ${SHA:0:8}}: its logs in $OUT/logs, and its lines as a baseline in $OUT/gate-baseline.txt"
bash "$JAYOS/tools/ci-gate.sh" compare "$JAYOS/tools/ci/gate-baseline.txt" "$OUT"/logs/*.log
