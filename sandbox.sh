#!/usr/bin/env bash
#
# A sandbox that runs the desktop of a JayOS checkout: a container for the
# shell, a VM for the boot path. docs/SANDBOX.md is the guide; docs/PLAN.md
# records why it is built this way and what has been run through it.
#
# The container (tier 1) -- build, install, run and look at the shell:
#
#   sandbox.sh build                the image, its packages read from the installers
#   sandbox.sh create               the container, with the tree bind-mounted
#   sandbox.sh install              ./install.sh --apply inside, as you
#   sandbox.sh check                ./install.sh --check inside, the session's
#                                   sound server handed to the suites that
#                                   want a real one
#   sandbox.sh verify [--trace [pattern]]
#                                   Hyprland --verify-config on the installed
#                                   Lua; --trace says each hl.* call it made
#   sandbox.sh suites [--summary] <name>...
#                                   tools/test-<name>.sh each, in the box;
#                                   --summary says each one's status and the
#                                   last line saying what it found, then a
#                                   count of those that passed, failed and
#                                   could not run
#   sandbox.sh mutate <suite> <mutations.json>
#                                   the suite over a copy of the tree, as it
#                                   is and then once per mutation
#   sandbox.sh gate [ref]           CI's gate, as a fresh `ci`, compared with
#                                   tools/ci/gate-baseline.txt, its differences
#                                   sorted into the box's own and the rest
#   sandbox.sh sync [checkout]      SANDBOX_TREE made to match a checkout
#                                   (the JayOS one by default), by content, and
#                                   its HEAD the checkout's where the tree is
#                                   a clone of the same repository
#   sandbox.sh fullrun [outdir]     sync, the tree's HEAD moved to the
#                                   checkout's, ./install.sh --apply and
#                                   --check, then the gate: each status, and
#                                   the gate's differences sorted
#   sandbox.sh probe [seconds]      what the idle shell starts and spends
#   sandbox.sh startup              the shell started again with the render
#                                   loop's log on: the time to its
#                                   configuration and to its first frame
#   sandbox.sh renders [seconds]    frames drawn per window over the window
#   sandbox.sh packages [install]   what the image lacks of the package list,
#                                   and with install, those added to the box
#   sandbox.sh up                   the compositors and the shell, headless
#   sandbox.sh down                 all of it stopped
#   sandbox.sh restart              down and up at the output's current size,
#                                   so changed QML is read
#   sandbox.sh deploy <path>...     files under config/quickshell copied
#                                   from the tree into the installed shell,
#                                   for the restart after an edit
#   sandbox.sh status               the mode, and what is running
#   sandbox.sh open <id> [arg]      a surface (ids: `sandbox.sh list`)
#   sandbox.sh list                 the surfaces the shell can open
#   sandbox.sh shot [--over image] [name]
#                                   a PNG of the screen, copied out, and
#                                   whether it holds anything
#   sandbox.sh pages [--over image] every control room page, a PNG of each
#   sandbox.sh surfaces [--over image]
#                                   every surface the shell lists, opened in
#                                   turn: a PNG of each, and its QML errors.
#                                   --over draws the three over an image, or
#                                   over `photo`, the photograph the tree ships
#   sandbox.sh walk <id> [arg] | walk all
#                                   a pad's walk through a widget, or a
#                                   control room page (walk settings <page>),
#                                   or every surface and page: each control
#                                   reached by direction or never, a step
#                                   that leaves the focus nowhere or unringed,
#                                   a trap, South doing nothing, and what
#                                   East does (sandbox/padwalk.py)
#   sandbox.sh backdrop [image | photo | off]
#                                   an image under the shell until off, for
#                                   every capture: glass over black shows
#                                   nothing of itself
#   sandbox.sh frames <name> N MS [X,Y WxH]
#                                   N captures MS apart, copied out: an
#                                   animation as frames
#   sandbox.sh logs [n]             the shell's log
#   sandbox.sh size WxH             the output resized in place: 2560x1440,
#                                   3360x1440 and 1760x1440 are the G9's
#                                   picture-by-picture halves
#   sandbox.sh pointer click|hold|scroll|move X Y [arg], drag X Y X2 Y2 MS,
#              or hover X Y MS [X2 Y2 MS2]...
#                                   a pointer on the session's output: a click
#                                   (left, right, middle), a press held for ms,
#                                   wheel notches (positive is down), a move,
#                                   a press carried to X2 Y2 over ms, and a
#                                   rest at each point, on one device
#   sandbox.sh hyprctl ...          passed to the nested Hyprland
#   sandbox.sh accept               the acceptance list, ok / fail / skip
#   sandbox.sh doctor               qs_manager.sh doctor, inside
#   sandbox.sh audio [add <description> | drop <description>]
#                                   the session's sound devices; a device
#                                   added under a name a surface looks for
#   sandbox.sh audio play|stop <application>
#                                   a stream under an application's name, for
#                                   the island's mixer and the Streams tab
#   sandbox.sh network [wifi|wired|bluetooth <state> | real]
#                                   the network helpers' stand-ins: Wi-Fi
#                                   connected, crowded or off, a cable, two
#                                   headphones connected -- the states in
#                                   sandbox/network
#   sandbox.sh pad [<state> | real]
#                                   a pad stood in for: a DualSense, an Xbox
#                                   pad or both (sandbox/pads)
#   sandbox.sh pad input on|off | press <button>... | hold <button> <ms> | pulses [clear]
#                                   a DualSense's event node for the pad
#                                   daemon from the next restart, its buttons
#                                   pressed through it, and the rumble the
#                                   daemon played on it
#   sandbox.sh cpu [<state> | real]
#                                   a CPU stood in for: a Ryzen or an Intel
#                                   hybrid (sandbox/cpu), for the
#                                   Processor page
#   sandbox.sh monitors [<state> | real]
#                                   displays stood in for: two, a laptop
#                                   with one beside it, or one
#                                   (sandbox/monitors), for the
#                                   Monitors page
#   sandbox.sh game [<state> | real]
#                                   a suspended game stood in for: one, two,
#                                   a game with no cover or a long name
#                                   (sandbox/games), for Quick Resume
#   sandbox.sh scene quickresume [focus=N] [armed] [pad=F] [name]
#                                   Quick Resume's screen, which only
#                                   Hyprland brings up, drawn as a PNG
#   sandbox.sh posture tablet|laptop|real
#                                   the Surface's tablet-mode switch, written
#   sandbox.sh progress [<state> | off]
#                                   the island's progress stood in for: a
#                                   Steam download, the launcher's installs
#                                   and a Bluetooth transfer, from
#                                   sandbox/progress (stack, many, download,
#                                   paused, installs, transfer)
#   sandbox.sh package <name>       one of the shell's own packages, built from
#                                   its pinned recipe and installed: jayos-audio
#                                   (every device the audio surfaces draw),
#                                   jayos-bluetooth, jayos-sony-xm5,
#                                   jayos-moonlander, jayos-video,
#                                   jayos-todoist, jayos-bitwarden,
#                                   jayos-localsend
#   sandbox.sh exec ...             any command inside, in /src
#   sandbox.sh destroy              the container removed (--volumes: its caches too)
#
# On the host, with gh logged in:
#
#   sandbox.sh ci-lines <id> [outdir]
#                                   a run of JayOS's CI on GitHub, by its
#                                   run's or its gate job's id: the gate's
#                                   logs rebuilt from the job's log, compared
#                                   with tools/ci/gate-baseline.txt, and
#                                   written as a whole baseline
#                                   (sandbox/ci-lines.sh)
#
# Or through compose, the same image, container and volumes:
#
#   sandbox.sh compose-file         the compose file create and build describe
#   sandbox.sh compose ...          podman compose over it, written fresh, with
#                                   podman-compose as its provider
#                                   (compose build, compose up -d, compose down)
#
# The VM (tier 2) -- bootstrap.sh against a real kernel, systemd and /boot:
#
#   sandbox.sh vm-fetch             the pinned Arch cloud image, hash-checked
#   sandbox.sh vm-up                booted from it, writes discarded on exit
#   sandbox.sh vm-shot [name]       the VM's screen from outside, through QMP
#   sandbox.sh vm-ssh [...]         a shell in it, as jay
#   sandbox.sh vm-bootstrap [--apply]  the tree copied in, bootstrap.sh run
#   sandbox.sh vm-down              powered off
#
# Podman runs every container here, rootless or rootful, and nothing else does
# (have_podman says why). Environment: JAYOS_TREE (the JayOS checkout, which
# sandbox/jayos.sh otherwise finds: the top of the git checkout the command is
# run in, else jayos beside this repository), SANDBOX_TREE (the tree to mount,
# the JayOS checkout by default; sync and fullrun write the one the box
# mounts), SANDBOX_UID/SANDBOX_GID (the container's user, yours by default,
# the tree's owner's as root, and never 0), SANDBOX_CA_FILE (a CA the image
# must trust to reach a mirror), SANDBOX_OUT (where screenshots go),
# SANDBOX_MODE=shell, SANDBOX_BASE (the image to build on, where docker.io's
# own refuses a pull), SANDBOX_NAME (the container, jayos-sandbox by default:
# another name is a box of its own), SANDBOX_VOLUMES (whose build caches it
# mounts, its own by default: another box's name shares that box's warm
# rust/target), SANDBOX_AUDIO=0 (no sound server in the session),
# SANDBOX_SIZE (the output's size at up, 1920x1080 by default),
# SANDBOX_STANDINS=0 (the shell started without the network stand-ins),
# SANDBOX_VM_MEMORY, SANDBOX_VM_CPUS, SANDBOX_VM_CPU, SANDBOX_LOCK (the file
# that keeps two runs on one box apart, <name>.lock in the cache by default:
# every verb that changes or reads the box's tree or session takes it, and
# waits its turn).

set -uo pipefail

HERE="$(cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")" && pwd)"
ASSETS="$HERE/sandbox"
# shellcheck source=sandbox/jayos.sh
source "$ASSETS/jayos.sh"
# The JayOS checkout, by jayos.sh's rule: looked for once, here, and refused
# only by a verb that needs one (need_jayos, need_tree), so that a verb that
# works over the box alone, status or shot, runs from anywhere.
jayos_find
if [[ -n "${SANDBOX_TREE:-}" ]]; then
    TREE="$(realpath "$SANDBOX_TREE")"
else
    TREE="$JAYOS"
fi
IMAGE="${SANDBOX_IMAGE:-jayos-sandbox}"
NAME="${SANDBOX_NAME:-jayos-sandbox}"
CACHE="${SANDBOX_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/jayos-sandbox}"
OUT="${SANDBOX_OUT:-$CACHE/shots}"
DRI="${SANDBOX_DRI_DIR:-/dev/dri}"
KVM="${SANDBOX_KVM_DEV:-/dev/kvm}"

die() { echo "sandbox: $*" >&2; exit 1; }

# A verb that reads the checkout itself -- its package list, or a sync from
# it -- refuses where there is none, saying how to name one.
need_jayos() { [[ -n "$JAYOS" ]] || die "$JAYOS_WHY"; }
# A verb that works on the tree a box mounts, which is the checkout unless
# SANDBOX_TREE names another.
need_tree() {
    [[ -n "$TREE" ]] && return 0
    [[ -n "${SANDBOX_TREE:-}" ]] && die "SANDBOX_TREE is $SANDBOX_TREE, which is no tree"
    die "$JAYOS_WHY"
}

# shellcheck source=sandbox/packages.sh
source "$ASSETS/packages.sh"

