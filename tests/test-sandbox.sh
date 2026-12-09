#!/usr/bin/env bash
# The sandbox: sandbox.sh, its image's package list, the session it runs
# inside the container, and its VM.
#
# WHY THIS SUITE
#
# docs/PLAN.md, implemented. The harness's value is what it lets a person
# see, and each way it can mislead is a case here: an image whose packages
# drifted from the installers', a container run as root that examines less
# and says nowhere, a shallow tree under which the commit-format suite fails,
# a blank capture called a screenshot, a page whose QML failed called loaded,
# Hyprland's verdict on the Lua misread, a VM image whose bytes are not the
# pinned ones, a seed that leaves the key placeholder in place, a JayOS
# checkout found somewhere other than where the rule says, and a box running
# a copy of the sandbox's files that is not this repository's.
#
# What is RUN: packages.sh against the JayOS checkout and against a copy with
# a package added; the lookup of that checkout from each place it can be;
# sandbox.sh's functions with a stand-in podman that records its arguments, a
# render node and a KVM device that are files in a box, shallow and full
# clones, a provenance file pinning a small file's hash, and a box that is a
# directory here, into which the sandbox's files are delivered; session.sh's
# functions against made PPMs, a made log, a Hyprland that prints what 0.57.0
# printed there, and the checkout's own SettingsPanel.qml; and the PPM-to-PNG
# fallback, decoded again. What is READ: the Containerfile, and that nothing
# calls pkgbuilds/build.sh. Podman, sway, Hyprland, Quickshell and QEMU are
# not run here, and podman-compose only where it is installed: the JayOS
# checkout's docs/REVIEW.md says what was run through them, and where. A
# Podman that refuses everything stands first on PATH for the whole run, and
# the suite will not start where podman is anything else, so a check whose
# own stand-in is missing cannot reach a real box.
#
# A path that is not this repository's own -- tools/, install.d/, config/,
# docs/REVIEW.md and the rest -- is the JayOS checkout's, found as
# sandbox/jayos.sh finds it. With none, nothing here can run.
#
# Exit: 0 clean, 1 a failure, 2 a subject missing, or a podman the suite
# cannot stand in front of.

set -uo pipefail

# A caller's SANDBOX_ names -- a box, a lock, a cache -- reach no run here:
# each check names what it means, and one carried in would aim a run at the
# caller's box or have it wait on the caller's lock.
unset "${!SANDBOX_@}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# The JayOS checkout, found as sandbox.sh finds it and handed on, so that
# every script run here reads the one checkout. Its real path, since the rule
# gives one and the mounts and messages compared below are written with it.
# shellcheck source=../sandbox/jayos.sh
source "$ROOT/sandbox/jayos.sh"
SRC=$(jayos_tree) || exit 2
export JAYOS_TREE="$SRC"
SANDBOX="$ROOT/sandbox.sh"
ASSETS="$ROOT/sandbox"
PACKAGES="$ASSETS/packages.sh"
SESSION="$ASSETS/session.sh"
CONTAINERFILE="$ASSETS/Containerfile"
PROV="$ASSETS/vm/PROVENANCE.md"
USERDATA="$ASSETS/vm/user-data"
GUIDE="$ROOT/docs/SANDBOX.md"
DESKTOP="$SRC/bootstrap.d/80-desktop.sh"
PANEL="$SRC/config/quickshell/settings/SettingsPanel.qml"
INDEX="$SRC/ts/src/settings/SettingsIndex.ts"

for f in "$SANDBOX" "$PACKAGES" "$SESSION" "$CONTAINERFILE" "$PROV" "$USERDATA" "$GUIDE" "$DESKTOP" "$PANEL" "$INDEX"; do
    [[ -r "$f" ]] || { echo "cannot read $f" >&2; exit 2; }
done
command -v python3 >/dev/null || { echo "no python3, which the capture check and the PNG fallback run on" >&2; exit 2; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/qs-test-sandbox.XXXXXX")" \
    || { echo "no temporary directory" >&2; exit 2; }
trap 'rm -rf "$WORK"' EXIT

# No check may reach a real engine. A Podman that refuses everything, and
# keeps what it was asked, stands first on PATH for the whole run, so a
# check's own stand-in, put before it, is the only Podman a run can reach,
# and one whose stand-in is missing -- a section cut away, a path misspelt --
# fails rather than driving the box of whoever runs the suite. Section 8
# holds that none reached it. The cache a run is given no other of, and with
# it the box's lock, is under this directory too, never the caller's.
GUARD="$WORK/guard"
mkdir -p "$GUARD" && : > "$WORK/guard.log" \
    || { echo "could not make the suite's own stand-in Podman" >&2; exit 2; }
cat > "$GUARD/podman" <<GUARD_END
#!/bin/sh
printf '%s\n' "\$*" >> "$WORK/guard.log"
echo "podman \$*: refused by the suite's own stand-in, since no check may reach a real engine" >&2
exit 125
GUARD_END
chmod +x "$GUARD/podman"
export PATH="$GUARD:$PATH"
export SANDBOX_CACHE="$WORK/cache.default"
# A podman found before it -- a function carried in from the caller, a PATH
# this script did not make -- is one no check here can stand in front of.
if [[ "$(command -v podman)" != "$GUARD/podman" ]]; then
    echo "podman is $(command -v podman || echo missing), not the suite's own stand-in: a check could reach a real engine, so nothing here runs" >&2
    exit 2
fi

# shellcheck source=/dev/null
source "$SRC/tools/lib/absent.sh"

PASS=0
FAIL=0
SKIP=0
pass() { PASS=$((PASS + 1)); printf '  \033[32mok\033[0m   %s\n' "$1"; }
bad()  { FAIL=$((FAIL + 1)); printf '  \033[31mfail\033[0m %s\n' "$1"; }
skip() { printf '  skip %s\n' "$1"; SKIP=$((SKIP + 1)); }
check() { # check <description> <expected> <actual>
    if [[ "$2" == "$3" ]]; then pass "$1"; else
        bad "$1"
        printf '         expected: %s\n' "$2"
        printf '         actual:   %s\n' "$3"
    fi
}
step() { printf '\n\033[1m%s\033[0m\n' "$1"; }

# sandbox.sh and session.sh as libraries: their functions, none of their verbs.
in_sandbox() { # in_sandbox <shell code>
    ( export SANDBOX_LIB=1; source "$SANDBOX"; eval "$1" )
}
in_session() { # in_session <shell code>
    ( export SANDBOX_SESSION_LIB=1; source "$SESSION"; eval "$1" )
}

# ── 1. the image's packages are the installers' ─────────────────────────────
step "the image's packages are read from the installers"

# The arrays, evaluated by bash itself from the stage's text -- not the
# word-splitting packages.sh does -- so the two readings can disagree.
CORE_EVAL=$(awk '/^CORE=\(/ { on = 1 } on { print } on && /^\)/ { exit }' "$DESKTOP")
CORE_WORDS=$(unset SESSION_COMPOSITOR; eval "$CORE_EVAL"; printf '%s\n' "${CORE[@]}")
REQUIRED_WORDS=$(awk '/^ensure_packages "required" \\$/ { on = 1; next } on { print; if ($0 !~ /\\$/) exit }' "$DESKTOP" \
    | tr -d '\\' | tr -s ' ' '\n' | grep -v '^$')
FONT_WORDS=$(bash -c "source '$SRC/config/common/scripts/font-catalogue.sh'; font_shell_families" | cut -d'|' -f2)
GOT=$(bash "$PACKAGES")
SOURCES=$(bash "$PACKAGES" --source)

check "every package of the desktop stage's CORE is in the image, in its order" \
    "$CORE_WORDS" "$(grep -xF -f <(printf '%s\n' "$CORE_WORDS") <<< "$GOT")"
check "with the compositor CORE names through SESSION_COMPOSITOR's default" "1" "$(grep -cx hyprland <<< "$GOT")"
check "and the required set the stage installs beside it" \
    "$REQUIRED_WORDS" "$(grep -xF -f <(printf '%s\n' "$REQUIRED_WORDS") <<< "$GOT")"
check "and each font the QML names, from the catalogue" \
    "$FONT_WORDS" "$(grep -xF -f <(printf '%s\n' "$FONT_WORDS") <<< "$GOT")"
check "and the harness's own: sway to nest in, grim to capture, a bus, qmllint and Lua" "5" \
    "$(grep -cxE 'sway|grim|dbus|qt6-declarative|lua' <<< "$GOT")"
check "no package twice" "" "$(sort <<< "$GOT" | uniq -d)"
check "the stage's OPTIONAL features are left out" "0" "$(grep -cxE 'dolphin|kate|tesseract|mangohud|ffmpeg' <<< "$GOT")"
check "each line says where it was read from" "0" "$(awk -F'\t' 'NF != 2 || $2 == ""' <<< "$SOURCES" | grep -c .)"

# The checkout's list, at the name it has there: tools/ci/packages.sh, or
# tools/sandbox/packages.sh in a checkout from before the sandbox had a
# repository of its own.
LIST_REL=tools/ci/packages.sh
[[ -f "$SRC/$LIST_REL" ]] || LIST_REL=tools/sandbox/packages.sh
LIST="$SRC/$LIST_REL"

# Then the box's own, BOX_ONLY: each one the checkout's list lacks, after it,
# in BOX_ONLY's order and labelled as this repository's.
CI_GOT=$(bash "$LIST")
BOX_ONLY_NOW=$(source "$PACKAGES"; printf '%s\n' "${BOX_ONLY[@]}")
BOX_ONLY_NEW=$(grep -vxF -f <(printf '%s\n' "$CI_GOT") <<< "$BOX_ONLY_NOW")
check "then the box's own, BOX_ONLY, that the checkout's list lacks, after it, each labelled as this repository's" \
    "$(printf '%s\n' "$CI_GOT" "$BOX_ONLY_NEW")|$(grep -c . <<< "$BOX_ONLY_NEW")" \
    "$GOT|$(grep -c $'\tsandbox/packages.sh BOX_ONLY$' <<< "$SOURCES")"
check "  cava, typst, tinymist, fwupd, udisks2, usbguard and imagemagick among them, and not umockdev, xdg-desktop-portal-kde or podman" \
    "7|0" "$(grep -cxE 'cava|typst|tinymist|fwupd|udisks2|usbguard|imagemagick' <<< "$GOT")|$(grep -cxE 'umockdev|xdg-desktop-portal-kde|podman|podman-compose' <<< "$GOT")"

# A package the desktop stage gains is in the next image, with nothing else
# edited: the point of reading the list rather than writing it.
FAKE="$WORK/tree"
mkdir -p "$FAKE/bootstrap.d" "$FAKE/config/common/scripts" "$FAKE/${LIST_REL%/*}"
: > "$FAKE/install.sh"; : > "$FAKE/bootstrap.sh"
cp "$LIST" "$FAKE/$LIST_REL"
cp "$SRC/config/common/scripts/font-catalogue.sh" "$FAKE/config/common/scripts/"
sed -e 's/^    jq$/    jq\n    hyprsunset-sandbox-canary/' \
    -e 's/^\(    libnotify libpulse playerctl socat wl-clipboard\)$/\1 \\\n    required-sandbox-canary jq/' \
    "$DESKTOP" > "$FAKE/bootstrap.d/80-desktop.sh"
fake_list() { JAYOS_TREE="$FAKE" bash "$PACKAGES"; }
check "a package added to CORE is in the image's list with no other edit" "1" \
    "$(fake_list | grep -cx hyprsunset-sandbox-canary)"
check "and one on a second continuation line of the required call" "1|1" \
    "$(grep -c '^    required-sandbox-canary jq$' "$FAKE/bootstrap.d/80-desktop.sh")|$(fake_list | grep -cx required-sandbox-canary)"
check "and a package two sources name, CORE's jq there, once" "1" \
    "$(fake_list | grep -cx jq)"
# The harness the gate calls the box's own is the list's HARNESS, read from
# the array: a name it gains is the box's with nothing here edited.
sed -i 's/^    fish fzf zoxide eza)$/    fish fzf zoxide eza harness-sandbox-canary)/' "$FAKE/$LIST_REL"
HARNESS_WORDS=$(source "$LIST"; printf '%s\n' "${HARNESS[@]}")
check "box_harness is the checkout's HARNESS and then BOX_ONLY, and a name HARNESS gains is in it with no other edit" \
    "$(printf '%s\n' "$HARNESS_WORDS"; grep -vxF -f <(printf '%s\n' "$HARNESS_WORDS") <<< "$BOX_ONLY_NOW")|1|1" \
    "$(source "$PACKAGES"; box_harness)|$(grep -c ' harness-sandbox-canary)$' "$FAKE/$LIST_REL")|$(JAYOS_TREE="$FAKE" bash -c 'source "$1"; box_harness' _ "$PACKAGES" | grep -cx harness-sandbox-canary)"
# A name BOX_ONLY shares with the checkout's list is the checkout's, once.
sed -i 's/ harness-sandbox-canary)$/ harness-sandbox-canary cava)/' "$FAKE/$LIST_REL"
FAKE_SOURCES=$(JAYOS_TREE="$FAKE" bash "$PACKAGES" --source)
check "  and a name BOX_ONLY shares with the checkout's list is in each once, as the checkout's" "1|1|0|1" \
    "$(grep -c ' harness-sandbox-canary cava)$' "$FAKE/$LIST_REL")|$(grep -c $'^cava\t' <<< "$FAKE_SOURCES")|$(grep -c $'^cava\tsandbox/packages.sh BOX_ONLY$' <<< "$FAKE_SOURCES")|$(JAYOS_TREE="$FAKE" bash -c 'source "$1"; box_harness' _ "$PACKAGES" | grep -cx cava)"

# The list wherever the checkout keeps it: CI's name first, the name it had
# before only where there is none, and neither a refusal that says so.
LISTS="$(realpath "$WORK")/lists"
mkdir -p "$LISTS/both/tools/ci" "$LISTS/both/tools/sandbox" "$LISTS/old/tools/sandbox" "$LISTS/none"
for d in both old none; do : > "$LISTS/$d/install.sh"; : > "$LISTS/$d/bootstrap.sh"; done
printf '#!/bin/sh\necho ci\n' > "$LISTS/both/tools/ci/packages.sh"
printf '#!/bin/sh\necho old\n' > "$LISTS/both/tools/sandbox/packages.sh"
printf '#!/bin/sh\necho old\n' > "$LISTS/old/tools/sandbox/packages.sh"
OUT=$(JAYOS_TREE="$LISTS/none" bash "$PACKAGES" 2>&1); rc=$?
# The checkout's list comes first, and BOX_ONLY after it.
check "the list is the checkout's tools/ci/packages.sh, and its tools/sandbox/packages.sh only where it has none" "ci|old" \
    "$(JAYOS_TREE="$LISTS/both" bash "$PACKAGES" | head -1)|$(JAYOS_TREE="$LISTS/old" bash "$PACKAGES" | head -1)"
check "  and a checkout with neither is a 2, saying so" "2|1" \
    "$rc|$(grep -cxF "sandbox: $LISTS/none has no tools/ci/packages.sh to read the package list from" <<< "$OUT")"

# ── 2. the container: never root, the tree mounted, the device passed ───────
step "the container is created as the person, over the tree itself"

OUT=$(SANDBOX_UID=0 in_sandbox 'sandbox_uid' 2>&1); rc=$?
check "uid 0 is refused, by name" "1|1" "$rc|$(grep -c 'never runs as root' <<< "$OUT")"
check "another uid is taken as given" "1234" "$(SANDBOX_UID=1234 in_sandbox 'sandbox_uid' 2>&1)"

mkdir -p "$WORK/nodri" "$WORK/dri"
: > "$WORK/dri/renderD128"
# Podman's two modes, which map the container's user differently: rootful
# keep-id maps root, so rootful runs as the uid by --user (sandbox.sh says how
# that was found).
ARGS_ROOTLESS=$(SANDBOX_UID=1000 SANDBOX_GID=1000 SANDBOX_DRI_DIR="$WORK/nodri" https_proxy= HTTPS_PROXY= in_sandbox 'create_args rootless')
ARGS_ROOTFUL=$(SANDBOX_UID=1000 SANDBOX_GID=1000 SANDBOX_DRI_DIR="$WORK/nodri" https_proxy= HTTPS_PROXY= in_sandbox 'create_args rootful')
ARGS_DRI=$(SANDBOX_UID=1000 SANDBOX_GID=1000 SANDBOX_DRI_DIR="$WORK/dri" https_proxy= HTTPS_PROXY= in_sandbox 'create_args rootless')
check "rootless maps the person to the box's uid with keep-id, and is given no --user" "1|0|0" \
    "$(grep -cx -- '--userns=keep-id:uid=1000,gid=1000' <<< "$ARGS_ROOTLESS")|$(grep -cx -- '--user' <<< "$ARGS_ROOTLESS")|$(grep -c '^0:\|:0$' <<< "$ARGS_ROOTLESS")"
check "rootful runs as the uid given, and never keep-id, which maps root there" "1|1|0" \
    "$(grep -cx -- '--user' <<< "$ARGS_ROOTFUL")|$(grep -cx '1000:1000' <<< "$ARGS_ROOTFUL")|$(grep -c -- '^--userns' <<< "$ARGS_ROOTFUL")"
check "both leave SELinux's labels alone" "1|1" \
    "$(grep -cx 'label=disable' <<< "$ARGS_ROOTLESS")|$(grep -cx 'label=disable' <<< "$ARGS_ROOTFUL")"
OUT=$(SANDBOX_UID=1000 SANDBOX_GID=1000 in_sandbox 'create_args docker' 2>&1); rc=$?
check "and any other mode is refused, by name" "1|1" "$rc|$(grep -c "rootless or rootful, not 'docker'" <<< "$OUT")"
check "the tree is bind-mounted at /src, not cloned" "1" "$(grep -cx "$SRC:/src" <<< "$ARGS_ROOTLESS")"
check "rust/target and node_modules are volumes of their own" "2" \
    "$(grep -cxE 'jayos-sandbox-(target:/src/rust/target|node:/src/ts/node_modules)' <<< "$ARGS_ROOTLESS")"
check "a render node is passed in where one exists, and only there" "1|0" \
    "$(grep -cx -- '--device' <<< "$ARGS_DRI")|$(grep -cx -- '--device' <<< "$ARGS_ROOTLESS")"
check "the image comes last" "jayos-sandbox" "$(tail -1 <<< "$ARGS_ROOTLESS")"

# The mode is Podman's own answer, and nothing else is taken for one.
FAKES="$WORK/fakes"
mkdir -p "$FAKES"
# A stand-in podman: the script given, first on PATH under the one name
# sandbox.sh runs. Prints the directory to put on PATH.
as_podman() { # as_podman <script>
    local d="$WORK/engines/$(basename "$1")"
    mkdir -p "$d" && ln -sf "$1" "$d/podman" && echo "$d"
}

# A verb that takes the box's lock runs itself again as a child, which the
# lock was taken for and which must not wait on it. One that did would hang
# at the first such verb below, and every case after it with it, rather than
# fail; so a locked verb that does not end stops the suite here, a failure.
# timeout signals its whole process group, the waiting child among it.
cat > "$FAKES/okengine" <<'SHEND'
#!/usr/bin/env bash
exit 0
SHEND
chmod +x "$FAKES/okengine"; as_podman "$FAKES/okengine" >/dev/null
OUT=$(timeout 20 env PATH="$WORK/engines/okengine:$PATH" SANDBOX_CACHE="$WORK/okcache" \
    bash "$SANDBOX" status 2>&1); rc=$?
if (( rc == 124 )); then
    bad "a verb that takes the box's lock ends, its own child not waiting on it: status had not ended after 20 s, so nothing after it can run"
    printf '%s\n' "$OUT" | tail -3 | sed 's/^/         /'
    printf '\n  \033[31m%d passed, %d failed\033[0m\n' "$PASS" "$FAIL"
    exit 1
fi
pass "a verb that takes the box's lock ends, its own child not waiting on it"
cat > "$FAKES/infoengine" <<'SHEND'
#!/usr/bin/env bash
[[ "$*" == "info --format {{.Host.Security.Rootless}}" ]] && printf '%s\n' "$INFO_SAYS"
exit 0
SHEND
chmod +x "$FAKES/infoengine"; as_podman "$FAKES/infoengine" >/dev/null
MODES=""
for says in true false "" "Error: cannot connect"; do
    said=$(INFO_SAYS="$says" PATH="$WORK/engines/infoengine:$PATH" in_sandbox 'podman_mode' 2>/dev/null); MODES+="$said=$? "
done
check "podman info's Rootless is the mode, and an answer that is neither is none" "rootless=0 rootful=0 =1 =1 " "$MODES"

# A whole history, or a refusal: tools/test-commit-format.sh reads the rule's commit from it.
REPO="$WORK/repo"
mkdir -p "$REPO"
git -C "$REPO" init -q
: > "$REPO/install.sh"; : > "$REPO/bootstrap.sh"
git -C "$REPO" add -A && git -C "$REPO" -c user.name=t -c user.email=t@t commit -qm one
: > "$REPO/two" && git -C "$REPO" add -A && git -C "$REPO" -c user.name=t -c user.email=t@t commit -qm two
git clone -q --depth 1 "file://$REPO" "$WORK/shallow" 2>/dev/null
git clone -q "$REPO" "$WORK/full" 2>/dev/null
OUT=$(SANDBOX_TREE="$WORK/shallow" in_sandbox 'check_tree' 2>&1); rc=$?
check "a shallow clone is refused, saying why" "1|1" "$rc|$(grep -c 'test-commit-format.sh needs the whole history' <<< "$OUT")"
OUT=$(SANDBOX_TREE="$WORK/full" in_sandbox 'check_tree' 2>&1); rc=$?
check "a whole one is taken" "0" "$rc"
mkdir -p "$WORK/notjayos"
git -C "$WORK/notjayos" init -q
: > "$WORK/notjayos/install.sh"
git -C "$WORK/notjayos" add -A && git -C "$WORK/notjayos" -c user.name=t -c user.email=t@t commit -qm one
OUT=$(SANDBOX_TREE="$WORK/notjayos" in_sandbox 'check_tree' 2>&1); rc=$?
check "and a tree that is not a JayOS checkout is refused, by what it lacks" "1|1" \
    "$rc|$(grep -c 'is not a JayOS checkout: it holds no install.sh and bootstrap.sh' <<< "$OUT")"

# build, against a podman that records what it is asked.
cat > "$FAKES/engine" <<'SHEND'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$ENGINE_LOG"
SHEND
chmod +x "$FAKES/engine"; as_podman "$FAKES/engine" >/dev/null
printf 'a test CA\n' > "$WORK/ca.crt"
PATH="$WORK/engines/engine:$PATH" ENGINE_LOG="$WORK/build.args" SANDBOX_CACHE="$WORK/cache" SANDBOX_UID=1000 SANDBOX_GID=1000 \
    SANDBOX_CA_FILE="$WORK/ca.crt" https_proxy= HTTPS_PROXY= bash "$SANDBOX" build >/dev/null 2>&1
check "the build is given the package list packages.sh reads, whole" \
    "PACKAGES=$(tr '\n' ' ' <<< "$GOT")" "$(grep '^PACKAGES=' "$WORK/build.args")"
check "and the uid it is to run as" "1" "$(grep -cx 'SANDBOX_UID=1000' "$WORK/build.args")"
check "and a CA it was asked to trust is in its context" "a test CA" "$(cat "$WORK/cache/context/extra-ca.crt" 2>/dev/null)"
check "and the sandbox's own files, whole, under assets/ with their digest, so a box made from the image needs no delivery" \
    "0|$(in_sandbox assets_digest)" \
    "$(diff -r -x .digest "$ASSETS" "$WORK/cache/context/assets" >/dev/null 2>&1; echo $?)|$(cat "$WORK/cache/context/assets/.digest" 2>/dev/null)"
check "no base is named unless one is asked for, and then it is the build's BASE" "0|1" \
    "$(grep -c '^BASE=' "$WORK/build.args")|$(PATH="$WORK/engines/engine:$PATH" ENGINE_LOG="$WORK/build-base.args" SANDBOX_CACHE="$WORK/cache" \
        SANDBOX_UID=1000 SANDBOX_GID=1000 SANDBOX_BASE=mirror.gcr.io/library/archlinux:base-devel https_proxy= HTTPS_PROXY= \
        bash "$SANDBOX" build >/dev/null 2>&1; grep -cx 'BASE=mirror.gcr.io/library/archlinux:base-devel' "$WORK/build-base.args")"

# ── 2b. compose: the same container, written from the same arguments ────────
step "compose makes the container create makes, from create's and build's own arguments"

# Over a plain clone: a linked worktree's tree, as a checkout of this one can
# be, adds its git directory's mount, which section 3b holds on its own.
FULL=$(realpath "$WORK/full")
compose_of() { # compose_of <rootless|rootful> <dri dir> [proxy]
    SANDBOX_TREE="$FULL" SANDBOX_UID=1000 SANDBOX_GID=1000 SANDBOX_DRI_DIR="$2" SANDBOX_CACHE="$WORK/cache" https_proxy="${3:-}" HTTPS_PROXY="${3:-}" \
        in_sandbox "compose_file $1"
}
CF_ROOTFUL=$(compose_of rootful "$WORK/nodri")
CF_ROOTLESS=$(compose_of rootless "$WORK/dri")
CF_PROXY=$(compose_of rootful "$WORK/nodri" http://127.0.0.1:3128)
if python3 -I -c 'import yaml' 2>/dev/null; then
    # The file as compose reads it: YAML, then the fields create's own
    # arguments set, compared with what create_args printed for the same call.
    yaml_get() { # yaml_get <file text> <python expression over c>
        python3 -I -c 'import sys, yaml, json; c = yaml.safe_load(sys.stdin.read()); print(eval(sys.argv[1]))' "$2" <<< "$1"
    }
    S='c["services"]["sandbox"]'
    check "it is YAML, and its container, hostname and image are create's names" "jayos-sandbox|jayos-sandbox|jayos-sandbox" \
        "$(yaml_get "$CF_ROOTFUL" "${S}[\"container_name\"] + \"|\" + ${S}[\"hostname\"] + \"|\" + ${S}[\"image\"]")"
    check "rootful's runs as the uid given; rootless's maps the person to it, as create's do" \
        "1000:1000|None|None|keep-id:uid=1000,gid=1000|['label=disable']|['label=disable']" \
        "$(yaml_get "$CF_ROOTFUL" "${S}[\"user\"]")|$(yaml_get "$CF_ROOTFUL" "$S.get(\"userns_mode\")")|$(yaml_get "$CF_ROOTLESS" "$S.get(\"user\")")|$(yaml_get "$CF_ROOTLESS" "${S}[\"userns_mode\"]")|$(yaml_get "$CF_ROOTFUL" "${S}[\"security_opt\"]")|$(yaml_get "$CF_ROOTLESS" "${S}[\"security_opt\"]")"
    check "and no pod in either, which Podman refuses beside --userns" "False|False" \
        "$(yaml_get "$CF_ROOTLESS" 'c["x-podman"]["in_pod"]')|$(yaml_get "$CF_ROOTFUL" 'c["x-podman"]["in_pod"]')"
    check "the tree at /src and the two volumes create makes, under create's names, so the two share one cache" \
        "$FULL:/src jayos-sandbox-target:/src/rust/target jayos-sandbox-node:/src/ts/node_modules|jayos-sandbox-target jayos-sandbox-node" \
        "$(yaml_get "$CF_ROOTFUL" "\" \".join(${S}[\"volumes\"]) + \"|\" + \" \".join(v[\"name\"] for v in c[\"volumes\"].values())")"
    check "the render node and its groups only where there is one" "['$WORK/dri']|None" \
        "$(yaml_get "$CF_ROOTLESS" "${S}[\"devices\"]")|$(yaml_get "$CF_ROOTFUL" "$S.get(\"devices\")")"
    check "the build is build's: its Containerfile in its context, and the package list whole" \
        "Containerfile|$WORK/cache/context|$(tr '\n' ' ' <<< "$GOT")" \
        "$(yaml_get "$CF_ROOTFUL" "${S}[\"build\"][\"dockerfile\"] + \"|\" + ${S}[\"build\"][\"context\"] + \"|\" + ${S}[\"build\"][\"args\"][\"PACKAGES\"]")"
    check "behind a proxy the container and its build share the host's network, and the proxy is handed in" "host|host|http://127.0.0.1:3128|http://127.0.0.1:3128" \
        "$(yaml_get "$CF_PROXY" "${S}[\"network_mode\"] + \"|\" + ${S}[\"build\"][\"network\"] + \"|\" + ${S}[\"environment\"][\"https_proxy\"] + \"|\" + ${S}[\"build\"][\"args\"][\"https_proxy\"]")"
    check "and with none, neither" "None|None" "$(yaml_get "$CF_ROOTFUL" "str($S.get(\"network_mode\")) + \"|\" + str(${S}[\"build\"].get(\"network\"))")"
else
    skip "the compose file read as YAML not exercised: python3 has no yaml module"
fi
check "every value is quoted, a quote doubled and compose's \$ escaped" "'it''s \$\$HOME'" "$(in_sandbox "yq_ \"it's \\\$HOME\"")"
OUT=$(SANDBOX_UID=1000 SANDBOX_GID=1000 in_sandbox 'create_args() { printf "%s\n" run -d --name x --privileged img; }; compose_file rootful' 2>&1); rc=$?
# Each with a uid, as every compose_file case: as root over a root-owned
# checkout the real half of the pair refuses root first, which it once printed
# and went past.
check "a flag create_args gains that the file cannot say stops the write, by name" "1|1" "$rc|$(grep -c 'create_args gave --privileged' <<< "$OUT")"
OUT=$(SANDBOX_UID=1000 SANDBOX_GID=1000 in_sandbox 'build_args() { printf "%s\n" build -f /c/Containerfile -t other /c; }; compose_file rootful' 2>&1); rc=$?
check "and so does a build that tags another image than the container runs" "1|1" "$rc|$(grep -c 'tags other and the container runs jayos-sandbox' <<< "$OUT")"
# podman-compose, the provider compose names, over both files: it reads
# each, and its dry run makes the container create makes, with no pod.
if command -v podman-compose >/dev/null 2>&1 && command -v podman >/dev/null 2>&1; then
    printf '%s\n' "$CF_ROOTLESS" > "$WORK/compose-rootless.yaml"
    printf '%s\n' "$CF_ROOTFUL" > "$WORK/compose-rootful.yaml"
    check "podman-compose reads both files" "0|0" \
        "$(podman-compose -f "$WORK/compose-rootless.yaml" config >/dev/null 2>&1; echo $?)|$(podman-compose -f "$WORK/compose-rootful.yaml" config >/dev/null 2>&1; echo $?)"
    DRY=$(cd "$WORK" && podman-compose --verbose --dry-run -f "$WORK/compose-rootless.yaml" up -d 2>&1 | grep 'podman create ')
    check "  and would make the box with no pod, keep-id, the runtime tmpfs and an init" "0|1|1|1" \
        "$(grep -c -- '--pod' <<< "$DRY")|$(grep -c -- '--userns keep-id:uid=1000,gid=1000' <<< "$DRY")|$(grep -c -- '--tmpfs /tmp/xdg-runtime:rw,exec,nosuid,nodev,mode=0700,U' <<< "$DRY")|$(grep -c -- ' --init ' <<< "$DRY")"
else
    skip "podman-compose's reading of the file not exercised: no podman-compose and podman here"
fi
CODE_SB=$(grep -vE '^[[:space:]]*#' "$SANDBOX")
check "compose build is build, since podman-compose's build leaves out the host's network a proxy needs" "1" \
    "$(grep -cF 'if [[ "${1:-}" == build ]]; then build; return; fi' <<< "$CODE_SB")"

# package, against a podman that records what it is asked: as the user
# unless -u 0, and answering the build's two questions as an image would.
cat > "$FAKES/pkgengine" <<'SHEND'
#!/usr/bin/env bash
a="$*"; printf '%s\n' "${a//$'\n'/ }" >> "$ENGINE_LOG"
case "$1" in
    container) exit 0 ;;
    cp) [[ "$2" == *:* ]] && touch "$3/$(basename "${2#*:}")"; exit 0 ;;
    exec)
        [[ "$*" == *"--printsrcinfo"* ]] && { printf 'rtkit\n'; exit 0; }
        [[ "$*" == *"makepkg -f --nocheck"* ]] && { printf '/tmp/sandbox-pkg.X/%s\n' "$AUDIO_PKG"; exit 0; }
        exit 0 ;;
esac
SHEND
chmod +x "$FAKES/pkgengine"; as_podman "$FAKES/pkgengine" >/dev/null
# The package's file as the recipe the checkout pins names it, so that a new
# pin needs no edit here: the cache is looked in by the recipe's version.
AUDIO_PKG="jayos-audio-$(sed -n 's/^pkgver=//p' "$SRC/pkgbuilds/jayos-audio/PKGBUILD" | head -1)-$(sed -n 's/^pkgrel=//p' "$SRC/pkgbuilds/jayos-audio/PKGBUILD" | head -1)-x86_64.pkg.tar.zst"
pkg_run() { # pkg_run <cache> <log> <name>
    PATH="$WORK/engines/pkgengine:$PATH" AUDIO_PKG="$AUDIO_PKG" ENGINE_LOG="$2" SANDBOX_CACHE="$1" SANDBOX_UID=1000 SANDBOX_GID=1000 https_proxy= HTTPS_PROXY= \
        bash "$SANDBOX" package "$3" 2>&1
}
OUT=$(pkg_run "$WORK/pcache" "$WORK/pkg.log" jayos-audio); rc=$?
check "a first package: the build's missing dependencies installed as root, then built as the user, then installed as root" \
    "0|1|1|1|1" \
    "$rc|$(grep -c '^exec -u 0 jayos-sandbox pacman -S --needed --noconfirm --asdeps rtkit$' "$WORK/pkg.log")|$(grep -c '^exec -i -u jay -w /src jayos-sandbox sh -c umask 022 && exec "\$@" sh bash -c set -e.*makepkg -f --nocheck' "$WORK/pkg.log")|$(grep -cxF "exec -u 0 jayos-sandbox pacman -U --noconfirm --needed /tmp/$AUDIO_PKG" "$WORK/pkg.log")|$(grep -c '^exec -i -u jay -w /src jayos-sandbox sh -c umask 022 && exec "\$@" sh rm -rf /tmp/sandbox-pkg.X$' "$WORK/pkg.log")"
check "and makepkg never as root" "0" "$(grep -c '^exec -u 0 .*makepkg' "$WORK/pkg.log")"
check "every command inside runs as the box's user under a login's umask, which an exec does not give" "$(grep -c '^exec -i ' "$WORK/pkg.log")" \
    "$(grep -c '^exec -i -u jay -w /src jayos-sandbox sh -c umask 022 && exec "\$@" sh ' "$WORK/pkg.log")"
check "the package is kept in the cache" "1" "$(ls "$WORK/pcache/packages" | grep -cxF "$AUDIO_PKG")"
: > "$WORK/pkg2.log"
OUT=$(pkg_run "$WORK/pcache" "$WORK/pkg2.log" jayos-audio); rc=$?
check "a second, the recipe's version kept: installed with no build" "0|0|1" \
    "$rc|$(grep -c 'makepkg' "$WORK/pkg2.log")|$(grep -c 'pacman -U --noconfirm --needed' "$WORK/pkg2.log")"
OUT=$(pkg_run "$WORK/pcache" "$WORK/pkg3.log" jayos-denoise); rc=$?
check "a name that is not one of the shell's own packages is refused, naming them" "1|1" \
    "$rc|$(grep -c 'one of jayos-audio jayos-bluetooth jayos-sony-xm5 jayos-moonlander jayos-video jayos-todoist jayos-bitwarden jayos-localsend' <<< "$OUT")"
OWN=$(in_sandbox 'printf "%s\n" "${OWN_PACKAGES[@]}"')
check "each of them a recipe here that pins a release" "$OWN" \
    "$(while read -r p; do grep -qE '^_release_commit=[0-9a-f]{40}$' "$SRC/pkgbuilds/$p/PKGBUILD" 2>/dev/null && echo "$p"; done <<< "$OWN")"


# ── 2c. the JayOS checkout: one rule, wherever a verb needs one ─────────────
step "the JayOS checkout is JAYOS_TREE, else the checkout a command is run in, else jayos beside this repository"

# A copy of this repository's scripts, so that "beside" is a directory of the
# case's own, and a checkout in each place the rule looks. git looks no
# higher than the case's directory, wherever the temporary one is.
LK="$(realpath "$WORK")/look"
mkdir -p "$LK/sb" "$LK/env" "$LK/cwd/sub/deep" "$LK/jayos" "$LK/plain" "$LK/elsewhere"
cp -a "$SANDBOX" "$ASSETS" "$LK/sb/"
for d in env cwd jayos; do : > "$LK/$d/install.sh"; : > "$LK/$d/bootstrap.sh"; done
: > "$LK/plain/install.sh"
git -C "$LK/cwd" init -q; git -C "$LK/plain" init -q
look() { # look <directory to run from> [VAR=value...]: what the copy's rule finds, and its status
    local from="$1"; shift
    (cd "$from" && env -u JAYOS_TREE GIT_CEILING_DIRECTORIES="$LK" "$@" \
        bash -c 'source "$1"; jayos_tree' _ "$LK/sb/sandbox/jayos.sh" 2>&1; echo "rc=$?")
}
check "JAYOS_TREE first, over the checkout a command is run in and the one beside" "$LK/env rc=0" \
    "$(look "$LK/cwd/sub/deep" JAYOS_TREE="$LK/env" | paste -sd' ')"
check "  then the top of the checkout a command is run in, from anywhere inside it" "$LK/cwd rc=0" \
    "$(look "$LK/cwd/sub/deep" | paste -sd' ')"
check "  then jayos beside this repository, where the checkout it is run in is not JayOS's, or there is none" \
    "$LK/jayos rc=0|$LK/jayos rc=0" "$(look "$LK/plain" | paste -sd' ')|$(look "$LK/elsewhere" | paste -sd' ')"
