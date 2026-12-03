#!/usr/bin/env bash
#
# The sandbox image's package list: CI's, which the JayOS checkout reads from
# the files that install the real machine, read from there rather than written
# out a second time here, and then the box's own, BOX_ONLY (below).
#
#   packages.sh            every package, one per line
#   packages.sh --source   each one with where it was read from
#
# The checkout's tools/ci/packages.sh is the reading: the desktop stage's CORE
# and its `required` call (bootstrap.d/80-desktop.sh), the families the QML
# names (font-catalogue.sh), and HARNESS, what CI's container and this image
# run the suites with that no installer installs. It stays in the checkout
# because CI runs without this repository. A second list here would drift from
# the installers with nothing to say so; read from them, a package the desktop
# stage gains is in the next image, and tests/test-sandbox.sh holds the
# reading to what those files say.
#
# What is the box's own stays here: BOX_ONLY, and the rules below by which
# gate.sh calls a line the box prints differently from CI because of a
# package the image installs the box's own rather than the change's.
#
# An image built before a name joined the list lacks it, and nothing said so:
# wtype joined after the image in use was built, and in every round since its
# seat had no keyboard. `create`, `up` and `packages` compare the container
# with this list (sandbox.sh).

set -uo pipefail

# shellcheck source=jayos.sh
source "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/jayos.sh"

# The box's own, beside the checkout's list: programs a JayOS suite runs
# where they are installed and skips where not, which no installer installs
# and CI's container goes without. They are here, not in the checkout's
# HARNESS, because CI need not carry them; box_harness names them with
# HARNESS, so gate.sh calls the lines they move the box's own as it does
# HARNESS's.
#   cava          tools/test-spectrum.sh hands its config to the real one,
#                 fed from a fifo rather than anyone's sound.
#   typst, tinymist
#                 tools/test-typst.sh reads the real ones' output.
#   fwupd         tools/test-firmware.sh reads the shape of a real
#                 fwupdmgr's answer, which firmware.sh gives whatever its
#                 daemon says.
#   udisks2       which fwupd depends on, named so that gate.sh knows the
#                 lines it moves: tools/test-storage.sh's action cases skip
#                 with it too, since they would act on real hardware.
#   usbguard      tools/test-usbguard.sh's comparison with the real
#                 usbguard-rule-parser.
#   imagemagick   tools/test-wallpaper.sh's WebP wallpaper, its
#                 thumbnails' format and its tile's probe, and
#                 tools/test-default-wallpaper.sh's reading of the
#                 photograph's pixels and dominant colour. With it a
#                 checkout whose wallpaper_prep.sh takes a decode that
#                 ImageMagick 7.1.2 only warns over, as JayOS's did before
#                 it refused one, fails tools/test-wallpaper.sh's cut
#                 thumbnail here, as it would on a machine with it.
BOX_ONLY=(cava typst tinymist fwupd udisks2 usbguard imagemagick)

# Left out, though a suite skips for want of each:
#   umockdev      for tools/test-usbguard.sh's live run, whose daemon has no
#                 umockdev backend in Arch's build: with it the run failed 6
#                 cases until JayOS's 86bc6d17, and since then skips as it
#                 does without it, in words no rule here calls the box's.
#   xdg-desktop-portal-kde
#                 which depends on plasma-workspace, KDE's desktop and a
#                 hundred packages more, for one case that reads a unit's
#                 name; with it the gate's note on the file picker would
#                 move too, which no rule here calls the box's.
#   podman, podman-compose
#                 for this repository's own suite, which JayOS's check no
#                 longer runs, and a Podman in the box would want privileges
#                 its user does not have.
#   the Bibata cursor, Bibata-Modern-Ice, which only the AUR packages.

