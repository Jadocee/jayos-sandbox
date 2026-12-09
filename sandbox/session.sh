#!/usr/bin/env bash
#
# The desktop inside the sandbox container: the compositors, the shell, and
# what an agent drives them with. sandbox.sh runs each verb here through
# podman exec, from the copy of sandbox/ it delivers into the box, which the
# box's sandbox-session runs.
#
#   sandbox-session up             a session bus, sway headless, Hyprland
#                                  nested in it where a render node is passed
#                                  in, and the shell
#   sandbox-session down           all of it stopped
#   sandbox-session status         the mode, and what is running
#   sandbox-session shot <file>    a PNG of every output, and whether it holds
#                                  anything (exit 1 for a blank one)
#   sandbox-session open <id> [arg]   a surface, through qs_manager.sh
#   sandbox-session pages <dir>    every control room page in turn, a PNG of
#                                  each, and the QML errors each one logged
#   sandbox-session surfaces <dir> every surface the shell lists, opened in
#                                  turn: a PNG of each, and its QML errors
#   sandbox-session walk <id> [arg] [--leave NAME | --only NAME]...
#   sandbox-session walk all <dir>
#                                  a pad's walk through a widget, a control
#                                  room page (walk settings <page>), or every
#                                  surface and page: what each step did with
#                                  the focus, as sandbox/padwalk.py
#                                  says, and a report of each as JSON
#   sandbox-session shot|pages|surfaces --over <image> ...
#                                  the same over an image, or over `photo`,
#                                  the tree's photograph, and the backdrop
#                                  that was up before it put back after
#   sandbox-session backdrop [<image> | photo | off]
#                                  an image on the background layer, under the
#                                  shell, until off: glass over black shows
#                                  nothing of itself
#   sandbox-session logs [n]       the shell's log, the last n lines
#   sandbox-session restart        down and up again at the output's size,
#                                  so changed QML is read
#   sandbox-session deploy <path>...   files under config/quickshell copied
#                                  from the tree into the installed shell
#   sandbox-session frames <dir> N MS [geometry]   N captures MS apart, for
#                                  an animation
#   sandbox-session pointer click|hold|scroll|move X Y [button|ms|notches]
#   sandbox-session pointer drag X Y X2 Y2 MS
#                                  a pointer, at the output's own pixels
#   sandbox-session size WxH       the output resized in place, e.g. 3360x1440
#   sandbox-session hyprctl ...    passed to Hyprland (full mode only)
#   sandbox-session verify [--trace [pattern]]
#                                  Hyprland --verify-config on the installed
#                                  configuration; --trace, in a copy behind
#                                  sandbox/hl-trace.lua, says each hl.*
#                                  call the Lua made, or those matching
#   sandbox-session suites <name>...   tools/test-<name>.sh each, its status
#                                  and tally
#   sandbox-session mutate <suite> <mutations.json>   the suite over a copy
#                                  of the tree, first as it is, then once per
#                                  mutation
#   sandbox-session probe [seconds]    what the idle shell starts and spends
#   sandbox-session startup        the shell started again with the render
#                                  loop's log on: the time to its configuration
#                                  and to its first frame
#   sandbox-session renders [seconds]  the frames each window drew over the
#                                  window, from the log startup turned on
#   sandbox-session accept         the acceptance list, in
#                                  docs/PLAN.md's
#                                  terms: ok, fail or skip for each, then exit
#                                  0, 1 for a failure, 2 where nothing ran
#   sandbox-session doctor         qs_manager.sh doctor
#   sandbox-session audio          the sound server's devices, as pactl lists them
#   sandbox-session audio add|drop <description>   an output under that name
#   sandbox-session audio play|stop <application>  a stream under that name
#   sandbox-session network [wifi|wired|bluetooth <state> | real]
#                                  the network helpers' stand-ins: a state
#                                  from sandbox/network, or the real
#                                  helpers again
#   sandbox-session cpu [<state> | real]   a CPU stood in for, from
#                                  sandbox/cpu: a Ryzen, or an Intel
#                                  hybrid with thermald and intel_lpmd
#   sandbox-session monitors [<state> | real]  displays stood in for, from
#                                  sandbox/monitors, answered by the
#                                  stand-in hyprctl first on the shell's PATH
#   sandbox-session game [<state> | real]  a suspended game stood in for,
#                                  from sandbox/games
#   sandbox-session scene quickresume [focus=N] [armed] [pad=F] [out=FILE]
#                                  Quick Resume's screen, drawn without
#                                  Hyprland, from sandbox/scenes
#   sandbox-session pad [<state> | real]   a pad stood in for, from
#                                  sandbox/pads
#   sandbox-session pad input on|off   a DualSense's event node for the pad
#                                  daemon, read from the next restart
#   sandbox-session pad press <button>... | hold <button> <ms>
#                                  its buttons pressed through that node
#   sandbox-session posture tablet|laptop|real   the tablet-mode switch's word
#
# TWO MODES, CHOSEN BY THE DEVICE, NEVER SILENTLY.
#
# Hyprland cannot start headless on its own: Aquamarine wants a DRM seat or a
# parent compositor, and as a client of a parent it still allocates its buffers
# through GBM on a render node. With no /dev/dri at all it aborts with
# "CBackend::create() failed!" -- run nested in headless sway, in
# a container whose kernel has no DRM. So:
#
#   full   a render node is in /dev/dri: sway headless, Hyprland nested in it,
#          and the shell under Hyprland, as on the machine.
#   shell  none is: the shell straight on sway headless, drawn by llvmpipe.
#          Its layer surfaces, fonts, IPC and every page are the machine's; its
#          workspaces are empty and Hyprland's IPC is absent, and each line
#          this prints in that mode says so.
#
# SANDBOX_MODE=shell forces the second where a render node exists.
#
# A SOUND SERVER, WITH DEVICES A PERSON WOULD HAVE. A container has no sound
# card, and with no server at all every surface that draws a device drew
# none: the volume popup, the bar's level, the OSD. So `up` starts PipeWire,
# WirePlumber and pipewire-pulse, as the session's user units do on the
# machine, and gives them two outputs and a microphone -- null devices,
# named as a desk's are. tools/test-volume-popup.sh's real-server leg runs
# against them (`check`, below). SANDBOX_AUDIO=0 leaves them out.
#
# STAND-INS FOR WHAT A CONTAINER CANNOT HAVE. No Wi-Fi card, no
# NetworkManager, no BlueZ: the network popup and the Bluetooth page drew one
# state each, "nothing here", and their design could not be iterated on.
# So the shell is started with its two helper directories
# (QS_BIN_DIR, QS_PKG_BIN_DIR; Paths.qml) pointed at directories of links
# this session makes -- every helper the real one, and jayos-wifi-scan,
# jayos-eth-status and jayos-bluetooth the stand-ins in sandbox/standins,
# which answer from a state `network` chose and run the real helper where
# none is chosen. Nothing installed is written over, so install.sh's checks
# read the machine as it is. SANDBOX_STANDINS=0 starts the shell without them.

set -uo pipefail

# A login's umask for everything the session starts. An exec under 0000,
# as a container made with that umask gives one, wrote every file it made
# world-writable: the verbs of sandbox.sh set 022 before they get here,
# an exec typed by hand did not (docs/REVIEW.md).
[[ "$(umask)" == 0000 ]] && umask 022

RUN="${XDG_RUNTIME_DIR:-/tmp/xdg-runtime}"
STATE="$RUN/sandbox"
SIZE="${SANDBOX_SIZE:-1920x1080}"
SHELL_QML="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/Shell.qml"
HYPR_ENTRY="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua"
QS_MANAGER="${XDG_CONFIG_HOME:-$HOME/.config}/common/scripts/qs_manager.sh"
SETTINGS_QML="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/settings/SettingsPanel.qml"
# The sandbox's own files, this script among them: the copy sandbox.sh
# delivers into the box, or the repository's own where a suite runs it. The
# pointer's source is one of them, and the recorder's is the tree's.
ASSETS="${SANDBOX_ASSETS:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
POINTER_SRC="${SANDBOX_POINTER_SRC:-$ASSETS/pointer.c}"
FF_RECORD_SRC="${SANDBOX_FF_RECORD_SRC:-/src/tools/lib/ff-record.c}"
# The mounted tree, which suites and mutate run from; the suite moves it.
SRC="${SANDBOX_SRC:-/src}"
TREE_QS="${SANDBOX_TREE_QS:-/src/config/quickshell}"
LOCAL_BIN="${SANDBOX_LOCAL_BIN:-$HOME/.local/bin}"
PKG_BIN="${SANDBOX_PKG_BIN:-/usr/bin}"
DRI="${SANDBOX_DRI_DIR:-/dev/dri}"

ok()   { printf '  ok   %s\n' "$*"; }
bad()  { printf '  fail %s\n' "$*"; FAILED=$((FAILED + 1)); }
skip() { printf '  skip %s not exercised: %s\n' "$1" "$2"; SKIPPED=$((SKIPPED + 1)); }
note() { printf '  note %s\n' "$*"; }
FAILED=0
SKIPPED=0
PASSED=0
pass() { ok "$@"; PASSED=$((PASSED + 1)); }

# The mode this container can run: full where a render node is present and
# shell is not asked for, shell otherwise.
sandbox_mode() {
    if [[ "${SANDBOX_MODE:-}" == "shell" ]]; then echo shell; return; fi
    if compgen -G "$DRI/renderD*" >/dev/null; then echo full; else echo shell; fi
}

# Wait up to $1 seconds for the command after it to succeed.
wait_for() {
    local deadline=$((SECONDS + $1)); shift
    until "$@" >/dev/null 2>&1; do
        (( SECONDS >= deadline )) && return 1
        sleep 0.5
    done
}

load_state() { [[ -r "$STATE/env" ]] && source "$STATE/env"; }

# The Wayland socket a new compositor added to $RUN, given the ones there
# before it started.
new_socket() { # new_socket <before>
    local s
    for s in "$RUN"/wayland-*; do
        # A socket, not a lock and not the pattern itself: with nothing there
        # yet the glob stays unexpanded, and was taken for the new display.
        [[ -S "$s" ]] || continue
        grep -qxF "$(basename "$s")" <<< "$1" || { basename "$s"; return 0; }
    done
    return 1
}
sockets() { local s; for s in "$RUN"/wayland-*; do [[ -S "$s" ]] && basename "$s"; done; }

# The file system the runtime directory is on, as stat names it.
runtime_fs() { stat -f -c %T "$RUN" 2>/dev/null; }

# tail -F watches a file through inotify only on a file system it trusts to
# report changes, and polls once a second elsewhere: on the image's overlayfs
# every pad surface reading the controller's event file answered up to a
# second late (docs/REVIEW.md). A container sandbox.sh
# creates has a tmpfs there, and one made before is said.
runtime_note() {
    local fs; fs=$(runtime_fs)
    [[ -z "$fs" || "$fs" == tmpfs ]] && return 0
    echo "  note: $RUN is on $fs, where tail -F polls once a second and the pad's surfaces answer late. sandbox.sh destroy and create give it a tmpfs"
}

# A keyboard on the seat, held for the session: wtype's virtual keyboard,
# asleep. A headless sway with WLR_LIBINPUT_NO_DEVICES has none, so a layer
# that asks for the keyboard is never given it and nothing typed reaches the
# shell. In the sandbox Escape did not close a popup and the
# pad's arrows, which jayos-osk-controller types with wtype, moved nothing.
# Held before the shell starts, since a keyboard the seat gains later was not
# given to a layer already open, and started again if it ends, since the
# seat losing it takes the focus with it. Without wtype it is said: an image
# built before wtype joined its list had none, and a run of rounds ran on
# it with no keyboard and nothing to say why.
hold_keyboard() { # hold_keyboard <display>
    if ! command -v wtype >/dev/null 2>&1; then
        echo "  note: no wtype in the image, so the seat has no keyboard and no layer is given one. sandbox.sh packages install adds it"
        return 0
    fi
    WAYLAND_DISPLAY="$1" setsid bash -c 'while :; do wtype -s 3600000 || sleep 5; done' \
        > /dev/null 2>&1 < /dev/null &
    echo $! > "$STATE/keyboard.pid"
}