check "  and a JAYOS_TREE that is not a checkout is refused, not passed over for the next" \
    "sandbox: JAYOS_TREE is $LK/plain, which holds no install.sh and bootstrap.sh, so it is not a JayOS checkout rc=1" \
    "$(look "$LK/cwd/sub/deep" JAYOS_TREE="$LK/plain" | paste -sd' ')"
mv "$LK/jayos" "$LK/jayos-away"
NONE="no JayOS checkout: set JAYOS_TREE to one, run this from inside one, or clone one at $LK/jayos"
check "  and with none of the three, a sentence that says how to name one" "sandbox: $NONE rc=1" \
    "$(look "$LK/elsewhere" | paste -sd' ')"

# The verbs that read the checkout refuse with that sentence before Podman is
# asked anything; one that works on the box alone goes on without it.
cat > "$FAKES/lookengine" <<'SHEND'
#!/usr/bin/env bash
a="$*"; printf '%s\n' "${a//$'\n'/ }" >> "$ENGINE_LOG"
exit 0
SHEND
chmod +x "$FAKES/lookengine"; as_podman "$FAKES/lookengine" >/dev/null
lk_verb() { # lk_verb <verb...>: the copy's sandbox.sh from a directory with no checkout near it
    (cd "$LK/elsewhere" && env -u JAYOS_TREE -u SANDBOX_TREE GIT_CEILING_DIRECTORIES="$LK" PATH="$WORK/engines/lookengine:$PATH" \
        ENGINE_LOG="$WORK/look.log" SANDBOX_UID=1000 SANDBOX_GID=1000 SANDBOX_CACHE="$WORK/lookcache" https_proxy= HTTPS_PROXY= \
        bash "$LK/sb/sandbox.sh" "$@" 2>&1)
}
WRONG=""
for v in build create packages sync fullrun; do
    : > "$WORK/look.log"; OUT=$(lk_verb "$v"); rc=$?
    [[ $rc -eq 1 && "$(tail -1 <<< "$OUT")" == "sandbox: $NONE" && ! -s "$WORK/look.log" ]] || WRONG+="$v:$rc "
done
check "build, create, packages, sync and fullrun refuse with it, asking nothing of Podman" "" "${WRONG% }"
: > "$WORK/look.log"; OUT=$(lk_verb status); rc=$?
check "  while status, which works on the box alone, goes on to it" "0|1" \
    "$rc|$(grep -c 'sandbox-session status$' "$WORK/look.log")"
OUT=$(cd "$LK/elsewhere" && env -u JAYOS_TREE GIT_CEILING_DIRECTORIES="$LK" bash "$LK/sb/sandbox/packages.sh" 2>&1); rc=$?
check "packages.sh with no checkout is a 2, with the same sentence" "2|sandbox: $NONE" "$rc|$OUT"
printf 'apply: exit 0\n' > "$WORK/look-base.txt"; printf 'exit 0\n' > "$WORK/look-apply.log"
OUT=$(cd "$LK/elsewhere" && env -u JAYOS_TREE GIT_CEILING_DIRECTORIES="$LK" \
    bash "$LK/sb/sandbox/gate.sh" --sort "$WORK/look-base.txt" "$WORK/look-apply.log" 2>&1); rc=$?
check "  and so is gate.sh --sort" "2|gate: $NONE" "$rc|$OUT"
mv "$LK/jayos-away" "$LK/jayos"
tree_of() { # tree_of [VAR=value...]: the tree the copy's sandbox.sh would mount
    (cd "$LK/elsewhere" && env -u JAYOS_TREE -u SANDBOX_TREE GIT_CEILING_DIRECTORIES="$LK" "$@" \
        bash -c 'export SANDBOX_LIB=1; source "$1"; printf "%s\n" "$TREE"' _ "$LK/sb/sandbox.sh" 2>&1)
}
check "the tree a box mounts is the checkout found, unless SANDBOX_TREE names another" "$LK/jayos|$LK/env|$LK/cwd" \
    "$(tree_of)|$(tree_of JAYOS_TREE="$LK/env")|$(tree_of JAYOS_TREE="$LK/env" SANDBOX_TREE="$LK/cwd")"

# ── 2d. one run on a box at a time ──────────────────────────────────────────
step "a run on a box takes the box's lock, and waits its turn, saying so, where another run holds it"

# The stand-in Podman logs each call; with LOCK_MARK it says whether that
# file was there when it was asked, and with LOCK_LINGER it leaves a process
# running with every descriptor it was given, as a podman an exec leaves
# behind does, its pid written there.
cat > "$FAKES/lockengine" <<'SHEND'
#!/usr/bin/env bash
a="$*"; printf '%s\n' "${a//$'\n'/ }" >> "$ENGINE_LOG"
if [[ -n "${LOCK_MARK:-}" ]]; then
    if [[ -e "$LOCK_MARK" ]]; then echo after >> "$ENGINE_LOG"; else echo before >> "$ENGINE_LOG"; fi
fi
if [[ -n "${LOCK_LINGER:-}" ]]; then
    sleep 30 </dev/null >/dev/null 2>&1 &
    echo "$!" >> "$LOCK_LINGER"
fi
exit 0
SHEND
chmod +x "$FAKES/lockengine"; as_podman "$FAKES/lockengine" >/dev/null
L="$WORK/box.lock"
LOCK_ENV=(PATH="$WORK/engines/lockengine:$PATH" ENGINE_LOG="$WORK/lock.log" SANDBOX_UID=1000 SANDBOX_GID=1000
    SANDBOX_CACHE="$WORK/lockcache" SANDBOX_LOCK="$L" https_proxy= HTTPS_PROXY=)
lock_run() { env -u SANDBOX_LOCKED "${LOCK_ENV[@]}" bash "$SANDBOX" "$@"; }
# held_until <file>: the lock taken by a run of another's, held until the
# file is made, or a minute on, so that what runs under it is under it however
# slow the machine is; returns once it is held.
held_until() {
    flock -o "$L" sh -c 'i=0; while [ ! -e "$1" ] && [ "$i" -lt 600 ]; do sleep 0.1; i=$((i + 1)); done' _ "$1" &
    HOLDER=$!
    lock_held
}
lock_held() {
    local i
    for i in $(seq 100); do
        flock -n "$L" true || return 0
        sleep 0.05
    done
}

OUT=$(SANDBOX_CACHE="$WORK/lockcache" in_sandbox 'printf "%s\n" "$LOCK"')
OUT+="|$(SANDBOX_CACHE="$WORK/lockcache" SANDBOX_NAME=other in_sandbox 'printf "%s\n" "$LOCK"')"
OUT+="|$(SANDBOX_CACHE="$WORK/lockcache" SANDBOX_LOCK="$WORK/mine.lock" in_sandbox 'printf "%s\n" "$LOCK"')"
check "the lock is the box's own, under the cache, and SANDBOX_LOCK names another" \
    "$WORK/lockcache/jayos-sandbox.lock|$WORK/lockcache/other.lock|$WORK/mine.lock" "$OUT"

# Every verb of the dispatch, filed: one that touches a box takes its lock,
# and the rest are named here, so a verb added to neither list is found.
VERBS=$(awk '/^case "\$verb" in$/ { on = 1; next } on && /^esac$/ { exit } on' "$SANDBOX" | grep -vE '^[[:space:]]*#' \
    | grep -oE '^    [a-z][a-z0-9|-]*\)' | tr -d ' )' | tr '|' '\n')
FREE_VERBS=" build compose-file ci-lines vm-fetch vm-up vm-shot vm-ssh vm-bootstrap vm-down "
LOCKING=" $(in_sandbox "for v in $(paste -sd' ' <<< "$VERBS"); do locks_box \"\$v\" && printf '%s ' \"\$v\"; done") "
UNFILED="" WRONGLY=""
for v in $VERBS; do
    if [[ "$FREE_VERBS" == *" $v "* ]]; then
        [[ "$LOCKING" == *" $v "* ]] && WRONGLY+="$v "
    elif [[ "$LOCKING" != *" $v "* ]]; then
        UNFILED+="$v "
    fi
done
check "every verb that changes or reads a box takes its lock, and build, compose-file, ci-lines and the VM's take none" \
    "54||" "$(grep -c . <<< "$VERBS")|${UNFILED% }|${WRONGLY% }"

if command -v flock >/dev/null 2>&1; then
    # Held by another run until this block lets it go: a verb that touches no
    # box goes on, and so does the run a lock was taken for. One that waited
    # would wait out its timeout, 124. Each one's own output is held, not its
    # status: vm-down with no VM exits 1 of its own.
    held_until "$WORK/lock.release"
    OUT="" WAITED=""
    for v in "compose-file rootless" vm-down ""; do
        vrc=0
        # shellcheck disable=SC2086 # a verb and its argument, or none
        OUT+=$(SANDBOX_DRI_DIR="$WORK/nodri" timeout 10 env -u SANDBOX_LOCKED "${LOCK_ENV[@]}" bash "$SANDBOX" $v 2>&1)$'\n' || vrc=$?
        (( vrc == 124 )) && WAITED+="${v:-usage} "
    done
    : > "$WORK/lock.log"
    OUT2=$(SANDBOX_LOCKED="$L" timeout 10 env "${LOCK_ENV[@]}" bash "$SANDBOX" status 2>&1); rc2=$?
    : > "$WORK/lock.release"
    wait "$HOLDER"
    check "while another run holds the lock, compose-file, the VM's verbs and the usage take none and go on" "|0|1|1" \
        "${WAITED% }|$(grep -c 'waiting for another run' <<< "$OUT")|$(grep -cx 'services:' <<< "$OUT")|$(grep -c '^A sandbox that runs the desktop of a JayOS checkout' <<< "$OUT")"
    check "  and so does the run the lock was taken for, SANDBOX_LOCKED naming it, which does not take it again" "0|0|1" \
        "$rc2|$(grep -c 'waiting for another run' <<< "$OUT2")|$(grep -c 'sandbox-session status$' "$WORK/lock.log")"

    # A run on the box under that hold, let go once the run says it waits, or
    # ten seconds on: the stand-in Podman says whether it was asked before
    # the hold ended or after.
    : > "$WORK/lock.log"
    held_until "$WORK/lock.release2"
    LOCK_MARK="$WORK/lock.release2" lock_run status > "$WORK/lock.out2" 2>&1 &
    RUN=$!
    for _ in $(seq 200); do
        grep -q 'waiting for another run' "$WORK/lock.out2" && break
        sleep 0.05
    done
    : > "$WORK/lock.release2"
    wait "$RUN"; rc=$?
    wait "$HOLDER"
    OUT=$(cat "$WORK/lock.out2")
    check "  while a verb on the box waits, says so, and runs once that run has ended" "0|1|0|1" \
        "$rc|$(grep -cxF "sandbox: waiting for another run on jayos-sandbox to end (its lock is $L)" <<< "$OUT")|$(grep -cx before "$WORK/lock.log")|$(grep -c 'sandbox-session status$' "$WORK/lock.log")"

    : > "$WORK/lock.pids"
    LOCK_LINGER="$WORK/lock.pids" lock_run status >/dev/null 2>&1
    flock -n "$L" true; FREE=$?
    LINGERING=$(grep -c . "$WORK/lock.pids")
    xargs kill < "$WORK/lock.pids" 2>/dev/null
    check "  and what a run leaves running holds no lock once the run has ended" "0|1" "$FREE|$(( LINGERING > 0 ))"

    : > "$WORK/lock.log"
    OUT=$(timeout 10 flock -o "$L" env -u SANDBOX_LOCKED "${LOCK_ENV[@]}" bash "$SANDBOX" status 2>&1); rc=$?
    check "  and a run its caller started under flock -o on the same file goes on under the caller's hold" "0|0|1" \
        "$rc|$(grep -c 'waiting for another run' <<< "$OUT")|$(grep -c 'sandbox-session status$' "$WORK/lock.log")"
else
    skip "the lock's waiting, and what holds it, not exercised: no flock here"
fi

# ── 3. the session: its mode, its verdicts ───────────────────────────────────
step "the session says which desktop it runs, and judges what it draws"

check "a render node runs Hyprland nested in sway" "full" "$(SANDBOX_DRI_DIR="$WORK/dri" in_session sandbox_mode)"
check "no render node runs the shell alone on sway" "shell" "$(SANDBOX_DRI_DIR="$WORK/nodri" in_session sandbox_mode)"
check "and SANDBOX_MODE=shell asks for that where there is one" "shell" \
    "$(SANDBOX_DRI_DIR="$WORK/dri" SANDBOX_MODE=shell in_session sandbox_mode)"

# PPMs: an output nothing drew on, one with a single pixel, and one with a
# bar along its top like the shell's, with its own shades.
python3 -I - "$WORK" <<'PYEND'
import sys
w, h = 200, 100
def ppm(name, px):
    open(f"{sys.argv[1]}/{name}.ppm", "wb").write(b"P6\n%d %d\n255\n" % (w, h) + bytes(px))
black = [0, 0, 0] * (w * h)
ppm("blank", black)
dot = list(black); dot[0:3] = [255, 255, 255]; ppm("dot", dot)
bar = list(black)
for y in range(0, 8):
    for x in range(w):
        i = (y * w + x) * 3
        bar[i:i + 3] = [30 + x % 40, 30 + y * 10, 60]
ppm("bar", bar)
PYEND
verdict() { in_session "ppm_has_content '$1' >/dev/null"; echo $?; }
check "a capture of nothing is blank, whatever grim's status" "1" "$(verdict "$WORK/blank.ppm")"
check "and so is one with a lone pixel" "1" "$(verdict "$WORK/dot.ppm")"
check "a bar along the top is content" "0" "$(verdict "$WORK/bar.ppm")"

# The pages walked are the control room's, all of them, in the sidebar's
# order -- held to the search index's copy, which its own suite holds to the
# panel's.
# Two habits the session shares with the machine it stands in for: Hyprland
# opens <config home>/hypr/hyprland.lua with no -c, as uwsm starts it, so a
# box whose hypr/ held another file never ran it; and a keyboard is held on
# sway's seat before the shell starts, or no layer there is given the
# keyboard and a widget's window has no control to hand the pad's keys to.
SESS=$(grep -vE '^[[:space:]]*#' "$SESSION")
UP=$(awk '/^up\(\) \{/ { f = 1 } f { print } f && /^\}$/ { exit }' <<< "$SESS")
check "the session's entry point is hypr/'s, and its Hyprland starts with no -c, as uwsm's does" "1|0|1" \
    "$(grep -cxF 'HYPR_ENTRY="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua"' <<< "$SESS")|$(grep -cE 'setsid Hyprland[^|>]*(-c|--config)' <<< "$UP")|$(grep -cE 'setsid Hyprland >' <<< "$UP")"
hold_at=$(grep -nE "while :; do wtype -s 3600000" <<< "$SESS" | head -1 | cut -d: -f1)
shell_at=$(grep -nE 'setsid quickshell -p "\$SHELL_QML" >' <<< "$SESS" | head -1 | cut -d: -f1)
check "the session holds a keyboard open before it starts the shell" "yes" \
    "$([[ -n "$hold_at" && -n "$shell_at" && "$hold_at" -lt "$shell_at" ]] && echo yes || echo "no: ${hold_at:-none} ${shell_at:-none}")"

IDS=$(XDG_CONFIG_HOME="$SRC/config" in_session page_ids)
INDEX_IDS=$(awk '/^export const PAGES: PageIndex\[\] = \[/ { on = 1; next } on && /^\];/ { exit } on' "$INDEX" \
    | grep -oE '^  \{ id: "[a-z0-9-]+"' | sed -E 's/.*"([^"]+)"/\1/')
check "every control room page is walked, in the sidebar's order" "$INDEX_IDS" "$IDS"
check "which is more than a handful" "1" "$(( $(grep -c . <<< "$IDS") >= 30 ))"

cat > "$WORK/shell.log" <<'LOGEND'
 WARN: Process failed to start, likely because the binary could not be found. Command: QList("/home/jay/.local/bin/jayos-usb", "watch")
 ERROR quickshell.service.pipewire.loop: Failed to connect pipewire context. Errno: 112
 WARN quickshell.service.notifications: Could not connect to DBus. Notification service will not work.
 WARN scene: QML FileView at @settings/SettingsPanel.qml[442:5]: Read of /home/jay/.cache/quickshell/settings/page failed: File does not exist.
LOGEND
check "an absent service, helper or file is no QML error" "" "$(in_session "qml_errors < '$WORK/shell.log'")"
printf ' WARN qml: file:///home/jay/.config/quickshell/osk/OskEmoji.js:212: TypeError: Cannot read property of undefined\n' >> "$WORK/shell.log"
printf ' WARN scene: file:///home/jay/.config/quickshell/settings/X.qml:3:1: Foo is not a type\n' >> "$WORK/shell.log"
check "a TypeError in a generated library and a missing type are" "2" "$(in_session "qml_errors < '$WORK/shell.log'" | grep -c .)"
printf ' WARN scene: QML QQuickImage at @movies/MovieWidget.qml[1424:41]: Error decoding: https://images.example/poster/img: Unsupported image format\n' >> "$WORK/shell.log"
check "and so is an image Qt cannot decode, in the form Quickshell logs it after the first" "3" "$(in_session "qml_errors < '$WORK/shell.log'" | grep -c .)"

# The ids are the groups' alone: a later `{ id:` in the panel, a model of
# something else, is not a page.
mkdir -p "$WORK/panel/quickshell/settings"
cat > "$WORK/panel/quickshell/settings/SettingsPanel.qml" <<'QMLEND'
Item {
    readonly property var groups: [
        { label: "", pages: [
                { id: "home", label: "Overview" },
                { id: "updates", label: "Updates" }
        ] }
    ]
    readonly property var other: [
                { id: "notapage", label: "A model of something else" }
    ]
}
QMLEND
check "the pages are the groups' ids, and nothing after them" "home updates" \
    "$(XDG_CONFIG_HOME="$WORK/panel" in_session page_ids | paste -sd' ')"

# Hyprland's verdict, as 0.57.0 printed it here: the lines after its marker,
# and its status.
cat > "$FAKES/Hyprland" <<'SHEND'
#!/usr/bin/env bash
printf 'DEBUG ]: [main] User-specified config location\n======== Config parsing result:\n'
if [[ -n "${HYPR_ERRORS:-}" ]]; then
    printf "/home/jay/.config/hypr/layout.lua:47: unknown config key 'master.always_center_master'\n"; exit 1
fi
printf 'config ok\n'
SHEND
chmod +x "$FAKES/Hyprland"
OUT=$(PATH="$FAKES:$PATH" in_session verify); rc=$?
check "a configuration Hyprland accepts reads ok" "0|config ok" "$rc|$OUT"
OUT=$(HYPR_ERRORS=1 PATH="$FAKES:$PATH" in_session verify); rc=$?
check "and one it does not, each error and a failure" "1|1" "$rc|$(grep -c "unknown config key" <<< "$OUT")"

WANT=$(in_session 'sed -nE "s/^\| Lua \|.* producing ([0-9]+) \`hl\.bind\` calls on .*/\1/p" "'"$SRC"'/docs/REVIEW.md" | head -1')
check "the bindings Hyprland is held to are the number docs/REVIEW.md's State table gives" \
    "1" "$(grep -cxE '[0-9]+' <<< "$WANT")"


# The sound server's devices: a stand-in pactl that records what it is asked
# and answers the lists a real one would.
AUDIO_STUB='load_state() { return 0; }
pactl() {
    printf "%s\n" "$*" >> "$PACTL_LOG"
    case "$1 ${2:-}" in
        "list sinks") printf "1\tsandbox_speakers\tPipeWire\n2\tsandbox_wh_1000xm5\tPipeWire\n" ;;
        "list modules") printf "536870913\tmodule-null-sink\tsink_name=sandbox_speakers sink_properties=device.description=Speakers\n536870914\tmodule-null-sink\tsink_name=sandbox_wh_1000xm5 sink_properties=device.description=\"WH-1000XM5\"\n536870915\tmodule-null-sink\tsink_name=sandbox_wh_1000xm5x\n" ;;
    esac
    return 0
}'
check "an output's name is made from its description, so drop finds what add made" "sandbox_wh_1000xm5|sandbox_sony_wh_1000xm5__jay_" \
    "$(in_session 'audio_sink_name "WH-1000XM5"')|$(in_session 'audio_sink_name "Sony WH-1000XM5 (Jay)"')"