# PODMAN, AND ONLY PODMAN, since the tree moved from Docker to Podman for
# everything. SANDBOX_ENGINE, which chose
# between two engines, went with that move, and the verbs below refuse one
# still set to anything but podman, so a person who had it pointing at another
# engine is told rather than quietly given Podman. A suite stands in for
# Podman with a program of that name first on PATH.
have_podman() { command -v podman >/dev/null 2>&1; }
need_podman() { have_podman || die "no podman: the sandbox runs on Podman alone (pacman -S podman)"; }
have_compose_provider() { command -v podman-compose >/dev/null 2>&1; }

# Rootless or rootful, as Podman itself says: the two give the container's
# user its uid differently (create_args), so the mode is read from the Podman
# that will run the container, never assumed.
podman_mode() {
    case "$(podman info --format '{{.Host.Security.Rootless}}' 2>/dev/null)" in
        true) echo rootless ;;
        false) echo rootful ;;
        *) return 1 ;;
    esac
}
need_mode() {
    podman_mode || die "podman info did not say whether Podman runs rootless or rootful. Run podman info to see why"
}

# The container's user: the uid that owns the mounted tree, so what it writes
# there is the person's -- and never root. As uid 0 tools/test-installers.sh
# counts its root-guarded blocks as skips rather than running them, and
# install.sh's root_refusal() stops every mode, so a sandbox run as root would
# examine less and say so nowhere a person reads.
sandbox_uid() {
    local uid="${SANDBOX_UID:-$(id -u)}"
    # As root with no SANDBOX_UID, the tree's owner, which the sentence below
    # told a person to name: a root host's box over a tree its user owns ran
    # nothing until SANDBOX_UID repeated what stat says.
    if [[ -z "${SANDBOX_UID:-}" ]] && (( uid == 0 )); then
        uid=$(stat -c %u -- "$TREE" 2>/dev/null) || uid=0
    fi
    [[ "$uid" =~ ^[0-9]+$ ]] || die "SANDBOX_UID is not a number: $uid"
    (( uid != 0 )) || die "the sandbox never runs as root; set SANDBOX_UID to the uid that owns $TREE (and own it as that user)"
    echo "$uid"
}
# Each caller takes the uid with `|| exit 1`: sandbox_uid refuses root with
# die, and a die inside $(...) ends that subshell alone. Read inside a string,
# as create_args and build_args used to read it, the refusal was
# printed and the box made all the same, with an empty uid, over a
# root-owned tree as root.
sandbox_gid() {
    [[ -n "${SANDBOX_GID:-}" ]] && { echo "$SANDBOX_GID"; return 0; }
    (( $(id -u) == 0 )) || { id -g; return 0; }
    sandbox_uid
}

# A tree with its whole history. tools/test-commit-format.sh holds the rule's
# commit to the one that added tools/commit-format.sh, and in a shallow clone
# that is the graft, so the suite fails over a tree with nothing wrong.
check_tree() {
    need_tree
    jayos_is "$TREE" || die "$TREE is not a JayOS checkout: it holds no install.sh and bootstrap.sh"
    # safe.directory: a tree owned by the container's user, as SANDBOX_UID
    # asks of a root host, is "dubious ownership" to git run as root.
    if [[ "$(git -c safe.directory="$TREE" -C "$TREE" rev-parse --is-shallow-repository 2>/dev/null)" == true ]]; then
        die "$TREE is a shallow clone; tools/test-commit-format.sh needs the whole history (git fetch --unshallow)"
    fi
}

# The build context: the Containerfile, the sandbox's own files and the CA,
# copied where Podman can read them, since a build sees only its context. The
# files go in whole under assets/, with the digest need_assets compares, so a
# box made from the image asks for no delivery.
prepare_context() {
    local ctx="$CACHE/context"
    mkdir -p "$ctx"
    cp "$ASSETS/Containerfile" "$ctx/"
    rm -rf "${ctx:?}/assets"
    mkdir -p "$ctx/assets" && cp -a "$ASSETS/." "$ctx/assets/" || die "could not copy $ASSETS into $ctx"
    assets_digest > "$ctx/assets/.digest" || die "could not read $ASSETS"
    if [[ -n "${SANDBOX_CA_FILE:-}" ]]; then cp "$SANDBOX_CA_FILE" "$ctx/extra-ca.crt"; else : > "$ctx/extra-ca.crt"; fi
}

# The arguments that build the image, one to a line, as create_args prints
# its own: build and compose_file both read them.
build_args() {
    local ctx="$CACHE/context"
    need_jayos
    local pkgs; pkgs=$(sandbox_packages | tr '\n' ' ')
    [[ -n "${pkgs// /}" ]] || die "no packages read from the installers"
    local uid gid
    uid=$(sandbox_uid) || exit 1
    gid=$(sandbox_gid) || exit 1
    local args=(build -f "$ctx/Containerfile" -t "$IMAGE"
        --build-arg "PACKAGES=$pkgs"
        --build-arg "SANDBOX_UID=$uid" --build-arg "SANDBOX_GID=$gid")
    # The image to build on, where docker.io's own is out of reach. docker.io
    # is the registry Arch's official image is published to, and an
    # unauthenticated pull from a shared address is refused once its rate
    # limit is spent ("toomanyrequests", met here), and a mirror of
    # the same official image -- mirror.gcr.io/library/archlinux:base-devel --
    # serves it. The Containerfile's BASE is the default.
    [[ -n "${SANDBOX_BASE:-}" ]] && args+=(--build-arg "BASE=$SANDBOX_BASE")
    # A proxy the host reaches through 127.0.0.1 is unreachable from a build
    # on its own network, so a build behind one shares the host's.
    if [[ -n "${https_proxy:-${HTTPS_PROXY:-}}" ]]; then
        args+=(--network host --build-arg "https_proxy=${https_proxy:-$HTTPS_PROXY}" --build-arg "http_proxy=${http_proxy:-${HTTP_PROXY:-${https_proxy:-$HTTPS_PROXY}}}")
    fi
    args+=("$ctx")
    printf '%s\n' "${args[@]}"
}

build() {
    need_podman
    prepare_context
    local args; args=$(build_args) || exit 1
    mapfile -t args <<< "$args"
    echo "building $IMAGE with podman: $(grep '^PACKAGES=' <<< "$(printf '%s\n' "${args[@]}")" | wc -w) packages from the installers"
    podman "${args[@]}"
}