up() {
    install -d -m 0700 "$RUN" "$STATE"
    if [[ -r "$STATE/env" ]] && load_state && kill -0 "${SWAY_PID:-0}" 2>/dev/null; then
        echo "already up, in $MODE mode"; return 0
    fi
    runtime_note
    # A new shell logs no frames until startup asks it to.
    rm -f "$STATE/render-log"
    local mode; mode=$(sandbox_mode)
    [[ -r "$SHELL_QML" ]] || { echo "no shell installed at $SHELL_QML: run sandbox.sh install first" >&2; return 1; }
    [[ "$mode" != full || -f "$HYPR_ENTRY" ]] \
        || { echo "no $HYPR_ENTRY, the one file Hyprland looks for: run sandbox.sh install first" >&2; return 1; }

    dbus-daemon --session --address="unix:path=$RUN/bus" --fork --nopidfile --print-pid > "$STATE/dbus.pid" || return 1
    export DBUS_SESSION_BUS_ADDRESS="unix:path=$RUN/bus"
    start_audio

    printf 'output HEADLESS-1 resolution %s\ndefault_border none\nfor_window [app_id=".*"] fullscreen enable\n' "$SIZE" > "$STATE/sway.conf"
    clear_stale_sockets
    local before; before=$(sockets)
    # pixman where there is no render node: wlroots' GLES2 renderer needs one
    # to open EGL on, and its autocreate does not fall back by itself here.
    local renderer=gles2
    [[ "$mode" == shell ]] && renderer=pixman
    WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER="$renderer" \
        setsid sway -c "$STATE/sway.conf" > "$STATE/sway.log" 2>&1 < /dev/null &
    local sway_pid=$!
    wait_for 15 new_socket "$before" || { echo "sway did not start; see $STATE/sway.log" >&2; tail -5 "$STATE/sway.log" >&2; return 1; }
    local sway_display; sway_display=$(new_socket "$before")

    # Before Hyprland, whose autostart starts the shell in full mode, as
    # well as before the shell this starts in shell mode: both inherit it.
    standin_env
    local display="$sway_display" hypr_pid="" signature=""
    if [[ "$mode" == full ]]; then
        before=$(sockets)
        # No -c: the session's uwsm starts Hyprland without one, and a -c here
        # is how this sandbox ran an entry point Hyprland never finds -- it
        # used to sit in ~/.config, not ~/.config/hypr. Without it,
        # the sandbox loads what a login loads, or says it found nothing.
        WAYLAND_DISPLAY="$sway_display" setsid Hyprland > "$STATE/hyprland.log" 2>&1 < /dev/null &
        hypr_pid=$!
        if wait_for 30 new_socket "$before"; then
            display=$(new_socket "$before")
            signature=$(ls -t "$RUN/hypr" 2>/dev/null | head -1)
            # A second output, headless, as Hyprland's own documented way to
            # add one for VNC and streaming: the hook for drawing the PBP
            # halves or a second monitor's bar without the hardware.
            [[ -n "${SANDBOX_EXTRA_OUTPUT:-}" ]] && HYPRLAND_INSTANCE_SIGNATURE="$signature" hyprctl output create headless >/dev/null
        else
            echo "Hyprland did not start; see $STATE/hyprland.log -- falling back to shell mode" >&2
            grep -m3 -E "failed|ERR|what\(\)" "$STATE/hyprland.log" >&2
            kill "$hypr_pid" 2>/dev/null; hypr_pid=""; mode=shell
        fi
    fi

    {
        printf 'MODE=%q\nWAYLAND_DISPLAY=%q\nSWAY_DISPLAY=%q\nSWAY_PID=%q\nHYPR_PID=%q\n' \
            "$mode" "$display" "$sway_display" "$sway_pid" "$hypr_pid"
        printf 'HYPRLAND_INSTANCE_SIGNATURE=%q\nDBUS_SESSION_BUS_ADDRESS=%q\n' "$signature" "$DBUS_SESSION_BUS_ADDRESS"
        printf 'export WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS\n'
    } > "$STATE/env"
    load_state

    hold_keyboard "$display"

    # Under Hyprland the configuration's autostart starts the shell
    # (hypr/autostart.lua, startup.sh --launch, three seconds in). Started a
    # second time it would draw every surface twice, so it is started here
    # only where nothing else will.
    if [[ "$mode" == full ]] && wait_for 20 pgrep -x quickshell; then
        :
    else
        QT_QPA_PLATFORM=wayland setsid quickshell -p "$SHELL_QML" > "$STATE/quickshell.out" 2>&1 < /dev/null &
    fi
    wait_for 30 quickshell -p "$SHELL_QML" ipc call shell list || {
        echo "the shell did not answer over IPC in 30 s; see sandbox-session logs" >&2; return 1; }
    # Awake, as the bar's stay-awake switch keeps it: the shell locks after
    # its idle time as on the machine, and its lock screen wants a password
    # a sandbox has no keyboard to type, so every capture after it was the
    # lock screen (seen ten minutes into a session).
    # `quickshell -p ~/.config/quickshell/Shell.qml ipc call idle enable`
    # brings the idle cycle back, for a run that is about it.
    keep_awake \
        && echo "  kept awake: the lock screen wants a password no one here can type (ipc call idle enable undoes it)"
    echo "up, in $mode mode, on $WAYLAND_DISPLAY at $SIZE"
    [[ "$mode" == shell ]] && echo "  no render node: the shell runs on sway without Hyprland -- workspaces are empty and hyprctl has nothing to talk to"
    return 0
}

# PipeWire, WirePlumber and pipewire-pulse, then the devices, in that order:
# a module loaded before WirePlumber has linked the graph is a device nobody
# routes to. Each is said if it fails; the shell runs without sound rather
# than not at all.
start_audio() {
    [[ "${SANDBOX_AUDIO:-1}" == 0 ]] && { echo "  SANDBOX_AUDIO=0: no sound server, so no surface has a device to draw"; return 0; }
    local p
    for p in pipewire wireplumber pipewire-pulse pactl; do
        command -v "$p" >/dev/null || { echo "  no $p in the image: no sound server, so no surface has a device to draw"; return 0; }
    done
    setsid pipewire > "$STATE/pipewire.log" 2>&1 < /dev/null &
    echo $! > "$STATE/pipewire.pid"
    wait_for 10 test -S "$RUN/pipewire-0" || { echo "  pipewire did not start; see $STATE/pipewire.log"; return 0; }
    setsid wireplumber > "$STATE/wireplumber.log" 2>&1 < /dev/null &
    echo $! > "$STATE/wireplumber.pid"
    setsid pipewire-pulse > "$STATE/pipewire-pulse.log" 2>&1 < /dev/null &
    echo $! > "$STATE/pipewire-pulse.pid"
    wait_for 15 pactl info || { echo "  pipewire-pulse did not answer; see $STATE/pipewire-pulse.log"; return 0; }
    pactl load-module module-null-sink sink_name=sandbox_speakers sink_properties=device.description=Speakers >/dev/null
    pactl load-module module-null-sink sink_name=sandbox_headphones sink_properties=device.description=Headphones >/dev/null
    pactl load-module module-null-sink sink_name=sandbox_mic media.class=Audio/Source/Virtual \
        sink_properties=device.description=Microphone >/dev/null
    pactl set-default-sink sandbox_speakers
    pactl set-default-source sandbox_mic
}

# A socket a dead sway left, beside a lock nobody holds. libwayland names a
# compositor's socket by the first wayland-N whose lock it can take, and
# unlinks a stale socket of that name as it binds; so a sway started after
# one that was killed came up on the dead one's name, which `before` already
# held, and new_socket never saw it: "sway did not start" over a sway that
# had (the sandbox, after a container restart). A lock someone
# holds is a live compositor's, and is left.
clear_stale_sockets() {
    local lock
    for lock in "$RUN"/wayland-*.lock; do
        [[ -e "$lock" ]] || continue
        flock -n "$lock" true 2>/dev/null && rm -f "${lock%.lock}" "$lock"
    done
    return 0
}

# The two helper directories the shell is started with (the header says
# why): every helper a link to the real one, and the stand-ins over those a
# box has nothing behind. Made again at every `up`, so a helper an install
# added since is in it.
standin_bins() {
    local bin="$STATE/bin" pkg="$STATE/pkgbin" f
    rm -rf "$bin" "$pkg" "$STATE/path"
    mkdir -p "$bin" "$pkg" "$STATE/net" "$STATE/path"
    # hyprctl, which the Monitors page runs by name from PATH, not through
    # QS_BIN_DIR: a directory of its own, first on the shell's PATH.
    ln -sfn "$ASSETS/standins/hyprctl" "$STATE/path/hyprctl"
    for f in "$LOCAL_BIN"/*; do [[ -e "$f" ]] && ln -s "$f" "$bin/${f##*/}"; done
    for f in "$PKG_BIN"/jayos-*; do [[ -e "$f" ]] && ln -s "$f" "$pkg/${f##*/}"; done
    ln -sfn "$ASSETS/standins/jayos-wifi-scan" "$bin/jayos-wifi-scan"
    ln -sfn "$ASSETS/standins/jayos-eth-status" "$bin/jayos-eth-status"
    ln -sfn "$ASSETS/standins/jayos-controllers" "$bin/jayos-controllers"
    ln -sfn "$ASSETS/standins/jayos-game-freeze" "$bin/jayos-game-freeze"
    ln -sfn "$ASSETS/standins/jayos-steam-library" "$bin/jayos-steam-library"
    ln -sfn "$ASSETS/standins/jayos-steam-downloads" "$bin/jayos-steam-downloads"
    ln -sfn "$ASSETS/standins/jayos-cpu" "$bin/jayos-cpu"
    ln -sfn "$ASSETS/standins/jayos-bluetooth" "$pkg/jayos-bluetooth"
}

standin_env() {
    if [[ "${SANDBOX_STANDINS:-1}" == 0 ]]; then
        echo "  SANDBOX_STANDINS=0: the network helpers are the real ones, which find nothing here"
        return 0
    fi
    [[ -d "$ASSETS/standins" ]] || { echo "  no $ASSETS/standins: the sandbox's files are not in the box, so no stand-ins"; return 0; }
    standin_bins
    export QS_BIN_DIR="$STATE/bin" QS_PKG_BIN_DIR="$STATE/pkgbin" SANDBOX_NET="$STATE/net" \
        SANDBOX_REAL_BIN="$LOCAL_BIN" SANDBOX_REAL_PKG_BIN="$PKG_BIN" PATH="$STATE/path:$PATH"
    # The pad's event node, where `pad input on` made one, held open for
    # writing while the session is up: a FIFO with no writer reads as end of
    # file at once, and the daemon read it so in a loop, a whole core for as
    # long as it ran (`probe`: 371 ticks in five seconds, and 1
    # with a writer held).
    if [[ -p "$STATE/input/dev/input/event70" ]]; then
        export QS_INPUT_ROOT="$STATE/input"
        pad_hold_open
        echo "  the pad daemon reads $QS_INPUT_ROOT (pad input off takes it away)"
        pad_record_daemon
    fi
}

# The pad daemon started with tools/lib/ff-record.c preloaded, where `pad
# input on` built it: a script in its place under QS_BIN_DIR, which the
# shell starts it from, so the daemon alone carries the recorder and nothing
# else the session runs does. Each effect it uploads, plays and erases on the
# stand-in's node is written to $STATE/input/ff.log, which `pad pulses` reads.
pad_record_daemon() {
    local so="$STATE/input/ff-record.so" real="$LOCAL_BIN/jayos-osk-controller" at="$STATE/bin/jayos-osk-controller"
    [[ -r "$so" && -x "$real" ]] || return 0
    rm -f "$at"
    printf '#!/bin/bash\nexport LD_PRELOAD=%q FF_RECORD_LOG=%q\nexec %q "$@"\n' "$so" "$STATE/input/ff.log" "$real" > "$at"
    chmod +x "$at"
    echo "  the pad daemon's pulses on it are written down (pad pulses)"
}