OUT=$(PACTL_LOG="$WORK/pactl.log" in_session "$AUDIO_STUB"'
audio add "Sony XM5"')
check "add loads a null sink under that name, its description quoted" "1|1" \
    "$(grep -cF 'load-module module-null-sink sink_name=sandbox_sony_xm5 sink_properties=device.description="Sony XM5"' "$WORK/pactl.log")|$(grep -c 'added the output Sony XM5' <<< "$OUT")"
: > "$WORK/pactl.log"
OUT=$(PACTL_LOG="$WORK/pactl.log" in_session "$AUDIO_STUB"'
audio add WH-1000XM5')
check "and one there already is said, not loaded twice" "0|1" "$(grep -c 'load-module' "$WORK/pactl.log")|$(grep -c 'is there already' <<< "$OUT")"
: > "$WORK/pactl.log"
PACTL_LOG="$WORK/pactl.log" in_session "$AUDIO_STUB"'
audio drop WH-1000XM5' >/dev/null
check "drop unloads that module alone, not one whose name only begins the same" "unload-module 536870914" "$(grep '^unload-module' "$WORK/pactl.log")"
check "SANDBOX_AUDIO=0 starts no sound server, and says so" "1|0" \
    "$(SANDBOX_AUDIO=0 in_session 'pipewire() { echo started; }; start_audio' | grep -c 'SANDBOX_AUDIO=0')|$(SANDBOX_AUDIO=0 in_session 'pipewire() { echo started; }; start_audio' | grep -c started)"

check "the surfaces walked are the shell's list's ids, in its order" "applauncher volume wallpaper" \
    "$(in_session 'surface_ids' <<< '[{"id":"applauncher","desc":"A"},{"id":"volume","desc":"B","hasArg":false},{"id":"wallpaper","hasArg":true}]' | paste -sd' ')"
SESSION_CODE=$(grep -vE '^[[:space:]]*#' "$SESSION")
check "up keeps the shell awake once it answers, since its lock screen wants a password no one types here" "1" \
    "$(awk '/^up\(\) \{/ { f = 1 } f && /ipc call shell list/ { l = NR } f && /^    keep_awake / { d = NR } f && /^\}/ { exit } END { print (l && d > l) ? 1 : 0 }' <<< "$SESSION_CODE")"
check "and the acceptance list opens every one after the pages, failing on a QML error in any" "1|1" \
    "$(awk '/^accept\(\) \{/ { f = 1 } f && /out=\$\(pages / { p = NR } f && /out=\$\(surfaces / { s = NR } f && /^\}/ { exit } END { print (p && s > p) ? 1 : 0 }' <<< "$SESSION_CODE")|$(awk '/^surfaces\(\) \{/ { f = 1 } f { print } f && /^\}/ { exit }' <<< "$SESSION_CODE" | grep -c 'qml_errors')"


# The pointer: its protocol written out by hand, so its opcodes are held to
# the order of its own request table, which is the protocol's.
POINTER="$ASSETS/pointer.c"
P_TABLE=$(awk '/^static const struct wl_message pointer_requests\[\] = \{/ { f = 1; next } f && /^\};/ { exit } f' "$POINTER" \
    | grep -oE '\{"[a-z_]+"' | tr -d '{"' | paste -sd' ')
check "the virtual pointer's requests are the protocol's nine, in its order" \
    "motion motion_absolute button axis frame axis_source axis_stop axis_discrete destroy" "$P_TABLE"
# Each P_ constant as declared, beside the place its request has in the
# table: the two must be the same number for every one it sends.
P_ENUM=$(grep -oE 'P_[A-Z_]+ = [0-9]+' "$POINTER" | while read -r n _ v; do
    name=$(tr 'A-Z' 'a-z' <<< "${n#P_}")
    at=$(awk -v w="$name" '{ for (i = 1; i <= NF; i++) if ($i == w) print i - 1 }' <<< "$P_TABLE")
    printf '%s=%s/%s ' "$name" "$v" "${at:-none}"; done)
check "and each opcode it sends is that request's place in the table" \
    "motion_absolute=1/1 button=2/2 frame=4/4 axis_source=5/5 axis_discrete=7/7 destroy=8/8 " "$P_ENUM"
if command -v gcc >/dev/null 2>&1 && pkg-config --exists wayland-client 2>/dev/null; then
    # shellcheck disable=SC2046 # pkg-config's flags are words
    OUT=$(gcc -O2 -Wall -Wextra -Werror -o "$WORK/sandbox-pointer" "$POINTER" $(pkg-config --cflags --libs wayland-client) 2>&1); rc=$?
    check "it builds with every warning an error" "0|" "$rc|$OUT"
    OUT=$(WAYLAND_DISPLAY=sandbox-test-none XDG_RUNTIME_DIR="$WORK" "$WORK/sandbox-pointer" click 10 10 2>&1); rc=$?
    check "and with no compositor to reach it says so and exits 2" "2|1" "$rc|$(grep -c 'no Wayland display' <<< "$OUT")"
    OUT=$("$WORK/sandbox-pointer" fly 1 2>&1); rc=$?
    check "and a verb it does not know is refused" "1|1" "$rc|$(grep -c '^usage:' <<< "$OUT")"
else
    skip "the pointer's build not exercised: no gcc or libwayland headers here"
fi
mkdir -p "$WORK/ptr/state" && printf 'int main(void){return 0;}\n' > "$WORK/ptr/pointer.c"
PTR_STUB='load_state() { return 0; }
pkg-config() { return 0; }
gcc() { echo built >> "$PTR_LOG"; local o; while (( $# )); do [[ "$1" == -o ]] && o="$2"; shift; done; printf "#!/bin/sh\necho ran \"\$@\"\n" > "$o"; chmod +x "$o"; }'
ptr_run() { STATE="$WORK/ptr/state" SANDBOX_POINTER_SRC="$WORK/ptr/pointer.c" PTR_LOG="$WORK/ptr/log" \
    in_session "STATE=\"$WORK/ptr/state\"; $PTR_STUB
pointer $*"; }
OUT=$(ptr_run click 5 6)
check "the session builds the pointer the first time, and hands it the verb" "1|ran click 5 6" "$(grep -c built "$WORK/ptr/log")|$OUT"
ptr_run scroll 5 6 2 >/dev/null
check "and not again while the source is no newer" "1" "$(grep -c built "$WORK/ptr/log")"
touch -d '+2 seconds' "$WORK/ptr/pointer.c"
ptr_run move 5 6 >/dev/null
check "and again once it is" "2" "$(grep -c built "$WORK/ptr/log")"

# The output's size: sway's headless output resized through the IPC socket of
# the sway this session started, which is how the shell is drawn at 2560, 3360
# and 1760 by 1440 -- the 5120x1440 panel's picture-by-picture halves -- with
# no second compositor. A stand-in swaymsg records the socket and the command.
mkdir -p "$WORK/sz" && : > "$WORK/sz/sway-ipc.1000.42.sock" && : > "$WORK/sz/sway-ipc.1000.7.sock"
size_run() { # size_run <load_state body> <swaymsg status> <args>
    local up="$1" said="$2"; shift 2
    in_session "RUN=\"$WORK/sz\"; load_state() { $up; }
swaymsg() { echo \"\$SWAYSOCK \$*\" >> \"$WORK/sz/log\"; return $said; }
size $*"
}
: > "$WORK/sz/log"
OUT=$(size_run 'SWAY_PID=42; MODE=shell' 0 1760x1440 2>&1); rc=$?
check "size resizes the headless output through this session's sway, and says what it is" \
    "0|$WORK/sz/sway-ipc.1000.42.sock output HEADLESS-1 resolution 1760x1440|the output is 1760x1440" \
    "$rc|$(cat "$WORK/sz/log")|$OUT"
: > "$WORK/sz/log"
RCS=""
for bad in 1760 1760x 12x1440 1760x1440x2 '1760x1440;reboot' ''; do
    size_run 'SWAY_PID=42; MODE=shell' 0 "'$bad'" >/dev/null 2>&1; RCS+="$? "
done
check "and refuses anything but WIDTHxHEIGHT, sending sway nothing" "1 1 1 1 1 1 |" "$RCS|$(cat "$WORK/sz/log")"
OUT=$(size_run 'SWAY_PID=43; MODE=shell' 0 1760x1440 2>&1); rc=$?
check "a sway whose socket is not there is a 2, said, and no other sway's is used" "2|1|" \
    "$rc|$(grep -c 'its socket for pid 43' <<< "$OUT")|$(cat "$WORK/sz/log")"
OUT=$(size_run 'SWAY_PID=42; MODE=shell' 1 1760x1440 2>&1); rc=$?
check "sway refusing the size is a 1, said" "1|1" "$rc|$(grep -c 'sway refused 1760x1440' <<< "$OUT")"
OUT=$(size_run 'return 1' 0 1760x1440 2>&1); rc=$?
check "and a session that is not up is a 2" "2|not up" "$rc|$OUT"

# ── the design loop: what the sandbox carries for iterating on a surface ────
#
# The container's compose files carry the setup, tools,
# settings and fixes used for iterative design and testing: the stand-ins,
# streams, deploy, restart,
# frames and the drag that the network popup's, the control room's and the
# island mixer's rounds were run with, each held here against stand-ins.
step "the sandbox carries the design loop: stand-ins, streams, deploy, restart, frames"
# The session's assets are this repository's sandbox/, as in the box they are
# the copy delivered there, named once for every session run here.
export SANDBOX_ASSETS="$ASSETS"

# A socket a dead sway left is cleared, a live one's never.
mkdir -p "$WORK/sk"
: > "$WORK/sk/wayland-1"; : > "$WORK/sk/wayland-1.lock"
: > "$WORK/sk/wayland-2"; : > "$WORK/sk/wayland-2.lock"
: > "$WORK/sk/wayland-3"
if command -v flock >/dev/null 2>&1; then
    flock "$WORK/sk/wayland-2.lock" sleep 5 & holder=$!
    sleep 0.3
    in_session "RUN=\"$WORK/sk\"; clear_stale_sockets"
    kill "$holder" 2>/dev/null; wait "$holder" 2>/dev/null
    check "a socket beside a lock nobody holds is cleared; a held one's and one with no lock are kept" "wayland-2 wayland-2.lock wayland-3" \
        "$(ls "$WORK/sk" | paste -sd' ')"
else
    skip "the stale socket's clearing not exercised: no flock here"
fi
check "and up clears them before it notes the sockets there, so sway's reuse of a name is seen" "1" \
    "$(awk '/^up\(\) \{/ { f = 1 } f && /^    clear_stale_sockets$/ { c = NR } f && /local before; before=\$\(sockets\)/ && !b { b = NR } f && /^\}/ { exit } END { print (c && b > c) ? 1 : 0 }' <<< "$SESSION_CODE")"

# The helper directories: links to the real helpers, the stand-ins over three.
mkdir -p "$WORK/lb" "$WORK/pb" "$WORK/sst"
for f in jayos-wifi-scan jayos-eth-status jayos-usb; do printf '#!/bin/sh\necho real %s "$@"\n' "$f" > "$WORK/lb/$f"; chmod +x "$WORK/lb/$f"; done
for f in jayos-bluetooth jayos-audio-state other-tool; do printf '#!/bin/sh\necho real %s "$@"\n' "$f" > "$WORK/pb/$f"; chmod +x "$WORK/pb/$f"; done
cp -a "$WORK/lb" "$WORK/lb.before"
OUT=$(in_session "STATE=\"$WORK/sst\"; LOCAL_BIN=\"$WORK/lb\"; PKG_BIN=\"$WORK/pb\"; standin_env
printf '%s|%s|%s\n' \"\$QS_BIN_DIR\" \"\$QS_PKG_BIN_DIR\" \"\$SANDBOX_NET\"")
check "the shell is started with both helper directories this session made, and where the states go" \
    "$WORK/sst/bin|$WORK/sst/pkgbin|$WORK/sst/net" "$OUT"
check "every helper the real one, and the stand-ins over Wi-Fi's, the wire's and the pads'" \
    "$WORK/lb/jayos-usb|$ASSETS/standins/jayos-wifi-scan|$ASSETS/standins/jayos-eth-status|$ASSETS/standins/jayos-controllers" \
    "$(readlink "$WORK/sst/bin/jayos-usb")|$(readlink "$WORK/sst/bin/jayos-wifi-scan")|$(readlink "$WORK/sst/bin/jayos-eth-status")|$(readlink "$WORK/sst/bin/jayos-controllers")"
check "and of the packages' helpers jayos-* alone, Bluetooth's the stand-in" \
    "$WORK/pb/jayos-audio-state|$ASSETS/standins/jayos-bluetooth|no" \
    "$(readlink "$WORK/sst/pkgbin/jayos-audio-state")|$(readlink "$WORK/sst/pkgbin/jayos-bluetooth")|$([[ -e "$WORK/sst/pkgbin/other-tool" ]] && echo yes || echo no)"
check "and nothing installed is written over" "0" "$(diff -r "$WORK/lb" "$WORK/lb.before" >/dev/null; echo $?)"
OUT=$(SANDBOX_STANDINS=0 in_session "STATE=\"$WORK/sst0\"; standin_env; printf '[%s]\n' \"\${QS_BIN_DIR:-}\"")
check "SANDBOX_STANDINS=0 starts the shell with the real directories, and says so" "1|[]" \
    "$(grep -c 'SANDBOX_STANDINS=0' <<< "$OUT")|$(tail -1 <<< "$OUT")"
check "and up makes them before Hyprland, whose autostart starts the shell, and before the shell" "1" \
    "$(awk '/^up\(\) \{/ { f = 1 } f && /^    standin_env$/ { e = NR } f && /setsid Hyprland/ { h = NR } f && /setsid quickshell/ { q = NR } f && /^\}/ { exit } END { print (e && h > e && q > e) ? 1 : 0 }' <<< "$SESSION_CODE")"

# The stand-ins themselves: a chosen state answered, the real helper otherwise.
mkdir -p "$WORK/net"
standin() { # standin <name> [args...]: run it against $WORK/net and the fake helpers
    local n="$1"; shift
    SANDBOX_NET="$WORK/net" SANDBOX_REAL_BIN="$WORK/lb" SANDBOX_REAL_PKG_BIN="${REAL_PKG:-$WORK/pb}" "$ASSETS/standins/$n" "$@"
}
check "with no state chosen, Wi-Fi's and the wire's are the real helpers, arguments and all" \
    "real jayos-wifi-scan panel|real jayos-eth-status" "$(standin jayos-wifi-scan panel)|$(standin jayos-eth-status)"
cp "$ASSETS/network/wifi-crowded.json" "$WORK/net/wifi.json"; cp "$ASSETS/network/wired-connected.json" "$WORK/net/wired.json"
check "with one, the popup's question is answered from it" "0|0" \
    "$(standin jayos-wifi-scan panel | cmp -s - "$WORK/net/wifi.json"; echo $?)|$(standin jayos-eth-status | cmp -s - "$WORK/net/wired.json"; echo $?)"
check "and any other is still the real helper's" "real jayos-wifi-scan connect x|real jayos-eth-status parse" \
    "$(standin jayos-wifi-scan connect x)|$(standin jayos-eth-status parse)"
OUT=$(standin jayos-bluetooth watch); 
check "Bluetooth's with no state is the package's program where it is installed" "real jayos-bluetooth watch" "$OUT"
OUT=$(REAL_PKG="$WORK/nopkg" standin jayos-bluetooth watch 2>&1); rc=$?
check "and not installed where it is not, as on a machine without it" "127|1" "$rc|$(grep -c 'not installed' <<< "$OUT")"
cp "$ASSETS/network/bluetooth-two.json" "$WORK/net/bluetooth.json"
if command -v timeout >/dev/null 2>&1; then
    OUT=$(printf '{"id":"7","op":"connect","device":"x"}\n' | timeout 3 bash -c "$(declare -f standin); WORK='$WORK'; ASSETS='$ASSETS'; standin jayos-bluetooth watch" 2>&1)
    check "with one, watch answers each command ok by its id and prints the state a line at a time" "1|1" \
        "$(grep -cx '{"event":"reply","id":"7","op":"connect","ok":true,"error":"","message":""}' <<< "$OUT")|$(( $(grep -c '"event": *"state"' <<< "$OUT") >= 1 ))"
    check "each state line the fixture's JSON, whole" "0" \
        "$(grep -m1 '"event": *"state"' <<< "$OUT" | python3 -I -c 'import json,sys; json.loads(sys.stdin.read())' 2>/dev/null; echo $?)"
    N=$(timeout 2 bash -c "$(declare -f standin); WORK='$WORK'; ASSETS='$ASSETS'; standin jayos-bluetooth daemon" </dev/null | grep -c '"event": *"state"'); rc=${PIPESTATUS[0]}
    check "and daemon waits, as the real one does, rather than exiting to be started again" "124" "$rc"
    check "  printing its state once a second with nothing to read, not as fast as it can" "1" "$(( N >= 1 && N <= 3 ))"
else
    skip "the Bluetooth stand-in's watch not exercised: no timeout here"
fi

# The states: whole JSON, each in the shape its reader takes.
SHAPES=$(python3 -I - "$ASSETS/network" <<'PYEND'
import json, os, sys
d = sys.argv[1]
want = {"wifi": {"present", "power", "connected", "networks"},
        "wired": {"present", "power", "device", "cable", "connected"},
        "bluetooth": {"event", "version", "bluez", "adapters", "devices"}}
seen = {}
for f in sorted(os.listdir(d)):
    kind = f.split("-")[0]
    try:
        v = json.load(open(os.path.join(d, f)))
    except Exception as e:
        print("bad", f, e); continue
    if kind not in want or not want[kind] <= set(v):
        print("shape", f)
    seen.setdefault(kind, []).append(f[len(kind) + 1:-5])
for k in sorted(seen):
    print(k, " ".join(seen[k]))
PYEND
)
check "the states are whole JSON in their readers' shapes: Wi-Fi's five, the wire's three, Bluetooth's four" \
    "bluetooth none off one two|wifi connected crowded disconnected empty off|wired absent connected unplugged" \
    "$(paste -sd'|' <<< "$SHAPES")"
check "a crowded room is two dozen networks, and an adapter off has nothing connected" "24|0" \
    "$(python3 -I -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["networks"]))' "$ASSETS/network/wifi-crowded.json")|$(python3 -I -c 'import json,sys; print(sum(1 for x in json.load(open(sys.argv[1]))["devices"] if x.get("connected")))' "$ASSETS/network/bluetooth-off.json")"

# The verb that chooses them.
mkdir -p "$WORK/nst/pkgbin" "$WORK/nst/net"
net_run() { in_session "STATE=\"$WORK/nst\"; load_state() { return 0; }; network $*"; }
OUT=$(net_run wifi crowded); rc=$?
check "network copies the state it is named, and says so" "0|0|crowded|1" \
    "$rc|$(cmp -s "$WORK/nst/net/wifi.json" "$ASSETS/network/wifi-crowded.json"; echo $?)|$(cat "$WORK/nst/net/wifi.state")|$(grep -c '^wifi: crowded' <<< "$OUT")"
check "and lists what is chosen, the rest the real helpers" "wifi: crowded|wired: the real helper|bluetooth: the real helper" \
    "$(net_run | paste -sd'|')"
RCS=""; for bad in "wifi nope" "wifi ../wifi-off" "wifi Crowded" "wifi ''" "radio on"; do net_run $bad >/dev/null 2>&1; RCS+="$? "; done
check "a state that is not one, a path, another case, none, or another kind is refused" "1 1 1 1 1 " "$RCS"
check "and a refusal names the states there are" "1" "$(net_run wired nope 2>&1 | grep -c 'there are: absent connected unplugged')"
net_run real >/dev/null
check "real takes every choice away" "" "$(ls "$WORK/nst/net")"
# A session's state there, as an older sandbox-session's or SANDBOX_STANDINS=0's
# up leaves it: no helper directories in it.
mkdir -p "$WORK/nst-none/net"
OUT=$(in_session "STATE=\"$WORK/nst-none\"; load_state() { return 0; }; network wifi off" 2>&1); rc=$?
check "and a session started without the stand-ins is told to restart, not given a state nothing reads" "2|1" "$rc|$(grep -c 'restart it' <<< "$OUT")"

# The pads' stand-in: the snapshot of a state chosen, the real helper's
# where none is; a watch that writes the state file whatever is chosen, and
# takes a state chosen after it started; and events as pads come and go.
mkdir -p "$WORK/pnet" "$WORK/plb"
printf '#!/bin/sh\nif [ "$1" = "" ]; then echo "{\\"count\\": 0, \\"controllers\\": [], \\"primary\\": null}"; else echo "real $*"; fi\n' > "$WORK/plb/jayos-controllers"
chmod +x "$WORK/plb/jayos-controllers"
padstand() { SANDBOX_NET="$WORK/pnet" SANDBOX_REAL_BIN="$WORK/plb" XDG_RUNTIME_DIR="$WORK/prun" "$ASSETS/standins/jayos-controllers" "$@"; }
check "with no pad chosen, the pads' helper is the real one, arguments and all" "real --all" "$(padstand --all)"
cp "$ASSETS/pads/xbox.json" "$WORK/pnet/pad.json"
check "with one, its snapshot, as the real one prints it" "0" "$(padstand | cmp -s - "$WORK/pnet/pad.json"; echo $?)"
rm -f "$WORK/pnet/pad.json"
if command -v timeout >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
    ( timeout 7 bash -c "$(declare -f padstand); WORK='$WORK'; ASSETS='$ASSETS'; padstand --watch" & sleep 1
      python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["count"], list(d)[-1])' "$WORK/prun/quickshell/controllers/state.json" > "$WORK/pw1" 2>&1
      cp "$ASSETS/pads/dualsense.json" "$WORK/pnet/pad.json"; sleep 3
      python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["count"], d["primary"]["kind"])' "$WORK/prun/quickshell/controllers/state.json" > "$WORK/pw2" 2>&1
      wait ) >/dev/null 2>&1
    check "the watch writes the real helper's state where none is chosen, updated last" "0 updated" "$(cat "$WORK/pw1")"
    check "  and a pad chosen after it started, within its two seconds" "1 playstation" "$(cat "$WORK/pw2")"
    rm -f "$WORK/pnet/pad.json"
    ( timeout 8 bash -c "$(declare -f padstand); WORK='$WORK'; ASSETS='$ASSETS'; padstand --events" > "$WORK/pev" 2>&1 & sleep 1
      cp "$ASSETS/pads/dualsense.json" "$WORK/pnet/pad.json"; sleep 3
      cp "$ASSETS/pads/xbox.json" "$WORK/pnet/pad.json"; sleep 3; wait ) >/dev/null 2>&1
    check "the events say a pad arriving, and one replaced by another, as the real ones do" \
        "playstation:|xbox:playstation" \
        "$(python3 -I -c '
import json, sys
for l in open(sys.argv[1]):
    d = json.loads(l)
    print(",".join(p["kind"] for p in d["connected"]) + ":" + ",".join(p["kind"] for p in d["disconnected"]))' "$WORK/pev" | paste -sd'|')"
else
    skip "the pads' watch and events not exercised: no timeout or python3 here"
fi
PADS=$(python3 -I - "$ASSETS/pads" <<'PYEND'
import json, os, sys
for f in sorted(os.listdir(sys.argv[1])):
    d = json.load(open(os.path.join(sys.argv[1], f)))
    ok = d["count"] == len(d["controllers"]) and d["primary"] == d["controllers"][0]
    print(f[:-5] + ("" if ok else "!") + ":" + ",".join(p["kind"] for p in d["controllers"]))
PYEND
)
check "the pads' states: a DualSense, an Xbox pad and both, each counted and its first the primary" \
    "dualsense:playstation|two:playstation,xbox|xbox:xbox" "$(paste -sd'|' <<< "$PADS")"

# The verbs that choose a pad and a posture.
mkdir -p "$WORK/pst/pkgbin" "$WORK/pst/net" "$WORK/prt"
pad_run() { in_session "STATE=\"$WORK/pst\"; RUN=\"$WORK/prt\"; load_state() { return 0; }; $*"; }
OUT=$(pad_run pad two); rc=$?
check "pad copies the state it is named, and says so" "0|0|two|1" \
    "$rc|$(cmp -s "$WORK/pst/net/pad.json" "$ASSETS/pads/two.json"; echo $?)|$(cat "$WORK/pst/net/pad.state")|$(grep -c '^pad: two' <<< "$OUT")"
RCS=""; for bad in "nope" "../pads/two" "Two"; do pad_run pad "$bad" >/dev/null 2>&1; RCS+="$? "; done
check "  and refuses a state that is not one, a path, or another case, naming those there are" "1 1 1 |1" \
    "$RCS|$(pad_run pad nope 2>&1 | grep -c 'there are: dualsense two xbox')"
pad_run pad real >/dev/null
check "  and real takes it away" "" "$(ls "$WORK/pst/net")"
pad_run posture tablet >/dev/null; T1=$(cat "$WORK/prt/quickshell/tablet-mode")
pad_run posture laptop >/dev/null; T2=$(cat "$WORK/prt/quickshell/tablet-mode")
pad_run posture real >/dev/null
check "posture writes the switch's word where the bar reads it, and real takes it away" "on|off|absent" \
    "$T1|$T2|$([[ -e "$WORK/prt/quickshell/tablet-mode" ]] && echo present || echo absent)"
check "  and refuses another word" "1" "$(pad_run posture slate >/dev/null 2>&1; echo $?)"

# Quick Resume's stand-ins (sandbox/standins/jayos-game-freeze and
# jayos-steam-library): the real helper, arguments and all, with no game
# chosen; with one, the state answered and changed as the real helper would.
if command -v jq >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
    mkdir -p "$WORK/gnet" "$WORK/glb"
    printf '#!/bin/sh\necho "real freeze $*"\n' > "$WORK/glb/jayos-game-freeze"
    printf '#!/bin/sh\necho "real library $*"\n' > "$WORK/glb/jayos-steam-library"
    chmod +x "$WORK/glb/jayos-game-freeze" "$WORK/glb/jayos-steam-library"
    gstand() { local n="$1"; shift; SANDBOX_NET="$WORK/gnet" SANDBOX_REAL_BIN="$WORK/glb" "$ASSETS/standins/$n" "$@"; }
    check "with no game chosen, the freeze and library helpers are the real ones, arguments and all" \
        "real freeze status|real library list" "$(gstand jayos-game-freeze status)|$(gstand jayos-steam-library list)"
    python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); [g.update(since=1000) or g.pop("ago") for g in d["games"]]; json.dump(d, open(sys.argv[2], "w"))' \
        "$ASSETS/games/two.json" "$WORK/gnet/game.json"
    check "with one, the games as the real helper prints them, and the library's names" \
        "game-620.scope:frozen,game-1245620.scope:frozen|Portal 2,Elden Ring|real library art 620" \
        "$(gstand jayos-game-freeze status | jq -r 'map(.scope + ":" + .state) | join(",")')|$(gstand jayos-steam-library list | jq -r 'map(.name) | join(",")')|$(gstand jayos-steam-library art 620)"
    gstand jayos-game-freeze thaw game-620.scope
    T1=$(gstand jayos-game-freeze status | jq -r 'map(.state) | join(",")')
    gstand jayos-game-freeze thaw game-9.scope 2>/dev/null; R1=$?
    gstand jayos-game-freeze quit game-620.scope
    T2=$(gstand jayos-game-freeze status | jq -r 'map(.scope) | join(",")')
    gstand jayos-game-freeze quit game-9.scope 2>/dev/null; R2=$?
    check "thaw sets one game running, quit takes it away, and either refuses a scope it does not hold" \
        "running,frozen|game-1245620.scope|1|1" "$T1|$T2|$R1|$R2"
    gstand jayos-game-freeze freeze 4300 --appid=70; gstand jayos-game-freeze freeze 4400
    gstand jayos-game-freeze freeze nope 2>/dev/null; R3=$?
    check "freeze adds a frozen game under its appid's scope, or its pid's with none, and refuses a pid that is not one" \
        "game-1245620.scope,game-70.scope:70:4300,game-pid4400.scope::4400|2" \
        "$(gstand jayos-game-freeze status | jq -r 'map(.scope + (if .scope == "game-1245620.scope" then "" else ":" + .appid + ":" + (.pids[0] | tostring) end)) | join(",")')|$R3"
    gstand jayos-game-freeze thaw
    check "  thaw with no scope sets every game running, and force-quit ends nothing and says ok" \
        "running,running,running|0" "$(gstand jayos-game-freeze status | jq -r 'map(.state) | join(",")')|$(gstand jayos-game-freeze force-quit 4300; echo $?)"
    GAMES=$(python3 -I - "$ASSETS/games" <<'PYEND'
import json, os, re, sys
for f in sorted(os.listdir(sys.argv[1])):
    d = json.load(open(os.path.join(sys.argv[1], f)))
    names = {e["appid"] for e in d["library"]}
    ok = all(re.fullmatch(r"game-([0-9]+|pid[0-9]+)\.scope", g["scope"]) and g["state"] == "frozen"
             and g["pids"] and int(g["ago"]) >= 0 and (g["appid"] == "" or g["appid"] in names) for g in d["games"])
    print(f[:-5] + ("" if ok else "!") + ":" + str(len(d["games"])))
PYEND
)
    check "the game states: one, two, one with no cover and one with a long name, each game frozen and in its library" \
        "long:1|noart:1|one:1|two:2" "$(paste -sd'|' <<< "$GAMES")"

    # The verb that chooses a game.
    mkdir -p "$WORK/gst/pkgbin" "$WORK/gst/net"
    game_run() { in_session "STATE=\"$WORK/gst\"; SHELL_QML=/nonexistent; load_state() { return 0; }; quickshell() { return 1; }; $*"; }
    OUT=$(game_run game two 2>&1); rc=$?
    NOW=$(date +%s)
    check "game draws the state it is named: each game's since from its ago, a PNG cover for each, and says so" \
        "0|two|ok|2|1|1" \
        "$rc|$(cat "$WORK/gst/net/game.state")|$(jq -r --argjson now "$NOW" 'if ([.games[].since] | map($now - . ) | (.[0] >= 7400 and .[0] < 7460 and .[1] >= 95 and .[1] < 155)) then "ok" else "off" end' "$WORK/gst/net/game.json")|$(jq -r '[.library[].art | select(. != "")] | map(select(test("/covers/[0-9]+\\.png$"))) | length' "$WORK/gst/net/game.json")|$(head -c 8 "$WORK/gst/net/covers/620.png" | od -An -tx1 | tr -d ' \n' | grep -c '^89504e470d0a1a0a$')|$(grep -c '^game: two (2 suspended)$' <<< "$OUT")"
    RCS=""; for bad in "nope" "../games/two" "Two"; do game_run game "$bad" >/dev/null 2>&1; RCS+="$? "; done
    check "  and refuses a state that is not one, a path, or another case, naming those there are" "1 1 1 |1" \
        "$RCS|$(game_run game nope 2>&1 | grep -c 'there are: long noart one two')"
    game_run game real >/dev/null
    check "  and real takes it away, covers and all" "" "$(ls "$WORK/gst/net")"
else
    skip "the game stand-ins and verb not exercised: no jq or python3 here"
fi

# The island's progress, stood in for (sandbox/standins/jayos-steam-downloads,
# the Bluetooth stand-in's transfers, and `progress`): the real watcher with
# no state chosen; with one, the download written where the real one writes
# its own, and kept running; a transfer merged into the Bluetooth state; and
# the verb writing each part where its reader looks.
if command -v jq >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
    mkdir -p "$WORK/snet" "$WORK/sbin" "$WORK/srun"
    printf '#!/bin/sh\necho "real downloads $*"\n' > "$WORK/sbin/jayos-steam-downloads"
    chmod +x "$WORK/sbin/jayos-steam-downloads"
    sstand() { SANDBOX_NET="$WORK/snet" SANDBOX_REAL_BIN="$WORK/sbin" XDG_RUNTIME_DIR="$WORK/srun" "$ASSETS/standins/jayos-steam-downloads" "$@"; }
    check "with no download chosen, the Steam watcher is the real one, arguments and all" \
        "real downloads --watch --interval 2" "$(sstand --watch --interval 2)"
    jq '.steam' "$ASSETS/progress/stack.json" > "$WORK/snet/steam.json"
    check "  with one, asked once, the download as the state holds it" "Portal 2|50" \
        "$(sstand | jq -r '.name + "|" + (.percent | tostring)')"
    sstand --watch --interval 2 & SPID=$!
    for _ in 1 2 3 4 5 6 7 8 9 10; do [[ -s "$WORK/srun/quickshell/steam/state.json" ]] && break; sleep 0.3; done
    ALIVE=$(kill -0 "$SPID" 2>/dev/null && echo running || echo gone)
    kill "$SPID" 2>/dev/null; wait "$SPID" 2>/dev/null
    check "  and watched, written where the real watcher writes, and still running, as the island needs" \
        "downloading|running" "$(jq -r .state "$WORK/srun/quickshell/steam/state.json" 2>/dev/null)|$ALIVE"

    cp "$ASSETS/network/bluetooth-one.json" "$WORK/snet/bluetooth.json"
    jq '.transfers' "$ASSETS/progress/stack.json" > "$WORK/snet/bluetooth-transfers.json"
    BT=$(SANDBOX_NET="$WORK/snet" timeout 3 "$ASSETS/standins/jayos-bluetooth" watch < /dev/null | head -n 1)
    check "a transfer chosen is in the Bluetooth stand-in's state, as the daemon lists it" "IMG_2041.HEIC|active" \
        "$(jq -r '.transfers[0].file + "|" + .transfers[0].status' <<< "$BT")"
    rm -f "$WORK/snet/bluetooth-transfers.json"
    check "  and none, the state's own" "0" \
        "$(SANDBOX_NET="$WORK/snet" timeout 3 "$ASSETS/standins/jayos-bluetooth" watch < /dev/null | head -n 1 | jq '.transfers | length')"

    # Each state: a download as the watcher writes one, installs as the
    # runner writes its lines, transfers as the daemon lists them.
    STATES=$(python3 -I - "$ASSETS/progress" <<'PYEND'
import json, os, sys
for f in sorted(os.listdir(sys.argv[1])):
    d = json.load(open(os.path.join(sys.argv[1], f)))
    ok = True
    s = d.get("steam")
    if s is not None:
        ok &= s.get("state") in ("downloading", "paused", "staging", "committing", "validating") and isinstance(s.get("percent"), int)
    for i in d.get("installs", {}).values():
        ok &= i.get("status") in ("running", "queued") and "at" not in i
    for t in d.get("transfers", []):
        ok &= t.get("status") == "active" and t.get("direction") in ("in", "out")
    print(f[:-5] + ("" if ok else "!") + ":" + "".join(k[0] for k in ("steam", "installs", "transfers") if d.get(k)))
PYEND
)
    check "the progress states, each read as its source writes it" \
        "download:s|installs:i|many:sit|paused:s|stack:sit|transfer:t" "$(paste -sd'|' <<< "$STATES")"

    mkdir -p "$WORK/pst/bin"
    NOW=$(date +%s)
    OUT=$(pad_run progress stack); rc=$?
    LAZY="$WORK/prt/quickshell/lazy-install/state.json"
    check "progress writes the download, the installs a day ahead and the transfer, and says so" \
        "0|Portal 2|obsidian|ahead|IMG_2041.HEIC|stack|1" \
        "$rc|$(jq -r .name "$WORK/pst/net/steam.json")|$(jq -r 'keys | join(",")' "$LAZY")|$(jq -r --argjson now "$NOW" 'if (.obsidian.at - $now) > 80000 then "ahead" else "stale" end' "$LAZY")|$(jq -r '.[0].file' "$WORK/pst/net/bluetooth-transfers.json")|$(cat "$WORK/pst/net/progress.state")|$(grep -c '^progress: stack' <<< "$OUT")"
    check "  and says a transfer needs a Bluetooth state where none is chosen" "1" \
        "$(grep -c 'no Bluetooth state is chosen' <<< "$OUT")"
    pad_run progress download >/dev/null
    check "  a state with no transfer or install takes the last one's away" "absent|{}" \
        "$([[ -e "$WORK/pst/net/bluetooth-transfers.json" ]] && echo present || echo absent)|$(jq -c . "$LAZY")"
    RCS=""; for bad in "nope" "../progress/stack" "Stack"; do pad_run progress "$bad" >/dev/null 2>&1; RCS+="$? "; done
    check "  refuses a state that is not one, a path, or another case, naming those there are" "1 1 1 |1" \
        "$RCS|$(pad_run progress nope 2>&1 | grep -c 'there are: download installs many paused stack transfer')"
    pad_run progress off >/dev/null
    check "  and off takes them all away" "absent|absent|{}" \
        "$([[ -e "$WORK/pst/net/steam.json" ]] && echo present || echo absent)|$([[ -e "$WORK/pst/net/progress.state" ]] && echo present || echo absent)|$(jq -c . "$LAZY")"
    rmdir "$WORK/pst/bin" 2>/dev/null
else
    skip "the island's progress stand-ins and verb not exercised: no jq or python3 here"
fi

# ci-lines (sandbox/ci-lines.sh): a gate job's log, as GitHub serves it,
# cut back into the three logs the job recorded and handed to the checkout's
# tools/ci-gate.sh, here a stand-in that says what it was given. gh is a
# stand-in too, serving a log made here in GitHub's shape.
mkdir -p "$WORK/cil/bin" "$WORK/cil/jayos/tools/ci"
: > "$WORK/cil/jayos/tools/ci/gate-baseline.txt"
cat > "$WORK/cil/jayos/tools/ci-gate.sh" <<'STUB'
#!/usr/bin/env bash
verb=$1; shift
[[ "$verb" == compare ]] && shift
if [[ "$verb" == baseline ]]; then
    printf '# image: %s\n# mirror: %s\n# taken: %s\n' "$CI_IMAGE" "$ARCH_MIRROR" "$GITHUB_SHA"
fi
for f in "$@"; do printf '%s:%s\n' "$(basename "$f" .log)" "$(paste -sd',' "$f")"; done
STUB
{
    for step in apply check jayos-check; do
        echo "2026-12-08T01:00:00.0000000Z ##[group]Run sudo podman exec arch tools/ci/arch-setup.sh record $step './x' </dev/null"
        echo "2026-12-08T01:00:00.0000001Z env:"
        echo "2026-12-08T01:00:00.0000002Z   ARCH_MIRROR: https://archive.example/repos/2026/12/05/\$repo/os/\$arch"
        echo "2026-12-08T01:00:00.0000003Z   CI_IMAGE: docker.io/library/archlinux:base-devel@sha256:00"
        echo "2026-12-08T01:00:00.0000004Z ##[endgroup]"
        printf '2026-12-08T01:00:01.0000000Z \033[32m  ok   %s fine\033[0m\n' "$step"
        echo "2026-12-08T01:00:02.0000000Z exit 0"
    done
    echo "2026-12-08T01:00:03.0000000Z ##[group]Run something after"
} > "$WORK/cil/job.log"
cat > "$WORK/cil/bin/gh" <<STUB
#!/usr/bin/env bash
case "\$*" in
    "api repos/Jadocee/jayos/actions/jobs/77 --jq .id") echo 77 ;;
    "api repos/Jadocee/jayos/actions/jobs/77 --jq .head_sha") echo abcdef0123456789 ;;
    "api repos/Jadocee/jayos/actions/jobs/77/logs") cat "$WORK/cil/job.log" ;;
    "api repos/Jadocee/jayos/actions/runs/5/jobs?per_page=50 --jq "*) echo 77 ;;
    *) exit 1 ;;
esac
STUB
chmod +x "$WORK/cil/bin/gh" "$WORK/cil/jayos/tools/ci-gate.sh"
cil() { PATH="$WORK/cil/bin:$PATH" bash "$ASSETS/ci-lines.sh" "$@"; }
OUT=$(cil 5 "$WORK/cil/jayos" "$WORK/cil/out"); rc=$?
check "ci-lines finds a run's gate job, cuts each recorded step's output back out, its colour and timestamps off" \
    "0|apply:  ok   apply fine,exit 0|jayos-check:  ok   jayos-check fine,exit 0" \
    "$rc|$(grep '^apply:' <<< "$OUT")|$(grep '^jayos-check:' <<< "$OUT")"
check "  and writes a baseline with the run's image, mirror and commit, read from the log and the job" \
    "docker.io/library/archlinux:base-devel@sha256:00|https://archive.example/repos/2026/12/05/\$repo/os/\$arch|abcdef0123456789" \
    "$(sed -n 's/^# image: //p' "$WORK/cil/out/gate-baseline.txt")|$(sed -n 's/^# mirror: //p' "$WORK/cil/out/gate-baseline.txt")|$(sed -n 's/^# taken: //p' "$WORK/cil/out/gate-baseline.txt")"
RCS=""
cil 9 "$WORK/cil/jayos" "$WORK/cil/out9" >/dev/null 2>&1; RCS+="$? "
cil x "$WORK/cil/jayos" >/dev/null 2>&1; RCS+="$? "
cil 5 "$WORK/cil/nojayos" >/dev/null 2>&1; RCS+="$? "
head -n 7 "$WORK/cil/job.log" > "$WORK/cil/short.log"; cp "$WORK/cil/short.log" "$WORK/cil/job.log"
cil 5 "$WORK/cil/jayos" "$WORK/cil/out2" >/dev/null 2>&1; RCS+="$?"
check "  and could not run, 2, for no such job, an id that is no number, no checkout, or a log with a step missing" \
    "2 2 2 2" "$RCS"

# The CPU's stand-in (sandbox/standins/jayos-cpu) and the verb that
# chooses one: the real helper, arguments and all, with none chosen; with one,
# the real helper reading the state's tree through QS_CPU_ROOT.
mkdir -p "$WORK/cnet" "$WORK/clb"
printf '#!/bin/sh\necho "real cpu $* root=${QS_CPU_ROOT:-none}"\n' > "$WORK/clb/jayos-cpu"; chmod +x "$WORK/clb/jayos-cpu"
cstand() { SANDBOX_NET="$WORK/cnet" SANDBOX_REAL_BIN="$WORK/clb" "$ASSETS/standins/jayos-cpu" "$@"; }
C1=$(cstand status); mkdir -p "$WORK/cnet/cpu-root"; C2=$(cstand epp power)
check "the CPU stand-in is the real helper, with the chosen state's tree as its root where there is one" \
    "real cpu status root=none|real cpu epp power root=$WORK/cnet/cpu-root" "$C1|$C2"
check "  and is a program of its own, never written through the helpers' links" "1|0" \
    "$([[ -f "$ASSETS/standins/jayos-cpu" && ! -L "$ASSETS/standins/jayos-cpu" ]] && echo 1)|$(grep -cE '>[[:space:]]*"\$bin/' <<< "$(grep -vE '^[[:space:]]*#' "$SESSION")")"
if command -v jq >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
    CPUS=$(python3 -I - "$ASSETS/cpu" <<'PYEND'
import json, os, sys
for f in sorted(os.listdir(sys.argv[1])):
    d = json.load(open(os.path.join(sys.argv[1], f)))
    ok = d["policies"] > 0 and d["epp"] in d["epps"] and d["governor"] in d["governors"] and d["boost"]["kind"] in ("cpufreq", "intel_pstate")
    print(f[:-5] + ("" if ok else "!") + ":" + d["vendor"])
PYEND
)
    check "the CPU states: a Ryzen and an Intel hybrid, each choosing values it offers" \
        "intel:GenuineIntel|ryzen:AuthenticAMD" "$(paste -sd'|' <<< "$CPUS")"
    mkdir -p "$WORK/cst/pkgbin" "$WORK/cst/net"
    cpu_run() { in_session "STATE=\"$WORK/cst\"; load_state() { return 0; }; $*"; }
    OUT=$(cpu_run cpu intel); rc=$?
    T="$WORK/cst/net/cpu-root"
    check "cpu builds the state's tree: a policy per thread, turbo on as no_turbo 0, the hybrid's lists, coretemp, the services" \
        "0|intel|20|0|0-11|12-19|coretemp|58000|1|1" \
        "$rc|$(cat "$WORK/cst/net/cpu.state")|$(ls -d "$T"/sys/devices/system/cpu/cpufreq/policy* | wc -l)|$(cat "$T/sys/devices/system/cpu/intel_pstate/no_turbo")|$(cat "$T/sys/devices/cpu_core/cpus")|$(cat "$T/sys/devices/cpu_atom/cpus")|$(cat "$T/sys/class/hwmon/hwmon0/name")|$(cat "$T/sys/class/hwmon/hwmon0/temp1_input")|$([[ -f "$T/usr/lib/systemd/system/thermald.service" ]] && echo 1)|$(grep -c '^cpu: intel (13th Gen Intel(R) Core(TM) i7-13800H)' <<< "$OUT")"
    # What runs, answered by the state's own systemctl, through the stand-in.
    printf '#!/bin/sh\nfor u in thermald.service intel_lpmd.service; do printf "%%s=%%s " "$u" "$(systemctl is-active "$u")"; done\nsystemctl restart thermald.service; echo "restart=$?"\n' > "$WORK/clb/jayos-cpu"
    SANDBOX_NET="$WORK/cst/net" SANDBOX_REAL_BIN="$WORK/clb" "$ASSETS/standins/jayos-cpu" > "$WORK/cst-sys.out" 2>/dev/null
    check "  and what runs is answered as systemd prints it, for is-active alone" \
        "thermald.service=active intel_lpmd.service=inactive restart=1" "$(cat "$WORK/cst-sys.out")"
    cpu_run cpu ryzen >/dev/null
    check "  and a Ryzen's: boost in cpufreq, amd_pstate's mode, k10temp, and none of the Intel tree left" \
        "1|active|k10temp|absent|absent" \
        "$(cat "$T/sys/devices/system/cpu/cpufreq/boost")|$(cat "$T/sys/devices/system/cpu/amd_pstate/status")|$(cat "$T/sys/class/hwmon/hwmon0/name")|$([[ -e "$T/sys/devices/cpu_atom" ]] && echo present || echo absent)|$([[ -e "$T/.bin" ]] && echo present || echo absent)"
    RCS=""; for bad in "nope" "../cpu/intel" "Intel"; do cpu_run cpu "$bad" >/dev/null 2>&1; RCS+="$? "; done
    check "  and refuses a state that is not one, a path, or another case, naming those there are" "1 1 1 |1" \
        "$RCS|$(cpu_run cpu nope 2>&1 | grep -c 'there are: intel ryzen')"
    cpu_run cpu real >/dev/null
    check "  and real takes it away" "" "$(ls "$WORK/cst/net")"
else
    skip "the CPU states and verb not exercised: no jq or python3 here"
fi