# The arguments that create the container. The tree is bind-mounted, never
# cloned: a clone is shallow by default, and the mount is the tree a person is
# editing. rust/target and ts/node_modules are volumes of their own: the
# release profile builds with lto="fat" and codegen-units=1, so a cold target
# is the slowest thing in the loop, and node_modules from the host holds
# symlinks into the host's pnpm store, which the container cannot follow.
#
# create_args <rootless|rootful>: the two modes podman_mode reads.
create_args() {
    local mode="$1" uid gid
    need_tree
    [[ "$mode" == rootless || "$mode" == rootful ]] || die "create_args: rootless or rootful, not '$mode'"
    uid=$(sandbox_uid) || exit 1
    gid=$(sandbox_gid) || exit 1
    # --init: an init that reaps, as PID 1. CMD is `sleep infinity`, which
    # waits on nothing, so every process a verb left behind stayed a zombie:
    # some 7,970 of them after a day of suites here.
    #
    # The build caches are the box's own unless SANDBOX_VOLUMES names another
    # box's: a second box beside the first, for a second worktree, then
    # starts with a warm rust/target rather than a cold one, which is the
    # slowest thing in the loop, and the two volumes held 2.9 GB for the main
    # box once (the per-agent boxes of that round shared them this way).
    local vols="${SANDBOX_VOLUMES:-$NAME}"
    local args=(run -d --init --name "$NAME" --hostname "$NAME"
        -v "$TREE:/src"
        -v "$vols-target:/src/rust/target"
        -v "$vols-node:/src/ts/node_modules")
    # A linked worktree's .git is a file naming a directory in the main
    # checkout's, which is not under /src. Mounted at its own path, git in
    # the box reads the history, so tools/test-commit-format.sh and every
    # suite that asks git are run rather than failed, as they were in a copy
    # with no history (docs/REVIEW.md).
    local common
    common=$(git -c safe.directory="$TREE" -C "$TREE" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
    [[ -n "$common" && -d "$common" && "$common" != "$TREE/.git" ]] && args+=(-v "$common:$common")
    # The runtime directory on a tmpfs, as a login's /run/user is. On the
    # image's overlayfs, `tail -F` falls back to polling once a second, so
    # every pad surface that reads the controller's event file answered up
    # to a second late in the box (docs/REVIEW.md). exec, for the
    # pointer the session builds there. U, Podman's own option, gives the
    # tmpfs to the container's user: Podman refuses uid= and gid= there
    # ("unknown mount option", Podman 4.9.3), and U mounted it
    # uid=1000,gid=1000, mode 0700, rootless and rootful alike.
    args+=(--tmpfs "/tmp/xdg-runtime:rw,exec,nosuid,nodev,mode=0700,U")
    # Rootless, keep-id maps the person running Podman to the uid the image's
    # user was built with, so the tree they own is that user's inside, and is
    # the container's default user. Rootful there is no user namespace to map
    # into, and keep-id maps the caller, who is root: `podman run
    # --userns=keep-id` said uid=0 as root, so a box made that
    # way ran as root, which sandbox_uid exists to refuse. Rootful takes the
    # uid by --user instead, the host's own uid there. label=disable in both,
    # so SELinux lets the box read a checkout without relabelling it.
    if [[ "$mode" == rootless ]]; then
        args+=(--userns="keep-id:uid=$uid,gid=$gid")
    else
        args+=(--user "$uid:$gid")
    fi
    args+=(--security-opt label=disable)
    # The render node is what lets Hyprland start (session.sh says why);
    # without it the session runs the shell alone, and says so.
    if compgen -G "$DRI/renderD*" >/dev/null; then
        args+=(--device "$DRI")
        local g; for g in video render; do getent group "$g" >/dev/null && args+=(--group-add "$(getent group "$g" | cut -d: -f3)"); done
    fi
    [[ -n "${SANDBOX_MODE:-}" ]] && args+=(-e "SANDBOX_MODE=$SANDBOX_MODE")
    [[ -n "${SANDBOX_AUDIO:-}" ]] && args+=(-e "SANDBOX_AUDIO=$SANDBOX_AUDIO")
    [[ -n "${SANDBOX_SIZE:-}" ]] && args+=(-e "SANDBOX_SIZE=$SANDBOX_SIZE")
    [[ -n "${SANDBOX_STANDINS:-}" ]] && args+=(-e "SANDBOX_STANDINS=$SANDBOX_STANDINS")
    # Behind a proxy the install's cargo and pnpm need it as the build did,
    # and node reads no system store, so it is pointed at the one the image
    # trusts SANDBOX_CA_FILE in.
    if [[ -n "${https_proxy:-${HTTPS_PROXY:-}}" ]]; then
        args+=(--network host -e "https_proxy=${https_proxy:-$HTTPS_PROXY}" -e "HTTPS_PROXY=${https_proxy:-$HTTPS_PROXY}"
            -e "no_proxy=${no_proxy:-${NO_PROXY:-localhost,127.0.0.1}}"
            -e NODE_EXTRA_CA_CERTS=/etc/ssl/certs/ca-certificates.crt)
    fi
    args+=("$IMAGE")
    printf '%s\n' "${args[@]}"
}

create() {
    check_tree
    need_podman
    podman container inspect "$NAME" >/dev/null 2>&1 && { echo "$NAME exists"; return 0; }
    local mode args
    mode=$(need_mode) || exit 1
    args=$(create_args "$mode") || exit 1
    mapfile -t args <<< "$args"
    podman "${args[@]}" >/dev/null || die "the container did not start"
    # The volumes are made root's; the container's user writes into them.
    podman exec -u 0 "$NAME" chown "$(sandbox_uid):$(sandbox_gid)" /src/rust/target /src/ts/node_modules
    echo "created $NAME from $IMAGE, $TREE at /src"
    compgen -G "$DRI/renderD*" >/dev/null || echo "  no render node in $DRI: the session will run the shell without Hyprland"
    packages_note
}

# The container's user, by the image's name for it (sandbox/Containerfile
# makes it with the uid the build was given). Every verb that runs inside runs
# as this user unless it says -u 0, whoever Podman would default to: a
# container compose or a person made another way can default to root, and
# one exec as root left a root-owned file in ~/.config that the next install
# could not copy over ("could not copy quickshell/").
BOX_USER=jay

# What the container lacks of sandbox/packages.sh's list, one a line:
# pacman -T inside, which names each dependency it cannot satisfy. An image
# built before a package joined the list lacks it, and said so nowhere:
# wtype, the seat's keyboard, was missing from the image a run of
# rounds used.
missing_packages() {
    local pkgs
    have_podman || return 2
    # Quiet with no checkout to read the list from: packages says why.
    [[ -n "$JAYOS" ]] || return 2
    mapfile -t pkgs < <(sandbox_packages)
    (( ${#pkgs[@]} )) || return 2
    podman exec -u "$BOX_USER" "$NAME" pacman -T -- "${pkgs[@]}" 2>/dev/null
    return 0
}

# A line where the container lacks some, naming them and what puts them in.
packages_note() {
    local missing
    missing=$(missing_packages) || return 0
    [[ -n "$missing" ]] || return 0
    echo "  the image lacks $(grep -c . <<< "$missing") of the packages sandbox/packages.sh names: $(paste -sd' ' <<< "$missing")"
    echo "  it was built before they joined the list: sandbox.sh build makes it again, or sandbox.sh packages install adds them here"
}

# packages [install]: what the container lacks of the list, and with install,
# those installed as its root. A full upgrade, -Syu, as Arch supports and the
# installers run: a package from today's mirror beside an image's older
# libraries is a partial upgrade.
packages() {
    local missing
    need_jayos
    need_box
    missing=$(missing_packages) || die "could not read the package list"
    if [[ -z "$missing" ]]; then
        echo "$NAME has every package sandbox/packages.sh names"
        return 0
    fi
    if [[ "${1:-}" != install ]]; then
        packages_note
        return 1
    fi
    local p="${https_proxy:-${HTTPS_PROXY:-}}" pass=() running=0
    [[ -n "$p" ]] && pass+=(-e "https_proxy=$p" -e "HTTPS_PROXY=$p")
    mapfile -t missing <<< "$missing"
    # A shell up through the upgrade is started again after it. The upgrade
    # replaces Qt, PipeWire and the rest under the running session, which
    # then holds the old libraries mapped and loads the new ones from disk
    # only as it first needs them: Qt Multimedia, for one, at the first pad
    # step that plays a sound. Its Quickshell once spun on "QSocketNotifier:
    # Invalid socket" after such an upgrade and answered no IPC, which the
    # same Quickshell on the upgraded libraries, started afresh, did not do
    # through a sound server restarted, killed mid-sound or gone
    # (docs/REVIEW.md, the round that traced it).
    podman exec -u "$BOX_USER" "$NAME" pgrep -x quickshell >/dev/null 2>&1 && running=1
    echo "installing ${missing[*]} as the container's root, with the upgrade pacman needs beside them"
    podman exec -u 0 "${pass[@]}" "$NAME" pacman -Syu --needed --noconfirm "${missing[@]}" \
        || die "pacman could not install them. sandbox.sh build makes the image again"
    missing=$(missing_packages)
    [[ -z "$missing" ]] || die "still missing: $(paste -sd' ' <<< "$missing")"
    echo "$NAME has every package sandbox/packages.sh names"
    if (( running )); then
        echo "the session was up through the upgrade, so it is started again on the new libraries"
        in_box sandbox-session restart
    fi
}

# The box's home given back to its user, where a command run as root left a
# file in it: an exec without -u, by hand or from a container made another
# way, did, and install.sh then could not copy the tree over it. As the
# container's root, which holds CAP_CHOWN (the person inside does not, which
# is why nothing could give it back from there). Said, and run before
# install and up, the two verbs a root-owned file breaks.
repair_home() {
    local out
    have_podman || return 0
    out=$(podman exec -u 0 "$NAME" sh -c '
        h=$(getent passwd "$1" | cut -d: -f6); [ -n "$h" ] && [ -d "$h" ] || exit 0
        find "$h" -xdev \( ! -user "$1" -o ! -group "$1" \) -print > /tmp/sandbox-foreign 2>/dev/null
        n=$(grep -c . /tmp/sandbox-foreign)
        [ "$n" -gt 0 ] || exit 0
        tr "\n" "\0" < /tmp/sandbox-foreign | xargs -0 chown -h "$1:$1" -- 2>/dev/null
        printf "%s %s\n" "$n" "$h"; head -3 /tmp/sandbox-foreign' _ "$BOX_USER" 2>/dev/null)
    [[ -n "$out" ]] || return 0
    local first; first=$(head -1 <<< "$out")
    echo "  gave ${first%% *} paths in ${first#* } back to $BOX_USER, which a command run as root had left there: $(tail -n +2 <<< "$out" | paste -sd' ')"
}

# ── compose: the same container, through podman compose ─────────────────────
#
# A compose file is the way in for a person who reaches for `podman compose`,
# and for an editor that opens a container from one. It
# is written here from create_args and build_args rather than committed beside
# them, so it cannot be a second copy that drifts: the package list is read
# from the installers at every write, as the build reads it, and a flag
# create_args gains that this does not translate stops the write instead of
# going missing from it. The names are create's own -- the container, its
# volumes and the image -- so every verb above works on a container compose
# made, and the two ways in share one cache.

# A YAML scalar, single-quoted, with compose's own interpolation of $ escaped.
yq_() { local v="${1//\'/\'\'}"; printf "'%s'" "${v//\$/\$\$}"; }

compose_file() { # compose_file <rootless|rootful>
    local c b
    c=$(create_args "$1") || return 1
    b=$(build_args) || return 1
    mapfile -t c <<< "$c"
    mapfile -t b <<< "$b"
    local name="" host="" user="" userns="" network="" init="" image="${c[-1]}"
    local vols=() named=() envs=() devs=() groups=() secopts=() tmpfs=()
    local i last=$(( ${#c[@]} - 1 ))
    for (( i = 0; i < last; i++ )); do
        case "${c[i]}" in
            run|-d) ;;
            --init) init=true ;;
            --name) name="${c[++i]}" ;;
            --hostname) host="${c[++i]}" ;;
            -v) vols+=("${c[++i]}"); [[ "${c[i]}" == /* ]] || named+=("${c[i]%%:*}") ;;
            --userns=*) userns="${c[i]#--userns=}" ;;
            --security-opt) secopts+=("${c[++i]}") ;;
            --user) user="${c[++i]}" ;;
            --device) devs+=("${c[++i]}") ;;
            --group-add) groups+=("${c[++i]}") ;;
            -e) envs+=("${c[++i]}") ;;
            --network) network="${c[++i]}" ;;
            --tmpfs) tmpfs+=("${c[++i]}") ;;
            *) echo "sandbox: compose: create_args gave ${c[i]}, which compose_file does not translate" >&2; return 1 ;;
        esac
    done
    local containerfile="" bimage="" bnet="" ctx="${b[-1]}" bargs=()
    last=$(( ${#b[@]} - 1 ))
    for (( i = 0; i < last; i++ )); do
        case "${b[i]}" in
            build) ;;
            -f) containerfile="${b[++i]}" ;;
            -t) bimage="${b[++i]}" ;;
            --build-arg) bargs+=("${b[++i]}") ;;
            --network) bnet="${b[++i]}" ;;
            *) echo "sandbox: compose: build_args gave ${b[i]}, which compose_file does not translate" >&2; return 1 ;;
        esac
    done
    [[ "$bimage" == "$image" ]] || { echo "sandbox: compose: the build tags $bimage and the container runs $image" >&2; return 1; }
    local v
    echo "# Written by sandbox.sh compose-file from create_args and build_args;"
    echo "# edit those, not this. docs/SANDBOX.md, *Through compose*."
    # No pod. podman-compose puts a project's containers in one by default,
    # and Podman refuses a pod beside --userns ("--userns and --pod cannot be
    # set together", rootless), so a rootless compose up made no
    # box. Without one, compose makes the one container create makes, and
    # destroy leaves nothing of it behind.
    echo "x-podman:"
    echo "  in_pod: false"
    echo "name: $(yq_ "$name")"
    echo "services:"
    echo "  sandbox:"
    echo "    image: $(yq_ "$image")"
    echo "    build:"
    echo "      context: $(yq_ "$ctx")"
    # The compose specification's name for the build's file, which
    # podman-compose reads as podman build's -f.
    echo "      dockerfile: $(yq_ "${containerfile#"$ctx"/}")"
    [[ -n "$bnet" ]] && echo "      network: $(yq_ "$bnet")"
    echo "      args:"
    for v in "${bargs[@]}"; do echo "        $(yq_ "${v%%=*}"): $(yq_ "${v#*=}")"; done
    echo "    container_name: $(yq_ "$name")"
    echo "    hostname: $(yq_ "$host")"
    [[ -n "$init" ]] && echo "    init: true"
    [[ -n "$user" ]] && echo "    user: $(yq_ "$user")"
    [[ -n "$userns" ]] && echo "    userns_mode: $(yq_ "$userns")"
    [[ -n "$network" ]] && echo "    network_mode: $(yq_ "$network")"
    if (( ${#secopts[@]} )); then echo "    security_opt:"; for v in "${secopts[@]}"; do echo "      - $(yq_ "$v")"; done; fi
    echo "    volumes:"
    for v in "${vols[@]}"; do echo "      - $(yq_ "$v")"; done
    if (( ${#tmpfs[@]} )); then echo "    tmpfs:"; for v in "${tmpfs[@]}"; do echo "      - $(yq_ "$v")"; done; fi
    if (( ${#devs[@]} )); then echo "    devices:"; for v in "${devs[@]}"; do echo "      - $(yq_ "$v")"; done; fi
    if (( ${#groups[@]} )); then echo "    group_add:"; for v in "${groups[@]}"; do echo "      - $(yq_ "$v")"; done; fi
    if (( ${#envs[@]} )); then
        echo "    environment:"
        for v in "${envs[@]}"; do echo "      $(yq_ "${v%%=*}"): $(yq_ "${v#*=}")"; done
    fi
    echo "volumes:"
    for v in "${named[@]}"; do echo "  $(yq_ "$v"):"; echo "    name: $(yq_ "$v")"; done
}

compose() { # compose <compose args...>
    check_tree
    need_podman
    # The image is built by build, whatever compose is asked: podman-compose
    # 1.6.0 leaves the file's build network out of the podman build it runs
    # (its dry run), and a build behind a proxy on the host's
    # loopback needs the host's network, as build says. The file still says
    # how the image is built, for `compose up --build` where there is no proxy.
    if [[ "${1:-}" == build ]]; then build; return; fi
    local file="$CACHE/compose.yaml" text mode
    mode=$(need_mode) || exit 1
    mkdir -p "$CACHE"
    prepare_context
    text=$(compose_file "$mode") || exit 1
    printf '%s\n' "$text" > "$file"
    # podman compose runs a provider, and takes Docker's own Compose before
    # podman-compose wherever both are installed: Podman 4.9.3 here ran
    # /usr/libexec/docker/cli-plugins/docker-compose until it was told
    # otherwise. The provider is named, so compose is Podman's
    # whatever else the machine has.
    have_compose_provider || die "no podman-compose, which podman compose runs here (pacman -S podman-compose)"
    PODMAN_COMPOSE_PROVIDER=podman-compose podman compose -f "$file" "$@"; local rc=$?
    # The volumes are made root's, as create says; the container's user
    # writes into them.
    if [[ "${1:-}" == up ]] && (( rc == 0 )) && podman container inspect "$NAME" >/dev/null 2>&1; then
        podman exec -u 0 "$NAME" chown "$(sandbox_uid):$(sandbox_gid)" /src/rust/target /src/ts/node_modules
    fi
    return $rc
}

# ── the sandbox's own files, in the box ─────────────────────────────────────
#
# The session, the gate, the stand-ins and the states the verbs choose run
# inside the box, and none of them is JayOS's: the image carries a copy at
# BOX_ASSETS, and a box whose copy differs from this repository's is given
# this one before a verb runs from it. A box made from an image built before
# the sandbox had a repository of its own ran them from tools/sandbox/ in the
# tree it mounts, which a checkout no longer has; it is given them the same
# way, and its sandbox-session pointed at them, so it keeps working without a
# rebuild. The digest is of the files as tar packs them, by name, content and
# mode, so a copy that is the same is not delivered again.
BOX_ASSETS=/usr/local/share/jayos-sandbox

assets_tar() { tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -C "$ASSETS" -cf - .; }
assets_digest() {
    local sum
    sum=$(assets_tar | sha256sum) || return 1
    printf '%s\n' "${sum%% *}"
}

# The copy put in place by the box's root: unpacked beside the one there,
# then moved into its place, so a copy that does not unpack leaves the old
# one whole. -m, so that pointer.c is newer than a pointer an older copy
# built, and is built again. Then sandbox-session pointed at it, as the
# image's own is.
DELIVER_SH=$(cat <<'SH'
set -e
dest=$1 digest=$2 wrapper=$3
mkdir -p "${dest%/*}"
new=$(mktemp -d "$dest.new.XXXXXX")
trap 'rm -rf "$new"' EXIT
tar -x -m --no-same-owner -f - -C "$new"
chmod -R u=rwX,go=rX "$new"
printf '%s\n' "$digest" > "$new/.digest"
old=""
if [ -e "$dest" ]; then old=$(mktemp -d "$dest.old.XXXXXX"); mv -T "$dest" "$old/copy"; fi
if ! mv -T "$new" "$dest"; then [ -z "$old" ] || mv -T "$old/copy" "$dest"; exit 1; fi
trap - EXIT
[ -z "$old" ] || rm -rf "$old"
printf '#!/bin/sh\nexec bash %s/session.sh "$@"\n' "$dest" > "$wrapper.new"
chmod 0755 "$wrapper.new"
mv -f "$wrapper.new" "$wrapper"
SH
)

# The copy goes in from a file rather than a pipe: through a pipe, tar is
# killed or fails on a reader that stops early, and whether the copy arrived
# would be two statuses rather than the box's one. The digest is of the very
# bytes delivered.
need_assets() {
    local pack want have rc=0
    pack=$(mktemp "${TMPDIR:-/tmp}/jayos-sandbox-assets.XXXXXX") || die "no temporary file to pack sandbox/ into"
    if ! assets_tar > "$pack" || ! want=$(sha256sum < "$pack"); then
        rm -f -- "${pack:?}"
        die "could not read $ASSETS"
    fi
    want=${want%% *}
    have=$(podman exec "$NAME" cat "$BOX_ASSETS/.digest" 2>/dev/null)
    if [[ "$have" != "$want" ]]; then
        echo "  delivering this repository's sandbox/ to $BOX_ASSETS in $NAME, whose copy is another or none" >&2
        podman exec -i -u 0 "$NAME" sh -c "$DELIVER_SH" sh "$BOX_ASSETS" "$want" /usr/local/bin/sandbox-session \
            < "$pack" || rc=$?
    fi
    rm -f -- "${pack:?}"
    (( rc == 0 )) || die "could not deliver sandbox/ to $BOX_ASSETS in $NAME: the box exited $rc"
}

in_box() { # in_box <command...>
    need_box
    [[ "${1:-}" == sandbox-session ]] && need_assets
    # A login's umask, whatever the container was made with. Podman gives an
    # exec the container's own, 022 unless it was made with another --umask
    # (rootless and rootful), and an exec that ran under 0000 made
    # every file a suite wrote world-writable, failing two suites -- the Git
    # page's mode, and systemd-analyze refusing a drop-in anyone could
    # write.
    # The session's own settings, where they are set out here: an exec takes
    # none of the caller's environment, so `SANDBOX_SIZE=2560x1440
    # sandbox.sh up` came up at 1920x1080. Set at create,
    # they are the container's, and an unset one here leaves that alone.
    local pass=() v
    for v in SANDBOX_SIZE SANDBOX_STANDINS SANDBOX_MODE SANDBOX_AUDIO; do
        [[ -n "${!v:-}" ]] && pass+=(-e "$v=${!v}")
    done
    # The proxy as the host has it now, not as it was at create: a proxy on
    # the host's loopback can come back on another port, and the container's
    # copy then pointed at nothing -- pacman could not reach a mirror there
    # once until the current one was handed in.
    local p="${https_proxy:-${HTTPS_PROXY:-}}"
    [[ -n "$p" ]] && pass+=(-e "https_proxy=$p" -e "HTTPS_PROXY=$p")
    podman exec -i -u "$BOX_USER" "${pass[@]}" -w /src "$NAME" sh -c 'umask 022 && exec "$@"' sh "$@"
}

# need_box: the container there and answering an exec, or a sentence that
# says what is wrong and what mends it. Podman's record of a container can
# outlive its processes: after a restart of the host inspect said
# running, every exec failed with "cannot exec in a stopped container", stop
# left it "stopping" and start refused it as "container state improper", so
# each verb failed with Podman's words and nothing said what to do. A
# container that is plainly stopped is started again. One whose record says
# it runs while its processes are gone has that record ended (settle_record)
# and is started again, keeping its writable layer: destroy and create, the
# advice before, kept its volumes but lost every package `packages install`
# had added, and remain the advice only where the record cannot be ended.
need_box() {
    need_podman
    local err
    # A record Podman cannot read is not a box that is missing: an exit file
    # written by hand with a newline failed inspect over the box, and create
    # was the wrong advice. `container exists` reads no state, so it answers.
    if ! err=$(podman container inspect "$NAME" 2>&1 >/dev/null); then
        podman container exists "$NAME" >/dev/null 2>&1 || die "no container $NAME: run sandbox.sh create"
        die "Podman cannot read $NAME's record, so it is left as it is: $(paste -sd' ' <<< "${err:-it gave no reason}")"
    fi
    podman exec "$NAME" true >/dev/null 2>&1 && return 0
    local state why=""
    state=$(podman container inspect --format '{{.State.Status}}' "$NAME" 2>/dev/null)
    case "$state" in
        exited|stopped|created|configured)
            if start_box; then
                echo "started $NAME, which was $state" >&2
                return 0
            fi
            ;;
        # The states Podman's checkExitFile reads an exit status in
        # (libpod/container_internal.go, Podman 4.9.3): any other it leaves
        # as it is, whatever the file says.
        running|stopping|paused)
            if why=$(settle_record "$state"); then
                if start_box; then
                    echo "$why; started $NAME again, its writable layer, its volumes and what packages install added kept" >&2
                    return 0
                fi
                why="$why, but it did not start again"
            fi
            ;;
    esac
    die "$NAME does not answer: Podman says it is ${state:-in no state it names}, and an exec in it fails${why:+; $why}. Where its record has outlived its processes, as a restart of the host while it ran leaves it, sandbox.sh destroy, then $(remake_line), make it again with its volumes kept and without what packages install added"
}
# Twice, since the first start after a restart of the host can fail with
# nothing wrong: Podman 4.9.3 refused it with "creating temporary passwd file
# ... merged/etc/passwd: no such file or directory", its overlay not mounted
# yet, and a second start, with nothing changed between them, started the box
# (seen here, after the repair below had ended the record). A box that will not
# start is still said so after the second.
start_box() {
    for _ in 1 2; do
        podman start "$NAME" >/dev/null 2>&1 && podman exec "$NAME" true >/dev/null 2>&1 && return 0
    done
    return 1
}

# settle_record <state>: Podman's record of this box ended where its
# processes have, by the exit status conmon would have written as they ended,
# so that `podman start` takes it as exited. A restart of the host leaves the
# record behind where Podman's tmp directory is not a tmpfs: Podman reads a
# restart from the absence of the `alive` file it keeps there
# (libpod/runtime.go), and here /run is on the disk, so the file outlived the
# boot and Podman never refreshed its records. Done by hand before it was
# done here, the container started with its layer and volumes.
#
# Only this box's record, by its name and full id, and only where the
# container's process and its conmon are both gone: a box that is busy, or
# merely slow to answer, is never touched. Says what it did, or why it did
# nothing, on stdout; 0 where the exit status is written.
settle_record() {
    local state="$1" rec name id pid conmon p tmp file
    rec=$(podman container inspect --format '{{.Name}} {{.ID}} {{.State.Pid}} {{.State.ConmonPid}}' "$NAME" 2>/dev/null)
    read -r name id pid conmon <<< "$rec"
    # Inspect takes a name or an id's prefix, so a record answering for
    # another container is refused rather than ended.
    if [[ "$name" != "$NAME" || ! "$id" =~ ^[0-9a-f]{64}$ ]]; then
        echo "its record answers as ${name:-no name} with id ${id:-none}, not as $NAME, so it is left as it is"
        return 1
    fi
    for p in "$pid" "$conmon"; do
        if box_process "$p" "$id"; then
            echo "process $p is still its own, so it is busy rather than gone, and is left as it is"
            return 1
        fi
    done
    if ! tmp=$(podman_tmpdir); then
        echo "podman --help names no tmp directory, where Podman keeps each container's exit status"
        return 1
    fi
    file="$tmp/exits/$id"
    if [[ ! -d "$tmp/exits" ]]; then
        echo "Podman has no exits directory at $tmp/exits to write its exit status in"
        return 1
    fi
    # 137, as for a process killed, and no newline: Podman reads the file
    # with strconv.Atoi, which refuses one, and conmon writes the bare
    # number. An `echo 137` there failed every podman command over the box
    # with "converting exit status code". Never over a file already there,
    # noclobber's O_EXCL, since that is one Podman has not taken.
    if ! (set -C; printf 137 > "$file") 2>/dev/null; then
        if [[ -e "$file" || -L "$file" ]]; then
            echo "$file is there already and Podman has not taken it"
        else
            echo "its record says $state with its processes gone, but $file could not be written"
        fi
        return 1
    fi
    echo "$NAME's record said $state with its processes gone, as a restart of the host leaves it: wrote the exit status 137 to $file"
}

# box_process <pid> <id>: 0 where the process at pid is this box's, the
# container's own or its conmon's. A pid alone is not enough: after a restart
# of the host the record's pids are the last boot's, and a new boot's early
# processes take low ones again. The container's process is in a cgroup named
# for its id, and conmon has the id on its command line. A process that is
# there but cannot be read counts as the box's, so nothing is ended over it.
box_process() {
    local pid="$1" id="$2" proc="${SANDBOX_PROC:-/proc}" rc
    [[ "$pid" =~ ^[1-9][0-9]*$ && -d "$proc/$pid" ]] || return 1
    grep -qsF -- "$id" "$proc/$pid/cmdline" "$proc/$pid/cgroup"; rc=$?
    (( rc != 1 ))
}

# Podman's tmp directory, where conmon writes each container's exit status
# under exits/ (ExitFilePath, libpod/oci_conmon_common.go): --tmpdir's
# default as `podman --help` gives it, which is containers.conf's tmp_dir
# where that sets one, and /run/libpod rootful otherwise. podman info names
# none of it.
podman_tmpdir() {
    local d
    d=$(podman --help 2>/dev/null | awk '
        /^ *--tmpdir / { on = 1 }
        on && /\(default "/ { sub(/.*\(default "/, ""); sub(/"\).*/, ""); print; exit }
        on && /^ *-/ && !/^ *--tmpdir / { exit }')
    [[ "$d" == /* ]] || return 1
    printf '%s\n' "$d"
}

# The whole check, as the `check` verb and fullrun run it: the session's sound
# server, where it is up, named to the suites that run against a real one.
# tools/test-volume-popup.sh's leg moves levels on null devices of its own
# there and puts the defaults back, and is a counted skip anywhere no server is
# named. tools/test-pad-sounds.sh decodes and plays the pad's five sounds
# there, as the same kind of leg. Only the server's runtime is handed on: the
# session's display and bus stay out of the suites, which make their own.
CHECK_SH='rt=$( (source /tmp/xdg-runtime/sandbox/env 2>/dev/null
        pactl info >/dev/null 2>&1 && printf %s "$XDG_RUNTIME_DIR") )
    [[ -n "$rt" ]] && export VOLUME_POPUP_LIVE_RUNTIME="$rt" PAD_SOUNDS_LIVE_RUNTIME="$rt"
    exec ./install.sh --check'

# The CI gate, run in the box as CI runs it (.github/workflows/ci.yml's gate
# job): a clone of the tree at <ref>, installed and checked as `ci`, a user
# the image makes and nothing here does, with a fresh home but the build
# caches, and every ok, fail, note and skip line compared with
# tools/ci/gate-baseline.txt, the lines that differ sorted into the box's own
# and the change's. As root, since the person's home is reset and the
# checkout handed to them. sandbox/gate.sh is the run, and exits 1 on a
# line that is the change's alone.
gate() { # gate [ref]
    need_box
    need_assets
    local p="${https_proxy:-${HTTPS_PROXY:-}}" pass=()
    [[ -n "$p" ]] && pass+=(-e "https_proxy=$p" -e "HTTPS_PROXY=$p")
    podman exec -i -u 0 "${pass[@]}" -w /src "$NAME" bash "$BOX_ASSETS/gate.sh" "${1:-HEAD}"
}

# ── a box's tree made to match a checkout ───────────────────────────────────
#
# A box can mount a tree that is not the checkout being edited: a copy a
# shared box mounts, which the next box over may mount another of. A change
# reaches the box only once its tree has it, and copying `git status`'s files
# alone left every change already committed since the copy out of it.
# So sync goes by content: every file git tracks, and every one
# it does not but also does not ignore, copied where its bytes, its link or its
# executable bit differ, and each file an earlier sync copied that the
# checkout has dropped since removed. And so is each file the tree's own git
# tracks that the checkout has dropped, where the tree's HEAD is a commit the
# checkout's history holds: such a file is the repository's, from a version
# the sync replaces, which no record names where the tree was a copy before
# any sync ran. A .mise.toml the checkout had dropped stayed in the tree that
# way, and tools/test-mise.sh failed the box's run over it.
# Nothing else is ever removed: a file of the tree's own that no sync put
# there and git does not track is the tree's, and so is every file of a tree
# whose HEAD the checkout does not know, which is another repository's.

# Whether two paths hold the same file: the same link, or two files with the
# same bytes and the same executable bit, which is all of a mode git keeps.
same_file() { # same_file <checkout's> <tree's>
    if [[ -L "$1" || -L "$2" ]]; then
        [[ -L "$1" && -L "$2" && "$(readlink -- "$1")" == "$(readlink -- "$2")" ]]
        return
    fi
    [[ -f "$2" ]] || return 1
    local x1=0 x2=0
    [[ -x "$1" ]] && x1=1
    [[ -x "$2" ]] && x2=1
    (( x1 == x2 )) && cmp -s -- "$1" "$2"
}

# Where the last sync's list is kept: in the tree's git directory, where no
# suite that lists the tree's files reads it (tools/test-citations.sh and
# tools/test-mise.sh both list the untracked ones), or beside the files of a
# tree that has none.
sync_record() {
    local top gd
    top=$(git -c safe.directory='*' -C "$TREE" rev-parse --show-toplevel 2>/dev/null)
    if [[ -n "$top" && "$(realpath "$top")" == "$TREE" ]] \
        && gd=$(git -c safe.directory='*' -C "$TREE" rev-parse --absolute-git-dir 2>/dev/null) && [[ -d "$gd" ]]; then
        echo "$gd/sandbox-synced-files"
    else
        echo "$TREE/.sandbox-synced-files"
    fi
}

# The tree's owner, as the box runs: the files a root host copies in are given
# to the box's user, or that user could not write over them. Nobody else can
# give a file away, and a person's own copy is already theirs.
sync_owner() { (( $(id -u) == 0 )) && echo "$(sandbox_uid):$(sandbox_gid)"; }

# A directory under the tree, each part made that is missing and given to the
# owner: mkdir -p as root left the new ones root's.
sync_dir() { # sync_dir <path under the tree> <owner or "">
    local acc="$TREE" part parts
    [[ "$1" == . ]] && return 0
    IFS=/ read -ra parts <<< "$1"
    for part in "${parts[@]}"; do
        acc+="/$part"
        [[ -d "$acc" && ! -L "$acc" ]] && continue
        mkdir -- "$acc" || return 1
        [[ -z "$2" ]] || chown "$2" "$acc" || return 1
    done
}

# The folders a removal emptied, from the removed file's own up to the tree's
# top. git tracks files alone, so a folder whose last file the checkout
# dropped stood on, empty, in the box's tree: the crate a package took away
# stayed a folder there, and tools/test-counts.sh counted nine crates over a
# checkout of eight. rmdir refuses a folder that holds anything, and a mount
# point, and a folder the checkout still has is left, empty or not.
sync_prune() { # sync_prune <checkout> <relative folder>
    local from="$1" d="$2"
    while [[ -n "$d" && "$d" != "." && "$d" != /* ]]; do
        [[ -d "$from/$d" ]] && return 0
        rmdir -- "$TREE/$d" 2>/dev/null || return 0
        d=$(dirname -- "$d")
    done
}

sync_tree() { # sync_tree [<checkout>]
    local from owner record list gone head rel n=0 r=0 failed=0
    [[ -n "${1:-}" ]] || need_jayos
    from=$(realpath -e -- "${1:-$JAYOS}" 2>/dev/null) || die "sync: no checkout at ${1:-$JAYOS}"
    [[ -d "$TREE" ]] || die "sync: no tree at $TREE, which SANDBOX_TREE names"
    # The default tree is the JayOS checkout, which a sync onto itself would
    # only read: the target is the tree a box mounts, named by SANDBOX_TREE.
    [[ "$from" != "$TREE" ]] || die "sync: SANDBOX_TREE is $from, the checkout itself. Set it to the tree the box mounts"
    [[ "$(git -c safe.directory='*' -C "$from" rev-parse --show-toplevel 2>/dev/null)" == "$from" ]] \
        || die "sync: $from is not the top of a git checkout"
    owner=$(sync_owner) || owner=""
    list=$(mktemp) || die "sync: no temporary file"
    git -c safe.directory='*' -C "$from" ls-files -z --cached --others --exclude-standard > "$list" \
        || { rm -f "$list"; die "sync: git could not list $from"; }
    while IFS= read -r -d '' rel; do
        # A file the index has and the work tree deleted is not copied: the
        # removal below is what takes it out of the box's tree.
        [[ -f "$from/$rel" || -L "$from/$rel" ]] || continue
        same_file "$from/$rel" "$TREE/$rel" && continue
        if sync_dir "$(dirname -- "$rel")" "$owner" \
            && cp -a --remove-destination -- "$from/$rel" "$TREE/$rel" \
            && { [[ -z "$owner" ]] || chown -h "$owner" "$TREE/$rel"; }; then
            n=$((n + 1))
        else
            failed=$((failed + 1)); echo "  could not copy $rel" >&2
        fi
    done < "$list"
    # The files the last sync copied, and those the tree's git tracks at a
    # commit the checkout knows, that the checkout no longer has, and only
    # those: a path in either list that leaves the tree is not the
    # repository's.
    record=$(sync_record)
    gone=$(mktemp) || { rm -f "$list"; die "sync: no temporary file"; }
    [[ -f "$record" ]] && cat -- "$record" >> "$gone"
    head=$(git -c safe.directory='*' -C "$TREE" rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null) \
        && git -c safe.directory='*' -C "$from" cat-file -e "$head^{commit}" 2>/dev/null \
        && git -c safe.directory='*' -C "$TREE" ls-files -z --cached | tr '\0' '\n' >> "$gone"
    if [[ -s "$gone" ]]; then
        while IFS= read -r rel; do
            [[ -n "$rel" && "$rel" != /* && "/$rel/" != */../* ]] || continue
            [[ -e "$from/$rel" || -L "$from/$rel" ]] && continue
            [[ -e "$TREE/$rel" || -L "$TREE/$rel" ]] || continue
            [[ -d "$TREE/$rel" && ! -L "$TREE/$rel" ]] && continue
            if rm -f -- "$TREE/$rel"; then
                r=$((r + 1)); sync_prune "$from" "$(dirname -- "$rel")"
            else
                failed=$((failed + 1)); echo "  could not remove $rel" >&2
            fi
        done < "$gone"
    fi
    tr '\0' '\n' < "$list" > "$record" || failed=$((failed + 1))
    [[ -z "$owner" ]] || chown "$owner" "$record" 2>/dev/null
    rm -f "$list" "$gone"
    echo "synced $from into $TREE: $n copied, $r removed"
    (( failed == 0 )) || { echo "sandbox: sync: $failed path(s) could not be copied or removed" >&2; return 1; }
}

# The tree's HEAD moved to the checkout's commit, its files left as sync made
# them: the gate clones /src at HEAD, so without this it tested whatever the
# tree was last committed at, and `git status` in the box listed every change
# since as the tree's own. A root host's fetch leaves git's new files root's,
# and the box's user then could not write the index, so they are given back.
point_head() { # point_head <checkout>
    local g=(git -c safe.directory='*' -C "$TREE") owner common
    [[ "$("${g[@]}" rev-parse --show-toplevel 2>/dev/null)" == "$TREE" ]] \
        || { echo "sandbox: $TREE is not a git checkout, and the gate clones /src at its HEAD" >&2; return 1; }
    # Every branch and tag the checkout has first, under refs/remotes/checkout/,
    # as CI's checkout of every branch has them (ci.yml's fetch-depth 0): the
    # gate's clone of this tree had this branch's history alone, and
    # tools/test-browser-prefs.sh found two of the five versions it reads
    # from git missing there. Then HEAD alone, for FETCH_HEAD.
    "${g[@]}" fetch -q "$1" '+refs/heads/*:refs/remotes/checkout/heads/*' \
        '+refs/remotes/*:refs/remotes/checkout/*' '+refs/tags/*:refs/tags/*' || return 1
    "${g[@]}" fetch -q "$1" HEAD && "${g[@]}" reset -q --mixed FETCH_HEAD || return 1
    owner=$(sync_owner) || owner=""
    if [[ -n "$owner" ]]; then
        common=$("${g[@]}" rev-parse --path-format=absolute --git-common-dir) && chown -R "$owner" "$common"
    fi
    echo "$TREE is at $("${g[@]}" log -1 --format='%h %s')"
}

# sync_head <checkout>: after a sync, the tree's HEAD moved to the checkout's,
# as fullrun moves it, wherever the tree is a clone of the same repository:
# its HEAD a commit the checkout knows, the test sync_tree's removals use. A
# sync alone left the history where the last fullrun put it, so a suite that
# reads git's history read an older one than the files: tools/test-installers.sh
# failed in the box over the game-performance sum 44ea465b added, a commit the
# box's HEAD, b6dc49f6, did not reach. A tree of another
# repository's, or with no git, keeps its HEAD, and one already at the
# checkout's says nothing.
sync_head() {
    local from head g=(git -c safe.directory='*' -C "$TREE")
    from=$(realpath -e -- "$1" 2>/dev/null) || return 0
    [[ "$("${g[@]}" rev-parse --show-toplevel 2>/dev/null)" == "$TREE" ]] || return 0
    head=$("${g[@]}" rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null) || return 0
    git -c safe.directory='*' -C "$from" cat-file -e "$head^{commit}" 2>/dev/null || return 0
    [[ "$head" == "$(git -c safe.directory='*' -C "$from" rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null)" ]] && return 0
    point_head "$from"
}

# box_tree: TREE made the tree the box mounts at /src, where SANDBOX_TREE does
# not name one. sync and fullrun write that tree, and the default, the JayOS
# checkout, is never it for a box made over a copy: both refused until
# SANDBOX_TREE named the very tree the container's record names.
# Read here, for these two, rather than for every verb: the rest work over
# the mount without knowing its path.
box_tree() {
    [[ -n "${SANDBOX_TREE:-}" ]] && return 0
    have_podman || return 0
    local mounted
    mounted=$(box_mount)
    [[ -n "$mounted" ]] || return 0
    TREE=$(realpath -m -- "$mounted")
}
box_mount() {
    podman container inspect --format '{{range .Mounts}}{{if eq .Destination "/src"}}{{.Source}}{{end}}{{end}}' "$NAME" 2>/dev/null
}
# The create that makes a box again over the tree it mounted. Once destroy has
# removed the record, nothing remembers that tree, and a plain create mounts
# the JayOS checkout: as root over a root-owned one, the refusal above, and a box
# over the wrong tree where it is a person's (after a restart of the host,
# when the main box mounted a copy owned by uid 1000).
remake_line() { # remake_line [<tree>]
    local mounted="${1:-$(box_mount)}"
    if [[ -n "$mounted" && "$(realpath -m -- "$mounted")" != "$JAYOS" ]]; then
        echo "SANDBOX_TREE=$mounted sandbox.sh create"
    else
        echo "create"
    fi
}

# The first line under a run of install.sh's Result heading.
result_of() { # result_of <log>
    sed 's/\x1b\[[0-9;]*m//g' "$1" 2>/dev/null | awk '/^Result$/ { if ((getline l) > 0) { sub(/^ +/, "", l); print l }; exit }'
}

# fullrun [outdir]: the whole run a change is held to in the box, as it was
# done by hand before it was a verb. In order: the tree synced from the JayOS
# checkout and its HEAD moved to the checkout's, /work cleared so the gate
# starts from a fresh clone as CI's job does, ./install.sh --apply and then
# --check as the box's user with no terminal, and CI's gate as root. Each
# log is copied out, the gate's three step logs under the names
# tools/ci-gate.sh labels them by, and the gate's differences come back
# sorted into the box's own lines, which stay CI's, and the rest
# (sandbox/gate.sh says which are which).
#
# Exit 0 when apply and check exit 0 and every line the gate moved is the
# box's own, 1 when apply or check fails or a line is not the box's, and 2
# when the gate could not compare anything.
fullrun() {
    need_podman
    need_jayos
    podman container inspect "$NAME" >/dev/null 2>&1 || die "no container $NAME: run sandbox.sh create"
    box_tree
    local out="${1:-$CACHE/fullrun/$(date +%Y%m%d-%H%M%S)}" mounted apply check gate_rc step
    # The tree synced has to be the one the box runs: a box over another
    # tree would install and check that, and every status here would be
    # about something this run never touched.
    mounted=$(podman container inspect --format '{{range .Mounts}}{{if eq .Destination "/src"}}{{.Source}}{{end}}{{end}}' "$NAME" 2>/dev/null)
    [[ -n "$mounted" && "$(realpath -m -- "$mounted")" == "$TREE" ]] \
        || die "fullrun: $NAME mounts ${mounted:-nothing} at /src, not $TREE: set SANDBOX_TREE to the tree it mounts"
    need_box
    mkdir -p "$out/gate" || die "fullrun: cannot make $out"
    echo "fullrun: $NAME over $TREE, its logs in $out"
    if [[ "$TREE" != "$JAYOS" ]]; then
        sync_tree "$JAYOS" || die "fullrun: the sync failed, so the box would run a tree half $JAYOS's"
        point_head "$JAYOS" || die "fullrun: could not move $TREE's HEAD to $JAYOS's"
    else
        echo "the box mounts $JAYOS itself, so there is nothing to sync"
    fi
    podman exec -u 0 "$NAME" rm -rf /work || die "fullrun: could not clear /work in $NAME"
    repair_home
    in_box bash -c './install.sh --apply </dev/null' </dev/null > "$out/apply.log" 2>&1; apply=$?
    echo "apply: exit $apply, $(result_of "$out/apply.log")"
    in_box bash -c "$CHECK_SH" </dev/null > "$out/check.log" 2>&1; check=$?
    echo "check: exit $check, $(result_of "$out/check.log")"
    gate HEAD </dev/null > "$out/gate.log" 2>&1; gate_rc=$?
    echo "gate: exit $gate_rc"
    for step in apply check jayos-check; do
        podman cp "$NAME:/work/run-$step.out" "$out/gate/$step.log" >/dev/null 2>&1 \
            || echo "  the gate left no /work/run-$step.out"
    done
    podman cp "$NAME:/work/baseline.txt" "$out/gate/baseline.txt" >/dev/null 2>&1
    printf 'apply=%d\ncheck=%d\ngate=%d\n' "$apply" "$check" "$gate_rc" > "$out/status"
    # The gate's sorting, as sandbox/gate.sh printed it.
    sed -n '/^gate: the differences, sorted$/,$p' "$out/gate.log"
    echo "the logs are in $out. The comparison again, by hand:"
    echo "  $ASSETS/gate.sh --sort $JAYOS/tools/ci/gate-baseline.txt $out/gate/apply.log $out/gate/check.log $out/gate/jayos-check.log"
    (( apply != 0 || check != 0 || gate_rc == 1 )) && return 1
    (( gate_rc == 0 )) || return 2
    return 0
}

mutate() { # mutate <suite> <mutations.json>: the list copied in, run in the box
    [[ $# -eq 2 && -r "$2" ]] || die "usage: sandbox.sh mutate <suite> <mutations.json>"
    need_podman
    # A name of this run's own, as the copy in the box is: two runs into one
    # box, from two worktrees, each wrote the one fixed name, and the second
    # list replaced the first under the run reading it.
    local list="/tmp/sandbox-mutations.$$.$RANDOM.json" rc
    podman cp "$2" "$NAME:$list" >/dev/null || die "could not copy $2 into $NAME"
    in_box sandbox-session mutate "$1" "$list"; rc=$?
    in_box rm -f "$list" >/dev/null 2>&1
    return "$rc"
}

# ── a backdrop under the shell ──────────────────────────────────────────────
#
# The box's screen is black under the shell: sway there has no swaybg, and the
# shell's own wallpaper is awww's, which the image does not carry. Glass over
# black shows nothing of itself, so a UI audit drew every surface
# over a photograph, through a second Quickshell on the background layer
# started by hand. `backdrop` is that Quickshell (sandbox/session.sh
# says how it is drawn), and --over on shot, pages and surfaces is it for one
# capture. `photo` is the photograph the tree ships as its default wallpaper,
# share/wallpapers/sunset-by-the-pier.jpg, under CC0 (its PROVENANCE.md), read
# from the mounted tree. Any other image is a file here, copied into the box.

# The image as the session takes it: photo and off as they are, a file here
# copied into the box's /tmp under a name of the box's own, so a name with a
# space or a path in it reaches no shell inside. A file that is not a PNG,
# JPEG or WebP by its name is refused before the box is asked.
box_image() { # box_image <image | photo | off>
    case "$1" in
        photo|off) echo "$1"; return 0 ;;
        "") echo "an image, photo or off" >&2; return 1 ;;
    esac
    [[ -f "$1" && -r "$1" ]] || { echo "no image at $1" >&2; return 1; }
    local ext="${1##*.}"
    ext="${ext,,}"
    case "$ext" in png|jpg|jpeg|webp) ;; *) echo "$1 is not a .png, .jpg or .webp" >&2; return 1 ;; esac
    podman cp "$1" "$NAME:/tmp/sandbox-backdrop.$ext" >/dev/null || { echo "could not copy $1 into $NAME" >&2; return 1; }
    echo "/tmp/sandbox-backdrop.$ext"
}

# The arguments a capture hands the session: --over and its image, as the
# box sees it, first where one was asked for.
over_args() { # over_args <--over image | nothing>; sets OVER
    OVER=()
    [[ "${1:-}" == --over ]] || return 0
    local img
    img=$(box_image "${2:-}") || die "usage: --over <image.png|.jpg|.webp | photo>"
    [[ "$img" != off ]] || die "--over takes an image or photo, not off"
    OVER=(--over "$img")
}

backdrop() { # backdrop [image | photo | off]
    if (( $# == 0 )); then in_box sandbox-session backdrop; return; fi
    local img
    img=$(box_image "$1") || die "usage: sandbox.sh backdrop [<image.png|.jpg|.webp> | photo | off]"
    in_box sandbox-session backdrop "$img"
}

shot() { # shot [--over image] [name]
    local OVER; over_args "$@"; (( ${#OVER[@]} )) && shift 2
    local name="${1:-shot-$(date +%Y%m%d-%H%M%S)}"
    # A file name, as frames' and scene's are: it is a path in the box and here.
    [[ "$name" =~ ^[A-Za-z0-9._-]+$ && "$name" != .* ]] || die "usage: sandbox.sh shot [--over <image> | --over photo] [name]"
    mkdir -p "$OUT"
    in_box sandbox-session shot "${OVER[@]}" "/tmp/$name.png"; local rc=$?
    podman cp "$NAME:/tmp/$name.png" "$OUT/$name.png" >/dev/null 2>&1 && echo "copied to $OUT/$name.png"
    return $rc
}

scene() { # scene <which> [args...]: drawn in the box, copied out as shot is
    local which="${1:-}"; shift || true
    local name="scene-$which" args=() a
    for a in "$@"; do
        case "$a" in
            focus=*|armed|pad=*) args+=("$a"); name+="-${a//=/}" ;;
            *) name="$a" ;;
        esac
    done
    # A file name, as frames' is: it is a path in the box and on the host.
    [[ "$name" =~ ^[A-Za-z0-9._-]+$ && "$name" != .* ]] \
        || die "usage: sandbox.sh scene quickresume [focus=0-3] [armed] [pad=FAMILY] [name]"
    mkdir -p "$OUT"
    in_box sandbox-session scene "$which" "${args[@]}" "out=/tmp/$name.png"; local rc=$?
    (( rc == 0 )) && podman cp "$NAME:/tmp/$name.png" "$OUT/$name.png" >/dev/null 2>&1 && echo "copied to $OUT/$name.png"
    return $rc
}

frames() { # frames <name> N MS [geometry]
    local name="${1:-}"; shift || true
    [[ "$name" =~ ^[A-Za-z0-9._-]+$ ]] || die "usage: sandbox.sh frames <name> N MS [X,Y WxH]"
    mkdir -p "$OUT/frames-$name"
    in_box sandbox-session frames "/tmp/frames-$name" "$@"; local rc=$?
    podman cp "$NAME:/tmp/frames-$name/." "$OUT/frames-$name/" >/dev/null 2>&1 && echo "copied to $OUT/frames-$name"
    return $rc
}

pages() { # pages [--over image]
    local OVER; over_args "$@"
    mkdir -p "$OUT/pages"
    in_box sandbox-session pages "${OVER[@]}" /tmp/pages; local rc=$?
    podman cp "$NAME:/tmp/pages/." "$OUT/pages/" >/dev/null 2>&1 && echo "copied to $OUT/pages"
    return $rc
}

surfaces() { # surfaces [--over image]
    local OVER; over_args "$@"
    mkdir -p "$OUT/surfaces"
    in_box sandbox-session surfaces "${OVER[@]}" /tmp/surfaces; local rc=$?
    podman cp "$NAME:/tmp/surfaces/." "$OUT/surfaces/" >/dev/null 2>&1 && echo "copied to $OUT/surfaces"
    return $rc
}

walk() { # walk <id> [arg] | all: a pad's walk, every report of `all` copied out
    [[ -n "${1:-}" ]] || die "usage: sandbox.sh walk <id> [arg] | walk all"
    if [[ "$1" != all ]]; then
        in_box sandbox-session walk "$@"
        return
    fi
    mkdir -p "$OUT/walk"
    in_box sandbox-session walk all /tmp/walk; local rc=$?
    podman cp "$NAME:/tmp/walk/." "$OUT/walk/" >/dev/null 2>&1 && echo "copied to $OUT/walk"
    return $rc
}

# ── the shell's own packages ────────────────────────────────────────────────
#
# The packages the shell is written against and bootstrap builds from the
# tree's pinned recipes (bootstrap.d/92-bluetooth.sh, 95-noise-suppression.sh),
# which no container stage installs: without jayos-audio the volume popup has
# no device to draw, nor a tile or the headset card that reads one (seen in the
# sandbox, "The jayos-audio package is not installed"). Built
# here as app-install.sh's arms build them -- the recipe copied into a
# directory of its own, makepkg there as the container's user with BUILDDIR
# and PKGDEST pinned to it, and the file `makepkg --packagelist` names
# installed -- and installed by pacman as the container's root, which resolves
# the runtime dependencies. The package is kept in the cache, so a container
# made again installs it without building it again; the build's tree, a
# gigabyte for jayos-audio, is removed.
OWN_PACKAGES=(jayos-audio jayos-bluetooth jayos-sony-xm5 jayos-moonlander jayos-video jayos-todoist jayos-bitwarden jayos-localsend)

package() { # package <name>
    local name="${1:-}"
    [[ " ${OWN_PACKAGES[*]} " == *" $name "* ]] || die "package: one of ${OWN_PACKAGES[*]}"
    need_tree
    need_box
    local recipe="$TREE/pkgbuilds/$name/PKGBUILD" ver rel
    [[ -r "$recipe" ]] || die "no recipe at pkgbuilds/$name"
    ver=$(sed -n 's/^pkgver=//p' "$recipe" | head -1); rel=$(sed -n 's/^pkgrel=//p' "$recipe" | head -1)
    local kept="$CACHE/packages" file="" f
    mkdir -p "$kept"
    for f in "$kept/$name-$ver-$rel-"*.pkg.tar*; do [[ -f "$f" && "$f" != *.sig ]] && { file="$f"; break; }; done
    if [[ -z "$file" ]]; then
        # What the recipe needs before makepkg will build it, which checks its
        # runtime dependencies as well as its build ones: depends,
        # makedepends and checkdepends, less what pacman -T finds installed,
        # as app-install.sh's bg_build_deps reads them. rtkit was the one
        # jayos-audio lacked in the image (the build refused).
        local missing
        missing=$(in_box bash -c 'cd "/src/pkgbuilds/$1" && BUILDDIR=/tmp makepkg --printsrcinfo 2>/dev/null \
            | sed -nE "s/^[[:space:]]+(depends|makedepends|checkdepends)(_[a-z0-9_]+)? = (.+)\$/\3/p" \
            | xargs -r -d "\n" pacman -T --' _ "$name")
        if [[ -n "$missing" ]]; then
            echo "installing what the build needs first: $(tr '\n' ' ' <<< "$missing")"
            mapfile -t missing <<< "$missing"
            podman exec -u 0 "$NAME" pacman -S --needed --noconfirm --asdeps "${missing[@]}" || die "pacman could not install the build's dependencies"
        fi
        echo "building $name $ver from pkgbuilds/$name, as bootstrap does; the first build takes minutes"
        local built
        built=$(in_box bash -c 'set -e
            tmp=$(mktemp -d /tmp/sandbox-pkg.XXXXXX)
            cp -r "/src/pkgbuilds/$1/." "$tmp/"
            cd "$tmp"
            BUILDDIR="$tmp" PKGDEST="$tmp" makepkg -f --nocheck >&2
            f=$(BUILDDIR="$tmp" PKGDEST="$tmp" makepkg --packagelist | grep -E "/$1-[^/]*\.pkg\.tar[^/]*\$" | head -1)
            [[ -f "$f" ]] || { echo "makepkg wrote no $1 package" >&2; exit 1; }
            echo "$f"' _ "$name") || die "the build of $name failed; its output is above"
        podman cp "$NAME:$built" "$kept/" >/dev/null || die "could not copy $built out of $NAME"
        in_box rm -rf "$(dirname "$built")"
        file="$kept/$(basename "$built")"
    else
        echo "installing $name $ver as built before: $file"
    fi
    podman cp "$file" "$NAME:/tmp/$(basename "$file")" >/dev/null || die "could not copy $file into $NAME"
    podman exec -u 0 "$NAME" pacman -U --noconfirm --needed "/tmp/$(basename "$file")" || die "pacman refused $file"
    podman exec -u 0 "$NAME" rm -f "/tmp/$(basename "$file")"
    echo "$name $ver installed; a running session reads it at its next sandbox.sh up"
}

# ── the VM ──────────────────────────────────────────────────────────────────

VMDIR="$CACHE/vm"
PROVENANCE="${SANDBOX_PROVENANCE:-$ASSETS/vm/PROVENANCE.md}"

# A field of the pinned image's table in PROVENANCE.md: url, sha256, file.
pinned() { # pinned <field>
    sed -nE "s/^\| $1 \| \`([^\`]+)\` \|$/\1/p" "$PROVENANCE" | head -1
}

sha256_of() { sha256sum "$1" | cut -d' ' -f1; }

vm_fetch() {
    local url sha file
    url=$(pinned url); sha=$(pinned sha256); file=$(pinned file)
    [[ -n "$url" && -n "$sha" && -n "$file" ]] || die "$PROVENANCE does not pin an image"
    mkdir -p "$VMDIR"
    local dest="$VMDIR/$file"
    if [[ ! -f "$dest" ]]; then
        echo "fetching $url"
        curl -fL --retry 3 --progress-bar -o "$dest.part" "$url" || { rm -f "$dest.part"; die "the download failed"; }
        mv "$dest.part" "$dest"
    fi
    local got; got=$(sha256_of "$dest")
    if [[ "$got" != "$sha" ]]; then
        mv "$dest" "$dest.rejected"
        die "$file's sha256 is $got, where $PROVENANCE pins $sha; kept as $dest.rejected"
    fi
    echo "$dest: sha256 matches $PROVENANCE"
}

# The firmware for a UEFI boot, which the cloud image supports, from where
# Arch's edk2-ovmf and Debian's ovmf put it; BIOS where there is none.
ovmf() {
    local f
    for f in /usr/share/edk2/x64/OVMF.4m.fd /usr/share/edk2/x64/OVMF.fd /usr/share/OVMF/OVMF.fd /usr/share/ovmf/OVMF.fd /usr/share/qemu/OVMF.fd; do
        [[ -r "$f" ]] && { echo "$f"; return 0; }
    done
    return 1
}

# cloud-init's NoCloud seed, as a directory QEMU presents as a FAT drive
# labelled CIDATA: no ISO tool is needed, and the seed is regenerated from the
# template each boot. The key is made once and kept with the cache.
vm_seed() {
    local seed="$VMDIR/seed"
    mkdir -p "$seed"
    if [[ ! -f "$VMDIR/id_ed25519" ]] && command -v ssh-keygen >/dev/null 2>&1; then
        ssh-keygen -q -t ed25519 -N '' -C jayos-sandbox -f "$VMDIR/id_ed25519"
    fi
    if [[ -f "$VMDIR/id_ed25519.pub" ]]; then
        local key; key=$(cat "$VMDIR/id_ed25519.pub")
        sed "s|@SSH_KEY@|$key|" "$ASSETS/vm/user-data" > "$seed/user-data"
    else
        # Still worth booting: the screen comes through QMP, not SSH.
        echo "sandbox: no ssh-keygen, so the VM has no key and vm-ssh cannot log in" >&2
        grep -v '@SSH_KEY@' "$ASSETS/vm/user-data" | grep -v '^    ssh_authorized_keys:$' > "$seed/user-data"
    fi
    # The CA the container trusts, put in the guest's anchors. Trusted by
    # vm-bootstrap, before anything in the guest reaches a mirror: cloud-init
    # runs bootcmd before write_files, so an update-ca-trust there would run
    # before the file is written on the boot that matters.
    if [[ -n "${SANDBOX_CA_FILE:-}" ]]; then
        printf 'write_files:\n  - path: /etc/ca-certificates/trust-source/anchors/sandbox-extra-ca.crt\n    encoding: b64\n    content: %s\n' \
            "$(base64 -w0 < "$SANDBOX_CA_FILE")" >> "$seed/user-data"
    fi
    printf 'instance-id: jayos-sandbox-%s\nlocal-hostname: jayos-sandbox\n' "$(date +%s)" > "$seed/meta-data"
    echo "$seed"
}

vm_args() {
    local image="$VMDIR/$(pinned file)" seed="$1"
    local args=(-name jayos-sandbox -machine q35 -m "${SANDBOX_VM_MEMORY:-4096}" -smp "${SANDBOX_VM_CPUS:-4}"
        -drive "file=$image,if=virtio,format=qcow2,snapshot=on"
        -drive "if=virtio,format=raw,readonly=on,file.driver=vvfat,file.dir=$seed,file.label=CIDATA"
        -nic "user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:${SANDBOX_VM_SSH_PORT:-2222}-:22"
        -device virtio-vga -display none
        -qmp "unix:$VMDIR/qmp.sock,server=on,wait=off"
        -serial "file:$VMDIR/serial.log"
        -pidfile "$VMDIR/qemu.pid" -daemonize)
    # KVM where the host has it; TCG otherwise, which boots but slowly. The
    # CPU model is chosen, not inherited: profiles/desktop-7950x-4080.conf's
    # REPO_CACHYOS_ARCH="x86-64-v4" needs AVX-512, which `host` has on that
    # machine and TCG's `max` does not.
    if [[ -w "$KVM" ]]; then args+=(-accel kvm -cpu "${SANDBOX_VM_CPU:-host}")
    else args+=(-accel tcg -cpu "${SANDBOX_VM_CPU:-max}"); fi
    local fw; fw=$(ovmf) && args+=(-bios "$fw")
    printf '%s\n' "${args[@]}"
}

qmp() { # qmp <json command>
    [[ -S "$VMDIR/qmp.sock" ]] || die "no VM running (no QMP socket)"
    printf '{"execute":"qmp_capabilities"}\n%s\n' "$1" | socat -t 5 - "UNIX-CONNECT:$VMDIR/qmp.sock"
}

vm_up() {
    command -v qemu-system-x86_64 >/dev/null || die "no qemu-system-x86_64: install qemu-base"
    command -v socat >/dev/null || die "no socat, which QMP is driven through"
    vm_fetch >/dev/null || return 1
    [[ -S "$VMDIR/qmp.sock" ]] && qmp '{"execute":"query-status"}' >/dev/null 2>&1 && { echo "already running"; return 0; }
    rm -f "$VMDIR/qmp.sock" "$VMDIR/serial.log"
    local seed; seed=$(vm_seed)
    local args; mapfile -t args < <(vm_args "$seed")
    qemu-system-x86_64 "${args[@]}" || die "QEMU did not start"
    echo "booting $(pinned file), $( [[ -w "$KVM" ]] && echo KVM || echo "TCG, no KVM: slow" ); serial console in $VMDIR/serial.log"
}

# PPM to PNG. QEMU's screendump writes PPM before 7.1 and takes a format
# after it; asking for PPM always and converting here works on both.
ppm_to_png() { # ppm_to_png <in.ppm> <out.png>
    if command -v magick >/dev/null 2>&1; then magick "$1" "$2"
    elif command -v convert >/dev/null 2>&1; then convert "$1" "$2"
    else
        python3 -I - "$1" "$2" <<'PYEND'
import sys, zlib, struct
data = open(sys.argv[1], "rb").read()
parts = data.split(maxsplit=4)
w, h = int(parts[1]), int(parts[2])
pix = parts[4][: w * h * 3]
raw = b"".join(b"\x00" + pix[y * w * 3:(y + 1) * w * 3] for y in range(h))
def chunk(t, d):
    return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) \
    + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
open(sys.argv[2], "wb").write(png)
PYEND
    fi
}

# The screen from outside the guest: it works when the guest has failed to
# boot, which is when a boot-path change most needs looking at.
vm_shot() { # vm_shot [name]
    local name="${1:-vm-$(date +%Y%m%d-%H%M%S)}"
    mkdir -p "$OUT"
    local ppm="$VMDIR/$name.ppm"
    qmp "{\"execute\":\"screendump\",\"arguments\":{\"filename\":\"$ppm\"}}" >/dev/null
    local i; for i in 1 2 3 4 5 6 7 8 9 10; do [[ -s "$ppm" ]] && break; sleep 0.3; done
    [[ -s "$ppm" ]] || die "QMP wrote no screendump"
    ppm_to_png "$ppm" "$OUT/$name.png" && rm -f "$ppm"
    echo "$OUT/$name.png"
}

vm_ssh() {
    ssh -i "$VMDIR/id_ed25519" -p "${SANDBOX_VM_SSH_PORT:-2222}" -o StrictHostKeyChecking=no \
        -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR jay@127.0.0.1 "$@"
}

# The tree into the VM by git archive -- what is committed, as a clone would
# have it -- then bootstrap.sh, a dry run unless --apply is given. Never
# pkgbuilds/build.sh: pacman/PKGBUILD reaches the network when it is merely
# parsed, and build.sh asks for a typed sentence before replacing pacman
# (docs/reference/DEPENDENCIES.md).
vm_bootstrap() {
    local apply=""
    need_tree
    [[ "${1:-}" == "--apply" ]] && apply="--apply"
    git -c safe.directory="$TREE" -C "$TREE" archive --format=tar --prefix=jayos/ HEAD \
        | vm_ssh 'rm -rf ~/jayos && tar -x -C ~' || die "could not copy the tree in"
    # A proxy on the host's loopback is the guest's 10.0.2.2, QEMU's user
    # network's address for the host; SANDBOX_VM_PROXY names one explicitly.
    local proxy="${SANDBOX_VM_PROXY:-}" env=""
    [[ -n "$proxy" ]] && env="export https_proxy=$proxy http_proxy=$proxy HTTPS_PROXY=$proxy HTTP_PROXY=$proxy; "
    vm_ssh "${env}{ [ -f /etc/ca-certificates/trust-source/anchors/sandbox-extra-ca.crt ] && sudo update-ca-trust; true; } && cd ~/jayos && ./bootstrap.sh $apply < /dev/null"
}

vm_down() {
    qmp '{"execute":"quit"}' >/dev/null 2>&1
    rm -f "$VMDIR/qmp.sock"
    echo "powered off; its writes are gone with it (-snapshot)"
}

# ── one run on a box at a time ──────────────────────────────────────────────
#
# Two runs on one box interleave: a sync rewrites the tree under an exec
# reading it, a restart takes the shell away from a shot, and each run's
# results are then partly the other's. So every verb that changes or reads
# the box's tree or session takes the box's lock first and, where another run
# holds it, says so and waits its turn. The lock is the box's own file under
# the cache, and SANDBOX_LOCK names another, such as one a caller's runs
# already share.
#
# The lock is held by this script and by nothing the run starts: the verb
# runs as a child with the lock's descriptor closed, as `flock -o` runs a
# command, since a session up leaves running, or a podman process an exec
# leaves behind, would otherwise keep an inherited lock for as long as it
# lived. That child, SANDBOX_LOCKED naming the lock it runs under, does not
# take it again.
LOCK="${SANDBOX_LOCK:-$CACHE/$NAME.lock}"

# The verbs that change or read a box's tree or session. build makes an
# image, compose-file prints a file, ci-lines reads a run on GitHub and the
# vm verbs drive the VM, none of which a box run disturbs: tests/test-sandbox.sh files every verb of the
# dispatch below as one or the other.
locks_box() { # locks_box <verb>
    case "$1" in
        create|install|check|verify|suites|probe|mutate|gate|sync|fullrun|backdrop) return 0 ;;
        up|restart|down|deploy|network|pad|posture|game|progress|cpu|monitors|status|logs) return 0 ;;
        accept|doctor|audio|pointer|size|startup|renders|packages|scene|frames) return 0 ;;
        open|list|hyprctl|shot|pages|surfaces|walk|exec|package|compose|destroy) return 0 ;;
        *) return 1 ;;
    esac
}

# The pids that hold a flock(2) lock on a file, read from /proc/locks, which
# names the file by its device and inode. A waiter's line, marked ->, has a
# field more, and is left out.
lock_holders() { # lock_holders <file>
    local maj min ino
    read -r maj min ino < <(stat -L -c '%Hd %Ld %i' -- "$1" 2>/dev/null) || return 1
    [[ -n "$ino" && -r /proc/locks ]] || return 1
    awk -v key="$(printf '%02x:%02x:%s' "$maj" "$min" "$ino")" '$2 == "FLOCK" && $6 == key { print $5 }' /proc/locks
}

# Whether the lock is held by this run's own caller: a command that started
# sandbox.sh under `flock -o` on the same file, as callers serialised their
# runs before the script took the lock itself. Waiting on it would be waiting
# on itself, for ever.
held_above() { # held_above <file>
    local holders p=$$
    holders=" $(lock_holders "$1" | paste -sd' ') "
    while [[ "$p" =~ ^[1-9][0-9]*$ ]]; do
        [[ "$holders" == *" $p "* ]] && return 0
        p=$(awk '/^PPid:/ { print $2 }' "/proc/$p/status" 2>/dev/null)
    done
    return 1
}

# The verb run under the box's lock, as a child that does not hold it, with
# this script's status the verb's. Returns only where the caller holds the
# lock already, for the verb to run here under that hold.
take_lock() { # take_lock <verb> <args...>
    command -v flock >/dev/null 2>&1 || die "no flock, which keeps two runs on $NAME apart (util-linux)"
    mkdir -p -- "$(dirname -- "$LOCK")" || die "no directory for the lock $LOCK"
    exec 9>>"$LOCK" || die "could not open the lock $LOCK"
    if ! flock -n 9; then
        if held_above "$LOCK"; then
            exec 9>&-
            return 0
        fi
        echo "sandbox: waiting for another run on $NAME to end (its lock is $LOCK)" >&2
        flock 9 || die "could not take the lock $LOCK"
    fi
    SANDBOX_LOCKED="$LOCK" "$BASH" "$(realpath -- "${BASH_SOURCE[0]}")" "$@" 9>&-
    exit $?
}

[[ "${SANDBOX_LIB:-0}" == 1 ]] && return 0 2>/dev/null

# have_podman says why SANDBOX_ENGINE is gone; one still set is said.
[[ -z "${SANDBOX_ENGINE:-}" || "$SANDBOX_ENGINE" == podman ]] \
    || die "SANDBOX_ENGINE=$SANDBOX_ENGINE: the sandbox runs on Podman alone since 2026-11-21, so unset it"

verb="${1:-}"; shift || true
if locks_box "$verb" && [[ "${SANDBOX_LOCKED:-}" != "$LOCK" ]]; then
    take_lock "$verb" "$@"
fi
case "$verb" in
    build) build ;;
    create) create ;;
    install) repair_home; in_box bash -c './install.sh --apply --no-reload < /dev/null' ;;
    # CHECK_SH says what is handed to the suites.
    check) in_box bash -c "$CHECK_SH" ;;
    verify) in_box sandbox-session verify "$@" ;;
    suites|probe) in_box sandbox-session "$verb" "$@" ;;
    mutate) mutate "$@" ;;
    gate) gate "$@" ;;
    # The checkout first, so that a sync with none to copy from asks nothing of
    # Podman.
    sync) [[ -n "${1:-}" ]] || need_jayos; box_tree; sync_tree "$@" && sync_head "${1:-$JAYOS}" ;;
    fullrun) fullrun "$@" ;;
    backdrop) backdrop "$@" ;;
    # up and restart give the home back first, and say what the image lacks.
    up|restart) repair_home; packages_note; in_box sandbox-session "$verb" "$@" ;;
    down|deploy|network|pad|posture|game|progress|cpu|monitors|status|logs|accept|doctor|audio|pointer|size|startup|renders) in_box sandbox-session "$verb" "$@" ;;
    packages) packages "$@" ;;
    scene) scene "$@" ;;
    frames) frames "$@" ;;
    open) in_box sandbox-session open "$@" ;;
    list) in_box bash -c 'source /tmp/xdg-runtime/sandbox/env && quickshell -p ~/.config/quickshell/Shell.qml ipc call shell list' ;;
    hyprctl) in_box sandbox-session hyprctl "$@" ;;
    shot) shot "$@" ;;
    pages) pages "$@" ;;
    surfaces) surfaces "$@" ;;
    walk) walk "$@" ;;
    exec) in_box "$@" ;;
    package) package "$@" ;;
    compose) compose "$@" ;;
    # The mode the running Podman says, or the one named, for a file to read
    # or hand to another machine.
    compose-file)
        mode="${1:-}"
        [[ -n "$mode" ]] || { need_podman; mode=$(need_mode) || exit 1; }
        compose_file "$mode" ;;
    destroy)
        need_podman
        # Another box's caches are that box's to remove.
        [[ "${1:-}" == "--volumes" && -n "${SANDBOX_VOLUMES:-}" && "$SANDBOX_VOLUMES" != "$NAME" ]] \
            && die "the volumes are $SANDBOX_VOLUMES's: destroy that box with --volumes to remove them"
        mounted=$(box_mount)
        podman rm -f "$NAME" >/dev/null 2>&1 && echo "removed $NAME; $(remake_line "$mounted") makes it again over the same tree"
        # An if, not `[[ ]] &&`: as the branch's last command a false test
        # was its status, so every destroy without --volumes exited 1 and a
        # `destroy && create` stopped after the removal.
        if [[ "${1:-}" == "--volumes" ]]; then
            podman volume rm "$NAME-target" "$NAME-node" >/dev/null 2>&1 && echo "removed its volumes"
        fi
        ;;
    ci-lines)
        need_jayos
        [[ -n "${1:-}" ]] || die "usage: sandbox.sh ci-lines <run or job id> [outdir]"
        bash "$ASSETS/ci-lines.sh" "$1" "$JAYOS" "${2:-}" ;;
    vm-fetch) vm_fetch ;;
    vm-up) vm_up ;;
    vm-shot) vm_shot "$@" ;;
    vm-ssh) vm_ssh "$@" ;;
    vm-bootstrap) vm_bootstrap "$@" ;;
    vm-down) vm_down ;;
    *) sed -n '3,/^$/p' "$0" | sed -n 's/^# \{0,1\}//p'; [[ -z "$verb" ]] && exit 0; exit 1 ;;
esac