network() { # network [wifi|wired|bluetooth <state> | real]
    load_state || { echo "not up" >&2; return 2; }
    local what="${1:-}" state="${2:-}" k
    [[ -d "$STATE/pkgbin" ]] \
        || { echo "this session started without the stand-ins (SANDBOX_STANDINS=0, or an older sandbox-session): restart it" >&2; return 2; }
    case "$what" in
        "")
            for k in wifi wired bluetooth; do
                printf '%s: %s\n' "$k" "$(cat "$STATE/net/$k.state" 2>/dev/null || echo "the real helper")"
            done
            return 0 ;;
        real)
            rm -f "$STATE/net"/*.json "$STATE/net"/*.state
            echo "the real helpers answer again"
            return 0 ;;
        wifi|wired|bluetooth) ;;
        *) echo "usage: sandbox-session network [wifi|wired|bluetooth <state> | real]" >&2; return 1 ;;
    esac
    local src="$ASSETS/network/$what-$state.json"
    if [[ ! "$state" =~ ^[a-z]+$ || ! -r "$src" ]]; then
        local have; have=$(cd "$ASSETS/network" 2>/dev/null && ls "$what"-*.json 2>/dev/null | sed -E "s/^$what-//; s/\.json$//" | paste -sd' ')
        echo "no $what state '$state'; there are: ${have:-none}" >&2
        return 1
    fi
    # Written whole, then moved, so a poll never reads half a state.
    cp "$src" "$STATE/net/.$what.json" && mv -f "$STATE/net/.$what.json" "$STATE/net/$what.json"
    echo "$state" > "$STATE/net/$what.state"
    echo "$what: $state (read at the helper's next run; the popup reads it as it opens)"
}

# A pad, stood in for, and the posture: what the bar's console pills, the
# lock's pad hints and the touch bar are drawn from. `pad <state>` hands the
# stand-in a snapshot from sandbox/pads/ (the header says how it is
# reached); `posture tablet|laptop` writes the word hypr/tablet-mode.sh writes
# from the Surface's tablet-mode switch, which a container has none of, and
# `posture real` takes it away. Each `real` puts the machine's own back.
pad() { # pad [<state> | real | input on|off | press <button>... | hold <button> <ms> | pulses [clear]]
    case "${1:-}" in
        input) shift; pad_input "$@"; return ;;
        press|hold) pad_press "$@"; return ;;
        pulses) shift; pad_pulses "$@"; return ;;
    esac
    load_state || { echo "not up" >&2; return 2; }
    [[ -d "$STATE/pkgbin" ]] \
        || { echo "this session started without the stand-ins (SANDBOX_STANDINS=0, or an older sandbox-session): restart it" >&2; return 2; }
    local want="${1:-}" src
    case "$want" in
        "") printf 'pad: %s\n' "$(cat "$STATE/net/pad.state" 2>/dev/null || echo "the real helper")"; return 0 ;;
        real) rm -f "$STATE/net/pad.json" "$STATE/net/pad.state"; echo "the real pad helper answers again"; return 0 ;;
    esac
    src="$ASSETS/pads/$want.json"
    if [[ ! "$want" =~ ^[a-z]+$ || ! -r "$src" ]]; then
        local have; have=$(cd "$ASSETS/pads" 2>/dev/null && ls -- *.json 2>/dev/null | sed 's/\.json$//' | paste -sd' ')
        echo "no pad state '$want'; there are: ${have:-none}" >&2
        return 1
    fi
    cp "$src" "$STATE/net/.pad.json" && mv -f "$STATE/net/.pad.json" "$STATE/net/pad.json"
    echo "$want" > "$STATE/net/pad.state"
    echo "pad: $want (the bar's watcher writes it within two seconds)"
}

# A pad's buttons pressed, as the kernel would hand them to the shell's pad
# daemon. A container has no /dev/input, so jayos-osk-controller found no pad
# and every pad case was driven by writing its events file instead, which
# leaves the daemon out. `pad input on` makes a DualSense's event node under
# $STATE/input -- its sysfs capabilities, ids and name, and a FIFO for its
# device -- which the daemon reads through QS_INPUT_ROOT from the next
# restart; `pad press` then writes evdev frames into it, each with its report.
# It is a DualSense's, product and rumble too, so the keyboard's pulses are
# played on it: a FIFO takes no ioctl, so the daemon is started with
# tools/lib/ff-record.c preloaded, which answers for the node and writes each
# effect down (`pad pulses`). Not uinput, which the kernel the box runs on was
# built without; the recorder's header says what that leaves unrun.
pad_input() { # pad_input on|off
    local INPUT_ROOT="$STATE/input" PAD_NODE="$STATE/input/dev/input/event70"
    case "${1:-}" in
        on)
            local dev="$INPUT_ROOT/sys/devices/pci0000:00/usb1/1-2/input/in-event70"
            pad_let_go; rm -rf "$INPUT_ROOT"
            mkdir -p "$INPUT_ROOT/dev/input" "$dev/capabilities" "$dev/id" "$INPUT_ROOT/sys/class/input/event70" || return 2
            # BTN_SOUTH to BTN_THUMBR, which is what the daemon reads a pad by;
            # and a DualSense's product and FF_RUMBLE, which is what it plays
            # the keyboard's pulses for.
            printf '%s\n' "7fff000000000000 0 0 0 0" > "$dev/capabilities/key"
            printf '%s\n' "10000 0" > "$dev/capabilities/ff"
            printf '%s\n' 054c > "$dev/id/vendor"
            printf '%s\n' 0ce6 > "$dev/id/product"
            printf 'pad event70\n' > "$dev/name"
            ln -s "$dev" "$INPUT_ROOT/sys/class/input/event70/device"
            mkfifo "$PAD_NODE"
            echo "pad input: a DualSense's node at $PAD_NODE; the daemon reads it from the next restart"
            pad_recorder ;;
        off) pad_let_go; rm -rf "$INPUT_ROOT"; echo "pad input: none; the daemon reads / again from the next restart" ;;
        *) echo "usage: sandbox-session pad input on|off" >&2; return 1 ;;
    esac
}

pad_recorder() { # tools/lib/ff-record.c built beside the node, or why not
    local so="$STATE/input/ff-record.so"
    if [[ ! -r "$FF_RECORD_SRC" ]]; then
        echo "pad input: no pulses written down: no $FF_RECORD_SRC (the tree is not mounted)"
    elif ! command -v cc >/dev/null; then
        echo "pad input: no pulses written down: no cc to build the recorder"
    elif ! cc -shared -fPIC -U_FORTIFY_SOURCE -o "$so" "$FF_RECORD_SRC" -ldl 2>/dev/null; then
        echo "pad input: no pulses written down: the recorder did not build"
    else
        echo "pad input: each pulse the daemon plays on it is written down once the shell restarts (pad pulses)"
    fi
}

# What the daemon asked of the stand-in's force feedback since the restart,
# as the recorder wrote it: each effect uploaded, played and erased. `clear`
# empties it, so a run reads its own.
pad_pulses() { # pad_pulses [clear]
    local log="$STATE/input/ff.log"
    [[ -r "$STATE/input/ff-record.so" ]] || { echo "no pulses written down: run pad input on, then restart" >&2; return 2; }
    case "${1:-}" in
        clear) : > "$log"; echo "pad pulses: cleared"; return 0 ;;
        "") ;;
        *) echo "usage: sandbox-session pad pulses [clear]" >&2; return 1 ;;
    esac
    if [[ -s "$log" ]]; then cat "$log"; else echo "pad pulses: none asked for since the restart"; fi
}

pad_hold_open() { # the node held open read-write by a process of its own, recorded to be stopped
    local node="$STATE/input/dev/input/event70" pidf="$STATE/input/holder.pid"
    [[ -r "$pidf" ]] && kill -0 "$(cat "$pidf")" 2>/dev/null && return 0
    setsid bash -c 'exec 3<>"$1"; exec sleep infinity' _ "$node" </dev/null >/dev/null 2>&1 &
    echo $! > "$pidf"
}

pad_let_go() { # the holder stopped, and gone before this returns
    local pidf="$STATE/input/holder.pid" pid i
    if [[ -r "$pidf" ]]; then
        pid=$(cat "$pidf")
        kill "$pid" 2>/dev/null
        # Gone or a zombie: an init that does not reap leaves the second.
        for (( i = 0; i < 20; i++ )); do
            [[ "$(awk '{ print $3 }' "/proc/$pid/stat" 2>/dev/null)" =~ ^[^Z]$ ]] || break; sleep 0.05
        done
    fi
    rm -f "$pidf"
}

pad_code() { # pad_code <button>: its evdev type, code and pressed value
    case "$1" in
        south|a|cross) echo "1 304 1" ;; east|b|circle) echo "1 305 1" ;;
        north|y|triangle) echo "1 307 1" ;; west|x|square) echo "1 308 1" ;;
        l1|lb) echo "1 310 1" ;; r1|rb) echo "1 311 1" ;;
        select|back|share) echo "1 314 1" ;; start|menu|options) echo "1 315 1" ;;
        guide|home|ps) echo "1 316 1" ;;
        left) echo "3 16 -1" ;; right) echo "3 16 1" ;; up) echo "3 17 -1" ;; down) echo "3 17 1" ;;
        *) return 1 ;;
    esac
}

pad_frame() { # pad_frame <type> <code> <value>: one input_event, 24 bytes, then a SYN_REPORT
    python3 -I -c 'import struct, sys; t, c, v = map(int, sys.argv[1:4]); z = bytes(16); sys.stdout.buffer.write(z + struct.pack("<HHi", t, c, v) + z + struct.pack("<HHi", 0, 0, 0))' "$@"
}

pad_press() { # pad_press press <button>... | hold <button> <ms>
    local how="$1" PAD_NODE="$STATE/input/dev/input/event70"; shift
    [[ -p "$PAD_NODE" ]] || { echo "no pad node: run pad input on, then restart" >&2; return 2; }
    local b t c v ms=80
    if [[ "$how" == hold ]]; then
        [[ $# -eq 2 && "$2" =~ ^[0-9]+$ ]] || { echo "usage: sandbox-session pad hold <button> <ms>" >&2; return 1; }
        ms="$2"; set -- "$1"
    fi
    (( $# )) || { echo "usage: sandbox-session pad press <button>..." >&2; return 1; }
    for b in "$@"; do pad_code "$b" >/dev/null || { echo "no button '$b': south east north west l1 r1 select start guide left right up down" >&2; return 1; }; done
    exec 7<>"$PAD_NODE" || return 2
    for b in "$@"; do
        read -r t c v <<< "$(pad_code "$b")"
        pad_frame "$t" "$c" "$v" >&7
        sleep "$(awk -v m="$ms" 'BEGIN { printf "%.3f", m / 1000 }')"
        pad_frame "$t" "$c" 0 >&7
        sleep 0.12
    done
    exec 7>&-
    echo "pad: $how $* into $PAD_NODE"
}

# ── what a check is driven with ───────────────────────────────────────────────

# suites [--summary] <name>...: each tools/test-<name>.sh in turn, its exit
# status and the line its tally ends on, its whole output kept under
# $STATE/suites. 0 when every one passed, 2 when none failed and one could
# not run, 1 otherwise -- the suites' own three statuses, which a list of
# them keeps.
#
# --summary is for a long list read at a glance. A suite that could not run
# prints no tally, and one that stopped part of the way prints none either,
# so each line is the last that says what the suite found -- its tally, a
# failure, a skip or why it could not run -- or its last line where none
# does; and the list ends on one line that counts them, naming each that
# failed and each that could not run, with the same status.
suites() {
    local summary=0
    if [[ "${1:-}" == --summary ]]; then
        summary=1
        shift
    fi
    (( $# )) || { echo "usage: sandbox-session suites [--summary] <name>..." >&2; return 1; }
    local s rc worst=0 log="${STATE}/suites" text found passed=0 failed=() unrun=()
    mkdir -p "$log"
    for s in "$@"; do
        if [[ ! "$s" =~ ^[a-z0-9-]+$ || ! -r "$SRC/tools/test-$s.sh" ]]; then
            printf '%-22s no suite tools/test-%s.sh\n' "$s" "$s"; worst=1; failed+=("$s"); continue
        fi
        ( cd "$SRC" && timeout 1800 bash "tools/test-$s.sh" ) </dev/null > "$log/$s.log" 2>&1; rc=$?
        text=$(sed 's/\x1b\[[0-9;]*m//g' "$log/$s.log")
        if (( summary )); then
            found=$(grep -aE '[0-9]+ (passed|failed)|not exercised|could not run|^ *(skip|fail|FAIL) ' <<< "$text" | tail -1)
            [[ -n "$found" ]] || found=$(grep -av '^[[:space:]]*$' <<< "$text" | tail -1)
        else
            found=$(grep -aE '[0-9]+ passed' <<< "$text" | tail -1)
        fi
        printf '%-22s %-4s %s\n' "$s" "$rc" "$(sed 's/^ *//' <<< "$found")"
        if (( rc == 2 )); then
            (( worst == 0 )) && worst=2
            unrun+=("$s")
        elif (( rc != 0 )); then
            worst=1
            failed+=("$s")
        else
            passed=$((passed + 1))
        fi
    done
    if (( summary )); then
        printf '%d suite%s: %d passed, %d failed%s, %d could not run%s; logs in %s\n' "$#" "$( (( $# == 1 )) || echo s)" \
            "$passed" "${#failed[@]}" "${failed[*]:+ (${failed[*]})}" "${#unrun[@]}" "${unrun[*]:+ (${unrun[*]})}" "$log"
    else
        echo "logs in $log"
    fi
    return $worst
}