# The displays' stand-in (sandbox/standins/hyprctl) and the verb that
# chooses them: the state's answer to `monitors -j`, an Apply recorded, and
# everything else the real hyprctl, which with no Hyprland says so.
if command -v jq >/dev/null 2>&1; then
    mkdir -p "$WORK/mnet" "$WORK/mreal"
    printf '#!/bin/sh\necho "real hyprctl $*"\n' > "$WORK/mreal/hyprctl"; chmod +x "$WORK/mreal/hyprctl"
    mh() { SANDBOX_NET="$WORK/mnet" PATH="$ASSETS/standins:$WORK/mreal:/usr/bin:/bin" "$ASSETS/standins/hyprctl" "$@"; }
    H1=$(mh monitors -j)
    cp "$ASSETS/monitors/two.json" "$WORK/mnet/monitors.json"
    H2=$(mh monitors -j | jq -r 'map(.name) | join(",")'); H3=$(mh eval 'hl.monitor({})'); H4=$(mh workspaces)
    check "the hyprctl stand-in is the real one with no state, and the state's displays and a recorded Apply with one" \
        "real hyprctl monitors -j|DP-1,DP-2|ok|eval hl.monitor({})|real hyprctl workspaces" \
        "$H1|$H2|$H3|$(cat "$WORK/mnet/hyprctl.log")|$H4"
    MS=$(for f in "$ASSETS"/monitors/*.json; do jq -r --arg f "$(basename "$f" .json)" \
        'if (type == "array") and (length > 0) and all(.[]; (.name | type) == "string" and (.width > 0) and (.availableModes | length > 0))
         then $f else "\($f)!" end' "$f"; done | paste -sd'|')
    check "  the states: a laptop with one beside it, one alone and two, each a list of displays with modes" \
        "laptop|single|two" "$MS"
    mkdir -p "$WORK/mst/net" "$WORK/mst/path" "$WORK/mst/pkgbin"
    mon_run() { in_session "STATE=\"$WORK/mst\"; load_state() { return 0; }; $*"; }
    OUT=$(mon_run monitors laptop); rc=$?
    check "  monitors chooses one, named by its displays, and real takes it away" \
        "0|laptop|eDP-1,DP-3|1|" \
        "$rc|$(cat "$WORK/mst/net/monitors.state")|$(jq -r 'map(.name) | join(",")' "$WORK/mst/net/monitors.json")|$(mon_run monitors nope >/dev/null 2>&1; echo $?)|$(mon_run monitors real >/dev/null; ls "$WORK/mst/net")"
else
    skip "the monitors states and verb not exercised: no jq here"
fi

# The scene: Quick Resume's screen, which only Hyprland brings up, drawn by
# its own quickshell from sandbox/scenes/. Every variable the verb
# hands it, the scene reads; and a surface it has no scene for is refused.
SCENE_QML="$ASSETS/scenes/QuickResumeScene.qml"
SENT=$(grep -oE 'SCENE_[A-Z]+=' "$SESSION" | sed 's/=$//' | sort -u | paste -sd' ')
READ=$(grep -oE 'Quickshell\.env\("SCENE_[A-Z]+"\)' "$SCENE_QML" | grep -oE 'SCENE_[A-Z]+' | sort -u | paste -sd' ')
check "the scene reads every variable the verb hands it" "SCENE_ARMED SCENE_FOCUS SCENE_FRAME SCENE_GAME SCENE_PAD|$SENT" "$READ|$READ"
check "  counts a pad only where one is named, as the card needs for a pad's buttons" "1" \
    "$(grep -cF 'ShellState.padsConnected = pad !== "" ? 1 : 0;' "$SCENE_QML")"
# By the refusal's own words as well as its status: past the arguments the
# verb fails for want of a shell here, which a status alone cannot tell apart.
RCS=""; for args in "nope" "quickresume focus=7" "quickresume pad=keyboard" "quickresume loud"; do
    OUT=$(in_session "STATE=\"$WORK/scn\"; load_state() { return 0; }; scene $args" 2>&1); rc=$?
    RCS+="$rc:$(grep -cE "^usage: sandbox-session scene |^scene: '${args#* }' is not " <<< "$OUT") "; done
check "  and a surface with no scene, a focus past Quit, a pad family it does not draw and a word it does not know are refused" \
    "1:1 1:1 1:1 1:1 " "$RCS"

# Streams under an application's name, against a paplay and a pactl that record.
# A program, not a function: the stream is started through setsid, which
# runs what it is given from PATH.
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "$PAPLAY_LOG"\nexec sleep 30\n' > "$FAKES/paplay"
chmod +x "$FAKES/paplay"
STREAM_STUB='load_state() { return 0; }
pactl() { [[ "$1" == info ]] && return 0; printf "%s\n" "$*" >> "$PACTL_LOG"; }'
st_run() { PATH="$FAKES:$PATH" PACTL_LOG="$WORK/st.pactl" PAPLAY_LOG="$WORK/st.paplay" in_session "STATE=\"$WORK/stst\"; $STREAM_STUB
audio $*"; }
# Dead or a zombie: a killed stream's parent is gone, and whoever adopts it
# reaps it in its own time.
alive() { [[ -n "$1" ]] && kill -0 "$1" 2>/dev/null && [[ "$(awk '{ print $3 }' "/proc/$1/stat" 2>/dev/null)" != Z ]] && echo alive || echo dead; }
OUT=$(st_run play Spotify); sleep 0.3
check "play starts a stream as that application, with its icon and a media name" "1|1" \
    "$(grep -cF -- '--property=application.name=Spotify --property=application.icon_name=spotify --property=media.name=Spotify' "$WORK/st.paplay")|$(grep -c 'playing a stream as Spotify' <<< "$OUT")"
LISTED='stream_levels() { echo "Spotify: 100%"; }'
st_listed() { PATH="$FAKES:$PATH" PACTL_LOG="$WORK/st.pactl" PAPLAY_LOG="$WORK/st.paplay" in_session "STATE=\"$WORK/stst\"; $STREAM_STUB
$LISTED
audio $*"; }
check "and a second play of it is said, not started twice" "1|1" \
    "$(st_listed play Spotify | grep -c 'playing already')|$(grep -c . "$WORK/st.paplay")"
OLD_PID=$(cat "$WORK/stst/streams/Spotify.pid" 2>/dev/null)
OUT=$(st_run play Spotify); sleep 0.3
check "but one whose server no longer lists it -- a restart's -- is ended and started again" "1|2|dead" \
    "$(grep -c 'playing a stream as Spotify' <<< "$OUT")|$(grep -c . "$WORK/st.paplay")|$(alive "$OLD_PID")"
PID=$(cat "$WORK/stst/streams/Spotify.pid" 2>/dev/null)
OUT=$(st_run stop Spotify); sleep 0.2
check "stop ends that stream, by its own pid" "1|dead" "$(grep -c 'stopped the stream Spotify' <<< "$OUT")|$(alive "${PID:-}")"
st_run play Firefox >/dev/null; sleep 0.3
FPID=$(cat "$WORK/stst/streams/Firefox.pid" 2>/dev/null)
PATH="$FAKES:$PATH" in_session "STATE=\"$WORK/stst\"; load_state() { SWAY_PID=2147483646; HYPR_PID=; return 0; }; pkill() { :; }; down" >/dev/null 2>&1; sleep 0.2
check "and down ends the session's streams with its sound server" "dead|0" "$(alive "$FPID")|$(ls "$WORK/stst/streams" | grep -c '\.pid$')"
RCS=""; for bad in "play" "play 'a;b'" "play '\$(id)'" "stop Nobody"; do st_run $bad >/dev/null 2>&1; RCS+="$? "; done
check "a name with a shell's characters in it, none, or a stream not playing is refused" "1 1 1 1 " "$RCS"
LEVELS=$(in_session 'pactl() { cat <<"PAEND"
Sink Input #86
	Driver: PipeWire
	Mute: no
	Volume: front-left: 16384 /  25% / -36.12 dB,   front-right: 16384 /  25% / -36.12 dB
	Properties:
		application.name = "Spotify"
Sink Input #92
	Mute: yes
	Volume: front-left: 65536 / 100% / 0.00 dB,   front-right: 65536 / 100% / 0.00 dB
	Properties:
		application.name = "Firefox"
PAEND
}; stream_levels')
check "the streams are listed by application, with their level and mute, as a drag is checked against" "Spotify: 25%|Firefox: 100%, muted" \
    "$(paste -sd'|' <<< "$LEVELS")"

# deploy: files under the tree's shell, by path, and nothing else.
mkdir -p "$WORK/dtree/island" "$WORK/dcfg/quickshell/island"
echo new > "$WORK/dtree/island/Island.qml"; echo old > "$WORK/dcfg/quickshell/island/Island.qml"; echo secret > "$WORK/outside"
dep_run() { XDG_CONFIG_HOME="$WORK/dcfg" in_session "TREE_QS=\"$WORK/dtree\"; deploy $*"; }
OUT=$(dep_run island/Island.qml); rc=$?
check "deploy copies a file of the tree's shell over the installed one, by its path, and says a restart reads it" "0|new|1" \
    "$rc|$(cat "$WORK/dcfg/quickshell/island/Island.qml")|$(grep -c 'sandbox-session restart' <<< "$OUT")"
RCS=""; for bad in "../outside" "/etc/passwd" "island/../../outside" "island/Nope.qml" "''" ""; do dep_run $bad >/dev/null 2>&1; RCS+="$? "; done
check "a path out of it, an absolute one, one that is not there, or none is refused" "1 1 1 1 1 1 " "$RCS"
echo old > "$WORK/dcfg/quickshell/island/Island.qml"
check "and a refusal copies nothing, the paths before it included" "1|old|no" \
    "$(dep_run island/Island.qml ../outside >/dev/null 2>&1; echo $?)|$(cat "$WORK/dcfg/quickshell/island/Island.qml")|$([[ -e "$WORK/dcfg/outside" ]] && echo yes || echo no)"

# keep_awake: the call made until the status says awake twice, since the
# idle service's own read of its files, after its load, undid a call made
# before it. A stand-in status that says awake from its third read on.
ka_run() { # ka_run <reads before awake>: keep_awake over a stand-in quickshell, its calls written down
    : > "$WORK/ka.log"; printf '0' > "$WORK/ka.n"
    in_session "sleep() { return 0; }
        quickshell() { printf '%s\n' \"\$*\" >> '$WORK/ka.log'
            if [[ \"\$*\" == *'idle status' ]]; then
                n=\$(( \$(cat '$WORK/ka.n') + 1 )); printf '%s' \"\$n\" > '$WORK/ka.n'
                (( n > $1 )) && printf '{\"stayAwake\":true}' || printf '{\"stayAwake\":false}'
            fi; return 0; }
        keep_awake"
}
ka_run 2 >/dev/null 2>&1; rc=$?
check "keep_awake calls again until the status says awake twice running, and stops there" "0|3|4" \
    "$rc|$(grep -c 'idle disable$' "$WORK/ka.log")|$(grep -c 'idle status$' "$WORK/ka.log")"
OUT=$(ka_run 99 2>&1); rc=$?
check "  and says so, 1, where it never does, after ten calls" "1|10|1" \
    "$rc|$(grep -c 'idle disable$' "$WORK/ka.log")|$(grep -c 'would not stay off after 10 tries' <<< "$OUT")"

# A running shell reloads what deploy copies, and the reload forgets the idle
# cycle up turned off: the reload's own line is waited for, and the cycle
# turned off after it, and not where no reload comes.
mkdir -p "$WORK/dstate"
dep_live() { # dep_live <reloads: 1|0>: deploy over a shell whose log the stand-in sleep grows where it reloads
    printf 'INFO: Configuration Loaded\n' > "$WORK/dstate/quickshell.out"; : > "$WORK/dipc.log"
    XDG_CONFIG_HOME="$WORK/dcfg" in_session "STATE='$WORK/dstate'; TREE_QS='$WORK/dtree'; load_state() { return 0; }
        quickshell() { printf '%s\n' \"\$*\" >> '$WORK/dipc.log'; [[ \"\$*\" == *'idle status' ]] && printf '{\"stayAwake\":true}'; return 0; }
        sleep() { [[ '$1' == 1 ]] && printf 'INFO: Reloading configuration...\nINFO: Configuration Loaded\n' >> '$WORK/dstate/quickshell.out'; return 0; }
        deploy island/Island.qml"
}
OUT=$(dep_live 1); rc=$?
check "over a running shell, deploy waits for its reload and turns the idle cycle off after it, said" "0|1|1" \
    "$rc|$(grep -c 'ipc call idle disable$' "$WORK/dipc.log")|$(grep -c 'the shell reloaded them, and is kept awake again' <<< "$OUT")"
OUT=$(dep_live 0); rc=$?
check "  and where no reload comes, it calls nothing and says a restart reads them" "0|0|1" \
    "$rc|$(grep -c 'idle' "$WORK/dipc.log")|$(grep -c 'sandbox-session restart' <<< "$OUT")"

# frames: N captures, numbered, a grim that records what it is given.
fr_run() { in_session "load_state() { return 0; }; grim() { printf '%s\n' \"\$*\" >> '$WORK/grim.log'; : > \"\${@: -1}\"; }; frames $*"; }
OUT=$(fr_run "'$WORK/fr'" 3 0 "'640,0 1280x700'"); rc=$?
check "frames takes N captures, numbered in order, at the geometry given" "0|frame-001.png frame-002.png frame-003.png|3" \
    "$rc|$(ls "$WORK/fr" | paste -sd' ')|$(grep -c '^-g 640,0 1280x700 ' "$WORK/grim.log")"
RCS=""; for bad in "'$WORK/fr2' 0 10" "'$WORK/fr2' 201 10" "'$WORK/fr2' x 10" "'$WORK/fr2' 2 -5" "'$WORK/fr2' 2 10 '1280x700'"; do fr_run $bad >/dev/null 2>&1; RCS+="$? "; done
check "and refuses a count outside 1 to 200, an interval that is not one, and a geometry that is not grim's" "1 1 1 1 1 " "$RCS"

# restart: down and up again at the size the output has now.
mkdir -p "$WORK/rs" && : > "$WORK/rs/sway-ipc.1000.42.sock"
OUT=$(in_session "RUN=\"$WORK/rs\"; load_state() { SWAY_PID=\$\$; return 0; }
: > \"$WORK/rs/sway-ipc.1000.\$\$.sock\"
swaymsg() { printf '[{\"name\":\"HEADLESS-1\",\"current_mode\":{\"width\":3360,\"height\":1440}}]'; }
down() { echo down >&2; }; up() { echo \"up at \$SIZE\"; }
backdrop_now() { :; }
restart" 2>&1)
# backdrop_now stood in, here and below: it reads the box's own record, so
# with a backdrop up in the box that runs this suite the case restarted it,
# and failed on the second Quickshell it could not start.
check "restart brings the session down and up at the output's current size, not SIZE's" "down|up at 3360x1440" "$(paste -sd'|' <<< "$OUT")"
OUT=$(in_session "load_state() { return 1; }; down() { echo down >&2; }; up() { echo \"up at \$SIZE\"; }; backdrop_now() { :; }; SIZE=1920x1080; restart" 2>&1)
check "and a session that was not up comes up at SIZE's" "down|up at 1920x1080" "$(paste -sd'|' <<< "$OUT")"
OUT=$(in_session "load_state() { return 1; }; down() { echo down >&2; }; up() { echo \"up at \$SIZE\"; }; backdrop_now() { echo photo; }; backdrop() { echo \"backdrop \$1\"; }; SIZE=1920x1080; restart" 2>&1)
check "and a backdrop up before it is put back after it" "down|up at 1920x1080|backdrop photo" "$(paste -sd'|' <<< "$OUT")"

# The session's settings, handed to an exec where they are set out here: an
# exec takes none of the caller's environment.
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "$ENGINE_LOG"\nexit 0\n' > "$FAKES/passengine"; chmod +x "$FAKES/passengine"; as_podman "$FAKES/passengine" >/dev/null
: > "$WORK/pass.log"
PATH="$WORK/engines/passengine:$PATH" ENGINE_LOG="$WORK/pass.log" SANDBOX_SIZE=2560x1440 SANDBOX_STANDINS=0 SANDBOX_UID=1000 SANDBOX_GID=1000 \
    bash "$SANDBOX" status >/dev/null 2>&1
check "a session setting set out here reaches the session, and none that is not" "1|1|0" \
    "$(grep -c -- '-e SANDBOX_SIZE=2560x1440' "$WORK/pass.log")|$(grep -c -- '-e SANDBOX_STANDINS=0' "$WORK/pass.log")|$(grep -c -- '-e SANDBOX_MODE' "$WORK/pass.log")"

# The proxy as the host has it now, handed to every exec: one on the host's
# loopback can come back on another port, and the container's copy from
# create pointed at nothing.
: > "$WORK/proxy.log"
HTTPS_PROXY=http://127.0.0.1:4321 https_proxy=http://127.0.0.1:4321 PATH="$WORK/engines/passengine:$PATH" ENGINE_LOG="$WORK/proxy.log" \
    SANDBOX_UID=1000 SANDBOX_GID=1000 bash "$SANDBOX" status >/dev/null 2>&1
check "every exec is handed the proxy the host has now" "1|1" \
    "$(grep -c -- '-e https_proxy=http://127.0.0.1:4321' "$WORK/proxy.log")|$(grep -c -- '-e HTTPS_PROXY=http://127.0.0.1:4321' "$WORK/proxy.log")"
OUT=$(SANDBOX_UID=1000 SANDBOX_GID=1000 SANDBOX_DRI_DIR="$WORK/nodri" in_sandbox 'create_args rootful')
check "the container runs an init that reaps, as its PID 1" "1" "$(grep -cx -- '--init' <<< "$OUT")"
OUT=$(SANDBOX_UID=1000 SANDBOX_GID=1000 SANDBOX_DRI_DIR="$WORK/nodri" SANDBOX_CACHE="$WORK/cache" in_sandbox 'compose_file rootful')
check "  and the compose file says it" "1" "$(grep -cx '    init: true' <<< "$OUT")"

# The gate: run as root in the box, as the image's ci, never making one.
: > "$WORK/gate.log"
PATH="$WORK/engines/passengine:$PATH" ENGINE_LOG="$WORK/gate.log" SANDBOX_UID=1000 SANDBOX_GID=1000 \
    bash "$SANDBOX" gate abc123 >/dev/null 2>&1
check "the host's gate delivers the sandbox's files to the box first, then runs its copy of gate.sh as root, at the ref given" "1|1" \
    "$(grep -cE -- '^exec -i -u 0 .*jayos-sandbox bash /usr/local/share/jayos-sandbox/gate\.sh abc123$' "$WORK/gate.log")|$(awk '/\/usr\/local\/bin\/sandbox-session$/ && !d { d = NR } /gate\.sh abc123$/ && !g { g = NR } END { print (d && g && d < g) ? 1 : 0 }' "$WORK/gate.log")"
GATE="$ASSETS/gate.sh"
if [[ $EUID -ne 0 ]]; then
    OUT=$(bash "$GATE" 2>&1); rc=$?
    check "  which refuses to run as anyone but root, saying how it is run" "2|1" "$rc|$(grep -c 'run as root inside the container' <<< "$OUT")"
else
    skip "the gate's refusal of a user not exercised: this run is root"
fi
CODE_GATE=$(grep -vE '^[[:space:]]*#' "$GATE")
# The command's name in a variable, as the suites hold notify-send's: written
# out, it is a line jayos-check notifycheck finds an account made on.
MAKE_USER="user""add"
check "  makes no account, and refuses where the image made none" "0|1" \
    "$(grep -cE "\\b($MAKE_USER|adduser)\\b" <<< "$CODE_GATE")|$(grep -c 'no user ci; the image makes one' <<< "$CODE_GATE")"
check "  runs CI's steps with no terminal, and compares with the commit's own baseline" "1|1|1" \
    "$(grep -cF 'tools/ci/arch-setup.sh record "${step%%|*}" "${step#*|}" </dev/null' <<< "$CODE_GATE")|$(grep -cF 'compare_sorted tools/ci-gate.sh tools/ci/gate-baseline.txt "$CI_LOGS"/*.log; rc=$?' <<< "$CODE_GATE")|$(grep -cE '^for step in "apply\|./install.sh --apply" "check\|./install.sh --check" "jayos-check\|jayos-check all ~/.config"; do$' <<< "$CODE_GATE")"
check "  with a runner's umask, not the exec's 0000, so the clone's modes are git's" "1" "$(grep -cx 'umask 022' <<< "$CODE_GATE")"
check "  and the image makes its user" "1" "$(grep -cx "RUN $MAKE_USER -m -U -s /bin/bash ci" "$ASSETS/Containerfile")"

# The fetch before CI's steps, through the gate's library mode, with
# stand-ins for getent, runuser, cargo and pnpm: as ci, from the checkout,
# through the proxy in both spellings and nothing else of the caller's,
# cargo's then pnpm's, each tried whatever the other did, and never the
# gate's failure. pnpm's writes the virtual store and record a real fetch
# writes under ts/node_modules, which install.sh read as an install, so the
# checkout is held to having none after it but one it had before.
PF="$WORK/prefetch"
mkdir -p "$PF/bin" "$PF/home/.local/bin" "$PF/co/ts"
cat > "$PF/bin/getent" <<PF_END
#!/bin/bash
[[ "\$*" == "passwd ci" && ! -e "$PF/no-ci" ]] && echo "ci:x:1001:1001::$PF/home:/bin/bash"
exit 0
PF_END
cat > "$PF/bin/runuser" <<PF_END
#!/bin/bash
echo "runuser \$1 \$2 \$3" >> "$PF/log"
shift 3
exec "\$@"
PF_END
for tool in cargo pnpm; do
    cat > "$PF/home/.local/bin/$tool" <<PF_END
#!/bin/bash
echo "$tool \$*|\$PWD|\${https_proxy:-}|\${HTTPS_PROXY:-}|\${HOME:-}|\${USER:-}|\${PF_CANARY:-none}" >> "$PF/log"
[[ "$tool" == pnpm && -d ts ]] && mkdir -p ts/node_modules/.pnpm && : > ts/node_modules/.modules.yaml
[[ -e "$PF/$tool-fails" ]] && exit 1
exit 0
PF_END
done
chmod +x "$PF/bin/"* "$PF/home/.local/bin/"*
prefetch_run() { # prefetch_run <https_proxy> <HTTPS_PROXY> [checkout]: what it said, then its status
    : > "$PF/log"
    (
        export PATH="$PF/bin:$PATH" PF_CANARY=leaked https_proxy="$1" HTTPS_PROXY="$2" SANDBOX_GATE_LIB=1
        # shellcheck source=../sandbox/gate.sh
        source "$GATE"
        prefetch "${3:-$PF/co}"
    ) 2>&1 | sed -E 's/ \([0-9]{2}:[0-9]{2}:[0-9]{2}\)$/ (T)/'
    echo "status ${PIPESTATUS[0]}"
}
PROXY="http://proxy.test:3128"
PF_FETCHED="$PF/co|$PROXY|$PROXY|$PF/home|ci|none"
OUT=$(prefetch_run "" "")
check "the gate's fetch: with no proxy, nothing is fetched and nothing said" "status 0|0" "$OUT|$(grep -c . "$PF/log")"
OUT=$(prefetch_run "$PROXY" "")
check "  with one, cargo's then pnpm's, as ci, from the checkout, through the proxy in both spellings and nothing else of the caller's" \
    "runuser -u ci --|cargo fetch --locked --manifest-path rust/Cargo.toml --quiet|$PF_FETCHED|pnpm --dir ts fetch --frozen-lockfile --silent|$PF_FETCHED|gate: fetch, through the proxy (T)|status 0" \
    "$(paste -sd'|' "$PF/log")|$(paste -sd'|' <<< "$OUT")"
check "  and the checkout left with no ts/node_modules, which the fetch made" "0" \
    "$(find "$PF/co" -path '*/node_modules*' | grep -c .)"
mkdir -p "$PF/co/ts/node_modules/kept"
OUT=$(prefetch_run "$PROXY" "")
check "  but one it had before the fetch kept" "1|status 0" \
    "$(find "$PF/co/ts/node_modules" -maxdepth 1 -name kept | grep -c .)|$(tail -n 1 <<< "$OUT")"
rm -rf "${PF:?}/co/ts/node_modules"
OUT=$(prefetch_run "" "http://upper.test:3128")
check "  the proxy named in capitals alone reaching both" "2|status 0" \
    "$(grep -c '|http://upper.test:3128|http://upper.test:3128|' "$PF/log")|$(tail -n 1 <<< "$OUT")"
touch "$PF/cargo-fails"
OUT=$(prefetch_run "$PROXY" "")
check "  a cargo that fails said, pnpm still tried, and the gate going on" "1|1|status 0" \
    "$(grep -c '^pnpm ' "$PF/log")|$(grep -cx 'gate: could not fetch through the proxy: cargo; the steps say what that leaves out' <<< "$OUT")|$(tail -n 1 <<< "$OUT")"
touch "$PF/pnpm-fails"
OUT=$(prefetch_run "$PROXY" "")
check "  both failing named together" "1|status 0" \
    "$(grep -cx 'gate: could not fetch through the proxy: cargo pnpm; the steps say what that leaves out' <<< "$OUT")|$(tail -n 1 <<< "$OUT")"
rm -f "$PF/cargo-fails"
OUT=$(prefetch_run "$PROXY" "")
check "  and pnpm's alone after cargo's fetch" "1|1|status 0" \
    "$(grep -c '^cargo ' "$PF/log")|$(grep -cx 'gate: could not fetch through the proxy: pnpm; the steps say what that leaves out' <<< "$OUT")|$(tail -n 1 <<< "$OUT")"
check "  a pnpm fetch that fails leaving no ts/node_modules either" "0" \
    "$(find "$PF/co" -path '*/node_modules*' | grep -c .)"
rm -f "$PF/pnpm-fails"
OUT=$(prefetch_run "$PROXY" "" "$PF/nowhere")
check "  a checkout it cannot enter fetching nothing, said" "0|1|status 0" \
    "$(grep -cE '^(cargo|pnpm) ' "$PF/log")|$(grep -cx "gate: cannot enter $PF/nowhere, so nothing was fetched" <<< "$OUT")|$(tail -n 1 <<< "$OUT")"
touch "$PF/no-ci"
OUT=$(prefetch_run "$PROXY" "")
check "  and with no ci to fetch as, nothing run, and that said" "0|1|status 0" \
    "$(grep -c . "$PF/log")|$(grep -cx 'gate: ci has no home, so nothing was fetched' <<< "$OUT")|$(tail -n 1 <<< "$OUT")"
rm -f "$PF/no-ci"
check "  the run fetching once, after ci owns the checkout and before the first step" "1|1" \
    "$(grep -cx 'prefetch "$W/jayos"' <<< "$CODE_GATE")|$(awk '/^tools\/ci\/arch-setup\.sh person / && !a { a = NR } /^prefetch "\$W\/jayos"$/ && !p { p = NR } /^for step in / && !f { f = NR } END { print (a && p && f && a < p && p < f) ? 1 : 0 }' <<< "$CODE_GATE")"

# suites and mutate, over a tree made here.
mkdir -p "$WORK/st/tools"
printf '#!/bin/bash\necho "  3 passed"\n' > "$WORK/st/tools/test-good.sh"
printf '#!/bin/bash\necho "  1 passed, 1 failed"; exit 1\n' > "$WORK/st/tools/test-broken.sh"
printf '#!/bin/bash\necho "nothing to examine"; exit 2\n' > "$WORK/st/tools/test-unrun.sh"
st() { in_session "SRC=\"$WORK/st\"; STATE=\"$WORK/sts\"; $*"; }
OUT=$(st suites good unrun broken nope); rc=$?
check "suites runs each and says its status and tally, and an unknown name is said" "1|good 0 3 passed|unrun 2|broken 1 1 passed, 1 failed|nope no suite tools/test-nope.sh" \
    "$rc|$(sed -n 1,4p <<< "$OUT" | sed -E 's/ +/ /g; s/ $//' | paste -sd'|')"
st suites good unrun >/dev/null; R1=$?; st suites good >/dev/null; R2=$?
check "  0 when every one passed, 2 when one could not run and none failed, and each log kept" "2|0|1" \
    "$R1|$R2|$(grep -c '3 passed' "$WORK/sts/suites/good.log")"
# --summary: a suite that skipped a case, and one that stopped before its tally.
printf '#!/bin/bash\necho "  skip the drawn cases not exercised: no X server"\necho "  2 passed, 1 not exercised"\n' > "$WORK/st/tools/test-partial.sh"
printf '#!/bin/bash\necho "  ok   one"\necho "  fail two"\necho "line 9: lua: command not found"\nexit 1\n' > "$WORK/st/tools/test-crash.sh"
OUT=$(st suites --summary good unrun broken partial crash nope); rc=$?
check "suites --summary: each one's status and the last line saying what it found, or its last line, then a count" \
    "1|good 0 3 passed|unrun 2 nothing to examine|broken 1 1 passed, 1 failed|partial 0 2 passed, 1 not exercised|crash 1 fail two|nope no suite tools/test-nope.sh|6 suites: 2 passed, 3 failed (broken crash nope), 1 could not run (unrun); logs in $WORK/sts/suites" \
    "$rc|$(sed -E 's/ +/ /g; s/ $//' <<< "$OUT" | paste -sd'|')"
OUT=$(st suites --summary good unrun); R1=$?; OUT+="|$(st suites --summary good)"; R2=$?
st suites --summary >/dev/null 2>&1; R3=$?
check "  with the suites' own statuses, the count saying which could not run, and a usage with no names" \
    "2|0|1|2 suites: 1 passed, 0 failed, 1 could not run (unrun); logs in $WORK/sts/suites|1 suite: 1 passed, 0 failed, 0 could not run; logs in $WORK/sts/suites" \
    "$R1|$R2|$R3|$(grep -E '^[0-9]+ suites?: ' <<< "${OUT//|/$'\n'}" | paste -sd'|')"
mkdir -p "$WORK/mt/tools" "$WORK/mt/rust" "$WORK/mt/ts"
printf 'colour = "green"\nsize = 4\n' > "$WORK/mt/thing.conf"
printf '#!/bin/bash\ngrep -q "^colour = \\"green\\"$" thing.conf\n' > "$WORK/mt/tools/test-thing.sh"
cat > "$WORK/mutations.json" <<'JSON'
[{"name": "colour", "file": "thing.conf", "old": "green", "new": "blue"},
 {"name": "size", "file": "thing.conf", "old": "size = 4", "new": "size = 5"},
 {"name": "absent", "file": "thing.conf", "old": "weight", "new": "mass"}]
JSON
mt() { in_session "SRC=\"$WORK/mt\"; TMPDIR=\"$WORK/mtmp\"; $*"; }
mkdir -p "$WORK/mtmp"
OUT=$(mt mutate thing "$WORK/mutations.json"); rc=$?
check "mutate: the baseline first, then each mutation caught, missed or not applied, the tree left as it was" \
    "1|1|colour caught (exit 1)|size MISSED (exit 0)|absent not applied (0 matches)|green" \
    "$rc|$(grep -c '^baseline: ' <<< "$OUT")|$(grep -vE '^baseline' <<< "$OUT" | sed -E 's/ +/ /g' | paste -sd'|')|$(sed -n 's/^colour = "\(.*\)"$/\1/p' "$WORK/mt/thing.conf")"
check "  over a copy of the run's own, gone once it ends" "0" "$(find "$WORK/mtmp" -mindepth 1 -maxdepth 1 | grep -c .)"
# Two runs into one box at once, as two worktrees' runs are: each its own
# copy, so neither empties the other's tree under it.
printf '#!/bin/bash\nsleep 1; grep -q "^colour = \\"green\\"$" thing.conf\n' > "$WORK/mt/tools/test-thing.sh"
mt mutate thing "$WORK/mutations.json" > "$WORK/mt-a.out" 2>&1 & MA=$!
mt mutate thing "$WORK/mutations.json" > "$WORK/mt-b.out" 2>&1 & MB=$!
wait "$MA"; RA=$?; wait "$MB"; RB=$?
check "  and two at once each say their own, with nothing left behind" "1|1|colour caught (exit 1)|colour caught (exit 1)|0" \
    "$RA|$RB|$(grep -h '^colour' "$WORK/mt-a.out" | sed -E 's/ +/ /g')|$(grep -h '^colour' "$WORK/mt-b.out" | sed -E 's/ +/ /g')|$(find "$WORK/mtmp" -mindepth 1 -maxdepth 1 | grep -c .)"
printf '#!/bin/bash\ngrep -q "^colour = \\"green\\"$" thing.conf\n' > "$WORK/mt/tools/test-thing.sh"
printf 'colour = "red"\n' > "$WORK/mt/thing.conf"
OUT=$(mt mutate thing "$WORK/mutations.json"); rc=$?
check "  and over a suite that fails as the tree is, refuses to say anything" "2|1|0" \
    "$rc|$(grep -c 'does not pass over the tree as it is' <<< "$OUT")|$(grep -c 'caught\|MISSED' <<< "$OUT")"

# The pad's input: a node the daemon reads, and buttons pressed into it.
OUT=$(in_session "STATE=\"$WORK/pin\"; pad input on")
check "pad input on makes a DualSense's node: a FIFO for its device, the buttons it has, its vendor" \
    "1|7fff000000000000 0 0 0 0|054c|1" \
    "$([[ -p "$WORK/pin/input/dev/input/event70" ]] && echo 1)|$(cat "$WORK/pin/input/sys/class/input/event70/device/capabilities/key")|$(cat "$WORK/pin/input/sys/class/input/event70/device/id/vendor")|$(grep -c 'from the next restart' <<< "$OUT")"
OUT=$(in_session "STATE=\"$WORK/pin\"; ASSETS=\"$ASSETS\"; LOCAL_BIN=\"$WORK/plb2\"; PKG_BIN=\"$WORK/ppb2\"; standin_env >/dev/null; printf '%s' \"\${QS_INPUT_ROOT:-}\"")
check "  which the session hands the daemon as its input root" "$WORK/pin/input" "$OUT"
HOLDER=$(cat "$WORK/pin/input/holder.pid" 2>/dev/null)
check "  and holds open for writing, so the daemon's reads wait rather than spin on end of file" "1|1" \
    "$([[ -n "$HOLDER" ]] && kill -0 "$HOLDER" 2>/dev/null && echo 1)|$(ls -l "/proc/$HOLDER/fd" 2>/dev/null | grep -c 'event70$')"
if command -v timeout >/dev/null 2>&1; then
    ( timeout 10 cat "$WORK/pin/input/dev/input/event70" > "$WORK/frames.bin" ) & reader=$!
    sleep 0.3
    in_session "STATE=\"$WORK/pin\"; pad press south down" >/dev/null 2>&1; rc=$?
    sleep 0.3; kill "$reader" 2>/dev/null; wait "$reader" 2>/dev/null
    check "pad press writes each button down and up, each with its report: south, then the d-pad's down" \
        "0|1:304:1 0:0:0 1:304:0 0:0:0 3:17:1 0:0:0 3:17:0 0:0:0" \
        "$rc|$(python3 -I -c 'import struct, sys; d = open(sys.argv[1], "rb").read(); print(" ".join("%d:%d:%d" % struct.unpack("<HHi", d[i + 16:i + 24]) for i in range(0, len(d), 24)))' "$WORK/frames.bin")"
else
    skip "pad press's frames not exercised: no timeout here"
fi
RCS=""; for args in "press" "press kick" "hold south" "hold south long"; do
    in_session "STATE=\"$WORK/pin\"; pad $args" >/dev/null 2>&1; RCS+="$? "; done
check "  and refuses no button, a button it does not know, and a hold with no time" "1 1 1 1 " "$RCS"
in_session "STATE=\"$WORK/pin\"; pad input off" >/dev/null
check "pad input off takes the node and its holder away, and a press then says how to make one" "0|0|2" \
    "$([[ -e "$WORK/pin/input" ]] && echo 1 || echo 0)|$([[ "$(awk '{ print $3 }' "/proc/$HOLDER/stat" 2>/dev/null)" =~ ^[^Z]$ ]] && echo 1 || echo 0)|$(in_session "STATE=\"$WORK/pin\"; pad press south" >/dev/null 2>&1; echo $?)"

# The node is a DualSense's, rumble and all, and the daemon is started with
# tools/lib/ff-record.c preloaded, which writes down each pulse it plays
# there (docs/SANDBOX.md). A stand-in daemon says whether the
# recorder is mapped into it.
if command -v cc >/dev/null 2>&1; then
    mkdir -p "$WORK/plb3"
    printf '#!/bin/bash\nif grep -q ff-record "/proc/$$/maps"; then echo 1; else echo 0; fi > %q\n' \
        "$WORK/preloaded" > "$WORK/plb3/jayos-osk-controller"
    chmod +x "$WORK/plb3/jayos-osk-controller"
    OUT=$(SANDBOX_FF_RECORD_SRC="$SRC/tools/lib/ff-record.c" in_session "STATE=\"$WORK/pff\"; pad input on")
    DEV="$WORK/pff/input/sys/class/input/event70/device"
    check "pad input on gives the node a DualSense's product and rumble, and builds the recorder beside it" \
        "0ce6|10000 0|1|1" \
        "$(cat "$DEV/id/product")|$(cat "$DEV/capabilities/ff")|$([[ -r "$WORK/pff/input/ff-record.so" ]] && echo 1)|$(grep -c 'is written down once the shell restarts' <<< "$OUT")"
    in_session "STATE=\"$WORK/pff\"; ASSETS=\"$ASSETS\"; LOCAL_BIN=\"$WORK/plb3\"; PKG_BIN=\"$WORK/ppb3\"; standin_env >/dev/null; \"\$STATE/bin/jayos-osk-controller\""
    check "  and the session starts the daemon from QS_BIN_DIR with the recorder preloaded" "1" \
        "$(cat "$WORK/preloaded" 2>/dev/null)"
    pp() { in_session "STATE=\"$WORK/pff\"; pad pulses $*" 2>&1; echo "rc=$?"; }
    NONE=$(pp); printf 'play event70 id=0 count=1\n' > "$WORK/pff/input/ff.log"; SOME=$(pp)
    CLEARED=$(pp clear); AFTER=$(pp); WRONG=$(pp kick)
    check "pad pulses: none at first, then what the recorder wrote, and clear empties it" \
        "pad pulses: none asked for since the restart rc=0|play event70 id=0 count=1 rc=0|rc=0|pad pulses: none asked for since the restart rc=0|rc=1" \
        "$(paste -sd' ' <<< "$NONE")|$(paste -sd' ' <<< "$SOME")|$(tail -1 <<< "$CLEARED")|$(paste -sd' ' <<< "$AFTER")|$(tail -1 <<< "$WRONG")"
    in_session "STATE=\"$WORK/pff\"; pad input off" >/dev/null
    check "  and with no recorder, says how to make one" "rc=2" "$(pp | tail -1)"
else
    skip "the pad's recorder not exercised: no cc here"
fi

# verify --trace: the installed configuration in a copy, behind the prelude.
check "the trace's prelude wraps hl.window_rule and hl.bind, and writes where HL_TRACE says" "1|1|1" \
    "$(grep -c '"window_rule"' "$ASSETS/hl-trace.lua")|$(grep -c '"bind"' "$ASSETS/hl-trace.lua")|$(grep -cF 'io.open(os.getenv("HL_TRACE")' "$ASSETS/hl-trace.lua")"
if command -v Hyprland >/dev/null 2>&1 && [[ -r "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua" ]]; then
    OUT=$(in_session "verify --trace 'hl.bind('" 2>&1); rc=$?
    n=$(grep -c '^hl\.bind(' <<< "$OUT")
    check "verify --trace: Hyprland parses the copy, the calls matching are listed, the installed file is left alone" \
        "0|1|0" "$rc|$(( n > 50 ))|$(grep -c 'HL_TRACE' "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua")"
    # And with no runtime directory, as a gate's user reached through runuser
    # has none, which Hyprland will not start without.
    OUT=$(env -u XDG_RUNTIME_DIR bash -c "$(declare -f in_session); SESSION='$SESSION'; in_session \"verify --trace 'hl.bind('\"" 2>&1); rc=$?
    check "  and with no XDG_RUNTIME_DIR, on a runtime directory of its own" "0|1" \
        "$rc|$(( $(grep -c '^hl\.bind(' <<< "$OUT") > 50 ))"
else
    skip "verify --trace not exercised: no Hyprland, or no configuration installed here"
fi
check "probe refuses a window that is not seconds" "1" "$(in_session "probe soon" >/dev/null 2>&1; echo $?)"

# The host's scene names its PNG by a word, refused where it is a path.
RCS=""; for bad in "../x" ".hidden" "a/b"; do
    PATH="$WORK/engines/passengine:$PATH" ENGINE_LOG="$WORK/scene.log" SANDBOX_UID=1000 SANDBOX_GID=1000 \
        bash "$SANDBOX" scene quickresume "$bad" >/dev/null 2>&1; RCS+="$? "; done
check "the host's scene refuses a name that is a path, before the box is asked" "1 1 1 |0" \
    "$RCS|$(grep -c 'scene' "$WORK/scene.log" 2>/dev/null || echo 0)"

# The pointer's drag: a press carried to a second point, its numbers read
# before any compositor is reached.
check "the pointer drags: a press, moves in 16 ms steps to the second point, a release" "1|1|1" \
    "$(grep -c '^    } else if (!strcmp(verb, "drag")) {$' "$POINTER")|$(grep -cF 'move_to(p, (uint32_t)(x + (x2 - x) * i / steps), (uint32_t)(y + (y2 - y) * i / steps));' "$POINTER")|$(grep -cF 'long steps = drag_ms / 16 > 0 ? drag_ms / 16 : 1;' "$POINTER")"
if [[ -x "$WORK/sandbox-pointer" ]]; then
    RCS=""; for bad in "drag 1 2 3" "drag 1 2 3 4" "drag 1 2 -3 4 5" "drag 1 2 3 4 -5"; do
        WAYLAND_DISPLAY=sandbox-test-none XDG_RUNTIME_DIR="$WORK" "$WORK/sandbox-pointer" $bad >/dev/null 2>&1; RCS+="$? "; done
    check "and a drag short of its numbers, or with one below zero, is refused before a compositor is asked" "1 1 1 1 " "$RCS"
else
    skip "the drag's refusals not exercised: the pointer was not built here"
fi

# The two settings reach the container, and so its compose file.
OUT=$(SANDBOX_SIZE=2560x1440 SANDBOX_STANDINS=0 SANDBOX_UID=1000 SANDBOX_GID=1000 SANDBOX_DRI_DIR="$WORK/nodri" in_sandbox 'create_args rootful')
check "SANDBOX_SIZE and SANDBOX_STANDINS are handed to the container, as SANDBOX_AUDIO is" "1|1" \
    "$(grep -cx 'SANDBOX_SIZE=2560x1440' <<< "$OUT")|$(grep -cx 'SANDBOX_STANDINS=0' <<< "$OUT")"
OUT=$(SANDBOX_SIZE=2560x1440 SANDBOX_UID=1000 SANDBOX_GID=1000 SANDBOX_DRI_DIR="$WORK/nodri" SANDBOX_CACHE="$WORK/cache" in_sandbox 'compose_file rootful')
check "and the compose file says it" "1" "$(grep -cxF "      'SANDBOX_SIZE': '2560x1440'" <<< "$OUT")"
CODE_SB=$(grep -vE '^[[:space:]]*#' "$SANDBOX")
check "and frames are copied out as shots are" "1" \
    "$(grep -cF 'podman cp "$NAME:/tmp/frames-$name/." "$OUT/frames-$name/"' <<< "$CODE_SB")"

# ── 3b. what a round in the box found, held ─────────────────────────────────
step "the box says what its image lacks, runs as its user, keeps its home, and has its runtime on a tmpfs"

check "wtype and qt6-imageformats are the harness's own, so an image has them" "2" \
    "$(grep -cxE 'wtype|qt6-imageformats' <<< "$GOT")"

# A recording podman that answers as a container would: pacman -T from a
# list of what is missing, which an install empties, the home's foreign
# files from another, and info's Rootless as BOX_ROOTLESS says.
cat > "$FAKES/boxengine" <<'SHEND'
#!/usr/bin/env bash
a="$*"; printf '%s\n' "${a//$'\n'/ }" >> "$ENGINE_LOG"
case "$1" in
    container) [[ "${BOX_ABSENT:-0}" == 1 ]] && exit 1; exit 0 ;;
    info) printf '%s\n' "${BOX_ROOTLESS-false}" ;;
    exec)
        case "$*" in
            *"pacman -T"*) cat "$BOX_MISSING" 2>/dev/null ;;
            *"pacman -Syu"*) : > "$BOX_MISSING" ;;
            *"! -user"*) cat "$BOX_FOREIGN" 2>/dev/null ;;
            *"pgrep -x quickshell"*) [[ "${BOX_SHELL_UP:-0}" == 1 ]]; exit ;;
        esac
        exit 0 ;;
esac
exit 0
SHEND
chmod +x "$FAKES/boxengine"; as_podman "$FAKES/boxengine" >/dev/null
box() { # box <verb...>: sandbox.sh against the recording podman
    PATH="$WORK/engines/boxengine:$PATH" ENGINE_LOG="$WORK/box.log" BOX_MISSING="$WORK/box.missing" BOX_FOREIGN="$WORK/box.foreign" \
        SANDBOX_CACHE="$WORK/cache" SANDBOX_UID=1000 SANDBOX_GID=1000 SANDBOX_DRI_DIR="$WORK/nodri" https_proxy= HTTPS_PROXY= \
        bash "$SANDBOX" "$@" 2>&1
}
: > "$WORK/box.missing"; : > "$WORK/box.foreign"

: > "$WORK/box.log"; box exec true >/dev/null
check "a command inside runs as the box's user by name, under a login's umask" \
    'exec -i -u jay -w /src jayos-sandbox sh -c umask 022 && exec "$@" sh true' "$(tail -1 "$WORK/box.log")"
WRONG=""
for v in up restart down deploy network pad posture game cpu monitors status logs accept doctor audio pointer size startup renders; do
    : > "$WORK/box.log"; box "$v" >/dev/null
    grep -qE "^exec -i -u jay -w /src jayos-sandbox sh -c umask 022 && exec \"\\\$@\" sh sandbox-session $v\$" "$WORK/box.log" || WRONG+="$v "
done
check "every session verb goes to the session, as the box's user, startup and renders among them" "" "${WRONG% }"

printf '2 /home/jay\n/home/jay/.config/quickshell\n/home/jay/.config/quickshell/Main.qml\n' > "$WORK/box.foreign"
printf 'wtype\n' > "$WORK/box.missing"
: > "$WORK/box.log"; OUT=$(box up)
check "up gives the home back first, says what it gave and what the image lacks, then starts the session" \
    "1|1|repair pacman-T session" \
    "$(grep -c 'gave 2 paths in /home/jay back to jay, which a command run as root had left there: /home/jay/.config/quickshell /home/jay/.config/quickshell/Main.qml' <<< "$OUT")|$(grep -c 'the image lacks 1 of the packages sandbox/packages.sh names: wtype' <<< "$OUT")|$(awk '/ ! -user / { printf "repair " } /pacman -T/ { printf "pacman-T " } /sandbox-session up$/ { printf "session" }' "$WORK/box.log")"