# The skips CI prints for want of a package the image installs for the
# suites, which a box that has the package does not: `<package> <ERE over the
# skip's sentence>`, one a line. gate.sh calls such a line, gone from the
# box's gate, the box's own, and only for a package box_harness names.
# tests/test-sandbox.sh holds each pattern to a skip the baseline holds.
HARNESS_ANSWERS=(
    'python-yaml yaml module'
    'qt6-shadertools no qsb'
    'dash dash is not installed'
    'archinstall archinstall not exercised: its Python package'
    'swtpm not exercised: (no )?swtpm$'
    'mpv mpv, ffmpeg or socat is not installed'
    'xorg-server-xvfb xvfb-run|no X server and OpenGL'
    'firefox Firefox over the browser preferences not exercised'
    'fish no fish here$'
    'fish no fish, or no fzf, on PATH$'
    'fzf no fzf on PATH$'
    'zoxide no zoxide on PATH$'
    'eza no eza on PATH$'
    'cava cava is not installed'
    'typst no typst on PATH$'
    'tinymist no tinymist on PATH$'
    'fwupd fwupd is not installed here$'
    'usbguard usbguard-rule-parser is not installed'
    'imagemagick not exercised: no ImageMagick'
)

# And a line CI prints that a package the image installs turns into another,
# for the same script: the package, the line CI prints and the line the box
# prints in its place, each an ERE over the text after the line's label,
# " => " between them. Only the pair is the box's; either half alone is the
# change's. A dot is written [.], since awk's -v reads a backslash as an
# escape.
#   firefox   install.d/50-integration.sh's Firefox policy step, which waits
#             for a Firefox in CI and, with one here, defers its root write
#             as every root step does with no terminal.
#   usbguard  tools/test-usbguard.sh's live run, which skips for want of
#             umockdev-wrapper once usbguard is installed.
#   udisks2   tools/test-storage.sh's action cases, which skip since they
#             would act on real hardware once udisksctl is installed.
HARNESS_MOVES=(
    'firefox ^ok firefox not installed, so its policy waits for it$ => ^note installing /etc/firefox/policies/policies[.]json needs root'
    'usbguard ^skip the live run not exercised: usbguard is not installed$ => ^skip the live run not exercised: umockdev-wrapper is not installed$'
    'udisks2 ^skip the udisks2 action cases not exercised: udisksctl is not installed here$ => ^skip the udisks2 action cases not exercised: they would act on real hardware$'
)

# The checkout's list: tools/ci/packages.sh, or tools/sandbox/packages.sh in
# a checkout from before the sandbox had a repository of its own, which read
# the same files under that name. On stdout, or why there is none on stderr
# and 2.
ci_file() {
    local root f
    root=$(jayos_tree) || return 2
    for f in tools/ci/packages.sh tools/sandbox/packages.sh; do
        if [[ -f "$root/$f" ]]; then
            printf '%s\n' "$root/$f"
            return 0
        fi
    done
    echo "sandbox: $root has no tools/ci/packages.sh to read the package list from" >&2
    return 2
}

# The list the image installs: CI's container's, as the checkout reads it
# from its installers, run rather than sourced so that its names and these
# never meet, and then each of BOX_ONLY it does not name already, labelled
# as this file's.
sandbox_packages() { # sandbox_packages [--source]
    local file list rc names p
    file=$(ci_file) || return 2
    list=$(bash "$file" "$@"); rc=$?
    [[ -n "$list" ]] && printf '%s\n' "$list"
    (( rc == 0 )) || return "$rc"
    names=$(cut -f1 <<< "$list")
    for p in "${BOX_ONLY[@]}"; do
        grep -qxF -- "$p" <<< "$names" && continue
        if [[ "${1:-}" == --source ]]; then
            printf '%s\tsandbox/packages.sh BOX_ONLY\n' "$p"
        else
            printf '%s\n' "$p"
        fi
    done
}

# The packages the image installs for the suites rather than for the desktop:
# the list's HARNESS, read from the array itself in a shell of its own, since
# --source labels a name by the first file that names it and a harness name
# the desktop stage gains would be labelled as the stage's; and then each of
# BOX_ONLY it does not name. gate.sh calls a line the box's own for a package
# here alone.
box_harness() {
    local file harness p
    file=$(ci_file) || return 2
    # shellcheck source=/dev/null
    harness=$(source "$file" && printf '%s\n' "${HARNESS[@]}") || return
    printf '%s\n' "$harness"
    for p in "${BOX_ONLY[@]}"; do
        grep -qxF -- "$p" <<< "$harness" || printf '%s\n' "$p"
    done
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    sandbox_packages "$@"
fi