# mutate <suite> <mutations.json>: the suite over a copy of the tree, first as
# it is -- a mutation run over a suite that already fails says nothing, which
# a run learned when a stand-in that did not compile made every
# mutant "caught" -- then once for each mutation, restored after each. The
# file is a list of {"name", "file", "old", "new"}; "old" must occur in
# "file" exactly once. Says caught, missed or not applied for each; 0 when
# every one was caught, 1 when one was missed or not applied, 2 when the
# baseline failed. The copy is this run's own and goes when it ends: one
# fixed directory, emptied at each start, was emptied under a run already
# in it by a second run into the same box, and both then reported tar's and
# rm's errors over a tree half gone.
mutate() {
    local suite="${1:-}" list="${2:-}"
    [[ $# -eq 2 && "$suite" =~ ^[a-z0-9-]+$ && -r "$SRC/tools/test-$suite.sh" && -r "$list" ]] \
        || { echo "usage: sandbox-session mutate <suite> <mutations.json>" >&2; return 1; }
    local copy rc
    copy=$(mktemp -d "${TMPDIR:-/tmp}/sandbox-mutate.XXXXXX") || return 2
    mutate_over "$suite" "$list" "$copy"; rc=$?
    rm -rf "$copy"
    return "$rc"
}

mutate_over() { # mutate_over <suite> <mutations.json> <copy>
    local suite=$1 list=$2 copy=$3
    # The tree whole, its history with it, but the two build directories
    # shared: a cold rust/target is the slowest thing in the loop.
    tar -C "$SRC" --exclude=./rust/target --exclude=./ts/node_modules -cf - . | tar -C "$copy" -xf - || return 2
    ln -sfn "$SRC/rust/target" "$copy/rust/target"; ln -sfn "$SRC/ts/node_modules" "$copy/ts/node_modules"
    local rc
    ( cd "$copy" && timeout 1800 bash "tools/test-$suite.sh" ) </dev/null > "$copy/.baseline.log" 2>&1; rc=$?
    if (( rc != 0 )); then
        echo "the suite does not pass over the tree as it is (exit $rc): no mutation run over it would say anything"
        sed 's/\x1b\[[0-9;]*m//g' "$copy/.baseline.log" | grep -aE '^ *(fail|FAIL)' -A2 | head -12
        return 2
    fi
    echo "baseline: $(sed 's/\x1b\[[0-9;]*m//g' "$copy/.baseline.log" | grep -aE '[0-9]+ passed' | tail -1 | sed 's/^ *//')"
    python3 -I - "$copy" "$suite" "$list" <<'PYEND'
import json, os, shutil, subprocess, sys
copy, suite, path = sys.argv[1:4]
worst = 0
for m in json.load(open(path)):
    f = os.path.join(copy, m["file"])
    text = open(f).read()
    n = text.count(m["old"])
    if n != 1:
        print(f"{m['name']:28} not applied ({n} matches)"); worst = 1; continue
    shutil.copy2(f, f + ".mutate-orig")
    open(f, "w").write(text.replace(m["old"], m["new"]))
    try:
        rc = subprocess.run(["timeout", "1800", "bash", f"tools/test-{suite}.sh"], cwd=copy,
                            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode
    finally:
        os.replace(f + ".mutate-orig", f)
    print(f"{m['name']:28} {'caught' if rc != 0 else 'MISSED'} (exit {rc})", flush=True)
    worst = worst or (rc == 0)
sys.exit(1 if worst else 0)
PYEND
}

# probe [seconds]: what the idle shell starts and spends over the window --
# the processes seen started, sampled every 50 ms from /proc and counted by
# command with long numbers folded, and the CPU ticks quickshell and the pad
# daemon spent. How the first performance round found the idle
# shell's largest spawns.
probe() {
    local secs="${1:-60}" qs dm q0 d0 p c
    [[ "$secs" =~ ^[0-9]+$ ]] || { echo "usage: sandbox-session probe [seconds]" >&2; return 1; }
    load_state || { echo "not up" >&2; return 2; }
    qs=$(pgrep -f 'quickshell -p .*Shell.qml' | head -1); dm=$(pgrep -f 'bin/jayos-osk-controller' | head -1)
    [[ -n "$qs" ]] || { echo "no shell running" >&2; return 2; }
    cpu() { awk '{ print $14 + $15 }' "/proc/$1/stat" 2>/dev/null || echo 0; }
    q0=$(cpu "$qs"); d0=$(cpu "${dm:-0}")
    # New is what the first pass did not see, not a pid above /proc/loadavg's
    # last: that is the host kernel's count, and a container's pids are its
    # own namespace's, so that comparison found nothing new here.
    # The snapshot by pid alone: reading each command line costs a fork, and
    # a first pass that read the 1,800 already running outlasted a short
    # window, so nothing was ever new.
    declare -A seen before
    for p in /proc/[0-9]*; do before[${p#/proc/}]=1; done
    local end=$(( $(date +%s) + secs ))
    while (( $(date +%s) < end )); do
        for p in /proc/[0-9]*; do
            p=${p#/proc/}; [[ -n "${before[$p]:-}${seen[$p]:-}" ]] && continue
            # Braced, so a process gone before it is read says nothing: a
            # redirection that fails is reported before a 2> after it applies.
            c=$({ tr '\0' ' ' < "/proc/$p/cmdline"; } 2>/dev/null | cut -c1-110); seen[$p]="${c:-?}"
        done
        sleep 0.05
    done
    echo "over ${secs}s: ${#seen[@]} processes started"
    echo "quickshell spent $(( $(cpu "$qs") - q0 )) ticks; the pad daemon $(( $(cpu "${dm:-0}") - d0 ))"
    for p in "${!seen[@]}"; do echo "${seen[$p]}"; done \
        | grep -vE '^(tr|cut|sleep 0\.05) ' | sed -E 's/[0-9]{3,}/N/g' | sort | uniq -c | sort -rn | head -40
}

# startup: the shell stopped and started again as `up` starts it in shell
# mode, with the render loop's log on, and the time from its exec to
# "Configuration Loaded", to its first frame and to the first frame that took
# any time to draw said. Quickshell's --log-times stamps each line to the
# millisecond. The log stays on for `renders`, until the next up or restart.
# A script the later performance rounds kept outside the tree.
startup() {
    load_state || { echo "not up" >&2; return 2; }
    [[ "$MODE" == shell ]] \
        || { echo "full mode: Hyprland's autostart starts the shell, so this measures shell mode only" >&2; return 2; }
    local qs backdrop_was
    # Every Quickshell is stopped, the backdrop's among them, and it is
    # started again once the shell has been timed.
    backdrop_was=$(backdrop_now)
    for qs in $(pgrep -x quickshell); do kill "$qs" 2>/dev/null; done
    wait_until_gone() { local n; for n in $(seq 50); do pgrep -x quickshell >/dev/null || return 0; sleep 0.1; done; return 1; }
    wait_until_gone || { echo "the shell did not stop" >&2; return 1; }
    # The pad daemon the shell starts, stopped with it, so the start counts
    # its own.
    pkill -f 'bin/jayos-osk-controller' 2>/dev/null
    sleep 1
    standin_env > /dev/null
    local log="$STATE/quickshell.out" t0
    # Emptied before the clock starts and appended to, as backdrop's log:
    # the last shell's lines carry stamps of their own, and read first they
    # would time this start from the one before it.
    : > "$log"
    t0=$(date +%s%3N)
    QT_QPA_PLATFORM=wayland QT_LOGGING_RULES="qt.scenegraph.time.renderloop.debug=true" \
        setsid quickshell --no-color --log-times -p "$SHELL_QML" >> "$log" 2>&1 < /dev/null &
    : > "$STATE/render-log"
    local n
    for n in $(seq 600); do
        grep -q 'Configuration Loaded' "$log" 2>/dev/null && grep -q 'frame rendered in' "$log" 2>/dev/null && break
        sleep 0.05
    done
    sleep 2
    quickshell -p "$SHELL_QML" ipc call idle disable >/dev/null 2>&1
    at() { # at <pattern>: the milliseconds the log's first line matching it was stamped
        local l; l=$(grep -m1 -E "$1" "$log" | cut -c1-23)
        [[ -n "$l" ]] && date -d "$l" +%s%3N 2>/dev/null
    }
    local cfg first ink
    cfg=$(at 'Configuration Loaded'); first=$(at 'frame rendered in')
    ink=$(at 'frame rendered in [1-9][0-9]*ms')
    [[ -n "$cfg" && -n "$first" ]] || { echo "the shell's log has no configuration or no frame in 30 s: $log says why" >&2; return 1; }
    local inked=never
    [[ -n "$ink" ]] && inked="$(( ink - t0 )) ms"
    echo "configuration loaded $(( cfg - t0 )) ms, first frame $(( first - t0 )) ms, first frame with ink $inked after exec"
    [[ -z "$backdrop_was" ]] || backdrop "$backdrop_was" >/dev/null || echo "  the backdrop over $backdrop_was did not start again" >&2
}

# renders [seconds]: the frames each of the shell's windows drew over the
# window, and the milliseconds they took between them, from the render
# loop's log `startup` turned on. What a surface at rest costs is how many
# frames it draws when nothing changes.
renders() {
    local secs="${1:-60}" log="$STATE/quickshell.out"
    [[ "$secs" =~ ^[0-9]+$ ]] || { echo "usage: sandbox-session renders [seconds]" >&2; return 1; }
    [[ -f "$STATE/render-log" && -r "$log" ]] \
        || { echo "the render loop's log is off: sandbox-session startup turns it on" >&2; return 2; }
    local n0; n0=$(wc -l < "$log")
    sleep "$secs"
    local win; win=$(tail -n +"$((n0 + 1))" "$log" | grep 'frame rendered in')
    echo "frames over ${secs}s: $(grep -c . <<< "$win")"
    grep -oE '\[window 0x[0-9a-f]+\]' <<< "$win" | sort | uniq -c | sort -rn
    echo "render ms summed: $(grep -oE 'frame rendered in [0-9]+ms' <<< "$win" | grep -oE '[0-9]+' | awk '{ s += $1 } END { print s + 0 }')"
}

posture() { # posture tablet|laptop|real
    load_state || { echo "not up" >&2; return 2; }
    local file="$RUN/quickshell/tablet-mode"
    case "${1:-}" in
        tablet) mkdir -p "${file%/*}" && echo on > "$file" ;;
        laptop) mkdir -p "${file%/*}" && echo off > "$file" ;;
        real) rm -f "$file" ;;
        "") printf 'posture: %s\n' "$(cat "$file" 2>/dev/null || echo "none written")"; return 0 ;;
        *) echo "usage: sandbox-session posture tablet|laptop|real" >&2; return 1 ;;
    esac
    echo "posture: ${1} (the bar reads it at once, or within three seconds)"
}

# Progress on the island, stood in for: the three kinds the island stacks
# (IslandJobs.ts) -- Steam's download, the launcher's installs, and a file
# going over Bluetooth. `progress <state>` takes a state from
# sandbox/progress/: its `steam` for jayos-steam-downloads' stand-in, which
# the shell runs as its watcher; its `installs` written where the launcher's
# runner writes its lines, each `at` a day ahead, since a running line the
# runner has not written for 45 seconds is one the shell drops
# (LazyInstall.ts, STALE_SECONDS) and no runner beats here; and its
# `transfers` for the Bluetooth stand-in, drawn where a Bluetooth state is
# chosen (`network bluetooth one`). The watcher the shell started is ended,
# so that its restart, three seconds on, is the stand-in's with the state.
# `progress off` takes all three away.
progress() { # progress [<state> | off]
    load_state || { echo "not up" >&2; return 2; }
    [[ -d "$STATE/bin" ]] \
        || { echo "this session started without the stand-ins (SANDBOX_STANDINS=0, or an older sandbox-session): restart it" >&2; return 2; }
    local want="${1:-}" src lazy="$RUN/quickshell/lazy-install"
    case "$want" in
        "") printf 'progress: %s\n' "$(cat "$STATE/net/progress.state" 2>/dev/null || echo "none stood in")"; return 0 ;;
        off)
            rm -f "$STATE/net/steam.json" "$STATE/net/bluetooth-transfers.json" "$STATE/net/progress.state"
            [[ -f "$lazy/state.json" ]] && printf '{}\n' > "$lazy/state.json"
            pkill -f 'jayos-steam-downloads --watch' 2>/dev/null
            echo "no progress stood in: each row goes as its source clears"; return 0 ;;
    esac
    src="$ASSETS/progress/$want.json"
    if [[ ! "$want" =~ ^[a-z]+$ || ! -r "$src" ]]; then
        local have; have=$(cd "$ASSETS/progress" 2>/dev/null && ls -- *.json 2>/dev/null | sed 's/\.json$//' | paste -sd' ')
        echo "no progress state '$want'; there are: ${have:-none}" >&2
        return 1
    fi
    mkdir -p "$STATE/net" "$lazy"
    chmod 700 "$lazy"
    python3 -I - "$src" "$STATE/net" "$lazy/state.json" <<'PYEND' || { echo "could not write the progress state" >&2; return 1; }
import json, os, sys, time
src, net, lazy = sys.argv[1:4]
state = json.load(open(src))
ahead = int(time.time()) + 86400

def put(path, value):
    # Beside and renamed over: a reader of half a file reads nothing.
    with open(path + ".tmp", "w") as f:
        json.dump(value, f)
    os.replace(path + ".tmp", path)

def drop(path):
    if os.path.exists(path):
        os.remove(path)

if state.get("steam"):
    put(f"{net}/steam.json", state["steam"])
else:
    drop(f"{net}/steam.json")
# In the file's order, the first waiting longest, as the runner's own lines are.
put(lazy, {k: dict(v, at=ahead + i) for i, (k, v) in enumerate(state.get("installs", {}).items())})
if state.get("transfers"):
    put(f"{net}/bluetooth-transfers.json", state["transfers"])
else:
    drop(f"{net}/bluetooth-transfers.json")
PYEND
    echo "$want" > "$STATE/net/progress.state"
    pkill -f 'jayos-steam-downloads --watch' 2>/dev/null
    if [[ -r "$STATE/net/bluetooth-transfers.json" && ! -r "$STATE/net/bluetooth.json" ]]; then
        echo "  note: no Bluetooth state is chosen, so its transfer is not drawn: sandbox.sh network bluetooth one"
    fi
    echo "progress: $want (on the island within a few seconds, while the launcher is shut)"
}

# A game suspended, stood in for: what Quick Resume's island pill, the quick
# launch's tile and the screen's card are drawn from. `game <state>` hands
# jayos-game-freeze's stand-in a state from sandbox/games/: its games
# with `since` made from each one's `ago`, so the time waited reads as the
# state says, and a cover drawn for each game the state colours, where
# jayos-steam-library's stand-in names it. Then the service is asked to read
# again, since it reads the helper at start and only while a game is frozen.
# `game real` takes the state away. The screen itself is drawn only over a
# game on Hyprland's focused workspace, which shell mode has none of; `scene
# quickresume` draws its card.
game() { # game [<state> | real]
    load_state || { echo "not up" >&2; return 2; }
    [[ -d "$STATE/pkgbin" ]] \
        || { echo "this session started without the stand-ins (SANDBOX_STANDINS=0, or an older sandbox-session): restart it" >&2; return 2; }
    local want="${1:-}" src
    case "$want" in
        "") printf 'game: %s\n' "$(cat "$STATE/net/game.state" 2>/dev/null || echo "the real helper")"; return 0 ;;
        real)
            rm -rf "$STATE/net/game.json" "$STATE/net/game.state" "$STATE/net/covers"
            quickshell -p "$SHELL_QML" ipc call quickresume refresh >/dev/null 2>&1
            echo "the real freeze and library helpers answer again"; return 0 ;;
    esac
    src="$ASSETS/games/$want.json"
    if [[ ! "$want" =~ ^[a-z]+$ || ! -r "$src" ]]; then
        local have; have=$(cd "$ASSETS/games" 2>/dev/null && ls -- *.json 2>/dev/null | sed 's/\.json$//' | paste -sd' ')
        echo "no game state '$want'; there are: ${have:-none}" >&2
        return 1
    fi
    mkdir -p "$STATE/net/covers"
    python3 -I - "$src" "$STATE/net/covers" "$STATE/net/.game.json" <<'PYEND' || { echo "could not make the game state" >&2; return 1; }
import json, struct, sys, time, zlib
src, covers, out = sys.argv[1:4]
state = json.load(open(src))
now = int(time.time())