check "the repair runs as the container's root, which can chown, over the box user's home, for jay" "1|1|1" \
    "$(grep -c '^exec -u 0 jayos-sandbox sh -c ' "$WORK/box.log")|$(grep -c 'find "$h" -xdev \\( ! -user "$1" -o ! -group "$1" \\) -print' "$WORK/box.log")|$(grep -cE 'xargs -0 chown -h "\$1:\$1" -- .* _ jay$' "$WORK/box.log")"
: > "$WORK/box.log"; box install >/dev/null
check "and install gives it back before install.sh copies over it" "repair install" \
    "$(awk '/ ! -user / { printf "repair " } /install\.sh --apply/ { printf "install" }' "$WORK/box.log")"
: > "$WORK/box.foreign"; : > "$WORK/box.missing"
check "a home that is all the user's, and an image with the whole list, say nothing" "" "$(box up | grep -E 'gave|lacks')"

printf 'wtype\nqt6-imageformats\n' > "$WORK/box.missing"
OUT=$(box packages); rc=$?
check "packages names what the image lacks, and exits 1" "1|1" "$rc|$(grep -c 'lacks 2 of the packages sandbox/packages.sh names: wtype qt6-imageformats' <<< "$OUT")"
: > "$WORK/box.log"; OUT=$(box packages install); rc=$?
check "packages install puts them in as the container's root, with the upgrade beside them, and says the list is whole" "0|1|1" \
    "$rc|$(grep -cx 'exec -u 0 jayos-sandbox pacman -Syu --needed --noconfirm wtype qt6-imageformats' "$WORK/box.log")|$(grep -c 'has every package' <<< "$OUT")"
check "  and with no shell up, starts nothing" "0" "$(grep -c 'sandbox-session restart' "$WORK/box.log")"
OUT=$(box packages); rc=$?
check "and with nothing missing, packages exits 0" "0" "$rc"
# A shell up through the upgrade is started again after it, on the new
# libraries: one that went on running on the old ones once spun.
printf 'wtype\n' > "$WORK/box.missing"
: > "$WORK/box.log"; OUT=$(BOX_SHELL_UP=1 box packages install); rc=$?
check "packages install with the shell up asks first, upgrades, then restarts the session, and says why" "0|ask pacman restart|1" \
    "$rc|$(awk '/pgrep -x quickshell/ { printf "ask " } /pacman -Syu/ { printf "pacman " } /sandbox-session restart$/ { printf "restart" }' "$WORK/box.log")|$(grep -c 'the session was up through the upgrade, so it is started again on the new libraries' <<< "$OUT")"
check "  asking as the box's user, and restarting as that user" "1|1" \
    "$(grep -cx 'exec -u jay jayos-sandbox pgrep -x quickshell' "$WORK/box.log")|$(grep -cE '^exec -i -u jay -w /src jayos-sandbox sh -c umask 022 && exec "\$@" sh sandbox-session restart$' "$WORK/box.log")"
printf 'wtype\n' > "$WORK/box.missing"
OUT=$(BOX_ABSENT=1 box create); rc=$?
check "create says what the image lacks" "1" "$(grep -c 'the image lacks 1 of the packages' <<< "$OUT")"
: > "$WORK/box.missing"

# create asks Podman its mode, and makes the box that mode needs.
: > "$WORK/box.log"; SANDBOX_TREE="$FULL" BOX_ABSENT=1 BOX_ROOTLESS=false box create >/dev/null
check "a rootful Podman's box runs as the uid by --user, its runtime a tmpfs of that user's" "1|0|1" \
    "$(grep -c '^run -d --init --name jayos-sandbox .* --user 1000:1000 ' "$WORK/box.log")|$(grep -c '^run .*--userns' "$WORK/box.log")|$(grep -c '^run .*--tmpfs /tmp/xdg-runtime:rw,exec,nosuid,nodev,mode=0700,U ' "$WORK/box.log")"
: > "$WORK/box.log"; SANDBOX_TREE="$FULL" BOX_ABSENT=1 BOX_ROOTLESS=true box create >/dev/null
check "a rootless one's maps the person to it with keep-id" "1|0" \
    "$(grep -c '^run -d --init .* --userns=keep-id:uid=1000,gid=1000 ' "$WORK/box.log")|$(grep -c '^run .* --user ' "$WORK/box.log")"
: > "$WORK/box.log"; OUT=$(SANDBOX_TREE="$FULL" BOX_ABSENT=1 BOX_ROOTLESS= box create); rc=$?
check "and where podman info says neither, nothing is made, and podman info is named" "1|0|1" \
    "$rc|$(grep -c '^run ' "$WORK/box.log")|$(grep -c 'podman info did not say whether Podman runs rootless or rootful' <<< "$OUT")"

# Podman alone: SANDBOX_ENGINE left set to another engine is refused by name,
# and with no podman a verb says what to install.
: > "$WORK/box.log"; OUT=$(SANDBOX_ENGINE=docker box status); rc=$?
check "a SANDBOX_ENGINE naming another engine is refused before Podman is asked anything" "1|1|0" \
    "$rc|$(grep -c 'SANDBOX_ENGINE=docker: the sandbox runs on Podman alone' <<< "$OUT")|$(grep -c . "$WORK/box.log")"
: > "$WORK/box.log"; SANDBOX_ENGINE=podman box status >/dev/null
check "  and one naming podman runs the verb" "1" "$(grep -c 'sandbox-session status$' "$WORK/box.log")"
path_without "$WORK/nopodman" podman
OUT=$(PATH="$WORK/nopodman" SANDBOX_UID=1000 SANDBOX_GID=1000 bash "$SANDBOX" status 2>&1); rc=$?
check "  and with no podman, a verb says the sandbox runs on Podman alone" "1|1" \
    "$rc|$(grep -c 'no podman: the sandbox runs on Podman alone' <<< "$OUT")"

# compose runs Podman's compose with podman-compose as its provider, named,
# since podman compose takes Docker's Compose first where both are installed.
cat > "$FAKES/composeengine" <<'SHEND'
#!/usr/bin/env bash
a="$*"; printf '%s provider=%s\n' "${a//$'\n'/ }" "${PODMAN_COMPOSE_PROVIDER:-}" >> "$ENGINE_LOG"
[[ "$1" == info ]] && echo false
exit 0
SHEND
chmod +x "$FAKES/composeengine"; CE=$(as_podman "$FAKES/composeengine")
printf '#!/bin/sh\nexit 0\n' > "$CE/podman-compose"; chmod +x "$CE/podman-compose"
: > "$WORK/compose.log"
PATH="$CE:$PATH" ENGINE_LOG="$WORK/compose.log" SANDBOX_TREE="$FULL" SANDBOX_CACHE="$WORK/ccache" SANDBOX_UID=1000 SANDBOX_GID=1000 \
    SANDBOX_DRI_DIR="$WORK/nodri" https_proxy= HTTPS_PROXY= bash "$SANDBOX" compose up -d >/dev/null 2>&1
check "compose up runs podman compose over the file it wrote, with podman-compose named its provider" "1|1" \
    "$(grep -cxF "compose -f $WORK/ccache/compose.yaml up -d provider=podman-compose" "$WORK/compose.log")|$(grep -c "^  in_pod: false$" "$WORK/ccache/compose.yaml")"
path_without "$WORK/nocompose" podman-compose
mkdir -p "$WORK/nocompose-podman" && ln -sf "$FAKES/composeengine" "$WORK/nocompose-podman/podman"
OUT=$(PATH="$WORK/nocompose-podman:$WORK/nocompose" ENGINE_LOG="$WORK/compose.log" SANDBOX_TREE="$FULL" SANDBOX_CACHE="$WORK/ccache" \
    SANDBOX_UID=1000 SANDBOX_GID=1000 SANDBOX_DRI_DIR="$WORK/nodri" https_proxy= HTTPS_PROXY= bash "$SANDBOX" compose up -d 2>&1); rc=$?
check "  and with no podman-compose it says so, rather than letting podman compose find the other engine's" "1|1" \
    "$rc|$(grep -c 'no podman-compose, which podman compose runs here' <<< "$OUT")"

ARGS=$(SANDBOX_UID=1000 SANDBOX_GID=1000 SANDBOX_TREE="$FULL" SANDBOX_DRI_DIR="$WORK/nodri" https_proxy= HTTPS_PROXY= in_sandbox 'create_args rootful')
check "the runtime directory is a tmpfs Podman gives the user with U, exec allowed for the pointer the session builds" "1|0" \
    "$(grep -cx '/tmp/xdg-runtime:rw,exec,nosuid,nodev,mode=0700,U' <<< "$(grep -A1 -x -- '--tmpfs' <<< "$ARGS")")|$(grep -c 'uid=\|gid=' <<< "$(grep -A1 -x -- '--tmpfs' <<< "$ARGS")")"
CF=$(compose_of rootful "$WORK/nodri")
check "and the compose file says it" "1|1" \
    "$(grep -cx '    tmpfs:' <<< "$CF")|$(grep -cxF "      - '/tmp/xdg-runtime:rw,exec,nosuid,nodev,mode=0700,U'" <<< "$CF")"
ARGS=$(SANDBOX_NAME=jayos-sandbox-deps SANDBOX_VOLUMES=jayos-sandbox SANDBOX_UID=1000 SANDBOX_GID=1000 SANDBOX_TREE="$FULL" SANDBOX_DRI_DIR="$WORK/nodri" https_proxy= HTTPS_PROXY= in_sandbox 'create_args rootful')
check "a second box is named and hosted by its own name, and can share the first's build caches" "1|1|1|1" \
    "$(grep -cx jayos-sandbox-deps <<< "$(grep -A1 -x -- '--name' <<< "$ARGS")")|$(grep -cx jayos-sandbox-deps <<< "$(grep -A1 -x -- '--hostname' <<< "$ARGS")")|$(grep -cx 'jayos-sandbox-target:/src/rust/target' <<< "$ARGS")|$(grep -cx 'jayos-sandbox-node:/src/ts/node_modules' <<< "$ARGS")"
git -C "$REPO" worktree add -q "$WORK/wt" 2>/dev/null
COMMON=$(realpath "$REPO/.git")
ARGS_WT=$(SANDBOX_UID=1000 SANDBOX_GID=1000 SANDBOX_TREE="$WORK/wt" SANDBOX_DRI_DIR="$WORK/nodri" https_proxy= HTTPS_PROXY= in_sandbox 'create_args rootful')
check "a linked worktree's git directory is mounted at its own path, so git in the box has the history" "1" \
    "$(grep -cx "$COMMON:$COMMON" <<< "$ARGS_WT")"
check "and a plain clone mounts nothing more than itself" "0" "$(grep -c "\.git" <<< "$(SANDBOX_UID=1000 SANDBOX_GID=1000 SANDBOX_TREE="$FULL" SANDBOX_DRI_DIR="$WORK/nodri" https_proxy= HTTPS_PROXY= in_sandbox 'create_args rootful')")"
: > "$WORK/box.log"; OUT=$(SANDBOX_NAME=jayos-sandbox-deps SANDBOX_VOLUMES=jayos-sandbox box destroy --volumes); rc=$?
check "destroy --volumes refuses another box's caches, removing nothing" "1|1|0" \
    "$rc|$(grep -c "the volumes are jayos-sandbox's" <<< "$OUT")|$(grep -c '^volume rm' "$WORK/box.log")"

# A refused uid stops the box being made. sandbox_uid refuses with die, which
# inside $(...) ends only that subshell, and create_args and build_args used to
# read it in strings: as root over a root-owned tree the refusal was
# printed and the box made all the same, with an empty uid.
OUT=$(SANDBOX_UID=0 SANDBOX_DRI_DIR="$WORK/nodri" https_proxy= HTTPS_PROXY= in_sandbox 'create_args rootful' 2>/dev/null); rc=$?
check "create_args stops at a refused uid, printing no arguments" "1|0" "$rc|$(grep -c . <<< "$OUT")"
OUT=$(SANDBOX_UID=0 SANDBOX_CACHE="$WORK/cache" in_sandbox 'build_args' 2>/dev/null); rc=$?
check "and so does build_args" "1|0" "$rc|$(grep -c . <<< "$OUT")"
check "and sandbox_gid, as root, refuses with it" "1" \
    "$(SANDBOX_UID=0 in_sandbox 'id() { echo 0; }; unset SANDBOX_GID; sandbox_gid >/dev/null' 2>/dev/null; echo $?)"
: > "$WORK/box.log"
OUT=$(PATH="$WORK/engines/boxengine:$PATH" ENGINE_LOG="$WORK/box.log" BOX_ABSENT=1 BOX_ROOTLESS=false \
    SANDBOX_CACHE="$WORK/cache" SANDBOX_UID=0 SANDBOX_DRI_DIR="$WORK/nodri" https_proxy= HTTPS_PROXY= bash "$SANDBOX" create 2>&1); rc=$?
check "and create says why, starts no container and says it made none" "1|1|0|0" \
    "$rc|$(grep -c 'never runs as root' <<< "$OUT")|$(grep -c '^run ' "$WORK/box.log")|$(grep -c '^created ' <<< "$OUT")"

# The session's own umask, for an exec typed by hand.
check "the session takes a login's umask from an exec's 0000" "0022" "$( (umask 0000; in_session 'umask') )"
check "and keeps one somebody chose" "0077" "$( (umask 0077; in_session 'umask') )"
check "a runtime directory not on a tmpfs is said, with what puts one there" "1" \
    "$(in_session 'runtime_fs() { echo overlayfs; }; runtime_note' | grep -c 'is on overlayfs, where tail -F polls once a second')"
check "and one on a tmpfs says nothing" "" "$(in_session 'runtime_fs() { echo tmpfs; }; runtime_note')"
mkdir -p "$WORK/kbstate" "$WORK/kbbin"
path_without "$WORK/nowtype" wtype
check "with no wtype the seat's keyboard is said to be missing, where it said nothing" "1" \
    "$(PATH="$WORK/nowtype" in_session "STATE='$WORK/kbstate'; hold_keyboard none" | grep -c 'no wtype in the image, so the seat has no keyboard')"
printf '#!/bin/sh\nexec sleep 30\n' > "$WORK/kbbin/wtype"; chmod +x "$WORK/kbbin/wtype"
PATH="$WORK/kbbin:$PATH" in_session "STATE='$WORK/kbstate'; hold_keyboard none" >/dev/null
check "and with one it is held for the session, as a group down stops" "1" "$( [[ -s "$WORK/kbstate/keyboard.pid" ]] && echo 1 || echo 0)"
[[ -s "$WORK/kbstate/keyboard.pid" ]] && kill -- "-$(cat "$WORK/kbstate/keyboard.pid")" 2>/dev/null

# The image's own umask for an exec went with the engine that gave an exec
# 0000: Podman gives the container's, and the verbs set 022 themselves.
CODE_CF=$(grep -vE '^[[:space:]]*#' "$CONTAINERFILE")
check "the image sets no BASH_ENV, which bash would read before every script it runs" "0|0" \
    "$(grep -c 'BASH_ENV' <<< "$CODE_CF")|$(grep -c 'sandbox-exec-umask' <<< "$CODE_CF")"

# startup and renders, against a stand-in shell that logs as --log-times does.
SST="$WORK/sst"; mkdir -p "$SST/run/sandbox" "$SST/bin"
printf 'MODE=shell\nWAYLAND_DISPLAY=none\nSWAY_PID=0\n' > "$SST/run/sandbox/env"
cat > "$SST/bin/quickshell" <<'SHEND'
#!/usr/bin/env bash
[[ " $* " == *" ipc "* ]] && exit 0
stamp() { date '+%Y-%m-%d %H:%M:%S.%3N'; }
sleep 0.2; echo "$(stamp) INFO: Configuration Loaded"
sleep 0.1; echo "$(stamp) DEBUG qt.scenegraph.time.renderloop: [window 0xaa] frame rendered in 0ms"
sleep 0.1; echo "$(stamp) DEBUG qt.scenegraph.time.renderloop: [window 0xaa] frame rendered in 4ms"
exec sleep 5
SHEND
printf '#!/bin/sh\nexit 1\n' > "$SST/bin/pgrep"
chmod +x "$SST/bin/quickshell" "$SST/bin/pgrep"
OUT=$(PATH="$SST/bin:$PATH" XDG_RUNTIME_DIR="$SST/run" SANDBOX_STANDINS=0 in_session 'startup' 2>&1); rc=$?
pkill -f "$SST/bin/quickshell" 2>/dev/null
check "startup times the shell's configuration and first frames from its own stamps" "0|1" \
    "$rc|$(grep -cE '^configuration loaded [0-9]+ ms, first frame [0-9]+ ms, first frame with ink [0-9]+ ms after exec$' <<< "$OUT")"
check "and leaves the render loop's log on for renders" "1" "$( [[ -f "$SST/run/sandbox/render-log" ]] && echo 1 || echo 0)"
( sleep 0.3; printf '%s\n' 'x [window 0xaa] frame rendered in 3ms' 'x [window 0xbb] frame rendered in 7ms' 'x [window 0xaa] frame rendered in 0ms' \
    >> "$SST/run/sandbox/quickshell.out" ) &
OUT=$(XDG_RUNTIME_DIR="$SST/run" in_session 'renders 1' 2>&1); rc=$?
wait
check "renders counts the frames drawn over its window, each window's, and the time they took" "0|frames over 1s: 3|2 [window 0xaa]|1 [window 0xbb]|render ms summed: 10" \
    "$rc|$(sed -n 1p <<< "$OUT")|$(sed -n 2p <<< "$OUT" | sed 's/^ *//')|$(sed -n 3p <<< "$OUT" | sed 's/^ *//')|$(sed -n 4p <<< "$OUT")"
rm -f "$SST/run/sandbox/render-log"
OUT=$(XDG_RUNTIME_DIR="$SST/run" in_session 'renders 1' 2>&1); rc=$?
check "and with the log off says what turns it on, exit 2" "2|1" "$rc|$(grep -c 'startup turns it on' <<< "$OUT")"

# ── 3c. sync, the full run, the gate's lines sorted, and a backdrop ─────────
step "sync makes a box's tree the checkout's, a full run is sorted against the baseline, and a backdrop lies under the shell"

# What a root run gives away, and to whom: a person's own copy is theirs
# already, so SANDBOX_UID is read only as root.
if [[ $EUID -eq 0 ]]; then OWN=(SANDBOX_UID=4242 SANDBOX_GID=4242); else OWN=(); fi
tgit() { git -c user.name=t -c user.email=t@example.invalid -c init.defaultBranch=main -c safe.directory='*' "$@"; }

# A checkout, and an older copy of it as a box's tree, with a file of its own.
CO="$WORK/sync/checkout" ST="$WORK/sync-box/tree"
mkdir -p "$CO/dir" "$WORK/sync-box"
tgit -C "$CO" init -q
printf 'one\n' > "$CO/a.txt"; printf '#!/bin/sh\n' > "$CO/dir/b.sh"; chmod +x "$CO/dir/b.sh"
ln -s a.txt "$CO/link"; printf '*.log\n' > "$CO/.gitignore"
tgit -C "$CO" add -A && tgit -C "$CO" commit -qm one
tgit clone -q "$CO" "$ST"
printf 'old\n' > "$ST/a.txt"; chmod -x "$ST/dir/b.sh"; rm -f "$ST/link"; printf 'mine\n' > "$ST/theirs.txt"
printf 'untracked\n' > "$CO/c.txt"; printf 'ignored\n' > "$CO/x.log"
mkdir -p "$CO/new/deep"; printf 'deep\n' > "$CO/new/deep/d.txt"
sync_to() { env "${OWN[@]}" SANDBOX_TREE="$1" bash "$SANDBOX" sync "${2:-$CO}" 2>&1; }
OUT=$(sync_to "$ST"); rc=$?
check "sync copies what differs by bytes, link or executable bit, and what git does not ignore" \
    "0|synced $CO into $ST: 5 copied, 0 removed|one|1|a.txt|untracked|deep|0|mine" \
    "$rc|$OUT|$(cat "$ST/a.txt")|$( [[ -x "$ST/dir/b.sh" ]] && echo 1)|$(readlink "$ST/link")|$(cat "$ST/c.txt")|$(cat "$ST/new/deep/d.txt" 2>/dev/null)|$( [[ -e "$ST/x.log" ]] && echo 1 || echo 0)|$(cat "$ST/theirs.txt")"
check "  and a second sync copies nothing" "synced $CO into $ST: 0 copied, 0 removed" "$(sync_to "$ST")"
check "  its record is in the tree's git directory, where no suite listing the tree's files reads it" "1|0" \
    "$( [[ -s "$ST/.git/sandbox-synced-files" ]] && echo 1)|$(tgit -C "$ST" status --porcelain --untracked-files=all | grep -c 'sandbox-synced')"
if [[ $EUID -eq 0 ]]; then
    check "  and as root, what it copies and the folders it makes are the box's user's" "4242|4242|4242" \
        "$(stat -c %u "$ST/c.txt")|$(stat -c %u "$ST/new")|$(stat -c %u "$ST/new/deep")"
else
    # Nobody but root can give a file away, so a person's copy is theirs.
    check "  and as a person, what it copies and the folders it makes are theirs" "$EUID|$EUID|$EUID" \
        "$(stat -c %u "$ST/c.txt")|$(stat -c %u "$ST/new")|$(stat -c %u "$ST/new/deep")"
fi
tgit -C "$CO" rm -q a.txt && tgit -C "$CO" commit -qm two
rm -f "$CO/c.txt"
# Beside the box's tree and not beside the checkout: a record line that
# climbs out of the tree names a file the checkout does not have.
printf 'outside\n' > "$WORK/sync-box/outside.txt"
printf '../outside.txt\n' >> "$ST/.git/sandbox-synced-files"
OUT=$(sync_to "$ST")
check "sync removes what an earlier sync copied and the checkout has dropped, and nothing of the tree's own or outside it" \
    "synced $CO into $ST: 0 copied, 2 removed|0|0|mine|outside" \
    "$(head -1 <<< "$OUT")|$( [[ -e "$ST/a.txt" ]] && echo 1 || echo 0)|$( [[ -e "$ST/c.txt" ]] && echo 1 || echo 0)|$(cat "$ST/theirs.txt")|$(cat "$WORK/sync-box/outside.txt" 2>/dev/null)"
# The HEAD with the files, where the tree is a clone of the checkout's
# repository: a sync alone left the box's history behind its files, and a
# suite reading git's history failed there.
check "  and moves a clone's HEAD to the checkout's, its index with it, saying so" \
    "$(tgit -C "$CO" rev-parse HEAD)|0|1" \
    "$(tgit -C "$ST" rev-parse HEAD)|$(tgit -C "$ST" diff --cached --name-only | grep -c .)|$(grep -c "^$ST is at $(tgit -C "$CO" log -1 --format='%h %s')$" <<< "$OUT")"
# A folder whose last file the checkout dropped goes with it, up to the top,
# where it stood on empty and a count of folders read one the checkout no
# longer has; a folder of the tree's own, a folder that still holds a file,
# and a folder the checkout keeps empty all stay.
mkdir -p "$ST/own-empty" "$CO/gone/deep" "$CO/kept/inner"
printf 'g\n' > "$CO/gone/deep/g.txt"; printf 'k\n' > "$CO/kept/inner/k.txt"
sync_to "$ST" >/dev/null
rm -rf "${CO:?}/gone"; rm -f "$CO/kept/inner/k.txt"
OUT=$(sync_to "$ST")
check "  and the folders that removal empties, up to the tree's top, and no other" \
    "synced $CO into $ST: 0 copied, 2 removed|0|0|1|1|1|1" \
    "$(head -1 <<< "$OUT")|$( [[ -e "$ST/gone" ]] && echo 1 || echo 0)|$( [[ -e "$ST/kept/inner/k.txt" ]] && echo 1 || echo 0)|$( [[ -d "$ST/kept/inner" ]] && echo 1)|$( [[ -d "$ST/own-empty" ]] && echo 1)|$( [[ -f "$ST/dir/b.sh" ]] && echo 1)|$( [[ -f "$ST/new/deep/d.txt" ]] && echo 1)"
rm -rf "${CO:?}/kept" "${ST:?}/kept" "${ST:?}/own-empty"
# A tree copied before any sync ran, so with no record: a file its git tracks
# and the checkout has dropped since is the repository's and goes, as the
# box's .mise.toml should have, and a file of its own stays. A
# tree whose HEAD the checkout does not know is another repository's, and
# what its git tracks stays.
printf 'stale\n' > "$CO/stale.txt"
tgit -C "$CO" add stale.txt && tgit -C "$CO" commit -qm three
T2="$WORK/sync-box/copied" T3="$WORK/sync-box/other"
tgit clone -q "$CO" "$T2"
printf 'mine\n' > "$T2/own.txt"
tgit -C "$CO" rm -q stale.txt && tgit -C "$CO" commit -qm four
mkdir -p "$T3"; tgit -C "$T3" init -q
printf 'theirs\n' > "$T3/stale.txt"; tgit -C "$T3" add stale.txt && tgit -C "$T3" commit -qm elsewhere
check "a first sync removes what the tree's git tracks at a commit the checkout knows and the checkout has dropped, and keeps the tree's own" \
    "synced $CO into $T2: 1 copied, 1 removed|0|mine" \
    "$(sync_to "$T2" | head -1)|$( [[ -e "$T2/stale.txt" ]] && echo 1 || echo 0)|$(cat "$T2/own.txt")"
T3_HEAD=$(tgit -C "$T3" rev-parse HEAD)
check "  and over a tree whose HEAD the checkout does not know, removes nothing its git tracks, and keeps that HEAD" \
    "synced $CO into $T3: 4 copied, 0 removed|theirs|$T3_HEAD" \
    "$(sync_to "$T3")|$(cat "$T3/stale.txt" 2>/dev/null)|$(tgit -C "$T3" rev-parse HEAD)"
mkdir -p "$WORK/sync/plain" "$WORK/sync/plaintree"
printf 'x\n' > "$WORK/sync/plain/f"
OUT1=$(sync_to "$CO"); R1=$?
OUT2=$(sync_to "$ST" "$WORK/sync/plain"); R2=$?
OUT3=$(sync_to "$WORK/sync/nowhere"); R3=$?
check "sync refuses the checkout as its own target, a folder that is not a checkout, and no tree" "1|1|1|1|1|1" \
    "$R1|$(grep -c 'the checkout itself' <<< "$OUT1")|$R2|$(grep -c 'not the top of a git checkout' <<< "$OUT2")|$R3|$(grep -c 'no tree at' <<< "$OUT3")"
OUT=$(sync_to "$WORK/sync/plaintree"); rc=$?
check "  and over a tree with no git directory keeps its record beside the files" "0|1" \
    "$rc|$( [[ -s "$WORK/sync/plaintree/.sandbox-synced-files" ]] && echo 1)"

# The tree's HEAD moved to the checkout's, its files as sync left them.
own_sandbox() { ( (( ${#OWN[@]} )) && export "${OWN[@]}"; in_sandbox "$1" ) 2>&1; }
OUT=$(SANDBOX_TREE="$ST" own_sandbox "point_head '$CO'"); rc=$?
check "point_head moves the tree's HEAD to the checkout's and its index with it, and no file" \
    "0|$(tgit -C "$CO" rev-parse HEAD)|0|mine" \
    "$rc|$(tgit -C "$ST" rev-parse HEAD)|$(tgit -C "$ST" diff --cached --name-only | grep -c .)|$(cat "$ST/theirs.txt")"
if [[ $EUID -eq 0 ]]; then
    check "  and as root gives git's new files to the box's user" "0" "$(find "$ST/.git" ! -user 4242 | grep -c .)"
else
    check "  and as a person leaves git's files theirs" "0" "$(find "$ST/.git" ! -user "$EUID" | grep -c .)"
fi
OUT=$(SANDBOX_TREE="$WORK/sync/plaintree" own_sandbox "point_head '$CO'"); rc=$?
check "  and refuses a tree that is not a checkout, since the gate clones /src at its HEAD" "1|1" \
    "$rc|$(grep -c 'is not a git checkout' <<< "$OUT")"

# A container whose record outlived its processes: inspect answers, every
# exec fails, and a stopped one is started again.
cat > "$FAKES/deadengine" <<'SHEND'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$ENGINE_LOG"
case "$*" in
    "container inspect --format {{.State.Status}} "*) printf '%s\n' "$DEAD_STATE"; exit 0 ;;
    "container inspect --format {{range .Mounts}}"*) printf '%s\n' "${DEAD_MOUNT:-}"; exit 0 ;;
    "container inspect "*) exit 0 ;;
    "start "*) [[ "$DEAD_STATE" == exited ]] && : > "$ENGINE_LOG.started"; exit 0 ;;
    "exec "*) [[ -e "$ENGINE_LOG.started" ]] && exit 0; exit 125 ;;
esac
exit 0
SHEND
chmod +x "$FAKES/deadengine"; DE=$(as_podman "$FAKES/deadengine")
dead_box() { # dead_box <state>: sandbox.sh exec true over the dead box
    rm -f "$WORK/dead.log" "$WORK/dead.log.started"
    PATH="$DE:$PATH" ENGINE_LOG="$WORK/dead.log" DEAD_STATE="$1" SANDBOX_UID=1000 SANDBOX_CACHE="$WORK/cache" \
        https_proxy= HTTPS_PROXY= bash "$SANDBOX" exec true 2>&1
}
OUT=$(dead_box running); rc=$?
check "a box whose record says running and whose exec fails is said, with what mends it, and nothing is run in it" "1|1|1|0" \
    "$rc|$(grep -c 'does not answer: Podman says it is running' <<< "$OUT")|$(grep -c 'sandbox.sh destroy, then create' <<< "$OUT")|$(grep -c 'exec -i' "$WORK/dead.log")"
OUT=$(DEAD_MOUNT="$WORK/copy" dead_box running); rc=$?
check "  and the create it names mounts the tree the dead box mounted, where that is not the JayOS checkout" "1|1" \
    "$rc|$(grep -c "destroy, then SANDBOX_TREE=$WORK/copy sandbox.sh create" <<< "$OUT")"
OUT=$(DEAD_MOUNT="$SRC" dead_box running)
check "  and a plain create where it mounted the JayOS checkout" "1|0" \
    "$(grep -c 'sandbox.sh destroy, then create' <<< "$OUT")|$(grep -c 'SANDBOX_TREE=' <<< "$OUT")"
OUT=$(dead_box exited); rc=$?
check "  and a stopped one is started again, said, and the command run in it" "0|1|1" \
    "$rc|$(grep -c 'started jayos-sandbox, which was exited' <<< "$OUT")|$(grep -c '^exec -i -u jay' "$WORK/dead.log")"

# The record ended where its processes are gone, as a restart of the host
# leaves it: Podman's exit status written for this box alone, and the box
# started again. The stand-in starts a record that says it runs only once
# that file holds what strconv.Atoi takes, as Podman 4.9.3's checkExitFile
# and handleExitFile do, and knows a second container, whose id must never
# be written.
STUCK_ID=$(printf 'a%.0s' {1..64}) OTHER_ID=$(printf 'b%.0s' {1..64})
cat > "$FAKES/stuckengine" <<'SHEND'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$ENGINE_LOG"
exitfile="$STUCK_TMP/exits/$STUCK_ID"
# Inspect syncs the record and reads an exit file there; exists does not.
if [[ "${STUCK_INSPECT_FAILS:-0}" == 1 && "$*" == "container inspect "* ]]; then
    printf 'Error: converting exit status code ("%s", err) for container 137\n to int: strconv.Atoi: parsing "137\\n": invalid syntax\n' "$STUCK_ID" >&2
    exit 125
fi
case "$*" in
    "container exists "*) [[ "${STUCK_ABSENT:-0}" == 1 ]] && exit 1; exit 0 ;;
    --help)
        printf '      --syslog                      Log to syslog\n'
        # --tmpdir's text as Podman 4.9.3 prints it, its default on a line
        # of its own, and with none where STUCK_TMP is empty; a flag after it
        # with a path for its default, which is not the tmp directory.
        printf '      --tmpdir string               Path to the tmp directory for libpod state content.\n                                    \n                                    Note: use the environment variable '"'"'TMPDIR'"'"' to change the temporary storage location for container images, '"'"'/var/tmp'"'"'.\n'
        [[ -n "$STUCK_TMP" ]] && printf '                                     (default "%s")\n' "$STUCK_TMP"
        printf '      --transient-store             Enable transient container storage\n'
        printf '      --volumepath string           Path to the volume directory in which volume data is stored (default "%s")\n' "$STUCK_VOLUMES"
        exit 0 ;;
    "container inspect --format {{.State.Status}} "*) printf '%s\n' "$STUCK_STATE"; exit 0 ;;
    "container inspect --format {{.Name}} {{.ID}} {{.State.Pid}} {{.State.ConmonPid}} "*)
        printf '%s %s %s %s\n' "${STUCK_NAME:-jayos-sandbox}" "$STUCK_ID" "$STUCK_PID" "$STUCK_CONMON"; exit 0 ;;
    "container inspect --format {{range .Mounts}}"*) exit 0 ;;
    "container inspect "*) exit 0 ;;
    "start "*)
        [[ "${STUCK_START_FAILS:-0}" == 1 ]] && exit 125
        # The first start after a restart of the host, refused with its
        # overlay not mounted yet; the next one starts.
        if [[ "${STUCK_START_FAILS_ONCE:-0}" == 1 && ! -e "$ENGINE_LOG.refused" ]]; then
            : > "$ENGINE_LOG.refused"
            echo "Error: creating temporary passwd file for container $STUCK_ID: open merged/etc/passwd: no such file or directory" >&2
            exit 125
        fi
        case "$STUCK_STATE" in
            exited|stopped) : > "$ENGINE_LOG.started"; exit 0 ;;
        esac
        if [[ -f "$exitfile" && "$(cat "$exitfile"; printf x)" =~ ^[0-9]+x$ ]]; then
            : > "$ENGINE_LOG.started"; exit 0
        fi
        echo "Error: container state improper" >&2; exit 125 ;;
    "exec "*) [[ "${STUCK_ANSWERS:-0}" == 1 || -e "$ENGINE_LOG.started" ]] && exit 0; exit 125 ;;
esac
exit 0
SHEND
chmod +x "$FAKES/stuckengine"; SE=$(as_podman "$FAKES/stuckengine")
SPROC="$WORK/stuck-proc" STMP="$WORK/stuck-libpod" SVOL="$WORK/stuck-volumes"
mkdir -p "$SVOL/exits"
stuck_run() { # stuck_run <state> [VAR=value...]: sandbox.sh exec true over a stuck box, $SPROC and $STMP as they stand
    local state="$1"; shift
    rm -f "$WORK/stuck.log" "$WORK/stuck.log.started" "$WORK/stuck.log.refused"
    env PATH="$SE:$PATH" ENGINE_LOG="$WORK/stuck.log" STUCK_STATE="$state" STUCK_ID="$STUCK_ID" \
        STUCK_PID=4711 STUCK_CONMON=4700 STUCK_TMP="$STMP" STUCK_VOLUMES="$SVOL" SANDBOX_PROC="$SPROC" \
        SANDBOX_UID=1000 SANDBOX_CACHE="$WORK/cache" https_proxy= HTTPS_PROXY= "$@" bash "$SANDBOX" exec true 2>&1
}
stuck_box() { # stuck_box <state> [VAR=value...]: the same over an empty proc and an empty exits directory
    rm -rf "$SPROC" "$STMP"; mkdir -p "$SPROC" "$STMP/exits"
    stuck_run "$@"
}
# What the exits directory holds: each file's name and bytes, the id shown as
# ours or the other's.
exits_hold() {
    local f out=""
    for f in "$STMP"/exits/*; do
        [[ -e "$f" || -L "$f" ]] || continue
        out+="${f##*/}=$(od -An -c "$f" 2>/dev/null | tr -s ' ' | sed 's/^ //; s/ $//') "
    done
    out="${out//$STUCK_ID/ours}"; printf '%s' "${out//$OTHER_ID/other}"
}
proc_entry() { # proc_entry <pid> <cmdline> <cgroup>: a process in the stand-in /proc
    mkdir -p "$SPROC/$1"
    # shellcheck disable=SC2086 # the command line's words, NUL-separated as the kernel gives them
    printf '%s\0' $2 > "$SPROC/$1/cmdline"
    printf '%s\n' "$3" > "$SPROC/$1/cgroup"
}

OUT=$(STUCK_ANSWERS=1 stuck_box running); rc=$?
check "a box that answers is left as it is: nothing written, nothing started, its record not read for pids" "0||0|0" \
    "$rc|$(exits_hold)|$(grep -c '^start ' "$WORK/stuck.log")|$(grep -c '{{.ID}}' "$WORK/stuck.log")"
for state in running stopping paused; do
    OUT=$(stuck_box "$state"); rc=$?
    check "a record that says $state with both processes gone has 137 written for its id, bare, and is started again, said, the command run" \
        "0|ours=1 3 7 |1|1|1" \
        "$rc|$(exits_hold)|$(grep -c "record said $state with its processes gone, as a restart of the host leaves it: wrote the exit status 137 to $STMP/exits/$STUCK_ID; started jayos-sandbox again" <<< "$OUT")|$(grep -c '^start jayos-sandbox$' "$WORK/stuck.log")|$(grep -c '^exec -i -u jay' "$WORK/stuck.log")"
done
# The pids taken again by a new boot's processes, which are not the box's.
rm -rf "$SPROC" "$STMP"; mkdir -p "$SPROC" "$STMP/exits"
proc_entry 4711 "/usr/lib/systemd/systemd-udevd" "0::/system.slice/systemd-udevd.service"
proc_entry 4700 "/usr/bin/sshd -D" "0::/system.slice/sshd.service"
OUT=$(stuck_run running); rc=$?
check "  and so does one whose pids a new boot's processes have taken, which are not the box's" "0|ours=1 3 7 " "$rc|$(exits_hold)"
# Its processes there, a box that is busy or slow: never touched.
alive_case() { # alive_case <pid> <cmdline | unreadable> [cgroup]: the run over a record one of whose processes is there
    rm -rf "$SPROC" "$STMP"; mkdir -p "$SPROC" "$STMP/exits"
    if [[ "$2" == unreadable ]]; then mkdir -p "$SPROC/$1"; else proc_entry "$1" "$2" "$3"; fi
    stuck_run running
}
OUT=$(alive_case 4711 "/run/podman-init -- sleep infinity" "0::/libpod_parent/libpod-$STUCK_ID"); rc=$?
check "a record whose container's process is there, in the box's cgroup, is left as it is: nothing written or started, said, with the advice" \
    "1||0|1|1" \
    "$rc|$(exits_hold)|$(grep -c '^start ' "$WORK/stuck.log")|$(grep -c 'process 4711 is still its own, so it is busy rather than gone, and is left as it is' <<< "$OUT")|$(grep -c 'sandbox.sh destroy, then create' <<< "$OUT")"
OUT=$(alive_case 4700 "/usr/bin/conmon --api-version 1 -c $STUCK_ID -u $STUCK_ID" "0::/libpod_parent/conmon"); rc=$?
check "  and so is one whose conmon is there, by the id on its command line" "1||0|1" \
    "$rc|$(exits_hold)|$(grep -c '^start ' "$WORK/stuck.log")|$(grep -c 'process 4700 is still its own' <<< "$OUT")"
OUT=$(alive_case 4711 unreadable); rc=$?
check "  and so is one whose process is there and cannot be read" "1||1" \
    "$rc|$(exits_hold)|$(grep -c 'process 4711 is still its own' <<< "$OUT")"
OUT=$(stuck_box stopped); rc=$?
check "a stopped record is started with no exit status written" "0||1" \
    "$rc|$(exits_hold)|$(grep -c 'started jayos-sandbox, which was stopped' <<< "$OUT")"
# What stops the write, each said, with nothing written and nothing started.
refused() { # refused <what the output says>: rc, the exits directory, starts, the reason and the advice
    printf '%s|%s|%s|%s|%s' "$rc" "$(exits_hold)" "$(grep -c '^start ' "$WORK/stuck.log")" \
        "$(grep -cF "$1" <<< "$OUT")" "$(grep -c 'sandbox.sh destroy, then create' <<< "$OUT")"
}
# A directory no file can be made in, whoever runs the suite: procfs's.
rm -rf "$SPROC" "$STMP"; mkdir -p "$SPROC" "$STMP"; ln -s /proc/self "$STMP/exits"
OUT=$(stuck_run running); rc=$?
rm -f "$STMP/exits"; mkdir -p "$STMP/exits"
check "an exit status whose write is refused is said, with the advice, and nothing started" "1||0|1|1" \
    "$(refused "with its processes gone, but $STMP/exits/$STUCK_ID could not be written")"
rm -rf "$SPROC" "$STMP"; mkdir -p "$SPROC"
OUT=$(stuck_run running); rc=$?
check "  and so is an exits directory that is not there, which is not made" "1|0|0|1|1" \
    "$rc|$( [[ -e "$STMP" ]] && echo 1 || echo 0)|$(grep -c '^start ' "$WORK/stuck.log")|$(grep -cF "Podman has no exits directory at $STMP/exits" <<< "$OUT")|$(grep -c 'sandbox.sh destroy, then create' <<< "$OUT")"
rm -rf "$SPROC" "$STMP"; mkdir -p "$SPROC" "$STMP/exits"
printf '137\n' > "$STMP/exits/$STUCK_ID"
OUT=$(stuck_run running); rc=$?
check "  and so is a file already there, an echo's 137 and its newline, which is left as it was" '1|ours=1 3 7 \n |0|1|1' \
    "$(refused "$STMP/exits/$STUCK_ID is there already and Podman has not taken it")"
OUT=$(stuck_box running STUCK_TMP=); rc=$?
check "  and so is a podman --help that names no tmp directory, whatever default a flag after it has" "1||0|1|1|" \
    "$(refused 'podman --help names no tmp directory')|$(ls "$SVOL/exits")"
OUT=$(stuck_box running STUCK_START_FAILS=1); rc=$?
check "  and a box that will not start after the write, tried twice, is said so, with the advice" "1|ours=1 3 7 |2|1|1" \
    "$rc|$(exits_hold)|$(grep -c '^start jayos-sandbox$' "$WORK/stuck.log")|$(grep -c 'wrote the exit status 137 to .*, but it did not start again' <<< "$OUT")|$(grep -c 'sandbox.sh destroy, then create' <<< "$OUT")"
OUT=$(stuck_box running STUCK_START_FAILS_ONCE=1); rc=$?
check "  and one whose first start is refused, as the first after a restart of the host can be, is started by the second, the command run" \
    "0|ours=1 3 7 |2|1|1" \
    "$rc|$(exits_hold)|$(grep -c '^start jayos-sandbox$' "$WORK/stuck.log")|$(grep -c 'started jayos-sandbox again' <<< "$OUT")|$(grep -c '^exec -i -u jay' "$WORK/stuck.log")"
# Another container's record, answering for this box's name or by an id's
# prefix: its id is never written.
OUT=$(stuck_box running STUCK_NAME=lockhold-1 STUCK_ID="$OTHER_ID"); rc=$?
check "a record that answers as another container is refused, and its id never written" "1||0|1|1" \
    "$(refused "its record answers as lockhold-1 with id $OTHER_ID, not as jayos-sandbox, so it is left as it is")"
OUT=$(stuck_box running STUCK_ID=1970552a); rc=$?
check "  and so is one whose id is not a whole one" "1||0|1|1" \
    "$(refused 'with id 1970552a, not as jayos-sandbox')"
OUT=$(stuck_box running SANDBOX_NAME=lockhold-1 STUCK_NAME=lockhold-1); rc=$?
check "  and another box, by SANDBOX_NAME, has its own record ended, by its own name" "0|ours=1 3 7 |1" \
    "$rc|$(exits_hold)|$(grep -c '^start lockhold-1$' "$WORK/stuck.log")"
# A record Podman cannot read, an exit file with a newline under it, is not
# a box that is missing.
OUT=$(stuck_box running STUCK_INSPECT_FAILS=1); rc=$?
check "a record Podman cannot read is said in Podman's words, as one that is there, and nothing is written or started" "1|1|0||0" \
    "$rc|$(grep -c "Podman cannot read jayos-sandbox's record, so it is left as it is: Error: converting exit status code (\"$STUCK_ID\", err) for container 137  to int" <<< "$OUT")|$(grep -c 'run sandbox.sh create' <<< "$OUT")|$(exits_hold)|$(grep -c '^start ' "$WORK/stuck.log")"
OUT=$(stuck_box running STUCK_INSPECT_FAILS=1 STUCK_ABSENT=1); rc=$?
check "  and a box Podman has no record of is named missing, with create" "1|1" \
    "$rc|$(grep -c '^sandbox: no container jayos-sandbox: run sandbox.sh create$' <<< "$OUT")"
# The tmp directory as Podman's help gives it, the default it reads from
# containers.conf, and nothing from another flag's default.
check "the tmp directory is --tmpdir's default in podman --help, and none where it gives none" "$STMP|1" \
    "$(PATH="$SE:$PATH" ENGINE_LOG="$WORK/stuck.log" STUCK_TMP="$STMP" STUCK_VOLUMES="$SVOL" in_sandbox 'podman_tmpdir')|$(PATH="$SE:$PATH" ENGINE_LOG="$WORK/stuck.log" STUCK_TMP= STUCK_VOLUMES="$SVOL" in_sandbox 'podman_tmpdir' >/dev/null; echo $?)"
# The tree a box mounts, read where SANDBOX_TREE names none, and kept where
# it does.
cat > "$FAKES/mountengine" <<'SHEND'
#!/usr/bin/env bash
[[ "$*" == "container inspect --format "* ]] && printf '%s\n' "$MOUNT_SAYS"
exit 0
SHEND
chmod +x "$FAKES/mountengine"; ME=$(as_podman "$FAKES/mountengine")
check "with no SANDBOX_TREE, sync and fullrun take the tree the box mounts, and SANDBOX_TREE where it is set" \
    "$WORK/full|$WORK/shallow" \
    "$(PATH="$ME:$PATH" MOUNT_SAYS="$WORK/full" in_sandbox 'unset SANDBOX_TREE; box_tree; echo "$TREE"')|$(PATH="$ME:$PATH" MOUNT_SAYS="$WORK/full" SANDBOX_TREE="$WORK/shallow" in_sandbox 'box_tree; echo "$TREE"')"
# destroy names the tree the box mounted, since once its record is gone
# nothing else does.
OUT=$(PATH="$ME:$PATH" MOUNT_SAYS="$WORK/copy" bash "$SANDBOX" destroy 2>&1); rc=$?
check "destroy names the create that makes the box again over the tree it mounted, and exits 0" "1|0" \
    "$(grep -c "^removed jayos-sandbox; SANDBOX_TREE=$WORK/copy sandbox.sh create makes it again over the same tree$" <<< "$OUT")|$rc"
# As root, the box's user is the tree's owner where SANDBOX_UID names none.
if (( EUID == 0 )); then
    mkdir -p "$WORK/owned"; chown 1000:1000 "$WORK/owned"
    check "as root with no SANDBOX_UID, the box's user is the uid that owns the tree" "1000|1" \
        "$(SANDBOX_TREE="$WORK/owned" in_sandbox 'unset SANDBOX_UID; sandbox_uid')|$(SANDBOX_TREE="$WORK" in_sandbox 'unset SANDBOX_UID; sandbox_uid' 2>&1 >/dev/null | grep -c 'never runs as root')"
else
    skip "the tree's owner as the box's user not exercised: not root, so no tree here is another uid's"
fi

# fullrun, from a checkout of its own, so that its sync and HEAD can be seen.
MINI="$WORK/full/checkout" FT="$WORK/full/tree"
mkdir -p "$MINI"
printf '#!/bin/sh\n' > "$MINI/install.sh"; printf '#!/bin/sh\n' > "$MINI/bootstrap.sh"
tgit -C "$MINI" init -q && tgit -C "$MINI" add -A && tgit -C "$MINI" commit -qm first
tgit clone -q "$MINI" "$FT"
printf 'second\n' > "$MINI/second.txt"; tgit -C "$MINI" add -A && tgit -C "$MINI" commit -qm second
# A branch the tree's clone never had, as the archive branch once was for
# the box's tree, and a tag.
tgit -C "$MINI" branch side HEAD~1 && tgit -C "$MINI" tag v0 HEAD~1
cat > "$FAKES/fullengine" <<'SHEND'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$ENGINE_LOG"
case "$*" in
    "container inspect --format "*) printf '%s\n' "$FULL_MOUNT"; exit 0 ;;
    "container inspect "*) exit 0 ;;
    "cp "*:/work/run-*.out" "*) printf '  ok   one line\nexit 0\n' > "${@: -1}"; exit 0 ;;
    "cp "*) : > "${@: -1}"; exit 0 ;;
    *"install.sh --apply"*) printf 'Result\n  ok   applied\n'; exit "${FULL_APPLY:-0}" ;;
    *"install.sh --check"*) printf 'Result\n  note nothing to fix\n'; exit "${FULL_CHECK:-0}" ;;
    *"gate.sh HEAD") printf 'gate: the differences, sorted\ngate: every line that differs is the box'"'"'s own\n'; exit "${FULL_GATE:-0}" ;;
esac
exit 0
SHEND
chmod +x "$FAKES/fullengine"; FE=$(as_podman "$FAKES/fullengine")
fullrun_() { # fullrun_ <out> [VAR=value...]: the run, its log in $WORK/full/<out>.log
    local out="$1"; shift
    : > "$WORK/full/$out.log"
    env -u https_proxy -u HTTPS_PROXY "${OWN[@]}" "$@" PATH="$FE:$PATH" ENGINE_LOG="$WORK/full/$out.log" SANDBOX_TREE="${FULL_TREE:-$FT}" \
        FULL_MOUNT="${FULL_MOUNT:-$FT}" SANDBOX_CACHE="$WORK/full/cache" JAYOS_TREE="$MINI" bash "$SANDBOX" fullrun "$WORK/full/$out" 2>&1
}
OUT=$(fullrun_ clean); rc=$?
L="$WORK/full/clean.log"
# 1 where the log holds each step, each after the one before, and 0 where it
# does not: an arithmetic over a missing line errs, and bash then drops the
# check it was an argument of without a word.
in_order() { awk -v want="$*" 'BEGIN { n = split(want, w, "|") } index($0, w[i + 1]) && i < n { i++ } END { print (i == n) ? 1 : 0 }' "$L"; }
check "fullrun syncs the box's tree and moves its HEAD to the checkout's first" "second|$(tgit -C "$MINI" rev-parse HEAD)" \
    "$(cat "$FT/second.txt" 2>/dev/null)|$(tgit -C "$FT" rev-parse HEAD)"
check "  and fetches every branch and tag the checkout has, as CI's checkout of every branch has them" \
    "$(tgit -C "$MINI" rev-parse side)|$(tgit -C "$MINI" rev-parse v0)" \
    "$(tgit -C "$FT" rev-parse -q --verify refs/remotes/checkout/heads/side)|$(tgit -C "$FT" rev-parse -q --verify refs/tags/v0)"
CODE_GATE_SH=$(grep -vE '^[[:space:]]*#' "$ASSETS/gate.sh")
check "  and the gate's clone fetches every branch and tag /src holds, the checkout's among them" "1" \
    "$(grep -cF "git_ fetch -q /src '+refs/heads/*:refs/remotes/origin/*' '+refs/remotes/*:refs/remotes/src/*' \\" <<< "$CODE_GATE_SH")"
check "  then clears /work as root, applies and checks as the box's user with no terminal, and gates as root, in that order" \
    "1|1|1|1|1" \
    "$(grep -c '^exec -u 0 jayos-sandbox rm -rf /work$' "$L")|$(grep -cF -- "exec -i -u jay -w /src jayos-sandbox sh -c umask 022 && exec \"\$@\" sh bash -c ./install.sh --apply </dev/null" "$L")|$(grep -c '^ *exec ./install.sh --check$' "$L")|$(grep -c '^exec -i -u 0 -w /src jayos-sandbox bash /usr/local/share/jayos-sandbox/gate.sh HEAD$' "$L")|$(in_order 'rm -rf /work|install.sh --apply|install.sh --check|gate.sh HEAD')"
check "  the check is the check verb's, the session's sound server handed on" "1" \
    "$(grep -cF 'export VOLUME_POPUP_LIVE_RUNTIME="$rt" PAD_SOUNDS_LIVE_RUNTIME="$rt"' "$L")"
check "  each status said, the gate's sorting shown, and its step logs copied out under compare's names" \
    "0|1|1|1|1|apply=0 check=0 gate=0|ok one line|ok one line|ok one line" \
    "$rc|$(grep -cx 'apply: exit 0, ok   applied' <<< "$OUT")|$(grep -cx 'check: exit 0, note nothing to fix' <<< "$OUT")|$(grep -cx 'gate: exit 0' <<< "$OUT")|$(grep -cx "gate: every line that differs is the box's own" <<< "$OUT")|$(paste -sd' ' "$WORK/full/clean/status")|$(head -1 "$WORK/full/clean/gate/apply.log" | sed 's/^ *//; s/  */ /g')|$(head -1 "$WORK/full/clean/gate/check.log" | sed 's/^ *//; s/  */ /g')|$(head -1 "$WORK/full/clean/gate/jayos-check.log" | sed 's/^ *//; s/  */ /g')"
RCS=""
for st in FULL_APPLY=1 FULL_CHECK=1 FULL_GATE=1 FULL_GATE=2; do
    fullrun_ "rc-${st,,}" "$st" >/dev/null; RCS+="$? "
done
check "  and exits 1 when apply or check fails or the gate finds a line not the box's, 2 when the gate compares nothing" \
    "1 1 1 2 " "$RCS"
OUT=$(FULL_MOUNT=/elsewhere fullrun_ elsewhere); rc=$?
check "fullrun refuses a box that mounts another tree, before it runs anything there" "1|1|0" \
    "$rc|$(grep -c 'mounts /elsewhere at /src' <<< "$OUT")|$(grep -c '^exec ' "$WORK/full/elsewhere.log")"
OUT=$(FULL_TREE="$MINI" FULL_MOUNT="$MINI" fullrun_ itself); rc=$?
check "  and over the JayOS checkout itself syncs nothing" "0|1" "$rc|$(grep -c 'nothing to sync' <<< "$OUT")"

# The gate's differences sorted, through the real tools/ci-gate.sh compare.
G="$WORK/gsort"; mkdir -p "$G"
cat > "$G/base.txt" <<'EOF'
apply: exit 0
apply: note 3 optional missing: tesseract wtype kitty
apply: note Install 35 package(s) from the repos needs root, and with no terminal sudo cannot ask for a password
check: exit 0
check: note nothing to fix, but 43 check(s) could not run
check: ok a check
check: skip the helper as root not exercised: not root, and no user namespace to be root in
check: skip a full runtime directory not exercised: no mount namespace to fill a tmpfs in
check: skip the real typst's output not exercised: no typst on PATH
check: skip the check ran, but 2 case(s) in it did not:
EOF
glog() { # glog <name> <lines...>: a step's log as install.sh prints it, with record's exit
    local name="$1"; shift
    printf '%s\n' "$@" > "$G/$name.log"
}
box_apply=("  note 2 optional missing: tesseract kitty" "  note Install 33 package(s) from the repos needs root, and with no terminal sudo cannot ask for a password" "exit 0")
box_check=("  ok   a check" "         the check ran, but 1 case(s) in it did not:" "         a step as nobody not exercised: not root, or no setpriv" "         the freeze not exercised: no cgroup2 hierarchy here" "  note nothing to fix, but 41 check(s) could not run" "exit 0")
# The sorted half alone: compare's own list above it prints the same lines.
gsort() { bash "$ASSETS/gate.sh" --sort "$G/base.txt" "$G/apply.log" "$G/check.log" 2>&1 | sed -n '/^gate: the differences, sorted$/,$p'; return "${PIPESTATUS[0]}"; }
glog apply "${box_apply[@]}"; glog check "${box_check[@]}"
OUT=$(gsort); rc=$?
check "the gate's sort calls the box's own its optional programs, its counts, its namespace, setpriv and cgroup skips, a tally, and a skip its packages answer" \
    "0|13|0|2|2|1" \
    "$rc|$(grep -cE "^           [+-] .*  \(" <<< "$OUT")|$(grep -c "the box does not explain" <<< "$OUT")|$(grep -cF '(wtype installed in the box)' <<< "$OUT")|$(grep -cF '(35 in CI, 33 in the box)' <<< "$OUT")|$(grep -cF "(typst, which the image installs for the suites)" <<< "$OUT")"
glog check "  ok   a check" "  fail a new failure" "         the check ran, but 1 case(s) in it did not:" "         a step as nobody not exercised: not root, or no setpriv" "         the freeze not exercised: no cgroup2 hierarchy here" "  note nothing to fix, but 41 check(s) could not run" "exit 1"
OUT=$(gsort); rc=$?
check "  and the rest the change's, exit 1: a failure, and an exit status" "1|1|1|1" \
    "$rc|$(grep -c "^gate: 3 line(s) the box does not explain" <<< "$OUT")|$(grep -cx '           + check: fail a new failure' <<< "$OUT")|$(grep -cx '           + check: exit 1' <<< "$OUT")"
glog check "${box_check[@]}"
glog apply "  note 3 optional missing: tesseract kitty gh" "${box_apply[@]:1}"
OUT=$(gsort); rc=$?
check "  a program only the box's line names is the change's, its line and CI's both" "1|1|1" \
    "$rc|$(grep -cx '           + apply: note 3 optional missing: tesseract kitty gh' <<< "$OUT")|$(grep -cx '           - apply: note 3 optional missing: tesseract wtype kitty' <<< "$OUT")"
glog apply "  note 1 optional missing: tesseract" "${box_apply[@]:1}"
OUT=$(gsort); rc=$?
check "  and so is one only CI's names that no harness package installs" "1|1" \
    "$rc|$(grep -cx '           + apply: note 1 optional missing: tesseract' <<< "$OUT")"
glog apply "${box_apply[@]:0:2}" "  ok   nothing to fix" "exit 0"
printf '%s\n' "apply: note nothing to fix, but 1 check(s) could not run" >> "$G/base.txt"
OUT=$(gsort); rc=$?
check "  and a box that ran every check pairs its nothing to fix with CI's count" "0|2" \
    "$rc|$(grep -cF '(1 in CI, 0 in the box)' <<< "$OUT")"
sed -i '/^apply: note nothing to fix, but 1 check/d' "$G/base.txt"
glog apply "${box_apply[@]:0:2}" "  ok   everything checks out" "exit 0"
printf '%s\n' "apply: note nothing to fix, but 1 check(s) could not run" >> "$G/base.txt"
OUT=$(gsort); rc=$?
check "  and so does an apply that ran every check, whose word for none is everything checks out" "0|2" \
    "$rc|$(grep -cF '(1 in CI, 0 in the box)' <<< "$OUT")"
sed -i '/^apply: note nothing to fix, but 1 check/d' "$G/base.txt"
glog apply "${box_apply[0]}" "exit 0"
OUT=$(gsort); rc=$?
check "  a count with no partner is the change's" "1|1" \
    "$rc|$(grep -cx '           - apply: note Install 35 package(s) from the repos needs root, and with no terminal sudo cannot ask for a password' <<< "$OUT")"
glog apply "${box_apply[@]}"
glog check "${box_check[@]:0:4}" "         the real typst's output not exercised: no typst on PATH" "${box_check[@]:4}"
sed -i '/typst/d' "$G/base.txt"
OUT=$(gsort); rc=$?
check "  a skip a harness package answers is the box's only where the box no longer prints it" "1|1" \
    "$rc|$(grep -cx "           + check: skip the real typst's output not exercised: no typst on PATH" <<< "$OUT")"
glog check "${box_check[@]}"
printf '%s\n' "check: skip the real typst's output not exercised: no typst on PATH" >> "$G/base.txt"
bash "$SRC/tools/ci-gate.sh" lines "$G/apply.log" "$G/check.log" > "$G/same.txt"
OUT=$(bash "$ASSETS/gate.sh" --sort "$G/same.txt" "$G/apply.log" "$G/check.log" 2>&1); rc=$?
check "  no line differing is 0, and says so" "0|1" "$rc|$(grep -cx 'gate: no line differs from the baseline' <<< "$OUT")"
: > "$G/empty.txt"
OUT=$(bash "$ASSETS/gate.sh" --sort "$G/empty.txt" "$G/apply.log" "$G/check.log" 2>&1); rc=$?
check "  and a baseline with nothing in it compares nothing, 2, as compare says" "2|0" "$rc|$(grep -c 'differences, sorted' <<< "$OUT")"
OUT=$(bash "$ASSETS/gate.sh" --sort "$G/base.txt" 2>&1); rc=$?
check "  --sort with no log is a usage, 2" "2|1" "$rc|$(grep -c 'usage: sandbox/gate.sh --sort' <<< "$OUT")"
# Each package an answer names is the harness's, and each answer is a skip
# the baseline holds: a pattern no skip matches calls nothing the box's.
ANSWERS=$(source "$PACKAGES"; printf '%s\n' "${HARNESS_ANSWERS[@]}")
HARNESS_NOW=" $(source "$PACKAGES"; box_harness | tr '\n' ' ')"
BASE_SKIPS=$(sed -nE 's/^[a-z-]+: skip //p' "$SRC/tools/ci/gate-baseline.txt")
NOT_HARNESS="" DEAD=""
while read -r pkg re; do
    [[ "$HARNESS_NOW" == *" $pkg "* ]] || NOT_HARNESS+="$pkg "
    grep -qE -- "$re" <<< "$BASE_SKIPS" || DEAD+="$pkg "
done <<< "$ANSWERS"
check "every package HARNESS_ANSWERS names is one box_harness names, and each answers a skip tools/ci/gate-baseline.txt holds" \
    "7||" "$(grep -c . <<< "$ANSWERS")|$NOT_HARNESS|$DEAD"
# The same of HARNESS_MOVES, whose first half is a line the baseline holds.
MOVES=$(source "$PACKAGES"; printf '%s\n' "${HARNESS_MOVES[@]}")
BASE_BODIES=$(sed -nE 's/^[a-z-]+: //p' "$SRC/tools/ci/gate-baseline.txt")
NOT_HARNESS="" DEAD=""
while read -r pkg rest; do
    [[ "$HARNESS_NOW" == *" $pkg "* ]] || NOT_HARNESS+="$pkg "
    if [[ "$rest" != *" => "* ]] || ! grep -qE -- "${rest%% => *}" <<< "$BASE_BODIES"; then
        DEAD+="$pkg "
    fi
done <<< "$MOVES"
check "every package HARNESS_MOVES names is one box_harness names, and the line each moves is one tools/ci/gate-baseline.txt holds" \
    "2||" "$(grep -c . <<< "$MOVES")|$NOT_HARNESS|$DEAD"
# An answer is the box's only for a package the image installs: the same
# answer, for a package HARNESS does not name, calls nothing the box's.
G2="$WORK/g2"; mkdir -p "$G2"
cp "$ASSETS/gate.sh" "$ASSETS/jayos.sh" "$G2/"
sed -e "s/^    'typst no typst/    'not-in-the-image no typst/" "$PACKAGES" > "$G2/packages.sh"
glog check "${box_check[@]}"
OUT=$(bash "$G2/gate.sh" --sort "$G/base.txt" "$G/apply.log" "$G/check.log" 2>&1 | sed -n '/^gate: the differences, sorted$/,$p'); rc=$?
check "  and a skip answered for a package the image does not install is the change's" "1|1" \
    "$(grep -c "not-in-the-image" "$G2/packages.sh")|$(grep -cx "           - check: skip the real typst's output not exercised: no typst on PATH" <<< "$OUT")"
# A whole check CI skips for want of a harness package, run in the box: the
# skip gone and the check's ok new are both the box's, where the ok begins
# with the skip's subject, and an ok of another subject is the change's.
G3="$WORK/g3"; mkdir -p "$G3"
printf '%s\n' "apply: exit 0" "check: exit 0" "check: note nothing to fix, but 2 check(s) could not run" \
    "check: skip Firefox over the browser preferences not exercised:" > "$G3/base.txt"
printf '%s\n' "exit 0" > "$G3/apply.log"
printf '%s\n' "  ok   Firefox over the browser preferences holds each one as asked" \
    "  note nothing to fix, but 1 check(s) could not run" "exit 0" > "$G3/check.log"
OUT=$(bash "$ASSETS/gate.sh" --sort "$G3/base.txt" "$G3/apply.log" "$G3/check.log" 2>&1 | sed -n '/^gate: the differences, sorted$/,$p'); rc=$?
check "a whole check the box runs for a harness package: its skip gone and its ok new, both the box's" "0|1|1" \
    "$rc|$(grep -cF '+ check: ok Firefox over the browser preferences holds each one as asked  (firefox, which the image installs for the suites and the check runs whole)' <<< "$OUT")|$(grep -cF '(firefox, which the image installs for the suites)' <<< "$OUT")"
printf '%s\n' "  ok   Chromium over the browser preferences holds each one as asked" \
    "  note nothing to fix, but 1 check(s) could not run" "exit 0" > "$G3/check.log"
OUT=$(bash "$ASSETS/gate.sh" --sort "$G3/base.txt" "$G3/apply.log" "$G3/check.log" 2>&1 | sed -n '/^gate: the differences, sorted$/,$p'); rc=$?
check "  and an ok of another subject beside it is the change's" "1|1" \
    "$rc|$(grep -cxF '           + check: ok Chromium over the browser preferences holds each one as asked' <<< "$OUT")"
# A line CI prints that a harness package turns into another, HARNESS_MOVES:
# the pair is the box's, and either half alone, the pair across two labels or
# the pair for a package the image does not install is the change's.
G4="$WORK/g4"; mkdir -p "$G4"
US_CI="check: skip the live run not exercised: usbguard is not installed"
US_BOX="the live run not exercised: umockdev-wrapper is not installed"
g4() { bash "${1:-$ASSETS}/gate.sh" --sort "$G4/base.txt" "$G4/apply.log" "$G4/check.log" 2>&1 | sed -n '/^gate: the differences, sorted$/,$p'; return "${PIPESTATUS[0]}"; }
printf '%s\n' "apply: exit 0" "check: exit 0" "$US_CI" > "$G4/base.txt"
printf '%s\n' "exit 0" > "$G4/apply.log"
printf '%s\n' "         $US_BOX" "exit 0" > "$G4/check.log"
OUT=$(g4); rc=$?
check "a line a harness package turns into another is the box's, both halves" "0|2" \
    "$rc|$(grep -cF '(usbguard, which the image installs for the suites, moves the line)' <<< "$OUT")"
printf '%s\n' "exit 0" > "$G4/check.log"
OUT=$(g4); rc=$?
check "  and CI's half, gone with nothing in its place, is the change's" "1|1" \
    "$rc|$(grep -cxF "           - $US_CI" <<< "$OUT")"
printf '%s\n' "         $US_BOX" "exit 0" > "$G4/apply.log"
OUT=$(g4); rc=$?
check "  and so is the pair across two labels" "1|1|1" \
    "$rc|$(grep -cxF "           - $US_CI" <<< "$OUT")|$(grep -cxF "           + apply: skip $US_BOX" <<< "$OUT")"
printf '%s\n' "exit 0" > "$G4/apply.log"
printf '%s\n' "  ok   the live run somewhere else" "exit 0" > "$G4/check.log"
OUT=$(g4); rc=$?
check "  and so is another line of the same label in the box's half's place" "1|1|1" \
    "$rc|$(grep -cxF "           - $US_CI" <<< "$OUT")|$(grep -cxF "           + check: ok the live run somewhere else" <<< "$OUT")"
printf '%s\n' "apply: exit 0" "check: exit 0" > "$G4/base.txt"
printf '%s\n' "         $US_BOX" "exit 0" > "$G4/check.log"
OUT=$(g4); rc=$?
check "  and the box's half with no line of CI's gone" "1|1" \
    "$rc|$(grep -cxF "           + check: skip $US_BOX" <<< "$OUT")"
printf '%s\n' "apply: exit 0" "check: exit 0" "$US_CI" > "$G4/base.txt"
sed -e "s/^    'usbguard ^skip the live run/    'not-in-the-image ^skip the live run/" "$PACKAGES" > "$G2/packages.sh"
OUT=$(g4 "$G2"); rc=$?
check "  and the pair for a package the image does not install" "1|1|1" \
    "$(grep -c "'not-in-the-image ^skip the live run" "$G2/packages.sh")|$rc|$(grep -cxF "           - $US_CI" <<< "$OUT")"
# A root install put off that names fewer packages in the box: the terminal's
# tools, four of which the image installs. The box's names are CI's, in CI's
# order, less some HARNESS installs, and the rest of the line is the same;
# anything else is the change's.
G5="$WORK/g5"; mkdir -p "$G5"
TOOLS_TAIL="needs root, and with no terminal sudo cannot ask for a password"
printf '%s\n' "apply: exit 0" "apply: note installing fish starship zoxide fzf eza fastfetch tealdeer $TOOLS_TAIL" "check: exit 0" > "$G5/base.txt"
printf '%s\n' "exit 0" > "$G5/check.log"
g5() { # g5 <the box's apply line> [gate.sh's directory]: the sort's verdict
    printf '%s\n' "  $1" "exit 0" > "$G5/apply.log"
    bash "${2:-$ASSETS}/gate.sh" --sort "$G5/base.txt" "$G5/apply.log" "$G5/check.log" 2>&1 | sed -n '/^gate: the differences, sorted$/,$p'
    return "${PIPESTATUS[0]}"
}
OUT=$(g5 "note installing starship fastfetch tealdeer $TOOLS_TAIL"); rc=$?
check "a root install put off that names fewer packages in the box, each one HARNESS installs, is the box's, both lines" "0|2" \
    "$rc|$(grep -cF '(fish, zoxide, fzf, eza installed in the box, so not put off)' <<< "$OUT")"
RCS=""
for line in "note installing starship gh fastfetch tealdeer $TOOLS_TAIL" \
    "note installing fish zoxide fzf eza fastfetch tealdeer $TOOLS_TAIL" \
    "note installing fastfetch starship tealdeer $TOOLS_TAIL" \
    "note installing starship fastfetch tealdeer gh $TOOLS_TAIL" \
    "note installing starship fastfetch tealdeer needs root, but sudo refused it" \
    "ok the terminal's tools are installed"; do
    g5 "$line" >/dev/null; RCS+="$? "
done
check "  and the change's where the box names one CI's does not, before or after CI's, CI's alone names one HARNESS does not, the order moves, the rest of the line differs, or another line stands in its place" \
    "1 1 1 1 1 1 " "$RCS"
printf '%s\n' "  note installing starship fastfetch tealdeer $TOOLS_TAIL" "exit 0" > "$G5/check.log"
printf '%s\n' "apply: exit 0" "apply: note installing fish starship zoxide fzf eza fastfetch tealdeer $TOOLS_TAIL" "check: exit 0" > "$G5/base.txt"
OUT=$(g5 "ok something else"); rc=$?
check "  and so is the pair across two labels" "1|0" \
    "$rc|$(grep -cF 'so not put off' <<< "$OUT")"
printf '%s\n' "exit 0" > "$G5/check.log"
# HARNESS is the checkout's, so an image that installs one of them no longer
# is a checkout whose list no longer names it.
G2J="$WORK/g2j"; mkdir -p "$G2J/${LIST_REL%/*}" "$G2J/install.d" "$G2J/tools"
: > "$G2J/install.sh"; : > "$G2J/bootstrap.sh"
cp "$SRC/install.d/10-files.sh" "$G2J/install.d/"; cp "$SRC/tools/ci-gate.sh" "$G2J/tools/"
sed -e 's/^    fish fzf zoxide eza)$/    fzf zoxide eza)/' "$LIST" > "$G2J/$LIST_REL"
OUT=$(JAYOS_TREE="$G2J" g5 "note installing starship fastfetch tealdeer $TOOLS_TAIL"); rc=$?
check "  and so is the pair where the image installs one of them no longer" "1|1" \
    "$(grep -cx '    fzf zoxide eza)' "$G2J/$LIST_REL")|$rc"
OUT=$(JAYOS_TREE="$WORK/nowhere" bash "$ASSETS/gate.sh" --sort "$G5/base.txt" "$G5/apply.log" "$G5/check.log" 2>&1); rc=$?
check "  and --sort with no JayOS checkout to compare through is a 2, saying why" "2|1|0" \
    "$rc|$(grep -cxF "gate: JAYOS_TREE is $WORK/nowhere, which holds no install.sh and bootstrap.sh, so it is not a JayOS checkout" <<< "$OUT")|$(grep -c 'differences, sorted' <<< "$OUT")"
# The baseline itself, as the box with the four prints it: every line CI's
# gate holds, with what those four move moved, and nothing else. Each move
# is made once, so a baseline whose lines have moved fails here first.
G6="$WORK/g6"; mkdir -p "$G6"
for step in apply check jayos-check; do
    sed -nE "s/^$step: //p" "$SRC/tools/ci/gate-baseline.txt" | awk '
        /^exit [0-9]+$/ { print; next }
        /^(ok|note|fail)( |$)/ { print "  " $0; next }
        /^skip / { sub(/^skip /, ""); print "         " $0 }' > "$G6/$step.log"
done
OUT=$(bash "$ASSETS/gate.sh" --sort "$SRC/tools/ci/gate-baseline.txt" "$G6"/{apply,check,jayos-check}.log 2>&1); rc=$?
check "the baseline's own lines, logged again, compare as the baseline" "0|1" "$rc|$(grep -cx 'gate: no line differs from the baseline' <<< "$OUT")"
# The box with the harness prints CI's own lines, the check above: CI
# installs the harness itself since JayOS's baseline is a run's on GitHub,
# so the terminal's four tools, fish, fzf, zoxide and eza, move nothing.
# And with BOX_ONLY's too, as the box prints them once it has those seven:
# the skips six of them answer gone, the two lines usbguard and udisks2 move
# moved, and cava, udisksctl and magick gone from the optional programs
# missing and from the count of packages to install. Each line here is one
# the box's check printed without them.
G7="$WORK/g7"; mkdir -p "$G7"
cp "$G6/jayos-check.log" "$G7/"
awk '
    /^  note [0-9]+ optional missing: / {
        line = $0; sub(/^.* optional missing: /, "", line); m = split(line, w, " "); kept = ""; gone = 0
        for (i = 1; i <= m; i++) if (w[i] == "cava" || w[i] == "udisksctl" || w[i] == "magick") gone++; else kept = kept " " w[i]
        printf "  note %d optional missing:%s\n", m - gone, kept; moved += (gone == 3); next
    }
    /^  note Install [0-9]+ package\(s\) from the repos / {
        match($0, /[0-9]+/); c = substr($0, RSTART, RLENGTH); sub(/Install [0-9]+ /, "Install " (c - 3) " "); print; moved++; next
    }
    { print }
    END { print moved + 0 > "/dev/stderr" }' "$G6/apply.log" > "$G7/apply.log" 2> "$G7/apply.moved"
printf '         %s\n' \
    "the config against a real cava not exercised: cava is not installed (it is optional; sudo pacman -S cava)" \
    "the real typst's output not exercised: no typst on PATH" \
    "the real tinymist's output not exercised: no tinymist on PATH" \
    "a real fwupdmgr not exercised: fwupd is not installed here" \
    "the comparison not exercised: usbguard-rule-parser is not installed (it comes with usbguard)" \
    "a WebP wallpaper not exercised: no ImageMagick here that writes WebP" \
    "the thumbnails' format not exercised: no ImageMagick here" \
    "the tile's probe under Qt not exercised: no ImageMagick to make its pictures with" \
    "the photograph's pixels not exercised: no ImageMagick to read them" \
    "the photograph's dominant colour not exercised: no ImageMagick" > "$G7/answered"
awk -v answered="$G7/answered" '
    BEGIN { while ((getline l < answered) > 0) drop[l] = 1 }
    ($0 in drop) { dropped++; next }
    $0 == "         the live run not exercised: usbguard is not installed" {
        print "         the live run not exercised: umockdev-wrapper is not installed"; moved++; next
    }
    $0 == "         the udisks2 action cases not exercised: udisksctl is not installed here" {
        print "         the udisks2 action cases not exercised: they would act on real hardware"; moved++; next
    }
    { print }
    END { printf "%d %d\n", dropped, moved > "/dev/stderr" }' "$G6/check.log" > "$G7/check.log" 2> "$G7/check.moved"
OUT=$(bash "$ASSETS/gate.sh" --sort "$SRC/tools/ci/gate-baseline.txt" "$G7"/{apply,check,jayos-check}.log 2>&1 | sed -n '/^gate: the differences, sorted$/,$p'); rc=$?
check "and as the box with BOX_ONLY's seven too prints them, every line that moves is the box's own" \
    "2|10 2|0|1|2|2|10|4" \
    "$(cat "$G7/apply.moved")|$(cat "$G7/check.moved")|$rc|$(grep -cx "gate: every line that differs is the box's own" <<< "$OUT")|$(grep -cF '(cava, udisksctl, magick installed in the box)' <<< "$OUT")|$(grep -cE '\([0-9]+ in CI, [0-9]+ in the box\)' <<< "$OUT")|$(grep -cE '\((cava|typst|tinymist|fwupd|usbguard|imagemagick), which the image installs for the suites\)' <<< "$OUT")|$(grep -cE '\((usbguard|udisks2), which the image installs for the suites, moves the line\)' <<< "$OUT")"

CODE_GATE=$(grep -vE '^[[:space:]]*#' "$GATE")
check "the gate in the box runs the commit's compare and baseline, sorted by this repository's gate.sh, and exits as the sort does" "1|1" \
    "$(grep -cxF 'compare_sorted tools/ci-gate.sh tools/ci/gate-baseline.txt "$CI_LOGS"/*.log; rc=$?' <<< "$CODE_GATE")|$(grep -cx 'exit \$rc' <<< "$CODE_GATE")"
# In the box the checkout is the tree at /src, named before anything reads
# one: git refuses root a top level there, and the copy's directory has no
# checkout beside it.
check "  and names /src as the JayOS checkout before anything there reads one" "1" \
    "$(awk '/^export JAYOS_TREE=\/src$/ && !e { e = NR } /^umask 022$/ && !u { u = NR } END { print (e && u && e < u) ? 1 : 0 }' <<< "$CODE_GATE")"

# The CRT harness's headers and libraries, which the image carries.
PKGS_NOW=$(bash "$PACKAGES")
check "the image carries the EGL and GLES headers tools/test-crt.sh builds its harness against, and Mesa to draw with" "1|1|1" \
    "$(grep -cx libglvnd <<< "$PKGS_NOW")|$(grep -cx mesa <<< "$PKGS_NOW")|$(grep -cE '^ARG BASE=docker\.io/library/archlinux:base-devel@' "$CONTAINERFILE")"
# The base by digest, the one sandbox/PROVENANCE.md records, and nothing in
# the Containerfile builds on another.
BASE_PROV="$ASSETS/PROVENANCE.md"
base_field() { sed -nE "s/^\| $1 \| \`([^\`]+)\` \|$/\1/p" "$BASE_PROV" | head -1; }
# No machine ID, as CI's container has none: the box is where a fault CI
# would meet is met first, libdbus's ending of a process that asks for one
# among them. Comments are stripped, since the Containerfile's says why.
check "the image and the session make no machine ID, as CI's container has none" "0" \
    "$(cat "$CONTAINERFILE" "$SANDBOX" "$ASSETS"/*.sh | grep -vE '^[[:space:]]*#' \
        | grep -cE 'machine-id|machine_id|dbus-uuidgen|systemd-machine-id-setup|systemd-firstboot')"
check "the image is built on Arch's base-devel by the digest sandbox/PROVENANCE.md records, and on nothing else" "1|1|1|2" \
    "$(base_field image | grep -cx 'docker\.io/library/archlinux:base-devel')|$(base_field digest | grep -cxE 'sha256:[0-9a-f]{64}')|$(grep -cxF "ARG BASE=$(base_field image)@$(base_field digest)" "$CONTAINERFILE")|$(grep -cE '^(ARG BASE|FROM)\b' "$CONTAINERFILE")"

# The backdrop, against a stand-in Quickshell that loads as the real one says
# it does, and a grim that writes down what was under the shell when it ran.
BD="$WORK/bd"; mkdir -p "$BD/run/sandbox" "$BD/bin" "$BD/src/share/wallpapers" "$BD/assets/scenes"
printf 'MODE=shell\nWAYLAND_DISPLAY=none\nSWAY_PID=999999\n' > "$BD/run/sandbox/env"
cp "$ASSETS/scenes/Backdrop.qml" "$BD/assets/scenes/"
printf 'photo\n' > "$BD/src/share/wallpapers/sunset-by-the-pier.jpg"
printf 'other\n' > "$BD/other.png"
cat > "$BD/bin/quickshell" <<'SHEND'
#!/usr/bin/env bash
printf '%s\n' "${BACKDROP_IMAGE:-}" >> "$BD_LOG"
[[ -n "${BD_SLOW:-}" ]] && sleep "$BD_SLOW"
[[ -n "${BD_QML_ERROR:-}" ]] && echo "WARN: file:///x/Backdrop.qml:30:5: TypeError: Cannot read property"
echo "INFO: Configuration Loaded"
exec sleep 60
SHEND
cat > "$BD/bin/grim" <<'SHEND'
#!/usr/bin/env bash
printf 'grim over %s\n' "$(cat "$BD_RUN/sandbox/backdrop/image" 2>/dev/null || echo black)" >> "$BD_LOG"
printf 'P6\n2 1\n255\n\0\0\0\0\0\0' > "${@: -1}"
SHEND
chmod +x "$BD/bin/quickshell" "$BD/bin/grim"
bd() { PATH="$BD/bin:$PATH" BD_LOG="$BD/log" BD_RUN="$BD/run" XDG_RUNTIME_DIR="$BD/run" SANDBOX_ASSETS="$BD/assets" \
    SANDBOX_SRC="$BD/src" SANDBOX_BACKDROP_WAIT=0 in_session "$*" 2>&1; }
bd_pid() { cat "$BD/run/sandbox/backdrop/pid" 2>/dev/null; }
: > "$BD/log"
OUT=$(bd 'backdrop photo'); rc=$?
PID1=$(bd_pid)
check "backdrop photo starts a Quickshell of its own over the tree's photograph, and keeps it" \
    "0|$BD/src/share/wallpapers/sunset-by-the-pier.jpg|photo|1|1" \
    "$rc|$(tail -1 "$BD/log")|$(cat "$BD/run/sandbox/backdrop/image")|$( [[ -n "$PID1" ]] && kill -0 "$PID1" 2>/dev/null && echo 1)|$(cmp -s "$ASSETS/scenes/Backdrop.qml" "$BD/run/sandbox/backdrop/Backdrop.qml" && echo 1)"
check "  backdrop alone says it, and status names it" "the shell is drawn over photo|1" \
    "$(bd 'backdrop')|$(bd 'status' | grep -cx 'backdrop: photo')"
OUT=$(bd "maybe_over shot --over '$BD/other.png' '$BD/out.png'"); rc=$?
check "a shot --over an image is taken over it, with a note that the verdict counts it, and the backdrop before is put back" \
    "grim over $BD/other.png|1|photo|$BD/src/share/wallpapers/sunset-by-the-pier.jpg" \
    "$(grep '^grim over' "$BD/log" | head -1)|$(grep -c "over $BD/other.png: the verdict counts the backdrop's pixels too" <<< "$OUT")|$(cat "$BD/run/sandbox/backdrop/image")|$(tail -1 "$BD/log")"
OUT=$(bd 'backdrop off'); rc=$?
sleep 0.2
check "backdrop off stops it and forgets it" "0|0|0|1" \
    "$rc|$(kill -0 "$(tail -1 <<< "$PID1")" 2>/dev/null && echo 1 || echo 0)|$( [[ -e "$BD/run/sandbox/backdrop/image" ]] && echo 1 || echo 0)|$(grep -c 'drawn over black' <<< "$OUT")"
: > "$BD/log"
OUT=$(bd "maybe_over shot --over photo '$BD/out.png'"); rc=$?
check "  and a shot --over with none before leaves none after" "grim over photo|0" \
    "$(grep '^grim over' "$BD/log" | sort -u)|$( [[ -e "$BD/run/sandbox/backdrop/image" ]] && echo 1 || echo 0)"
N=$(grep -c . "$BD/log")
OUT=$(bd "backdrop '$BD/none.png'"); R1=$?
OUT2=$(bd 'maybe_over shot --over'); R2=$?
check "backdrop refuses an image that is not there before starting anything, and --over wants one" "1|$N|1|1" \
    "$R1|$(grep -c . "$BD/log")|$(grep -c 'no image at' <<< "$OUT")|$R2"
OUT=$(BD_QML_ERROR=1 bd 'backdrop photo'); rc=$?
check "  and one whose QML errs is stopped and said, and not kept" "1|1|0" \
    "$rc|$(grep -c 'the backdrop failed' <<< "$OUT")|$( [[ -e "$BD/run/sandbox/backdrop/image" ]] && echo 1 || echo 0)"
# The last backdrop's log says it loaded, and this one is slow to say
# anything: the wait has to read this start's lines, not that one's. With
# the log emptied only by the launch's own redirection, a full run read the
# old line first and kept a backdrop whose QML failed.
printf 'INFO: Configuration Loaded\n' > "$BD/run/sandbox/backdrop/out"
OUT=$(BD_SLOW=1 BD_QML_ERROR=1 bd 'backdrop photo'); rc=$?
check "  and over the last backdrop's log, a slow one that errs is waited for, stopped and said" "1|1|0|0" \
    "$rc|$(grep -c 'the backdrop failed' <<< "$OUT")|$( [[ -e "$BD/run/sandbox/backdrop/image" ]] && echo 1 || echo 0)|$(grep -c 'Configuration Loaded' "$BD/run/sandbox/backdrop/out" | awk '{ print ($1 > 1) }')"
pkill -f "$BD/bin/quickshell" 2>/dev/null
SESSION_CODE=$(grep -vE '^[[:space:]]*#' "$SESSION")
# Each launch whose log a wait reads empties that log itself and appends to
# it, so a stale line from the start before is never what the wait finds.
LOG_STARTS=0
for f in '"$dir/out"' '"$STATE/scene.out"' '"$log"'; do
    grep -qxF "    : > $f" <<< "$SESSION_CODE" \
        && grep -qE "setsid quickshell .*>> $(sed 's/[$.]/\\&/g' <<< "$f") 2>&1 < /dev/null &$" <<< "$SESSION_CODE" \
        && LOG_STARTS=$((LOG_STARTS + 1))
done
check "the backdrop, the scene and the start-up timing each empty the log they wait on before the start, and the start appends" "3|0" \
    "$LOG_STARTS|$(grep -cE 'setsid quickshell .* > "\$(dir/out|STATE/scene\.out|log)"' <<< "$SESSION_CODE")"
check "down forgets the backdrop, restart and startup start it again, and accept counts no capture over one" "1|1|1|1" \
    "$(grep -cF 'rm -f "$STATE/backdrop/pid" "$STATE/backdrop/image"' <<< "$(awk '/^down\(\) \{/,/^\}/' <<< "$SESSION_CODE")")|$(grep -cF '[[ -z "$backdrop_was" ]] || backdrop "$backdrop_was"' <<< "$(awk '/^restart\(\) \{/,/^\}/' <<< "$SESSION_CODE")")|$(grep -cF '[[ -z "$backdrop_was" ]] || backdrop "$backdrop_was" >/dev/null' <<< "$(awk '/^startup\(\) \{/,/^\}/' <<< "$SESSION_CODE")")|$(awk '/^accept\(\) \{/,/^\}/' <<< "$SESSION_CODE" | grep -A1 -xF '    if [[ -n "$(backdrop_now)" ]]; then' | grep -cF 'a backdrop is up, and a capture over it always holds something')"
BQ=$(grep -vE '^[[:space:]]*//' "$ASSETS/scenes/Backdrop.qml")
check "the backdrop is on the background layer of every screen, under the bar's zone, reading the image it is handed and nothing of the shell's" \
    "1|1|1|1|0" \
    "$(grep -cF 'WlrLayershell.layer: WlrLayer.Background' <<< "$BQ")|$(grep -cF 'model: Quickshell.screens' <<< "$BQ")|$(grep -cF 'exclusionMode: ExclusionMode.Ignore' <<< "$BQ")|$(grep -cF 'Quickshell.env("BACKDROP_IMAGE")' <<< "$BQ")|$(grep -c '^import "' <<< "$BQ")"

# The host's side: an image here copied into the box, photo as it is, and a
# file that is no picture refused before the box is asked.
hb() { : > "$WORK/hb.log"; PATH="$WORK/engines/passengine:$PATH" ENGINE_LOG="$WORK/hb.log" SANDBOX_UID=1000 SANDBOX_GID=1000 \
    SANDBOX_OUT="$WORK/hbout" bash "$SANDBOX" "$@" >/dev/null 2>&1; }
printf 'png\n' > "$WORK/pic.png"; printf 'text\n' > "$WORK/pic.txt"
hb shot --over photo one
L1=$(grep -c '^exec -i -u jay .* sandbox-session shot --over photo /tmp/one.png$' "$WORK/hb.log")
hb shot --over "$WORK/pic.png" two
L2="$(grep -cx "cp $WORK/pic.png jayos-sandbox:/tmp/sandbox-backdrop.png" "$WORK/hb.log")$(grep -c '^exec -i -u jay .* sandbox-session shot --over /tmp/sandbox-backdrop.png /tmp/two.png$' "$WORK/hb.log")"
hb pages --over photo
L3=$(grep -c '^exec -i -u jay .* sandbox-session pages --over photo /tmp/pages$' "$WORK/hb.log")
hb surfaces
L4=$(grep -c '^exec -i -u jay .* sandbox-session surfaces /tmp/surfaces$' "$WORK/hb.log")
hb backdrop off
L5=$(grep -c '^exec -i -u jay .* sandbox-session backdrop off$' "$WORK/hb.log")
hb check
check "the check verb runs the check fullrun runs, the session's sound server handed on" "1|1" \
    "$(grep -cF 'export VOLUME_POPUP_LIVE_RUNTIME="$rt" PAD_SOUNDS_LIVE_RUNTIME="$rt"' "$WORK/hb.log")|$(grep -c '^ *exec ./install.sh --check$' "$WORK/hb.log")"
check "the host's shot, pages and surfaces hand --over on, an image copied in under a name of the box's, and backdrop its word" \
    "1|11|1|1|1" "$L1|$L2|$L3|$L4|$L5"
RCS=""; EXECS=0
for args in "shot --over $WORK/pic.txt" "shot --over off" "shot --over $WORK/missing.png" "shot ../x" "backdrop $WORK/pic.txt"; do
    hb $args; RCS+="$? "; EXECS=$((EXECS + $(grep -c '^exec ' "$WORK/hb.log")))
done
check "  and refuses a file that is no picture, off, a missing one and a shot named by a path, before the box is asked" \
    "1 1 1 1 1 |0" "$RCS|$EXECS"

# ── 3d. the sandbox's own files in the box: this repository's copy ──────────
step "a box runs the sandbox's files from a copy of its own, this repository's, delivered where it holds another or none"

# A box that is a directory here: an exec as its root runs the command it is
# given with the paths handed to it moved under BOX_ROOT, and cat reads from
# there. ASSET_REFUSE has the box refuse the copy, and ASSET_CUT hands it
# only the archive's first 4 KiB. It starts as a box made from an image built
# before the sandbox had a repository of its own: a sandbox-session that runs
# session.sh from the tree it mounts, and no copy.
BR="$WORK/assetbox" DEST="$WORK/assetbox/usr/local/share/jayos-sandbox"
mkdir -p "$BR/usr/local/bin"
printf '%s\n' '#!/bin/sh' 'if [ -r /src/tools/sandbox/session.sh ]; then exec bash /src/tools/sandbox/session.sh "$@"; fi' \
    'exec bash /usr/local/lib/sandbox-session.sh "$@"' > "$BR/usr/local/bin/sandbox-session"
chmod 0755 "$BR/usr/local/bin/sandbox-session"
cat > "$FAKES/assetengine" <<'SHEND'
#!/usr/bin/env bash
a="$*"; printf '%s\n' "${a//$'\n'/ }" >> "$ENGINE_LOG"
[[ "$1" == exec ]] || exit 0
shift
user=""
while [[ "${1:-}" == -* ]]; do
    case "$1" in
        -u) user=$2; shift 2 ;;
        -w|-e) shift 2 ;;
        *) shift ;;
    esac