def png(path, w, h, top, bottom):
    # A cover as Steam's library_600x900 is: portrait, a gradient between the
    # state's two colours with a band across it, so one game's art is told
    # from another's at a glance.
    a = [int(top[i:i + 2], 16) for i in (1, 3, 5)]
    b = [int(bottom[i:i + 2], 16) for i in (1, 3, 5)]
    rows = []
    for y in range(h):
        t = y / (h - 1)
        c = bytes(round(a[k] + (b[k] - a[k]) * t) for k in range(3))
        band = 0.55 < t < 0.62
        rows.append(b"\x00" + (bytes(255 - v // 3 for v in c) if band else c) * w)
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) \
        + chunk(b"IDAT", zlib.compress(b"".join(rows), 6)) + chunk(b"IEND", b"")
    open(path, "wb").write(data)

games = []
for g in state["games"]:
    g = dict(g)
    g["since"] = now - int(g.pop("ago", 0))
    games.append(g)
library = []
for entry in state.get("library", []):
    art = ""
    if entry.get("cover"):
        art = f"{covers}/{entry['appid']}.png"
        png(art, 300, 450, *entry["cover"])
    library.append({"appid": entry["appid"], "name": entry["name"], "art": art})
json.dump({"games": games, "library": library}, open(out, "w"))
PYEND
    mv -f "$STATE/net/.game.json" "$STATE/net/game.json"
    echo "$want" > "$STATE/net/game.state"
    quickshell -p "$SHELL_QML" ipc call quickresume refresh >/dev/null 2>&1 \
        || echo "  the shell did not take the refresh: its next look reads it" >&2
    echo "game: $want ($(jq -r '[.games[] | select(.state == "frozen")] | length' "$STATE/net/game.json") suspended)"
}

cpu() { # cpu [<state> | real]
    load_state || { echo "not up" >&2; return 2; }
    [[ -d "$STATE/pkgbin" ]] \
        || { echo "this session started without the stand-ins (SANDBOX_STANDINS=0, or an older sandbox-session): restart it" >&2; return 2; }
    local want="${1:-}" src
    case "$want" in
        "") printf 'cpu: %s\n' "$(cat "$STATE/net/cpu.state" 2>/dev/null || echo "the real helper")"; return 0 ;;
        real) rm -rf "$STATE/net/cpu-root" "$STATE/net/cpu.state"; echo "the real CPU helper answers again"; return 0 ;;
    esac
    src="$ASSETS/cpu/$want.json"
    if [[ ! "$want" =~ ^[a-z]+$ || ! -r "$src" ]]; then
        local have; have=$(cd "$ASSETS/cpu" 2>/dev/null && ls -- *.json 2>/dev/null | sed 's/\.json$//' | paste -sd' ')
        echo "no cpu state '$want'; there are: ${have:-none}" >&2
        return 1
    fi
    rm -rf "$STATE/net/.cpu-root"
    # The tree jayos-cpu reads under QS_CPU_ROOT: /proc/cpuinfo, a cpufreq
    # policy per logical CPU, the boost or turbo file, the pstate driver's
    # mode, a hybrid part's cpu_core and cpu_atom lists, the temperature
    # sensors, sched_ext's state and the services' unit files.
    python3 -I - "$src" "$STATE/net/.cpu-root" <<'PYEND' || { echo "could not make the cpu state" >&2; return 1; }
import json, os, sys
st = json.load(open(sys.argv[1])); root = sys.argv[2]
def put(path, value):
    p = os.path.join(root, path.lstrip("/")); os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w") as f: f.write(str(value) + "\n")
put("/proc/cpuinfo", f"processor\t: 0\nvendor_id\t: {st['vendor']}\nmodel name\t: {st['model']}")
for i in range(st["policies"]):
    b = f"/sys/devices/system/cpu/cpufreq/policy{i}/"
    put(b + "scaling_driver", st["driver"]); put(b + "scaling_governor", st["governor"])
    put(b + "scaling_available_governors", " ".join(st["governors"]))
    put(b + "energy_performance_preference", st["epp"])
    put(b + "energy_performance_available_preferences", " ".join(st["epps"]))
    put(b + "scaling_cur_freq", int(st["freqs"][i % len(st["freqs"])] * 1000))
boost = st.get("boost") or {}
if boost.get("kind") == "cpufreq": put("/sys/devices/system/cpu/cpufreq/boost", boost["value"])
if boost.get("kind") == "intel_pstate": put("/sys/devices/system/cpu/intel_pstate/no_turbo", boost["value"])
if st.get("driverMode"):
    put("/sys/devices/system/cpu/" + ("amd_pstate" if st["vendor"] == "AuthenticAMD" else "intel_pstate") + "/status", st["driverMode"])
for kind, cpus in (st.get("coreTypes") or {}).items(): put(f"/sys/devices/{kind}/cpus", cpus)
for j, hm in enumerate(st.get("hwmon", [])):
    put(f"/sys/class/hwmon/hwmon{j}/name", hm["name"])
    for t, (label, celsius) in enumerate(hm["temps"], 1):
        put(f"/sys/class/hwmon/hwmon{j}/temp{t}_label", label)
        put(f"/sys/class/hwmon/hwmon{j}/temp{t}_input", int(celsius * 1000))
put("/sys/kernel/sched_ext/state", st.get("scx", "disabled"))
for unit in st.get("units", []): put(f"/usr/lib/systemd/system/{unit}", "[Unit]")
# Which of them run: a box has no systemd to ask, and jayos-cpu says "not
# known" of every unit there, which is true and draws one state of three. A
# state that names what runs gets a systemctl that answers is-active from
# that list, as systemd prints it, and refuses every other verb; the
# stand-in puts it first on PATH.
if "running" in st:
    running = " ".join(st["running"])
    put("/.bin/systemctl", "#!/bin/sh\n"
        "[ \"$1\" = is-active ] || { echo \"the sandbox's CPU state answers is-active only\" >&2; exit 1; }\n"
        "shift; q=; [ \"$1\" = --quiet ] && { q=1; shift; }\n"
        f"case \" {running} \" in *\" $1 \"*) s=active ;; *) s=inactive ;; esac\n"
        "[ -n \"$q\" ] || echo \"$s\"; [ \"$s\" = active ]")
    os.chmod(os.path.join(root, ".bin/systemctl"), 0o755)
PYEND
    rm -rf "$STATE/net/cpu-root" && mv "$STATE/net/.cpu-root" "$STATE/net/cpu-root"
    echo "$want" > "$STATE/net/cpu.state"
    echo "cpu: $want ($(jq -r '.model' "$src")), read at the page's next look"
}

# The displays the Monitors page arranges: sandbox/monitors/ holds
# `hyprctl monitors -j` as Hyprland answers it, and the stand-in hyprctl first
# on the shell's PATH (sandbox/standins/hyprctl) answers it from the
# state chosen, and records what an Apply sends in net/hyprctl.log. `real`
# takes the state away, and hyprctl is the real one again.
monitors() { # monitors [<state> | real]
    load_state || { echo "not up" >&2; return 2; }
    [[ -d "$STATE/path" ]] \
        || { echo "this session started without the stand-ins (SANDBOX_STANDINS=0, or an older sandbox-session): restart it" >&2; return 2; }
    local want="${1:-}" src
    case "$want" in
        "") printf 'monitors: %s\n' "$(cat "$STATE/net/monitors.state" 2>/dev/null || echo "the real hyprctl")"; return 0 ;;
        real) rm -f "$STATE/net/monitors.json" "$STATE/net/monitors.state" "$STATE/net/hyprctl.log"
              echo "the real hyprctl answers again"; return 0 ;;
    esac
    src="$ASSETS/monitors/$want.json"
    if [[ ! "$want" =~ ^[a-z]+$ || ! -r "$src" ]]; then
        local have; have=$(cd "$ASSETS/monitors" 2>/dev/null && ls -- *.json 2>/dev/null | sed 's/\.json$//' | paste -sd' ')
        echo "no monitors state '$want'; there are: ${have:-none}" >&2
        return 1
    fi
    cp "$src" "$STATE/net/.monitors.json" && mv "$STATE/net/.monitors.json" "$STATE/net/monitors.json"
    rm -f "$STATE/net/hyprctl.log"
    echo "$want" > "$STATE/net/monitors.state"
    echo "monitors: $want ($(jq -r 'map(.name) | join(", ")' "$src")), read at the page's next look"
}

# A surface Hyprland would put up, drawn without it: sandbox/scenes/
# holds a file that lays out what the surface draws, using the shell's own
# components. `scene quickresume [focus=N] [armed] [pad=FAMILY] [out=FILE]`
# draws Quick Resume's screen over a drawn frozen frame, for the chosen game
# state's most lately suspended game (`game <state>`), or for a stand-in
# game where none is chosen. The installed shell is copied and the scene put
# beside its Shell.qml, so it reaches every type and singleton the shell's
# root does, and run as a second Quickshell until it is captured; its QML
# errors are printed. Nothing installed is written.
scene() { # scene quickresume [focus=N] [armed] [pad=FAMILY] [out=FILE]
    load_state || { echo "not up" >&2; return 2; }
    local which="${1:-}"; shift || true
    case "$which" in
        quickresume) ;;
        *) echo "usage: sandbox-session scene quickresume [focus=0-3] [armed] [pad=xbox|playstation|nintendo|generic] [out=FILE]" >&2; return 1 ;;
    esac
    local focus=0 armed=0 padf="" out="$STATE/scene-$which.png" arg
    for arg in "$@"; do
        case "$arg" in
            focus=[0-3]) focus="${arg#focus=}" ;;
            armed) armed=1 ;;
            pad=xbox|pad=playstation|pad=nintendo|pad=generic) padf="${arg#pad=}" ;;
            out=*) out="${arg#out=}" ;;
            *) echo "scene: '$arg' is not focus=0-3, armed, pad=xbox|playstation|nintendo|generic or out=FILE" >&2; return 1 ;;
        esac
    done
    local game='{"scope":"game-620.scope","name":"Portal 2","art":"","since":0,"addresses":[],"workspace":1}'
    if [[ -r "$STATE/net/game.json" ]]; then
        game=$(jq -c '(.library | map({(.appid): .}) | add // {}) as $lib
            | [.games[] | select(.state == "frozen")] | sort_by(.since) | last
            | if . == null then null else
              {scope, appid, name: ($lib[.appid].name // "A game"), art: ($lib[.appid].art // ""),
               since, addresses: [], workspace: 1} end' "$STATE/net/game.json")
        [[ "$game" != null ]] || { echo "the game state holds no suspended game" >&2; return 1; }
    else
        game=$(jq -c --argjson now "$(date +%s)" '.since = $now - 754' <<< "$game")
    fi
    local tree="$STATE/scene-qs" frame="$STATE/scene-frame.png"
    rm -rf "$tree"
    cp -a "$(dirname "$SHELL_QML")" "$tree" || { echo "could not copy the installed shell" >&2; return 1; }
    cp "$ASSETS/scenes/QuickResumeScene.qml" "$tree/SandboxScene.qml" || return 1
    [[ -s "$frame" ]] || python3 -I - "$frame" <<'PYEND' || return 1
import struct, sys, zlib
# A frozen frame: sky, a low sun, two ridges and a floor, as a game's
# paused world would sit under the shade; enough in it that the shade and
# the card's glass are judged over something rather than flat black.
w, h = 960, 540
rows = []
for y in range(h):
    row = bytearray()
    for x in range(w):
        t = y / h
        r, g, b = int(40 + 120 * t), int(70 + 90 * t), int(140 + 60 * t)
        if (x - 700) ** 2 + (y - 300) ** 2 < 60 ** 2:
            r, g, b = 250, 200, 120
        if y > 330 + 60 * __import__("math").sin(x / 90):
            r, g, b = 45, 60, 70
        if y > 400 + 30 * __import__("math").sin(x / 40 + 1):
            r, g, b = 30, 90, 50
        if y > 470:
            r, g, b = 90, 70, 50
        row += bytes((r, g, b))
    rows.append(b"\x00" + bytes(row))
def chunk(t, d):
    return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                              + chunk(b"IDAT", zlib.compress(b"".join(rows), 6)) + chunk(b"IEND", b""))
PYEND
    # Emptied before the start and appended to, as backdrop's log, so the
    # wait reads this scene's lines and never the last one's.
    : > "$STATE/scene.out"
    SCENE_GAME="$game" SCENE_FRAME="$frame" SCENE_FOCUS="$focus" SCENE_ARMED="$armed" SCENE_PAD="$padf" \
        QT_QPA_PLATFORM=wayland setsid quickshell -p "$tree/SandboxScene.qml" >> "$STATE/scene.out" 2>&1 < /dev/null &
    local pid=$!
    if ! wait_for 20 grep -q "Configuration Loaded" "$STATE/scene.out"; then
        kill "$pid" 2>/dev/null; echo "the scene did not load; $STATE/scene.out:" >&2; tail -n 20 "$STATE/scene.out" >&2; return 1
    fi
    sleep 1.5
    grim -t png "$out"; local rc=$?
    kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
    grep -E '\.qml:[0-9]+|ReferenceError|TypeError' "$STATE/scene.out" | sed 's/^/  qml: /'
    (( rc == 0 )) && echo "$out"
    return $rc
}

# An output under a name a surface looks for: the volume popup's headset
# card is drawn where an output's description is a WH-1000XM5
# (ts/src/volume/SonyQuick.ts, xm5Output), so `audio add WH-1000XM5` shows
# its setup offer with no headset, and `audio drop WH-1000XM5` takes it away.
# A null sink, as the three above are; its name is made from the description
# so the second verb finds what the first made.
audio_sink_name() { local n; n=$(tr -c 'A-Za-z0-9\n' '_' <<< "$1" | tr 'A-Z' 'a-z'); echo "sandbox_${n}"; }