done
shift
[[ "${1:-}" == cat ]] && exec cat "$BOX_ROOT$2"
if [[ "$user" == 0 && "${1:-}" == sh && "${2:-}" == -c ]]; then
    [[ -n "${ASSET_REFUSE:-}" ]] && exit 3
    if [[ -n "${ASSET_CUT:-}" ]]; then
        head -c 4096 | sh -c "$3" "$4" "$BOX_ROOT$5" "$6" "$BOX_ROOT$7"
        exit
    fi
    exec sh -c "$3" "$4" "$BOX_ROOT$5" "$6" "$BOX_ROOT$7"
fi
exit 0
SHEND
chmod +x "$FAKES/assetengine"; as_podman "$FAKES/assetengine" >/dev/null
ab() { # ab <sandbox.sh> <verb...>: a sandbox.sh against the box that is a directory
    local sb="$1"; shift
    PATH="$WORK/engines/assetengine:$PATH" ENGINE_LOG="$WORK/asset.log" BOX_ROOT="$BR" SANDBOX_UID=1000 SANDBOX_GID=1000 \
        https_proxy= HTTPS_PROXY= bash "$sb" "$@" 2>&1
}
: > "$WORK/asset.log"; OUT=$(ab "$SANDBOX" status); rc=$?
check "a session verb in a box with no copy delivers this repository's sandbox/ first, whole, with its digest, and says so" \
    "0|1|0|$(in_sandbox assets_digest)" \
    "$rc|$(grep -c "delivering this repository's sandbox/ to /usr/local/share/jayos-sandbox in jayos-sandbox" <<< "$OUT")|$(diff -r -x .digest "$ASSETS" "$DEST" >/dev/null 2>&1; echo $?)|$(cat "$DEST/.digest" 2>/dev/null)"
check "  before the verb, which then runs from it" "1" \
    "$(awk '/ -u 0 jayos-sandbox sh -c / && !d { d = NR } /sandbox-session status$/ && !v { v = NR } END { print (d && v && d < v) ? 1 : 0 }' "$WORK/asset.log")"
check "  and points the older image's sandbox-session at the copy, as the image's own is" \
    "$(printf '%s\n' '#!/bin/sh' 'exec bash /usr/local/share/jayos-sandbox/session.sh "$@"')|1" \
    "$(sed "s|$BR||" "$BR/usr/local/bin/sandbox-session")|$([[ -x "$BR/usr/local/bin/sandbox-session" ]] && echo 1)"
check "  its files dated as delivered, not as packed, so pointer.c is newer than a pointer an older copy built" "1" \
    "$(( $(stat -c %Y "$DEST/pointer.c") > 1000000000 ))"
: > "$WORK/asset.log"; OUT=$(ab "$SANDBOX" status); rc=$?
check "a box whose copy is this repository's is delivered nothing" "0|0|0|1" \
    "$rc|$(grep -c 'delivering' <<< "$OUT")|$(grep -c ' -u 0 jayos-sandbox sh -c ' "$WORK/asset.log")|$(grep -c 'sandbox-session status$' "$WORK/asset.log")"
# Another copy: a file changed, one taken out, and one the host left
# writable by its group, as a umask of 002 leaves every file.
SBC="$WORK/sbcopy"; mkdir -p "$SBC"
cp -a "$SANDBOX" "$ASSETS" "$SBC/"
printf '\n-- changed here\n' >> "$SBC/sandbox/hl-trace.lua"
rm -f "$SBC/sandbox/pads/two.json"
chmod g+w "$SBC/sandbox/pads/xbox.json"
: > "$WORK/asset.log"; OUT=$(ab "$SBC/sandbox.sh" status); rc=$?
check "a box whose copy is another's is given this one whole, the file taken out gone with it, and nothing left beside it" "0|0|0|0" \
    "$rc|$(diff -r -x .digest "$SBC/sandbox" "$DEST" >/dev/null 2>&1; echo $?)|$([[ -e "$DEST/pads/two.json" ]] && echo 1 || echo 0)|$(find "$BR/usr/local/share" -mindepth 1 -maxdepth 1 -name 'jayos-sandbox?*' | grep -c .)"
check "  written by root alone and read by anyone, each script's executable bit kept and no other given" "0|755|1|0" \
    "$(find "$DEST" -perm /022 | grep -c .)|$(stat -c %a "$DEST")|$([[ -x "$DEST/standins/hyprctl" ]] && echo 1)|$([[ -x "$DEST/pads/xbox.json" ]] && echo 1 || echo 0)"
cp -a "$DEST" "$WORK/dest-before"
printf '\n-- changed again\n' >> "$SBC/sandbox/hl-trace.lua"
: > "$WORK/asset.log"; OUT=$(ASSET_REFUSE=1 ab "$SBC/sandbox.sh" status); rc=$?
check "a copy the box refuses stops the verb before it runs, saying so" "1|1|0" \
    "$rc|$(grep -c 'could not deliver sandbox/ to /usr/local/share/jayos-sandbox in jayos-sandbox: the box exited 3' <<< "$OUT")|$(grep -c 'sandbox-session status$' "$WORK/asset.log")"
: > "$WORK/asset.log"; OUT=$(ASSET_CUT=1 ab "$SBC/sandbox.sh" status); rc=$?
check "  and one that does not unpack leaves the copy there whole, and nothing of its own beside it" "1|0|0|0" \
    "$rc|$(diff -r "$WORK/dest-before" "$DEST" >/dev/null 2>&1; echo $?)|$(find "$BR/usr/local/share" -mindepth 1 -maxdepth 1 -name 'jayos-sandbox?*' | grep -c .)|$(grep -c 'sandbox-session status$' "$WORK/asset.log")"
printf 'stale\n' > "$DEST/.digest"
: > "$WORK/asset.log"; ab "$SANDBOX" exec true >/dev/null
check "a verb that runs none of the sandbox's files reads no copy and delivers none, whatever the box holds" "0|0" \
    "$(grep -c '\.digest' "$WORK/asset.log")|$(grep -c -- ' -u 0 ' "$WORK/asset.log")"

# ── 4. the VM: the image's bytes pinned, its seed whole ─────────────────────
step "the VM boots the pinned image, and nothing else"

check "PROVENANCE.md pins a file, its https URL and a sha256" "1|1|1" \
    "$(in_sandbox 'pinned file' | grep -cE '^Arch-Linux-x86_64-cloudimg-[0-9.]+\.qcow2$')|$(in_sandbox 'pinned url' | grep -cE '^https://.*/'"$(in_sandbox 'pinned file')"'$')|$(in_sandbox 'pinned sha256' | grep -cE '^[0-9a-f]{64}$')"