audio() {
    load_state || { echo "not up" >&2; return 2; }
    pactl info >/dev/null 2>&1 || { echo "no sound server answers (SANDBOX_AUDIO=0, or it did not start: see $STATE/pipewire*.log)"; return 1; }
    local verb="${1:-}" what="${2:-}" sink
    case "$verb" in
        add|drop)
            [[ -n "$what" ]] || { echo "usage: sandbox-session audio $verb <description>" >&2; return 1; }
            sink=$(audio_sink_name "$what")
            if [[ "$verb" == add ]]; then
                # A here-string, not a pipe: under pipefail grep -q's early
                # exit can leave pactl's status the pipeline's.
                grep -qx -- "$sink" <<< "$(pactl list sinks short | awk '{ print $2 }')" && { echo "$what is there already, as $sink"; return 0; }
                pactl load-module module-null-sink "sink_name=$sink" "sink_properties=device.description=\"$what\"" >/dev/null \
                    || { echo "pactl refused the output $what" >&2; return 1; }
                echo "added the output $what, as $sink"
            else
                local ids; ids=$(pactl list modules short | awk -F'\t' -v s="sink_name=$sink" '$2 == "module-null-sink" { n = split($3, a, " "); for (i = 1; i <= n; i++) if (a[i] == s) print $1 }')
                [[ -n "$ids" ]] || { echo "no output $what to drop" >&2; return 1; }
                local id; for id in $ids; do pactl unload-module "$id"; done
                echo "dropped the output $what"
            fi
            return 0 ;;
        play|stop)
            [[ "$what" =~ ^[A-Za-z0-9][A-Za-z0-9\ ._-]*$ ]] \
                || { echo "usage: sandbox-session audio $verb <application>, letters, digits, spaces, dots, dashes" >&2; return 1; }
            stream "$verb" "$what"
            return ;;
        "") ;;
        *) echo "usage: sandbox-session audio [add|drop <description> | play|stop <application>]" >&2; return 1 ;;
    esac
    echo "outputs:"; pactl list sinks short | awk '{ print "  " $2 }'
    echo "inputs:";  pactl list sources short | awk '!/\.monitor/ { print "  " $2 }'
    echo "streams:"; stream_levels | sed 's/^/  /'
    printf 'default output: %s\ndefault input: %s\n' "$(pactl get-default-sink)" "$(pactl get-default-source)"
}

# A stream under an application's name, for the surfaces that list what
# plays -- the island's mixer, the volume popup's Streams tab -- which drew
# "Nothing else is playing" in a session where nothing could. Silence from
# /dev/zero into the default output, its application.name and icon the
# application's, so it is drawn as that application would be; the pid is
# kept, so `stop` ends that one stream and no other.
stream() { # stream play|stop <application>
    local verb="$1" app="$2" file
    file="$STATE/streams/$(tr -c 'A-Za-z0-9\n' '_' <<< "$app").pid"
    mkdir -p "$STATE/streams"
    if [[ "$verb" == stop ]]; then
        [[ -r "$file" ]] || { echo "no stream $app to stop" >&2; return 1; }
        kill "$(cat "$file")" 2>/dev/null
        rm -f "$file"
        echo "stopped the stream $app"
        return 0
    fi
    # Playing only where the server lists it: a stream whose server went
    # (a restart) can live on unheard, and was said to be playing.
    if [[ -r "$file" ]] && kill -0 "$(cat "$file")" 2>/dev/null; then
        if grep -qF -- "$app: " <<< "$(stream_levels)"; then
            echo "$app is playing already"; return 0
        fi
        kill "$(cat "$file")" 2>/dev/null
    fi
    command -v paplay >/dev/null || { echo "no paplay in the image: no stream to play" >&2; return 2; }
    setsid paplay --raw --format=s16le --rate=44100 --channels=2 \
        "--property=application.name=$app" \
        "--property=application.icon_name=$(tr 'A-Z ' 'a-z-' <<< "$app")" \
        "--property=media.name=$app" < /dev/zero > /dev/null 2>&1 &
    echo $! > "$file"
    echo "playing a stream as $app"
}

# Each stream's application, level and mute, from pactl's own listing: what
# a drag on a mixer's slider is checked against.
stream_levels() {
    pactl list sink-inputs 2>/dev/null | awk '
        /^Sink Input #/ { if (name != "") print name ": " vol (mute ? ", muted" : ""); name = ""; vol = ""; mute = 0 }
        /^[[:space:]]*Mute: yes/ { mute = 1 }
        /^[[:space:]]*Volume:/ && vol == "" { for (i = 1; i <= NF; i++) if ($i ~ /%$/) { vol = $i; break } }
        /application\.name = / { sub(/.*application\.name = "/, ""); sub(/"$/, ""); name = $0 }
        END { if (name != "") print name ": " vol (mute ? ", muted" : "") }'
}