# A provenance pinning a small file's hash: the real image is 550 MB.
printf 'the right bytes\n' > "$WORK/right"
RIGHT_SHA=$(sha256sum "$WORK/right" | cut -d' ' -f1)
cat > "$WORK/PROVENANCE.md" <<MDEND
| file | \`small.qcow2\` |
| url | \`https://example.invalid/small.qcow2\` |
| sha256 | \`$RIGHT_SHA\` |
MDEND
mkdir -p "$WORK/vmcache/vm"
printf 'some other bytes\n' > "$WORK/vmcache/vm/small.qcow2"
OUT=$(SANDBOX_PROVENANCE="$WORK/PROVENANCE.md" SANDBOX_CACHE="$WORK/vmcache" in_sandbox vm_fetch 2>&1); rc=$?
check "an image that is not the pinned bytes is refused, and set aside" "1|1|1" \
    "$rc|$(grep -c "sha256 is" <<< "$OUT")|$([[ -f "$WORK/vmcache/vm/small.qcow2.rejected" && ! -f "$WORK/vmcache/vm/small.qcow2" ]] && echo 1)"
cp "$WORK/right" "$WORK/vmcache/vm/small.qcow2"
OUT=$(SANDBOX_PROVENANCE="$WORK/PROVENANCE.md" SANDBOX_CACHE="$WORK/vmcache" in_sandbox vm_fetch 2>&1); rc=$?
check "and the pinned bytes are taken" "0|1" "$rc|$(grep -c "matches" <<< "$OUT")"

: > "$WORK/kvm"
VMARGS_KVM=$(SANDBOX_PROVENANCE="$WORK/PROVENANCE.md" SANDBOX_CACHE="$WORK/vmcache" SANDBOX_KVM_DEV="$WORK/kvm" in_sandbox "vm_args '$WORK/seed'")
VMARGS_TCG=$(SANDBOX_PROVENANCE="$WORK/PROVENANCE.md" SANDBOX_CACHE="$WORK/vmcache" SANDBOX_KVM_DEV="$WORK/nokvm" in_sandbox "vm_args '$WORK/seed'")
check "every write is discarded with the VM (-snapshot)" "1" "$(grep -c 'snapshot=on' <<< "$VMARGS_KVM")"
check "no window, and a QMP socket to see and stop it through" "1|1" \
    "$(grep -cx 'none' <<< "$VMARGS_KVM")|$(grep -cE '^unix:.*/qmp\.sock,server=on,wait=off$' <<< "$VMARGS_KVM")"
check "the seed is a drive labelled CIDATA, which cloud-init's NoCloud reads" "1" "$(grep -c "file.label=CIDATA" <<< "$VMARGS_KVM")"
check "KVM with the host's CPU where there is KVM, TCG with max where not" "kvm host|tcg max" \
    "$(grep -A1 -x -- '-accel' <<< "$VMARGS_KVM" | tail -1) $(grep -A1 -x -- '-cpu' <<< "$VMARGS_KVM" | tail -1)|$(grep -A1 -x -- '-accel' <<< "$VMARGS_TCG" | tail -1) $(grep -A1 -x -- '-cpu' <<< "$VMARGS_TCG" | tail -1)"

if command -v ssh-keygen >/dev/null; then
    SEED=$(SANDBOX_CACHE="$WORK/seedcache" SANDBOX_CA_FILE="$WORK/ca.crt" in_sandbox vm_seed 2>/dev/null)
    check "the seed carries the key made for it, and no placeholder" "1|0" \
        "$(grep -cF "$(cat "$WORK/seedcache/vm/id_ed25519.pub")" "$SEED/user-data")|$(grep -c '@SSH_KEY@' "$SEED/user-data")"
    check "and the CA it was asked to trust, as cloud-init writes files, after the template's last key" "1|1|write_files:" \
        "$(grep -c "content: $(base64 -w0 < "$WORK/ca.crt")" "$SEED/user-data")|$(grep -cx 'bootcmd:' "$SEED/user-data")|$(grep -E '^[a-z_]+:' "$SEED/user-data" | tail -1)"
    check "sshd is started in cloud-init's first stage, not its last" "1" \
        "$(awk '/^bootcmd:/ { on = 1; next } /^[a-z_]+:/ { on = 0 } on' "$SEED/user-data" | grep -c 'enable, --now, --no-block, sshd')"
else
    skip "the seed's key not exercised: no ssh-keygen here"
fi
path_without "$WORK/nokeygen" ssh-keygen
SEED=$(PATH="$WORK/nokeygen" SANDBOX_CACHE="$WORK/nokeycache" in_sandbox vm_seed 2>"$WORK/seed.err")
check "without ssh-keygen it boots keyless and says so, with no placeholder or empty key list left" "1|0|0" \
    "$(grep -c 'vm-ssh cannot log in' "$WORK/seed.err")|$(grep -c '@SSH_KEY@' "$SEED/user-data")|$(grep -cE '^ +ssh_authorized_keys:' "$SEED/user-data")"
check "the seed's meta-data names the host" "1" "$(grep -c '^local-hostname: jayos-sandbox$' "$SEED/meta-data")"

# QMP's screendump, PPM always, to PNG without ImageMagick: decoded again and
# compared pixel for pixel.
path_without "$WORK/nomagick" magick convert
PATH="$WORK/nomagick" in_sandbox "ppm_to_png '$WORK/bar.ppm' '$WORK/bar.png'"
check "a PPM becomes the same picture as a PNG with nothing but python" "same" "$(python3 -I - "$WORK/bar.ppm" "$WORK/bar.png" <<'PYEND'
import sys, zlib, struct
ppm = open(sys.argv[1], "rb").read().split(maxsplit=4)
w, h, pix = int(ppm[1]), int(ppm[2]), ppm[4][: int(ppm[1]) * int(ppm[2]) * 3]
png = open(sys.argv[2], "rb").read()
assert png[:8] == b"\x89PNG\r\n\x1a\n"
pos, idat, dims = 8, b"", None
while pos < len(png):
    n = struct.unpack(">I", png[pos:pos + 4])[0]; t = png[pos + 4:pos + 8]; d = png[pos + 8:pos + 8 + n]
    if t == b"IHDR": dims = struct.unpack(">II", d[:8])
    if t == b"IDAT": idat += d
    pos += 12 + n
raw = zlib.decompress(idat)
rows = b"".join(raw[y * (w * 3 + 1) + 1:(y + 1) * (w * 3 + 1)] for y in range(h))
print("same" if dims == (w, h) and rows == pix else "different")
PYEND
)"

# ── 5. read: the image, and what is never run ───────────────────────────────
step "the image and the VM, read"

# Every verb the dispatch takes is in the header's list, which is the verb's
# usage, and in the guide: doctor and exec were taken and the guide named
# neither.
VERBS=$(grep -vE '^[[:space:]]*#' "$SANDBOX" | awk '/^case "\$verb" in$/ { on = 1; next } on && /^esac$/ { exit } on' \
    | grep -oE '^    [a-z][a-z|-]*\)' | tr -d ' )' | tr '|' '\n' | sort -u)
UNNAMED=""
for v in $VERBS; do
    grep -qE "^#   sandbox\.sh $v( |$)" "$SANDBOX" || UNNAMED+="header:$v "
    grep -qE "sandbox\.sh $v( |\`|$)|\`${v}[\` ]" "$GUIDE" || UNNAMED+="guide:$v "
done
check "every verb sandbox.sh takes, fifty-four, is in its header's list and in docs/SANDBOX.md" "54|" \
    "$(grep -c . <<< "$VERBS")|$UNNAMED"

CF=$(grep -vE '^[[:space:]]*#' "$CONTAINERFILE")
check "the image installs the list it is given, and fails without one" "1|1" \
    "$(grep -c 'pacman -Syu --noconfirm --needed \$PACKAGES' <<< "$CF")|$(grep -c 'test -n "\$PACKAGES"' <<< "$CF")"
# The user's line by its arguments, not its command's name: jayos-check
# notifycheck holds every shell file to never naming the commands that make or
# remove an account, and a pattern that spells one is read as doing it.
check "it runs as a user made with the uid given, never as root" "1|1" \
    "$(grep -cF -- '-m -u "$SANDBOX_UID" -g "$SANDBOX_GID" -s /bin/bash jay' <<< "$CF")|$(grep -cx 'USER jay' <<< "$CF")"
check "sway's file capability is dropped, which a container refuses to exec" "1" "$(grep -c 'setcap -r /usr/bin/sway' <<< "$CF")"
CODE=$(grep -vE '^[[:space:]]*#' "$SANDBOX")
check "nothing in the harness runs pkgbuilds/build.sh, which parses pacman's PKGBUILD off the network" "0" \
    "$(grep -c 'pkgbuilds/build\.sh' <<< "$CODE")"
check "the image carries the sandbox's files at /usr/local/share/jayos-sandbox, and its session runs from them" "1|1" \
    "$(grep -cxF 'COPY assets/ /usr/local/share/jayos-sandbox/' <<< "$CF")|$(grep -cF "printf '%s\n' '#!/bin/sh' 'exec bash /usr/local/share/jayos-sandbox/session.sh \"\$@\"' > /usr/local/bin/sandbox-session" <<< "$CF")"
check "check hands the suites the session's sound server only where it answers, and nothing else of the session's" "1|1" \
    "$(grep -cF 'pactl info >/dev/null 2>&1 && printf %s "$XDG_RUNTIME_DIR") )' <<< "$CODE")|$(grep -cF '[[ -n "$rt" ]] && export VOLUME_POPUP_LIVE_RUNTIME="$rt"' <<< "$CODE")"
check ".gitignore keeps a stray image out of a commit" "1" "$(grep -cx '\*\.qcow2' "$ROOT/.gitignore")"
UD=$(grep -vE '^[[:space:]]*#' "$USERDATA")
check "the seed installs no packages, which would wait on the guest's network" "0" "$(grep -c '^packages:' <<< "$UD")"

# ── 6. a pad's walk ──────────────────────────────────────────────────────────
step "walk drives a pad's steps through a widget and says what the focus did"

# sandbox/padwalk.py against a stand-in shell: a widget made of a
# model, which takes the walk's event lines as the shell does and answers
# `padFocus` in its shape (SpatialFocus.report, held under Qt by
# tools/test-pad-nav.sh). Each fault the walk says is one the model has.
WALKER="$ASSETS/padwalk.py"
W="$WORK/walk"
mkdir -p "$W"
cat > "$W/shell.py" <<'PYEND'
import json, os, sys
here = os.path.dirname(os.path.abspath(__file__))
model = json.load(open(os.path.join(here, "model.json")))
sp = os.path.join(here, "state.json")
st = json.load(open(sp)) if os.path.exists(sp) else {"open": False, "focus": None, "menu": False, "seen": 0, "outcome": "", "pressed": [], "cleared": False}
C = model["controls"]
def prop(k, name, default=None):
    # What a menu's entry does under the control that opened it, where that
    # is its own: one dropdown drawn for many rows, as the gesture grid's.
    under = C[k].get("under", {}).get(st.get("opener") or "", {})
    return under[name] if name in under else C[k].get(name, default)
def shown(k):
    # A ghost is drawn only while the widget is still settling, as a page's
    # grid stood elsewhere, at another size, while the control room opened.
    # A menu's entries are drawn while a menu is open, or that menu alone
    # where they name it; a list's row it makes as it scrolls, only while
    # the focus is near it; and a row of another listing, only once a press
    # in the menu has listed it, as Up does in the file browser.
    menu = C[k].get("menu")
    return (not menu or (st["menu"] and (menu is True or menu == st.get("opens")))) \
        and not (C[k].get("clearable") and st.get("cleared")) \
        and not (C[k].get("listed") and not st.get("listed")) \
        and not (C[k].get("ghost") and st.get("unsettled", 0) <= 0) \
        and not ("near" in C[k] and st.get("focus") not in C[k]["near"])
def first():
    f = model["first"]
    return next((k for k in f if shown(k)), None) if isinstance(f, list) else f
def step(a):
    act, d, f = a["action"], a.get("direction"), st["focus"]
    if not st["open"]:
        return
    # A step that reaches the widget before it has settled, which a walk
    # told it has not should never send.
    if st.get("unsettled", 0) > 0:
        st["early"] = st.get("early", 0) + 1
    if act == "move":
        if f is None:
            st["focus"], st["outcome"] = first(), "moved"
            return
        to = prop(f, "moves", {}).get(d)
        if to is None or (to in C and not shown(to)):
            st["outcome"] = "edge"
        elif to == "LOST":
            st["focus"], st["outcome"] = None, "moved"
        elif to == "CLOSE":
            st["open"] = False
        else:
            st["focus"], st["outcome"] = to, "moved"
            # A page that polls on a timer of its own, as the Network page
            # asks every few seconds: a check out again as the step lands.
            if model.get("polls") and st.get("unsettled", 0) <= 0:
                st["unsettled"], st["why"], st["then"] = model["polls"], "polling", 0
    elif act == "select" and f is not None:
        st["pressed"].append(f)
        s = prop(f, "south", "pressed")
        st["outcome"] = {"none": "none", "own": "", "lose": ""}.get(s, "pressed")
        if s == "menu":
            st["menu"] = not st["menu"]
            if st["menu"]:
                # A list opened from the focus takes it on the value set, as
                # the control room's dropdown does, or on its first entry.
                st["opener"], st["opens"], st["listed"] = f, C[f].get("opens"), False
                st["focus"] = st.get("current", {}).get(f) or C[f].get("focuses", f)
        if s == "lose":
            st["focus"] = None
        if s == "clear":
            st["cleared"], st["focus"] = True, C[f].get("after")
        if s == "list":
            st["listed"] = True
        if s == "choose":
            st.setdefault("current", {})[st.get("opener") or ""] = prop(f, "chooses", f)
            st["menu"], st["focus"] = False, C[f].get("opener", st.get("opener"))
        if s == "load":
            st["unsettled"], st["why"], st["then"] = C[f].get("loads", 3), "loading", C[f].get("lays", 0)
        if s == "probe":
            st["unsettled"], st["why"], st["then"] = C[f].get("probes", 3), "probing", C[f].get("lays", 0)
        if s == "poll":
            st["unsettled"], st["why"], st["then"] = C[f].get("polls", 3), "polling", 0
    elif act == "back":
        e = prop(f, "east", "close") if f is not None else "close"
        if e == "close":
            st["open"], st["outcome"] = False, "closed"
        elif e == "menuclose":
            st["menu"], st["focus"], st["outcome"] = False, C[f].get("opener", st.get("opener")), ""
        elif e.startswith("back:"):
            st["focus"], st["outcome"] = e[5:], "back"
        else:
            st["outcome"] = ""
def label(k):
    # A dropdown's chip says the value it holds, as the control room's do.
    held = st.get("current", {}).get(k)
    return C[held]["label"] if C[k].get("shows") and held else C[k]["label"]
def report():
    keys = [k for k in C if shown(k)]
    cands = [{"type": C[k]["type"], "label": label(k), "path": k, "box": C[k]["box"], "within": [],
              "ends": C[k].get("ends", ""), "row": C[k].get("row", [])} for k in keys]
    f = st["focus"]
    if f is None:
        focus = {"type": "FakeWidget", "label": "", "path": "", "box": [0, 0, 400, 300], "inWidget": True,
                 "visible": True, "enabled": True, "candidate": -1, "pointer": False, "view": None, "ring": "", "shown": 1}
    else:
        focus = dict(cands[keys.index(f)], inWidget=True, visible=True, enabled=True, candidate=keys.index(f),
                     pointer=False, view=C[f].get("view"), ring=C[f].get("ring", "ring"), shown=1)
    out = {"candidates": cands if st["open"] else [], "focus": focus if st["open"] else None,
           "widget": model["widget"] if st["open"] else "hidden", "outcome": st["outcome"],
           "windowActive": True, "pads": 1}
    # Whether it has settled, where the model says it settles (PadSettle.qml):
    # a shell that says nothing of it is read as before.
    if "settle" in model:
        out["settled"] = st.get("unsettled", 0) <= 0
        out["waiting"] = "" if out["settled"] else st.get("why", "")
    return out
verb = sys.argv[1]
if verb == "open":
    st.update(open=True, focus=model.get("start"), menu=False, opener=None, opens=None, outcome="", listed=False,
              unsettled=model.get("settle", 0), why="opening")
    st["opens_n"] = st.get("opens_n", 0) + 1
    open(os.path.join(here, "surface"), "w").write(model.get("surface", "widget"))
elif verb == "close":
    if model.get("closing") and st["open"]:
        st["unsettled"], st["why"], st["closing"] = model["closing"], "opening", True
    else:
        st["open"] = False
elif verb == "read":
    if model.get("dead"):
        sys.exit(1)
    lines = open(os.path.join(here, "events")).read().splitlines()
    for line in lines[st["seen"]:]:
        step(json.loads(line))
    st["seen"] = len(lines)
    print(json.dumps(report()))
    # A read a frame later: what was still to settle is one read nearer, and
    # what loaded lays itself out after it.
    if st.get("unsettled", 0) > 0:
        st["unsettled"] -= 1
        if st["unsettled"] == 0 and st.get("then", 0) > 0:
            st["unsettled"], st["why"], st["then"] = st["then"], "layout", 0
        if st["unsettled"] == 0 and st.get("closing"):
            st["open"], st["closing"] = False, False
json.dump(st, open(sp, "w"))
PYEND
# walk_with <model json> [padwalk.py option]...: the walk over the model, its
# output and status in $W.
walk_with() {
    rm -f "$W/state.json" "$W/surface" "$W/report.json"; : > "$W/events"
    printf '%s\n' "$1" > "$W/model.json"
    python3 -I "$WALKER" --read "python3 -I $W/shell.py read" --open "python3 -I $W/shell.py open" \
        --close "python3 -I $W/shell.py close" --events "$W/events" --surface "$W/surface" \
        --wait 0 --budget 60 --json "$W/report.json" "${@:2}" fake > "$W/out.txt" 2>&1
    echo $? > "$W/rc"
}
said() { grep -cF -- "$1" "$W/out.txt"; }
# pressed_ <key>: how many times the stand-in shell took South on it.
pressed_() { python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1])).get("pressed", []).count(sys.argv[2]))' "$W/state.json" "$1"; }

# One of each fault: Delta nothing leads to; down from Gamma loses the focus;
# Beta has no ring; Trap leads nowhere; South on Gamma does nothing; up from
# Alpha closes the widget; South on Menu opens two entries, East from the
# first puts them away and from the second closes the widget; and South on
# Drop leaves the focus on nothing.
walk_with '{"widget": "fake", "first": "a", "start": null, "controls": {
 "a": {"type": "PillButton", "label": "Alpha", "box": [0, 0, 100, 40], "moves": {"right": "b", "down": "c", "left": "t", "up": "CLOSE"}},
 "b": {"type": "PillButton", "label": "Beta", "box": [120, 0, 100, 40], "moves": {"left": "a", "down": "m"}, "ring": ""},
 "c": {"type": "ToggleSwitch", "label": "Gamma", "box": [0, 60, 100, 40], "moves": {"up": "a", "down": "LOST", "right": "x"}, "south": "none"},
 "d": {"type": "PillButton", "label": "Delta", "box": [0, 200, 100, 40], "moves": {"up": "c"}},
 "t": {"type": "IconButton", "label": "Trap", "box": [240, 0, 40, 40], "moves": {}},
 "m": {"type": "MouseArea", "label": "Menu", "box": [120, 60, 100, 40], "moves": {"up": "b", "down": "m1"}, "south": "menu"},
 "m1": {"type": "MouseArea", "label": "First", "box": [120, 100, 100, 30], "menu": true, "moves": {"up": "m", "down": "m2"}, "east": "menuclose", "opener": "m"},
 "m2": {"type": "MouseArea", "label": "Second", "box": [120, 130, 100, 30], "menu": true, "moves": {"up": "m1"}, "east": "close"},
 "x": {"type": "PillButton", "label": "Drop", "box": [240, 60, 100, 40], "moves": {"left": "c"}, "south": "lose"}}}'
check "a widget with faults exits 1" "1" "$(cat "$W/rc")"
check "a control nothing leads to is never reached" "1" "$(said 'fault unreached  PillButton "Delta": no direction leads to it')"
check "a step that leaves the focus on no control is lost" "1" "$(said 'fault lost       down from ToggleSwitch "Gamma": the focus is on FakeWidget at the widget itself, which is no control')"
check "a control reached with no ring is unringed" "1" "$(said 'fault unringed   right from PillButton "Alpha": PillButton "Beta" has the focus and no ring')"
check "a control no direction leaves is a trap" "1" "$(said 'fault trap       IconButton "Trap": no direction leads to another control')"
check "South that does nothing is said" "1" "$(said 'fault south      ToggleSwitch "Gamma": South does nothing')"
check "a move that closes the widget is said" "1" "$(said 'fault closed     up from PillButton "Alpha": a move closed the widget')"
check "what South opens is walked a level down, and East there closing the widget is a fault" "1|1|1" \
    "$(said 'note  opened     MouseArea "Menu": South opened 2 controls, walked a level down')|$(said 'fault east       MouseArea "Second", after South on MouseArea "Menu": East closes the whole widget, not what South opened')|$(said 'a level down: taken by what is open')"
check "South that leaves the focus on nothing is lost" "1" "$(said 'fault lost       South on PillButton "Drop": the focus is on FakeWidget at the widget itself, which is no control')"
check "no fault the model does not have, each control's said once" "8" "$(grep -c '^  fault ' "$W/out.txt")"
check "the summary counts the controls, the reached and the never reached" "1" \
    "$(said 'walk fake: 7 controls, 6 reached, 1 never reached,')"
check "and the report is kept, with the faults and the steps between the controls" "8|yes" \
    "$(python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); print(len(d["faults"]), "yes" if any(e["from"] == "@PillButton|a" and e["dir"] == "right" and e["to"] == "@PillButton|b" for e in d["edges"]) else "no", sep="|")' "$W/report.json")"

# A widget a pad walks whole: two controls, each leading to the other.
walk_with '{"widget": "fake", "first": "a", "start": "a", "controls": {
 "a": {"type": "PillButton", "label": "Alpha", "box": [0, 0, 100, 40], "moves": {"right": "b"}},
 "b": {"type": "PillButton", "label": "Beta", "box": [120, 0, 100, 40], "moves": {"left": "a"}}}}'
check "a widget walked whole exits 0 and says no fault" "0|0|1" \
    "$(cat "$W/rc")|$(grep -c '^  fault ' "$W/out.txt")|$(said 'walk fake: 2 controls, 2 reached, 0 never reached,')"

# A widget that opens on a list walking its own rows, as the wallpaper
# picker opens on its carousel: the list reached as its view is reached as
# the control it is, where it was said never reached.
walk_with '{"widget": "fake", "first": "v", "start": "v", "controls": {
 "v": {"type": "ListView", "label": "carousel", "box": [0, 60, 300, 100], "view": {"currentIndex": 0, "count": 3}, "moves": {"up": "a"}},
 "a": {"type": "PillButton", "label": "Alpha", "box": [0, 0, 100, 40], "moves": {"down": "v"}}}}'
check "a list the widget opens on, walked as its view, is reached as a control too" "0|1|0" \
    "$(cat "$W/rc")|$(said 'walk fake: 2 controls, 2 reached, 0 never reached,')|$(grep -c 'fault unreached' "$W/out.txt")"

# A press that empties part of the widget before the walk comes to a menu,
# as the battery popup's Clear all empties the notifications: every move from
# a fresh open then goes elsewhere. The menu's entries are come at again
# through South on the chip that opens it, once the focus is on the chip,
# and South is pressed on nothing a replay lands on by chance: the order
# menu's entries were said never reached, and a replay's South pressed
# Silent.
walk_with '{"widget": "fake", "first": ["clr", "g"], "start": null, "controls": {
 "clr": {"type": "IconButton", "label": "Clear all", "clearable": true, "south": "clear", "after": "dnd", "box": [200, 0, 40, 40], "moves": {"down": "dnd", "right": "g"}},
 "g": {"type": "PillButton", "label": "Mute", "box": [300, 0, 60, 40], "moves": {"left": "clr", "down": "v"}},
 "dnd": {"type": "MouseArea", "label": "Silent", "box": [120, 60, 100, 40], "moves": {"up": "clr", "left": "chip", "right": "v", "down": "n1"}},
 "chip": {"type": "MouseArea", "label": "Order", "box": [0, 60, 100, 40], "south": "menu", "moves": {"right": "dnd", "down": "e1"}},
 "e1": {"type": "MouseArea", "label": "Newest", "menu": true, "south": "choose", "east": "menuclose", "opener": "chip", "box": [0, 100, 220, 30], "moves": {"up": "chip", "down": "e2"}},
 "e2": {"type": "MouseArea", "label": "Oldest", "menu": true, "south": "choose", "east": "menuclose", "opener": "chip", "box": [0, 130, 220, 30], "moves": {"up": "e1", "down": "e3"}},
 "e3": {"type": "MouseArea", "label": "By app", "menu": true, "south": "choose", "east": "menuclose", "opener": "chip", "box": [0, 160, 220, 30], "moves": {"up": "e2"}},
 "n1": {"type": "MouseArea", "label": "A notification", "clearable": true, "box": [0, 200, 220, 60], "moves": {"up": "dnd"}},
 "v": {"type": "PillButton", "label": "Volume", "box": [300, 60, 60, 40], "moves": {"up": "g", "left": "dnd"}}}}'
check "a menu past a press that emptied part of the widget: every entry reached, no fault" "0|0|0|1" \
    "$(cat "$W/rc")|$(grep -c '^  fault ' "$W/out.txt")|$(said 'irreproducible')|$(said 'walk fake: 6 controls, 6 reached, 0 never reached,')"
check "  each entry chosen once, and East from each puts the menu away" "1|1|1|1" \
    "$(pressed_ e1)|$(pressed_ e2)|$(pressed_ e3)|$(said 'note  east       3 controls: a level down: taken by what is open')"
check "  and South pressed on nothing a replay landed on: Silent once, the walk's own" "1|1" \
    "$(pressed_ dnd)|$(pressed_ chip | awk '{ print ($1 >= 4) }')"

# Menus that offer the same, as each of the Trackpad page's gesture chips
# opens the control room's one dropdown on the same actions: a list's rows,
# the focus on the value set as it opens. Each entry is pressed and backed
# out of under the first chip; under the second each is come at from the one
# pressed before it, by the steps the first chip's walk saw lead there, and
# pressed, and one backed out of. The list's last row is made only as it
# scrolls to it, as the two-finger pinch's lists, drawn lower on the page,
# made ten of their twelve rows: it is the menu's as well. A third chip's
# menu offers other entries and is walked whole. Every entry stepped to from
# the menu's start, pressed and backed out of under every chip spent the
# page's 900 s, and 2,700, in its menus; each press and East had opened the
# widget again to come back to its chip, where the menu, put away, left the
# focus on the chip and the widget as it was, and South there opens it again.
SAME_MENUS='{"widget": "fake", "first": "a", "start": "a", "controls": {
 "a": {"type": "PillButton", "label": "Alpha", "east": "stay", "box": [0, 0, 100, 40], "moves": {"down": "c1"}},
 "c1": {"type": "MouseArea", "label": "Swipe left", "south": "menu", "opens": "acts", "focuses": "9.#0.1", "east": "stay", "box": [0, 60, 200, 40], "moves": {"up": "a", "down": "c2"}},
 "c2": {"type": "MouseArea", "label": "Swipe right", "south": "menu", "opens": "acts", "focuses": "9.#0.1", "east": "stay", "box": [0, 110, 200, 40], "moves": {"up": "c1", "down": "c3"}},
 "c3": {"type": "MouseArea", "label": "Held with", "south": "menu", "opens": "mods", "focuses": "8.#0.1", "east": "stay", "box": [0, 160, 200, 40], "moves": {"up": "c2"}},
 "9.#0.1": {"type": "MouseArea", "label": "nothing", "menu": "acts", "south": "choose", "east": "menuclose", "box": [220, 60, 200, 40], "moves": {"down": "9.#1.1"}},
 "9.#1.1": {"type": "MouseArea", "label": "switch workspace", "menu": "acts", "south": "choose", "east": "menuclose", "box": [220, 100, 200, 40], "moves": {"up": "9.#0.1", "down": "9.#2.1"}},
 "9.#2.1": {"type": "MouseArea", "label": "close the window", "menu": "acts", "south": "choose", "east": "menuclose", "box": [220, 140, 200, 40], "moves": {"up": "9.#1.1", "down": "9.#3.1"}},
 "9.#3.1": {"type": "MouseArea", "label": "fullscreen", "menu": "acts", "near": ["9.#2.1", "9.#3.1"], "south": "choose", "east": "menuclose", "box": [220, 180, 200, 40], "moves": {"up": "9.#2.1"}},
 "8.#0.1": {"type": "MouseArea", "label": "no modifier", "menu": "mods", "south": "choose", "east": "menuclose", "box": [220, 160, 200, 40], "moves": {"down": "8.#1.1"}},
 "8.#1.1": {"type": "MouseArea", "label": "Alt", "menu": "mods", "south": "choose", "east": "menuclose", "box": [220, 200, 200, 40], "moves": {"up": "8.#0.1"}}}}'
opens_() { python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1])).get("opens_n", 0))' "$W/state.json"; }
walk_with "$SAME_MENUS"
check "menus that offer the same: every control reached, no fault" "0|0|1" \
    "$(cat "$W/rc")|$(grep -c '^  fault ' "$W/out.txt")|$(said 'walk fake: 4 controls, 4 reached, 0 never reached,')"
check "  each entry pressed under each chip, and the other menu's each" "8|2|1|1" \
    "$(( $(pressed_ 9.#0.1) + $(pressed_ 9.#1.1) + $(pressed_ 9.#2.1) + $(pressed_ 9.#3.1) ))|$(pressed_ 9.#3.1)|$(pressed_ 8.#0.1)|$(pressed_ 8.#1.1)"
check "  and East from each under the first, one under the second, and the other menu's each" "1" \
    "$(said 'note  east       7 controls: a level down: taken by what is open')"
check "  the second said to be the first's, every entry come at from the one before and pressed there" "1" \
    "$(said 'note  same-menu  MouseArea "Swipe right": offers what South on MouseArea "Swipe left" did, each entry pressed and backed out of there: here 4 stepped to from the one before and pressed, and one backed out of')"
check "  and each menu put away is come at again by South on its chip: no open but the walk's first two" "2" "$(opens_)"
# A menu like one walked before still has its faults found: under the first
# chip South on Oldest does nothing, which is said there alone; under the
# second By app is reached by no step; under the third no entry takes South;
# under the fourth East closes the whole widget. The menu leaves the focus on
# its chip as it opens, so the steps the first chip's walk took from its chip
# are the second's from its own.
walk_with '{"widget": "fake", "first": "a", "start": "a", "controls": {
 "a": {"type": "PillButton", "label": "Alpha", "east": "stay", "box": [0, 0, 100, 40], "moves": {"down": "c1"}},
 "c1": {"type": "MouseArea", "label": "First", "south": "menu", "opens": "m", "east": "stay", "box": [0, 60, 100, 40], "moves": {"up": "a", "right": "c2", "down": "e1"}},
 "c2": {"type": "MouseArea", "label": "Second", "south": "menu", "opens": "m", "east": "stay", "box": [120, 60, 100, 40], "moves": {"left": "c1", "right": "c3", "down": "e1"}},
 "c3": {"type": "MouseArea", "label": "Third", "south": "menu", "opens": "m", "east": "stay", "box": [240, 60, 100, 40], "moves": {"left": "c2", "right": "c4", "down": "e1"}},
 "c4": {"type": "MouseArea", "label": "Fourth", "south": "menu", "opens": "m", "east": "stay", "box": [360, 60, 100, 40], "moves": {"left": "c3", "down": "e1"}},
 "e1": {"type": "MouseArea", "label": "Newest", "menu": "m", "south": "choose", "east": "menuclose", "box": [0, 100, 220, 30], "moves": {"down": "e2"},
        "under": {"c3": {"south": "none"}, "c4": {"east": "close"}}},
 "e2": {"type": "MouseArea", "label": "Oldest", "menu": "m", "south": "none", "east": "menuclose", "box": [0, 130, 220, 30], "moves": {"up": "e1", "down": "e3"},
        "under": {"c2": {"moves": {"up": "e1"}}, "c4": {"east": "close"}}},
 "e3": {"type": "MouseArea", "label": "By app", "menu": "m", "south": "choose", "east": "menuclose", "box": [0, 160, 220, 30], "moves": {"up": "e2"},
        "under": {"c3": {"south": "none"}, "c4": {"east": "close"}}}}}'
check "a menu like one walked before: its faults found, and no other" "1|5" "$(cat "$W/rc")|$(grep -c '^  fault ' "$W/out.txt")"
check "  a press that does nothing, under the chip the menu was first walked from" "1" \
    "$(said 'fault south      MouseArea "Oldest", after South on MouseArea "First": South does nothing')"
check "  an entry no step reaches, under a later chip" "1" \
    "$(said 'fault unreached  MouseArea "By app", after South on MouseArea "Second": no direction leads to it')"
check "  a menu whose entries take no press, under a later chip: each entry pressed there" "1|1" \
    "$(said 'fault south      MouseArea "Newest", after South on MouseArea "Third": South does nothing')|$(said 'fault south      MouseArea "By app", after South on MouseArea "Third": South does nothing')"
check "  and an entry that did nothing under the first chip, said there alone" "1" \
    "$(grep -c 'Oldest.*South does nothing' "$W/out.txt")"
check "  and a menu East does not put away, under a later chip" "1" \
    "$(said 'fault east       MouseArea "Newest", after South on MouseArea "Fourth": East closes the whole widget, not what South opened')"

# A level whose list a press in it lists again, as the file browser's Up and
# a folder entered do: the rows of the other listing are another state's,
# which no walk from the level's opening comes to, and are not the level's.
# Taken as rows the list made as it scrolled, under the SSH page's From a
# file four rows and a breadcrumb were said never reached. The list's rows
# made as it scrolls still are its own (SAME_MENUS, above).
walk_with '{"widget": "fake", "first": "a", "start": "a", "controls": {
 "a": {"type": "PillButton", "label": "From a file", "south": "menu", "opens": "fb", "focuses": "4.#0.1", "east": "stay", "box": [0, 0, 100, 40], "moves": {}},
 "up": {"type": "IconButton", "label": "The folder above", "menu": "fb", "south": "list", "east": "menuclose", "box": [220, 0, 40, 40], "moves": {"down": "4.#0.1", "right": "cancel"}},
 "4.#0.1": {"type": "ListCard", "label": "id_ed25519.pub", "menu": "fb", "south": "choose", "east": "menuclose", "box": [220, 50, 300, 40], "moves": {"up": "up", "down": "4.#1.1"}},
 "4.#1.1": {"type": "ListCard", "label": "jay", "menu": "fb", "listed": true, "south": "choose", "east": "menuclose", "box": [220, 90, 300, 40], "moves": {"up": "4.#0.1"}},
 "cancel": {"type": "PillButton", "label": "Cancel", "menu": "fb", "south": "choose", "east": "menuclose", "box": [420, 150, 100, 40], "moves": {"left": "up"}}}}'
check "a press that lists the folder above: no row of that listing said never reached" "0|0|0|1" \
    "$(cat "$W/rc")|$(grep -c '^  fault ' "$W/out.txt")|$(said '"jay"')|$(said 'walk fake: 1 controls, 1 reached, 0 never reached,')"
check "  and the press that lists it was made" "1" "$(pressed_ up | awk '{ print ($1 >= 1) }')"

# Chips that say the value each holds, as the Trackpad page's gesture chips
# do, in rows that say which setting each is: each named by its row's words
# as well, since its own words are a value the walk's presses change, and
# two chips that held one value read as one. Under the first chip each entry
# pressed left the chip saying another value, so under the second the same
# press must leave it saying the same: switch workspace, chosen there, takes
# nothing instead.
VALUE_MENUS='{"widget": "fake", "first": "a", "start": "a", "controls": {
 "a": {"type": "PillButton", "label": "Alpha", "east": "stay", "box": [0, 0, 100, 40], "moves": {"down": "c1"}},
 "c1": {"type": "MouseArea", "label": "nothing", "shows": true, "row": ["Swipe left", "Three fingers"], "south": "menu", "opens": "acts", "focuses": "9.#0.1", "east": "stay", "box": [0, 60, 200, 40], "moves": {"up": "a", "down": "c2"}},
 "c2": {"type": "MouseArea", "label": "nothing", "shows": true, "row": ["Swipe left", "Four fingers"], "south": "menu", "opens": "acts", "focuses": "9.#0.1", "east": "stay", "box": [0, 110, 200, 40], "moves": {"up": "c1"}},
 "9.#0.1": {"type": "MouseArea", "label": "nothing", "menu": "acts", "south": "choose", "east": "menuclose", "box": [220, 60, 200, 40], "moves": {"down": "9.#1.1"}},
 "9.#1.1": {"type": "MouseArea", "label": "switch workspace", "menu": "acts", "south": "choose", "east": "menuclose", "box": [220, 100, 200, 40], "moves": {"up": "9.#0.1"},
            "under": {"c2": {"chooses": "9.#0.1"}}}}}'
walk_with "$VALUE_MENUS"
check "an entry that takes another value under a later chip: the one fault" "1|1|1" \
    "$(cat "$W/rc")|$(grep -c '^  fault ' "$W/out.txt")|$(grep -cE '^  fault south      MouseArea "switch workspace", after South on MouseArea "[^"]+" in "Swipe left", "Four fingers": South left what opened it saying "nothing", where the same press under MouseArea "[^"]+" in "Swipe left", "Three fingers" left that saying "switch workspace"$' "$W/out.txt")"
check "  every control named by its row's words as well, in the notes and the report" "2|1" \
    "$(grep -cE '^  note  opened     MouseArea "[^"]+" in "Swipe left", "(Three|Four) fingers": ' "$W/out.txt")|$(python3 -I -c 'import json, sys; r = json.load(open(sys.argv[1])); print(int(sorted(map(tuple, (c["row"] for c in r["controls"]))) == [(), ("Swipe left", "Four fingers"), ("Swipe left", "Three fingers")]))' "$W/report.json")"
check "  each entry pressed under each chip" "2|2" "$(pressed_ 9.#0.1)|$(pressed_ 9.#1.1)"
walk_with "${VALUE_MENUS/\"chooses\": \"9.#0.1\"/\"chooses\": \"9.#1.1\"}"
check "  and the same value taken under both: no fault" "0|0|1" \
    "$(cat "$W/rc")|$(grep -c '^  fault ' "$W/out.txt")|$(said 'note  same-menu')"

# A shell that says it has not settled, as the control room did while its
# panel opened and its page made its rows: four reads after each open, and
# three after South on Beta, which loads something, then two while what it
# loaded lays itself out. The walk waited for two
# reads alike, which a slow shell gives part of the way through: the steps
# it sent then landed elsewhere the next time. Now no step is sent before the
# shell says it has settled, and a shell that says nothing of it, as every
# model above, is read as before.
early_() { python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1])).get("early", 0))' "$W/state.json"; }
walk_with '{"widget": "fake", "first": "a", "start": "a", "settle": 4, "controls": {
 "a": {"type": "PillButton", "label": "Alpha", "box": [0, 0, 100, 40], "moves": {"right": "b", "down": "c"}},
 "b": {"type": "PillButton", "label": "Beta", "box": [120, 0, 100, 40], "moves": {"left": "a"}, "south": "load", "loads": 3, "lays": 2},
 "c": {"type": "PillButton", "label": "Gamma", "box": [0, 60, 100, 40], "moves": {"up": "a"}}}}'
check "a shell that has not settled is stepped through only once it says it has: every control reached" "0|0|1" \
    "$(cat "$W/rc")|$(grep -c '^  fault ' "$W/out.txt")|$(said 'walk fake: 3 controls, 3 reached, 0 never reached,')"
check "  no step sent while it opened, while South's load went on, or while what it loaded was laid out" "0|1" "$(early_)|$(pressed_ b)"
# And no control counted from a read the shell says was taken as it settled:
# a ghost drawn only as the widget opens and closes, which the walk does
# again to come back to Alpha, which nothing leads back to.
walk_with '{"widget": "fake", "first": "a", "start": "a", "settle": 3, "closing": 3, "controls": {
 "a": {"type": "PillButton", "label": "Alpha", "box": [0, 0, 100, 40], "moves": {"right": "b", "down": "c"}},
 "b": {"type": "PillButton", "label": "Beta", "box": [120, 0, 100, 40], "moves": {"down": "c"}},
 "c": {"type": "PillButton", "label": "Gamma", "box": [0, 60, 100, 40], "moves": {"right": "b"}},
 "g": {"type": "PillButton", "label": "Ghost", "ghost": true, "box": [240, 0, 100, 40]}}}'
check "  nor a control counted from a read taken as it opened or closed" "1|0|1" \
    "$(said 'walk fake: 3 controls, 3 reached, 0 never reached,')|$(said 'Ghost')|$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["opens"] > 1)' "$W/report.json" | sed 's/True/1/; s/False/0/')"

# A page's own probe, which answered after the shell said it had settled
# and moved the Trackpad page under the walk's steps: the shell says
# `probing` while one is out (PadSettle.qml), four reads after South on
# Check again, then two while what it answered is laid out, and no step is
# sent before it has settled. One still out after a whole settle wait is
# said once and waited for no more, so a page that asks a slow helper on
# every open is not walked at a settle wait a step.
PROBE_MODEL='{"widget": "fake", "first": "a", "start": "a", "settle": 2, "controls": {
 "a": {"type": "PillButton", "label": "Alpha", "box": [0, 0, 100, 40], "moves": {"right": "b", "down": "c"}},
 "b": {"type": "PillButton", "label": "Check again", "box": [120, 0, 100, 40], "moves": {"left": "a"}, "south": "probe", "probes": 4, "lays": 2},
 "c": {"type": "PillButton", "label": "Gamma", "box": [0, 60, 100, 40], "moves": {"up": "a"}}}}'
walk_with "$PROBE_MODEL"
check "a probe South set going is waited for: every control reached, no step sent while it was out" "0|1|0|1" \
    "$(cat "$W/rc")|$(said 'walk fake: 3 controls, 3 reached, 0 never reached,')|$(early_)|$(pressed_ b)"
walk_with "${PROBE_MODEL/\"probes\": 4/\"probes\": 100000}" --settle-wait 0.3
check "  one still out after the settle wait is said once and waited for no more" "0|1|1" \
    "$(cat "$W/rc")|$(said 'walk fake: 3 controls, 3 reached, 0 never reached,')|$(said 'note  probe      fake: a probe was still out after 0.3 s; walked from then on without waiting for one')"

# A page that polls, as the Network page asks every few seconds: the shell
# says `polling` while a check is out again with its last answer drawn. A
# move asks nothing, so a poll a move meets is the page's own and is not
# waited for, where waiting walked such a page at what each check took, a
# step at a time; South can ask one, so a poll after it is waited for as a
# probe is. What the waiting cost, and how many moves met a poll, are said.
walk_with '{"widget": "fake", "first": "a", "start": "a", "settle": 2, "polls": 3, "controls": {
 "a": {"type": "PillButton", "label": "Alpha", "box": [0, 0, 100, 40], "moves": {"right": "b", "down": "c"}},
 "b": {"type": "PillButton", "label": "Beta", "box": [120, 0, 100, 40], "moves": {"left": "a"}},
 "c": {"type": "PillButton", "label": "Gamma", "box": [0, 60, 100, 40], "moves": {"up": "a"}}}}'
check "a poll a move meets is not waited for: every control reached, steps sent through it" "0|1|1" \
    "$(cat "$W/rc")|$(said 'walk fake: 3 controls, 3 reached, 0 never reached,')|$(( $(early_) > 0 ))"
check "  and the moves that met one are counted and said" "1|1" \
    "$(grep -cE "^  note  poll       fake: a poll was out after [0-9]+ moves, which ask nothing: the page's own, not waited for$" "$W/out.txt")|$(python3 -I -c 'import json, sys; print(int(json.load(open(sys.argv[1]))["polled"] > 0))' "$W/report.json")"
walk_with "${PROBE_MODEL/\"south\": \"probe\", \"probes\": 4, \"lays\": 2/\"south\": \"poll\", \"polls\": 4}"
check "  one South set going is waited for: no step sent while it was out, and no poll counted" "0|0|1|0" \
    "$(cat "$W/rc")|$(early_)|$(pressed_ b)|$(said 'note  poll')"
check "  and what the waiting cost is said, and kept in the report" "1|1" \
    "$(grep -cE '^  note  probe      fake: waited [0-9.]+ s for probes and polls, over [0-9]+ reads$' "$W/out.txt")|$(python3 -I -c 'import json, sys; r = json.load(open(sys.argv[1])); print(int(r["probeReads"] >= 4 and r["polled"] == 0))' "$W/report.json")"
check "the summary says how long the walk took, and the report keeps it" "1|1" \
    "$(grep -cE '^walk fake: 3 controls, 3 reached, 0 never reached, [0-9]+ steps, [0-9]+ opens, [0-9]+ s$' "$W/out.txt")|$(python3 -I -c 'import json, sys; print(int(json.load(open(sys.argv[1]))["seconds"] > 0))' "$W/report.json")"

# A widget that walks its own actions by a highlight, as the setup wizards
# do: every arrow taken where the focus is, the widget itself.
walk_with '{"widget": "fake", "first": "a", "start": null, "controls": {
 "a": {"type": "MouseArea", "label": "Install", "box": [0, 0, 100, 40]}}}'
sed -i 's/st\["focus"\], st\["outcome"\] = first(), "moved"/st["outcome"] = ""/' "$W/shell.py"
walk_with '{"widget": "fake", "first": "a", "start": null, "controls": {
 "a": {"type": "MouseArea", "label": "Install", "box": [0, 0, 100, 40]}}}'
check "a widget that takes every arrow itself is walked by its highlight, not lost" "0|1" \
    "$(cat "$W/rc")|$(said 'takes the arrows itself and walks its 1 control by a highlight of its own')"

# What South is not pressed on: a control that says what it ends, by its
# `ends` (SpatialFocus.endsOf), whatever its words -- the battery popup's
# log-out glyph says none a list could match -- and words alone leave a
# control pressed unless --south-skip names them.
ENDS_MODEL='{"widget": "fake", "first": "a", "start": "a", "controls": {
 "a": {"type": "PillButton", "label": "Alpha", "box": [0, 0, 100, 40], "moves": {"right": "g"}},
 "g": {"type": "MouseArea", "label": "\udb80\udf43", "ends": "the session", "box": [120, 0, 40, 40], "moves": {"left": "a", "right": "w"}},
 "w": {"type": "PillButton", "label": "Log out", "box": [180, 0, 100, 40], "moves": {"left": "g"}}}}'
walk_with "$ENDS_MODEL"
check "a control that says it ends the session is not pressed, and the walk says why" "0|1|0" \
    "$(pressed_ g)|$(said 'note  south-skipped MouseArea')|$(grep -c 'south-skipped PillButton' "$W/out.txt")"
check "  the note names what it ends" "1" "$(said ': not pressed: it ends the session')"
check "  and words alone are no reason: a control called Log out that ends nothing is pressed" "1|1" \
    "$(pressed_ w)|$(pressed_ a)"
walk_with "$ENDS_MODEL" --south-skip '\blog ?out\b'
check "  unless --south-skip names its words, for a walk by hand" "0|0|1" \
    "$(pressed_ g)|$(pressed_ w)|$(said 'not pressed: its words match')"
check "the walker's default leaves words to the controls: no word list of its own" "1|0" \
    "$(grep -vE '^[[:space:]]*#' "$WALKER" | grep -cF 'p.add_argument("--south-skip", default="")')|$(grep -vE '^[[:space:]]*#' "$WALKER" | grep -cE 'log \?out|power \?off')"

# A surface that reads the pad's events itself, and a shell that does not
# answer: neither is walked, and the walk says it examined nothing.
walk_with '{"widget": "fake", "surface": "quicklaunch", "first": "a", "start": "a", "controls": {
 "a": {"type": "PillButton", "label": "Alpha", "box": [0, 0, 100, 40]}}}'
check "a surface that reads the pad itself is not walked, exit 2" "2|1" \
    "$(cat "$W/rc")|$(said "skip fake not exercised: it reads the pad's events itself (the surface is quicklaunch)")"
walk_with '{"widget": "fake", "dead": true, "first": "a", "controls": {"a": {"type": "PillButton", "label": "Alpha", "box": [0, 0, 100, 40]}}}'
check "a shell that does not answer is said, exit 2" "2|1" \
    "$(cat "$W/rc")|$(said 'skip fake not exercised: the shell did not answer')"

# The session's verb, read with comments stripped: it asks the shell's own
# padFocus, writes into the event file the shell tails, walks the control
# room's sidebar once and leaves it out of every page, and puts back the
# settings a walk's presses changed.
WALK_CODE=$(grep -vE '^[[:space:]]*#' "$SESSION" | awk '/^walk\(\) \{/,/^}$/; /^walk_one\(\) \{/,/^}$/; /^walk_all\(\) \{/,/^}$/')
check "walk reads the shell's padFocus and writes the event file it tails" "1|1|1" \
    "$(grep -cF 'ipc call shell padFocus' <<< "$WALK_CODE")|$(grep -cF 'local osk="$RUN/quickshell/osk"' <<< "$WALK_CODE")|$(grep -cF -- '--events "$osk/events" --surface "$osk/surface"' <<< "$WALK_CODE")"
check "walk all walks the sidebar once on its own and leaves it out of each page" "1|1" \
    "$(grep -cF -- '--only sidebar' <<< "$WALK_CODE")|$(grep -cF -- '"$dir/settings-$id.json" --leave sidebar' <<< "$WALK_CODE")"
check "and the settings are kept before a walk and put back after it" "1|1" \
    "$(grep -cF 'cp -p "$settings" "$STATE/walk-settings.json"' <<< "$WALK_CODE")|$(grep -cF 'cp "$STATE/walk-settings.json" "$settings"' <<< "$WALK_CODE")"
check "the verb is the session's and the host's" "1|1" \
    "$(grep -vE '^[[:space:]]*#' "$SESSION" | grep -cE '^[[:space:]]+walk\) walk "\$@" ;;$')|$(grep -vE '^[[:space:]]*#' "$SANDBOX" | grep -cE '^[[:space:]]+walk\) walk "\$@" ;;$')"

# ── 7. run by this repository's check ───────────────────────────────────────
step "tools/check.sh runs this suite"
REG=$(grep -vE '^[[:space:]]*#' "$ROOT/tools/check.sh" 2>/dev/null)
check "tools/check.sh runs every suite under tests/, this one among them" "1|1" \
    "$(grep -cxF 'suites=("$ROOT"/tests/test-*.sh)' <<< "$REG")|$(grep -cxF '    run "${suite#"$ROOT"/}" bash "$suite"' <<< "$REG")"

# ── 8. no engine but a stand-in ─────────────────────────────────────────────
step "no check reaches a real engine, and the suite will not start where one could"
check "no run here asked the suite's own stand-in Podman, which refuses everything: each had one of its own" "" \
    "$(paste -sd'|' "$WORK/guard.log")"
check "  and a run given no cache keeps it, and the box's lock, under the suite's directory, whatever its caller named" \
    "$WORK/cache.default|$WORK/cache.default/jayos-sandbox.lock" "$(in_sandbox 'printf "%s|%s\n" "$CACHE" "$LOCK"')"
# A podman before the suite's own, as a function carried in from the caller's
# environment is, and the suite refuses to start: 2, saying which podman it
# found, and that podman never asked. Bounded, since a suite that started
# would run whole under it.
: > "$WORK/fn-podman.log"
OUT=$(podman() { printf '%s\n' "$*" >> "$PODMAN_FN_LOG"; }
    export -f podman
    PODMAN_FN_LOG="$WORK/fn-podman.log" timeout 60 bash "$ROOT/tests/test-sandbox.sh" 2>&1); rc=$?
check "  and a podman found before that stand-in, as a function carried in, stops the suite before any check: 2, saying so, and that podman never asked" \
    "2|1|0|0" \
    "$rc|$(grep -cxF "podman is podman, not the suite's own stand-in: a check could reach a real engine, so nothing here runs" <<< "$OUT")|$(sed 's/\x1b\[[0-9;]*m//g' <<< "$OUT" | grep -cE '^  (ok|fail) ')|$(grep -c . "$WORK/fn-podman.log")"

echo
SKIPPED=""
(( SKIP > 0 )) && SKIPPED=", $SKIP not exercised"
if (( FAIL > 0 )); then
    printf '  \033[31m%d passed, %d failed%s\033[0m\n' "$PASS" "$FAIL" "$SKIPPED"
    exit 1
fi
printf '  \033[32m%d passed%s\033[0m\n' "$PASS" "$SKIPPED"
exit 0