down() {
    load_state || { echo "not up"; return 0; }
    pkill -x quickshell 2>/dev/null
    # The backdrop's Quickshell went with the line above, and its state goes too.
    rm -f "$STATE/backdrop/pid" "$STATE/backdrop/image"
    local p
    # The session's streams go with its sound server.
    for p in "$STATE"/streams/*.pid; do [[ -r "$p" ]] && kill "$(cat "$p")" 2>/dev/null; rm -f "$p"; done
    for p in pipewire-pulse wireplumber pipewire; do
        [[ -r "$STATE/$p.pid" ]] && kill "$(cat "$STATE/$p.pid")" 2>/dev/null
        rm -f "$STATE/$p.pid"
    done
    # The held keyboard's loop and its wtype, as one process group (setsid).
    [[ -r "$STATE/keyboard.pid" ]] && kill -- "-$(cat "$STATE/keyboard.pid")" 2>/dev/null
    rm -f "$STATE/keyboard.pid"
    pad_let_go
    [[ -n "${HYPR_PID:-}" ]] && kill "$HYPR_PID" 2>/dev/null
    kill "${SWAY_PID:-0}" 2>/dev/null
    [[ -r "$STATE/dbus.pid" ]] && kill "$(cat "$STATE/dbus.pid")" 2>/dev/null
    rm -f "$STATE/env" "$STATE/render-log"
    echo "down"
}

status() {
    load_state || { echo "not up"; return 1; }
    echo "mode: $MODE"
    echo "display: $WAYLAND_DISPLAY"
    printf 'sway: %s\n' "$(kill -0 "$SWAY_PID" 2>/dev/null && echo running || echo stopped)"
    [[ "$MODE" == full ]] && printf 'Hyprland: %s\n' "$(kill -0 "$HYPR_PID" 2>/dev/null && echo running || echo stopped)"
    printf 'shell: %s\n' "$(pgrep -x quickshell >/dev/null && echo running || echo stopped)"
    printf 'sound: %s\n' "$(pactl info >/dev/null 2>&1 && echo "running, default output $(pactl get-default-sink)" || echo "none")"
    printf 'backdrop: %s\n' "$(backdrop_now | grep . || echo none)"
}

# Whether a PPM holds anything: a capture of a missing or unpainted output is
# one colour all over, and that is the failure a screenshot harness exists to
# catch, so it is judged by content and not by grim's exit status. Anything
# is at least 0.2% of the pixels in another colour than the commonest, and at
# least eight colours in all: the bar alone, over a black output, is about 3%
# and several hundred.
ppm_has_content() { # ppm_has_content <file.ppm>
    python3 -I - "$1" <<'PYEND'
import sys
from collections import Counter
data = open(sys.argv[1], "rb").read()
fields, pos = [], 0
while len(fields) < 4:
    while data[pos:pos + 1].isspace():
        pos += 1
    if data[pos:pos + 1] == b"#":
        pos = data.index(b"\n", pos) + 1
        continue
    end = pos
    while not data[end:end + 1].isspace():
        end += 1
    fields.append(data[pos:end]); pos = end
pos += 1
if fields[0] != b"P6" or int(fields[3]) != 255:
    print("not an 8-bit P6 PPM"); sys.exit(2)
w, h = int(fields[1]), int(fields[2])
pixels = data[pos:pos + w * h * 3]
counts = Counter(pixels[i:i + 3] for i in range(0, len(pixels), 3))
common = counts.most_common(1)[0][1]
other = (w * h - common) / (w * h)
print(f"{w}x{h}, {len(counts)} colours, {other:.2%} off the commonest")
sys.exit(0 if other >= 0.002 and len(counts) >= 8 else 1)
PYEND
}

shot() { # shot <file.png>
    load_state || { echo "not up" >&2; return 2; }
    local out="${1:-$STATE/shot.png}"
    grim -t png "$out" || return 2
    grim -t ppm "$STATE/shot.ppm" || return 2
    local verdict; verdict=$(ppm_has_content "$STATE/shot.ppm"); local rc=$?
    rm -f "$STATE/shot.ppm"
    echo "$out: $verdict"
    [[ "$MODE" == shell ]] && echo "  shell mode: drawn without Hyprland"
    # A capture over an image always holds something, so the verdict says
    # nothing of the shell there.
    [[ -n "$(backdrop_now)" ]] && echo "  over $(backdrop_now): the verdict counts the backdrop's pixels too"
    return $rc
}

# ── a backdrop under the shell ──────────────────────────────────────────────
#
# An image on the background layer of every output, drawn by a Quickshell of
# its own from sandbox/scenes/Backdrop.qml, which the session copies
# into its state as scene does its scene. The screen under the shell is black
# here otherwise -- sway has no swaybg, and the shell's wallpaper is awww's,
# which the image lacks -- and glass over black shows nothing of itself: the
# UI audit started such a Quickshell by hand to draw every surface
# over a photograph. It lasts until `backdrop off` or `down`, and `restart`
# and `startup` start it again, since both stop every Quickshell.
#
# `photo` is the photograph the tree ships as its default wallpaper, under
# CC0 (share/wallpapers/PROVENANCE.md), from the mounted tree.
photo() { echo "${SANDBOX_PHOTO:-$SRC/share/wallpapers/sunset-by-the-pier.jpg}"; }

backdrop_now() { cat "$STATE/backdrop/image" 2>/dev/null; }

backdrop_stop() {
    local pid n
    pid=$(cat "$STATE/backdrop/pid" 2>/dev/null)
    if [[ "$pid" =~ ^[0-9]+$ ]] && kill "$pid" 2>/dev/null; then
        for n in $(seq 50); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
    fi
    rm -f "$STATE/backdrop/pid" "$STATE/backdrop/image"
}

backdrop() { # backdrop [<image> | photo | off]
    load_state || { echo "not up" >&2; return 2; }
    local want="${1:-}" image dir="$STATE/backdrop" pid
    if [[ -z "$want" ]]; then
        if [[ -n "$(backdrop_now)" ]]; then echo "the shell is drawn over $(backdrop_now)"
        else echo "no backdrop: the shell is drawn over black"; fi
        return 0
    fi
    backdrop_stop
    if [[ "$want" == off ]]; then echo "no backdrop: the shell is drawn over black"; return 0; fi
    image="$want"
    [[ "$want" == photo ]] && image=$(photo)
    [[ -f "$image" && -r "$image" ]] || { echo "no image at $image" >&2; return 1; }
    mkdir -p "$dir" && cp "$ASSETS/scenes/Backdrop.qml" "$dir/Backdrop.qml" || return 1
    # The log is emptied here, before the start, and the start appends to
    # it. A `>` in the launch empties it only once the forked child gets as
    # far as its redirection, and a busy machine lets the wait below read
    # the last backdrop's "Configuration Loaded" first: a backdrop whose QML
    # failed was then kept, and the sandbox suite's case for one failed
    # under a full run. The scene and the start-up timing wait the same way.
    : > "$dir/out"
    BACKDROP_IMAGE="$image" QT_QPA_PLATFORM=wayland \
        setsid quickshell -p "$dir/Backdrop.qml" >> "$dir/out" 2>&1 < /dev/null &
    pid=$!
    echo "$pid" > "$dir/pid"
    if ! wait_for 20 grep -q 'Configuration Loaded' "$dir/out"; then
        backdrop_stop; echo "the backdrop did not load, and $dir/out says why:" >&2; tail -n 20 "$dir/out" >&2; return 1
    fi
    # A frame drawn with the image in it, before anything is captured over it.
    sleep "${SANDBOX_BACKDROP_WAIT:-1}"
    local errors; errors=$(qml_errors < "$dir/out")
    if [[ -n "$errors" ]] || ! kill -0 "$pid" 2>/dev/null; then
        backdrop_stop; echo "the backdrop failed over $image:" >&2; head -5 <<< "${errors:-it exited}" >&2; return 1
    fi
    printf '%s\n' "$want" > "$dir/image"
    echo "the shell is drawn over $image, until backdrop off"
}

# over <image> <verb> [args...]: one capture over an image, and the backdrop
# that was there before it, or none, put back after.
over() {
    local image="$1" before rc
    shift
    before=$(backdrop_now)
    backdrop "$image" > /dev/null || return 2
    "$@"; rc=$?
    if [[ -n "$before" ]]; then backdrop "$before" > /dev/null; else backdrop off > /dev/null; fi
    return $rc
}

# The verbs that take --over first: shot, pages and surfaces.
maybe_over() { # maybe_over <verb> [--over <image>] [args...]
    local verb="$1"
    shift
    if [[ "${1:-}" == --over ]]; then
        [[ -n "${2:-}" ]] || { echo "usage: sandbox-session $verb --over <image> | photo ..." >&2; return 1; }
        over "$2" "$verb" "${@:3}"
    else
        "$verb" "$@"
    fi
}

open_surface() { # open_surface <id> [arg]
    load_state || { echo "not up" >&2; return 2; }
    bash "$QS_MANAGER" open "$1" "${2:-}"
}

# The control room's page ids, in its sidebar's order: each `{ id: "..."`
# entry in SettingsPanel.qml's groups, which is what openPage() matches.
page_ids() {
    awk '/^    readonly property var groups: \[/ { on = 1 } on && /^    \]/ { exit } on' "$SETTINGS_QML" \
        | grep -oE '^ +\{ id: "[a-z0-9-]+"' | sed -E 's/.*"([^"]+)"/\1/'
}

# A QML error in the shell's log: what a page that failed to load, or a
# binding that threw, leaves -- in a .qml file with its location, or in one of
# the generated .js libraries, which only the error's name marks. Quickshell's
# own lines about absent services (no PipeWire, no DBus) and a FileView's
# missing file match none of these. An image the server sent and Qt could not
# decode is one, and Quickshell logs it in two forms, `file.qml:1424:41:` the
# first time and `@file.qml[1424:41]:` after, the second of which no pattern
# here matched: the decoder's own words find both (the movie browser's WebP
# posters with no qt6-imageformats).
qml_errors() { # qml_errors < log
    sed 's/\x1b\[[0-9;]*m//g' \
        | grep -E 'qrc:|file://.*\.qml:[0-9]+|\.qml:[0-9]+:[0-9]+: |is not a type|is not installed|TypeError|ReferenceError|Cannot assign|Failed to load|Unsupported image format' \
        || true
}

# The shell's whole log: Quickshell's own, which holds the instance's output
# however it was started -- by this script in shell mode, by the
# configuration's autostart under Hyprland -- and the output this script
# kept where that cannot be read.
shell_log() {
    quickshell --no-color log -p "$SHELL_QML" --tail 1000000 2>/dev/null \
        || cat "$STATE/quickshell.out" 2>/dev/null
}

pages() { # pages <dir>
    load_state || { echo "not up" >&2; return 2; }
    local dir="${1:-$STATE/pages}" id n=0 failed=0
    mkdir -p "$dir"
    while read -r id; do
        n=$((n + 1))
        local before; before=$(shell_log | wc -l)
        # `open settings <page>` writes the page qs_manager.sh's settings
        # panel reads as it is shown, and with the panel already open its
        # FileView reads it again, so each page is reached the way the top
        # bar's buttons reach one. `toggle` would close the panel every
        # second page.
        open_surface settings "$id" >/dev/null
        sleep "${SANDBOX_PAGE_WAIT:-2}"
        grim -t png "$dir/$(printf '%02d' "$n")-$id.png"
        local errors; errors=$(shell_log | tail -n +"$((before + 1))" | qml_errors)
        if [[ -n "$errors" ]]; then
            failed=$((failed + 1)); echo "  fail $id"; head -3 <<< "$errors" | sed 's/^/         /'
        else
            echo "  ok   $id"
        fi
    done < <(page_ids)
    echo "$n pages, $failed with QML errors, drawn into $dir"
    (( n > 0 )) || return 2
    (( failed == 0 ))
}

# The surfaces the shell opens, as its own IPC lists them (`shell list`, a
# JSON array of {id, desc, ...}), in its order.
surface_ids() { # surface_ids < the shell's list
    jq -r '.[].id' 2>/dev/null
}

# Every surface opened in turn, drawn, and the log read for a QML error, as
# pages does for the control room's pages: a popup the window registry loads
# by URL is compiled only when it opens, so a type it cannot find is said
# nowhere until then. The volume popup failed so ("QuickTile is not a
# type") while every harness passed, and only opening it here showed it.
surfaces() { # surfaces <dir>
    load_state || { echo "not up" >&2; return 2; }
    local dir="${1:-$STATE/surfaces}" id n=0 failed=0 list
    list=$(quickshell -p "$SHELL_QML" ipc call shell list 2>/dev/null) || { echo "the shell did not list its surfaces" >&2; return 2; }
    mkdir -p "$dir"
    while read -r id; do
        n=$((n + 1))
        local before; before=$(shell_log | wc -l)
        open_surface "$id" >/dev/null
        sleep "${SANDBOX_PAGE_WAIT:-2}"
        grim -t png "$dir/$(printf '%02d' "$n")-$id.png"
        local errors; errors=$(shell_log | tail -n +"$((before + 1))" | qml_errors)
        bash "$QS_MANAGER" close >/dev/null 2>&1
        sleep 0.5
        if [[ -n "$errors" ]]; then
            failed=$((failed + 1)); echo "  fail $id"; head -3 <<< "$errors" | sed 's/^/         /'
        else
            echo "  ok   $id"
        fi
    done < <(surface_ids <<< "$list")
    echo "$n surfaces, $failed with QML errors, drawn into $dir"
    (( n > 0 )) || return 2
    (( failed == 0 ))
}

# A pad's walk through a widget (sandbox/padwalk.py, whose header says
# what it reports): its moves, selects and backs appended to the shell's event
# file, as jayos-osk-controller writes them, and the focus read after each
# step through `shell padFocus`. A capture shows where a ring is, and nothing
# of a step that left the focus nowhere, so a walk by hand missed exactly the
# faults a pad is stopped by. `walk <id> [arg]` walks one widget, `walk
# settings <page>` one control room page, and `walk all [dir]` every surface
# the shell lists and every page, each one's report kept in dir as JSON.
# SANDBOX_WALK_WAIT is the pause after a step, SANDBOX_WALK_BUDGET the seconds
# one widget may take.
walk() { # walk <id> [arg] | all [dir]
    load_state || { echo "not up" >&2; return 2; }
    [[ -r "$ASSETS/padwalk.py" ]] || { echo "no $ASSETS/padwalk.py" >&2; return 2; }
    [[ -n "${1:-}" ]] || { echo "usage: sandbox-session walk <id> [arg] | all [dir]" >&2; return 1; }
    if [[ "$1" == all ]]; then
        walk_all "${2:-$STATE/walk}"
        return
    fi
    mkdir -p "$STATE/walk"
    # walk <id> [arg] [--leave NAME | --only NAME]...
    local id="$1" arg=""
    shift
    if [[ -n "${1:-}" && "$1" != --* ]]; then
        arg="$1"
        shift
    fi
    walk_one "$id" "$arg" "$STATE/walk/$id${arg:+-$arg}.json" "$@"
}

walk_one() { # walk_one <id> <arg> <json file, or ""> [padwalk.py option]...
    local osk="$RUN/quickshell/osk" settings="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/settings.json" rc
    mkdir -p "$osk" && touch "$osk/events" || return 2
    # The settings as they were, put back after: South is pressed on every
    # control, and what it changed was still changed for the next widget's
    # walk. The control room's sidebar folded by one page's walk was the
    # layout every page after it was walked in.
    [[ -f "$settings" ]] && cp -p "$settings" "$STATE/walk-settings.json"
    local args=(--read "quickshell -p $(printf %q "$SHELL_QML") ipc call shell padFocus"
        --open "bash $(printf %q "$QS_MANAGER") open" --close "bash $(printf %q "$QS_MANAGER") close"
        --events "$osk/events" --surface "$osk/surface"
        --wait "${SANDBOX_WALK_WAIT:-0.15}" --budget "${SANDBOX_WALK_BUDGET:-900}")
    [[ -n "$3" ]] && args+=(--json "$3")
    python3 -I "$ASSETS/padwalk.py" "${args[@]}" "${@:4}" "$1" ${2:+"$2"}; rc=$?
    if [[ -f "$STATE/walk-settings.json" ]] && ! cmp -s "$STATE/walk-settings.json" "$settings"; then
        cp "$STATE/walk-settings.json" "$settings" && sleep 1
    fi
    return "$rc"
}

# Every surface the shell lists but the control room, which is walked a page
# at a time after them, and its sidebar once on its own: the same rows beside
# every page, walked fifty times over, were most of the time a walk of the
# control room took. 0 where none had a fault, 1 where one did, 2 where none
# could be walked.
walk_all() { # walk_all <dir>
    local dir="$1" list id rc n=0 walked=0 faulted=0 first
    list=$(quickshell -p "$SHELL_QML" ipc call shell list 2>/dev/null) || { echo "the shell did not list its surfaces" >&2; return 2; }
    mkdir -p "$dir"
    while read -r id; do
        [[ "$id" == settings ]] && continue
        n=$((n + 1)); walk_one "$id" "" "$dir/$id.json"; rc=$?
        (( rc == 2 )) || walked=$((walked + 1)); (( rc == 1 )) && faulted=$((faulted + 1))
    done < <(surface_ids <<< "$list")
    first=$(page_ids | head -1)
    n=$((n + 1)); walk_one settings "$first" "$dir/settings-sidebar.json" --only sidebar; rc=$?
    (( rc == 2 )) || walked=$((walked + 1)); (( rc == 1 )) && faulted=$((faulted + 1))
    while read -r id; do
        n=$((n + 1)); walk_one settings "$id" "$dir/settings-$id.json" --leave sidebar; rc=$?
        (( rc == 2 )) || walked=$((walked + 1)); (( rc == 1 )) && faulted=$((faulted + 1))
    done < <(page_ids)
    echo "$walked of $n walked, $faulted with faults; reports in $dir"
    (( walked > 0 )) || return 2
    (( faulted == 0 ))
}

# A pointer, which sway's headless backend has none of: its seat offers no
# pointer, so no surface could be scrolled, clicked or held, and a control
# below a page's fold or a key's pressed state could not be drawn. pointer.c
# is a client of the wlroots virtual pointer protocol, built here from the
# sandbox's own files the first time it is asked for, and again when the source is
# newer, so no image carries it and no rebuild is needed for a change.
pointer() { # pointer click|hold|scroll|move X Y [arg], drag X Y X2 Y2 MS, or hover X Y MS [X2 Y2 MS2]...
    load_state || { echo "not up" >&2; return 2; }
    local src="$POINTER_SRC" bin="$STATE/sandbox-pointer"
    [[ -r "$src" ]] || { echo "no $src: the sandbox's files are not in the box" >&2; return 2; }
    if [[ ! -x "$bin" || "$src" -nt "$bin" ]]; then
        command -v gcc >/dev/null && pkg-config --exists wayland-client 2>/dev/null \
            || { echo "no gcc or libwayland headers in the image to build the pointer with" >&2; return 2; }
        # shellcheck disable=SC2046 # pkg-config's flags are words
        gcc -O2 -Wall -o "$bin" "$src" $(pkg-config --cflags --libs wayland-client) \
            || { echo "the pointer did not build" >&2; return 2; }
    fi
    "$bin" "$@"
}

# The output resized in place, so the shell is drawn at a monitor's shape
# without a restart: the desktop's G9 in picture-by-picture is two 2560x1440
# halves, or a 3360x1440 21:9 and a 1760x1440 11:9 (16:9, 11:9 and 21:9 are
# supported). sway's headless
# output takes any resolution, and the shell follows the screen it is on.
size() { # size WIDTHxHEIGHT
    load_state || { echo "not up" >&2; return 2; }
    [[ "${1:-}" =~ ^[0-9]{3,5}x[0-9]{3,5}$ ]] || { echo "usage: sandbox-session size WIDTHxHEIGHT, e.g. 3360x1440" >&2; return 1; }
    local sock; sock=$(ls "$RUN"/sway-ipc.*."${SWAY_PID:-none}".sock 2>/dev/null | head -1)
    [[ -n "$sock" ]] || { echo "no sway to resize (its socket for pid ${SWAY_PID:-none} is not in $RUN)" >&2; return 2; }
    SWAYSOCK="$sock" swaymsg output HEADLESS-1 resolution "$1" >/dev/null || { echo "sway refused $1" >&2; return 1; }
    [[ "$MODE" == full ]] && echo "  full mode: Hyprland's output is its window in sway, which this resizes; not run here"
    echo "the output is $1"
}

# Down and up again, at the size the output has now rather than SIZE's: a
# changed QML file is read only by a shell started after it (Quickshell
# reloads on its own only where it watches, and a layer surface it rebuilt
# under a live session kept the old component -- the network popup's),
# and a restart that fell back to 1920x1080 lost the shape a
# `size` had set.
restart() {
    local size="" backdrop_was
    # down stops every Quickshell, the backdrop's among them.
    backdrop_was=$(backdrop_now)
    if load_state && kill -0 "${SWAY_PID:-0}" 2>/dev/null; then
        local sock; sock=$(ls "$RUN"/sway-ipc.*."$SWAY_PID".sock 2>/dev/null | head -1)
        [[ -n "$sock" ]] && size=$(SWAYSOCK="$sock" swaymsg -r -t get_outputs 2>/dev/null | python3 -I -c '
import json, sys
o = [x for x in json.load(sys.stdin) if x.get("current_mode")]
print("%dx%d" % (o[0]["current_mode"]["width"], o[0]["current_mode"]["height"]) if o else "")' 2>/dev/null)
    fi
    down >/dev/null
    [[ "$size" =~ ^[0-9]+x[0-9]+$ ]] && SIZE="$size"
    up || return
    [[ -z "$backdrop_was" ]] || backdrop "$backdrop_was"
}

# The idle cycle off, as the bar's stay-awake switch turns it off, and read
# back on: the idle service keeps the switch in two files and reads them
# again as the shell starts or reloads, by a process that answers after
# "Configuration Loaded". A `disable` sent before that read lands is undone
# by it (seen in the box: the switch said off a second after `up` turned it
# on, and after a deploy's reload), so the call is made until the status
# says awake twice, a second apart. 1 where it never did.
keep_awake() {
    local try status
    for try in 1 2 3 4 5 6 7 8 9 10; do
        quickshell -p "$SHELL_QML" ipc call idle disable >/dev/null 2>&1
        sleep 1
        status=$(quickshell -p "$SHELL_QML" ipc call idle status 2>/dev/null)
        [[ "$status" == *'"stayAwake":true'* ]] || continue
        sleep 1
        status=$(quickshell -p "$SHELL_QML" ipc call idle status 2>/dev/null)
        [[ "$status" == *'"stayAwake":true'* ]] && return 0
    done
    echo "  the shell's idle cycle would not stay off after $try tries" >&2
    return 1
}

# Files of the tree's shell copied over the installed one's, by path under
# config/quickshell -- the step between an edit and a restart that a whole
# install.sh --apply made minutes long. Paths only, each one checked, and
# none outside the tree's shell: a name with .. in it, or an absolute one,
# is refused before anything is copied.
deploy() { # deploy <path under config/quickshell>...
    (( $# )) || { echo "usage: sandbox-session deploy <path under config/quickshell>..." >&2; return 1; }
    local dst="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell" p
    [[ -d "$TREE_QS" ]] || { echo "no $TREE_QS: the tree is not mounted" >&2; return 2; }
    for p in "$@"; do
        if [[ -z "$p" || "$p" == /* || "/$p/" == */../* || ! -e "$TREE_QS/$p" ]]; then
            echo "refused '$p': a file or folder under config/quickshell, by its path there" >&2
            return 1
        fi
    done
    local log="$STATE/quickshell.out" before=-1 n
    [[ -r "$log" ]] && before=$(grep -c 'Configuration Loaded' "$log")
    (cd "$TREE_QS" && cp -R --parents -- "$@" "$dst/") || return 1
    # Quickshell watches its files and reloads on the copy, and a reload
    # forgets the idle cycle `up` turned off: ten minutes on the box locked
    # itself behind a password nobody here can type, and a walk taken under
    # it reached nothing. So the reload's own "Configuration Loaded" is
    # waited for, and the cycle turned off again after it, never before,
    # where the reload would undo it.
    if (( before >= 0 )) && load_state; then
        for n in $(seq 150); do
            (( $(grep -c 'Configuration Loaded' "$log") > before )) && break
            sleep 0.1
        done
        if (( $(grep -c 'Configuration Loaded' "$log") > before )) && keep_awake; then
            echo "copied $# path(s) into $dst; the shell reloaded them, and is kept awake again"
            return 0
        fi
    fi
    echo "copied $# path(s) into $dst; the shell reads them after: sandbox-session restart"
}

# N captures MS apart, numbered in order: an animation seen as frames, which
# one shot after it cannot show -- the launcher growing out of the island,
# the mixer opening. A geometry is grim's, "X,Y WxH".
frames() { # frames <dir> N MS [geometry]
    load_state || { echo "not up" >&2; return 2; }
    local dir="${1:-}" n="${2:-}" ms="${3:-}" geom="${4:-}" i
    [[ -n "$dir" && "$n" =~ ^[0-9]+$ && "$n" -ge 1 && "$n" -le 200 && "$ms" =~ ^[0-9]+$ ]] \
        || { echo "usage: sandbox-session frames <dir> N MS [X,Y WxH], N from 1 to 200" >&2; return 1; }
    [[ -z "$geom" || "$geom" =~ ^[0-9]+,[0-9]+\ [0-9]+x[0-9]+$ ]] || { echo "a geometry is X,Y WxH, as grim takes it" >&2; return 1; }
    mkdir -p "$dir" || return 1
    for (( i = 1; i <= n; i++ )); do
        if [[ -n "$geom" ]]; then grim -g "$geom" "$(printf '%s/frame-%03d.png' "$dir" "$i")" || return 2
        else grim "$(printf '%s/frame-%03d.png' "$dir" "$i")" || return 2; fi
        (( i < n )) && sleep "$(awk -v m="$ms" 'BEGIN { printf "%.3f", m / 1000 }')"
    done
    echo "$n frame(s) in $dir"
}

logs() { # logs [n]
    load_state || { echo "not up" >&2; return 2; }
    # The invocation doctor.d/30-session.sh prints for a reader to run by
    # hand when it finds error lines in the shell's log.
    quickshell --no-color log -p "$SHELL_QML" --tail "${1:-200}" --log-times 2>/dev/null \
        || tail -n "${1:-200}" "$STATE/quickshell.out"
}

verify() { # verify [--trace [pattern]]
    if [[ "${1:-}" == --trace ]]; then verify_trace "${2:-}"; return; fi
    local out; out=$(Hyprland --verify-config -c "$HYPR_ENTRY" 2>&1); local rc=$?
    sed 's/\x1b\[[0-9;]*m//g' <<< "$out" | awk '/^======== Config parsing result:/ { on = 1; next } on'
    return $rc
}

# The installed configuration parsed by Hyprland with sandbox/hl-trace.lua
# before it, in a copy under its own HOME, so the installed files are left as
# they are: what --verify-config says, then each hl.* call the Lua made, or
# those matching <pattern>.
verify_trace() { # verify_trace [pattern]
    local pattern="${1:-}" cfg="${XDG_CONFIG_HOME:-$HOME/.config}" t
    [[ -r "$HYPR_ENTRY" ]] || { echo "no Hyprland configuration at $HYPR_ENTRY: run sandbox.sh install first" >&2; return 1; }
    command -v Hyprland >/dev/null || { echo "no Hyprland in the image" >&2; return 2; }
    t=$(mktemp -d "${TMPDIR:-/tmp}/sandbox-trace.XXXXXX") || return 2
    mkdir -p "$t/.config"
    cp -a "$cfg/hypr" "$t/.config/" || return 2
    [[ -d "$cfg/common" ]] && cp -a "$cfg/common" "$t/.config/"
    [[ -d "$cfg/quickshell" ]] && { mkdir -p "$t/.config/quickshell"; cp -a "$cfg/quickshell/settings.json" "$t/.config/quickshell/" 2>/dev/null; }
    { cat "$ASSETS/hl-trace.lua"; cat "$t/.config/hypr/hyprland.lua"; } > "$t/entry.lua" \
        && mv -f "$t/entry.lua" "$t/.config/hypr/hyprland.lua"
    # A runtime directory of its own where there is none: Hyprland will not
    # start without XDG_RUNTIME_DIR, and a gate's user, reached through
    # runuser, has none -- the first gate run here traced nothing for it.
    local rt="${XDG_RUNTIME_DIR:-}"
    [[ -n "$rt" && -d "$rt" ]] || { rt="$t/run"; mkdir -m 0700 -p "$rt"; }
    local out rc
    out=$(HOME="$t" XDG_CONFIG_HOME="$t/.config" XDG_RUNTIME_DIR="$rt" HL_TRACE="$t/trace.txt" timeout 60 \
        Hyprland --verify-config -c "$t/.config/hypr/hyprland.lua" 2>&1); rc=$?
    sed 's/\x1b\[[0-9;]*m//g' <<< "$out" | awk '/^======== Config parsing result:/ { on = 1; next } on'
    if [[ ! -f "$t/trace.txt" ]]; then
        echo "-- Hyprland stopped before the configuration ran (exit $rc):"
        sed 's/\x1b\[[0-9;]*m//g' <<< "$out" | grep -E 'ERROR|CRIT' | head -5
        return $(( rc == 0 ? 2 : rc ))
    fi
    echo "-- the calls$([[ -n "$pattern" ]] && printf ' matching %s' "$pattern"):"
    if [[ -n "$pattern" ]]; then grep -F -- "$pattern" "$t/trace.txt"; else cat "$t/trace.txt"; fi
    echo "-- $(wc -l < "$t/trace.txt") calls in all; the copy is $t"
    return $rc
}

# The number of hl.bind calls docs/REVIEW.md's State table gives, which
# tools/test-counts.sh holds to the Lua stub harness: the compositor that
# parses the Lua for real should register the same.
expected_binds() {
    sed -nE 's/^\| Lua \|.* producing ([0-9]+) `hl\.bind` calls on .*/\1/p' /src/docs/REVIEW.md | head -1
}

accept() {
    echo "Acceptance, in $(sandbox_mode) mode"
    local out
    if command -v Hyprland >/dev/null; then
        if out=$(verify); then pass "Hyprland $(Hyprland --version | head -1 | awk '{print $2}') parses the Lua configuration: $(grep -v '^$' <<< "$out" | paste -sd' ')"
        else bad "Hyprland --verify-config reports errors:"; sed 's/^/         /' <<< "$out"; fi
    else
        skip "the Lua configuration under Hyprland" "no Hyprland in the image"
    fi

    if ! load_state; then
        bad "the session is up (run sandbox-session up)"
        printf '%d passed, %d failed, %d not exercised\n' "$PASSED" "$FAILED" "$SKIPPED"; return 1
    fi

    if [[ "$MODE" == full ]]; then
        local want got
        want=$(expected_binds)
        got=$(hyprctl -j binds 2>/dev/null | jq length 2>/dev/null)
        if [[ -n "$want" && "$got" == "$want" ]]; then pass "hyprctl binds lists $got, the $want docs/REVIEW.md's State table counts"
        else bad "hyprctl binds lists ${got:-nothing}, where docs/REVIEW.md's State table counts ${want:-none}"; fi
    else
        skip "hyprctl binds" "shell mode, no render node for Hyprland"
    fi

    if pgrep -x quickshell >/dev/null; then pass "the shell is running and answers over IPC"
    else bad "the shell is not running"; fi

    local errors; errors=$(shell_log | qml_errors)
    if [[ -z "$errors" ]]; then pass "the shell's log holds no QML error"
    else bad "the shell's log holds QML errors:"; head -5 <<< "$errors" | sed 's/^/         /'; fi

    if [[ -n "$(backdrop_now)" ]]; then
        skip "grim's capture holding the shell" "a backdrop is up, and a capture over it always holds something (backdrop off)"
    elif out=$(shot "$STATE/accept.png"); then pass "grim's capture holds the shell: $(head -1 <<< "${out#*: }")"
    else bad "grim's capture is blank or failed: $out"; fi

    if out=$(pages "$STATE/pages" 2>&1); then pass "every control room page opened with no QML error: $(tail -1 <<< "$out")"
    else bad "control room pages: $(tail -1 <<< "$out")"; grep '^  fail' <<< "$out" | head -5; fi

    if out=$(surfaces "$STATE/surfaces" 2>&1); then pass "every surface the shell lists opened with no QML error: $(tail -1 <<< "$out")"
    else bad "surfaces: $(tail -1 <<< "$out")"; awk '/^  fail/ { f = 1; print; next } f && /^         / { print; next } { f = 0 }' <<< "$out" | head -8; fi

    if [[ -r "$QS_MANAGER" ]]; then
        # A note, not a verdict: a container has no uwsm, logind, user
        # manager or hardware, and the doctor says so, which is it working.
        out=$(bash "$QS_MANAGER" doctor 2>&1); local doctor_rc=$?
        note "qs_manager.sh doctor ran, exit $doctor_rc, with $(sed 's/\x1b\[[0-9;]*m//g' <<< "$out" | grep -cE '^ +FAIL ') FAIL lines; sandbox.sh doctor shows them"
    fi

    printf '%d passed, %d failed, %d not exercised\n' "$PASSED" "$FAILED" "$SKIPPED"
    (( FAILED > 0 )) && return 1
    (( PASSED == 0 )) && return 2
    return 0
}

[[ "${SANDBOX_SESSION_LIB:-0}" == 1 ]] && return 0 2>/dev/null

verb="${1:-status}"; shift || true
case "$verb" in
    up) up ;;
    down) down ;;
    status) status ;;
    shot|pages|surfaces) maybe_over "$verb" "$@" ;;
    walk) walk "$@" ;;
    backdrop) backdrop "$@" ;;
    open) open_surface "$@" ;;
    logs) logs "$@" ;;
    restart) restart ;;
    deploy) deploy "$@" ;;
    frames) frames "$@" ;;
    network) network "$@" ;;
    pad) pad "$@" ;;
    posture) posture "$@" ;;
    game) game "$@" ;;
    progress) progress "$@" ;;
    cpu) cpu "$@" ;;
    monitors) monitors "$@" ;;
    scene) scene "$@" ;;
    pointer) pointer "$@" ;;
    size) size "$@" ;;
    hyprctl)
        load_state || { echo "not up" >&2; exit 2; }
        [[ "$MODE" == full ]] || { echo "shell mode: Hyprland is not running here (no render node)" >&2; exit 2; }
        hyprctl "$@" ;;
    verify) verify "$@" ;;
    suites) suites "$@" ;;
    mutate) mutate "$@" ;;
    probe) probe "$@" ;;
    startup) startup ;;
    renders) renders "$@" ;;
    accept) accept ;;
    doctor) load_state; bash "$QS_MANAGER" doctor ;;
    audio) audio "$@" ;;
    page-ids) page_ids ;;
    *) echo "usage: sandbox-session up|down|status|shot [--over <image>] <file>|open <id> [arg]|pages [--over <image>] <dir>|surfaces [--over <image>] <dir>|backdrop [<image> | photo | off]|logs [n]|restart|deploy <path>...|frames <dir> N MS [geometry]|pointer click|hold|scroll|move X Y [arg]|pointer drag X Y X2 Y2 MS|pointer hover X Y MS [X2 Y2 MS2]...|size WxH|hyprctl ...|verify [--trace [pattern]]|suites <name>...|mutate <suite> <mutations.json>|probe [seconds]|startup|renders [seconds]|accept|doctor|audio [add|drop <description> | play|stop <application>]|network [wifi|wired|bluetooth <state> | real]|pad [<state> | real | input on|off | press <button>... | hold <button> <ms> | pulses [clear]]|posture tablet|laptop|real|game [<state> | real]|scene quickresume ..." >&2; exit 1 ;;
esac
