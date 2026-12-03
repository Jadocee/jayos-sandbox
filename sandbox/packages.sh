#!/usr/bin/env bash
#
# The sandbox image's package list: CI's, which the JayOS checkout reads from
# the files that install the real machine, read from there rather than written
# out a second time here.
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
# What is the box's own stays here: the rules below, by which gate.sh calls a
# line the box prints differently from CI because of a package the image
# installs the box's own rather than the change's.
#
# An image built before a name joined the list lacks it, and nothing said so:
# wtype joined after the image in use was built, and in every round since its
# seat had no keyboard. `create`, `up` and `packages` compare the container
# with this list (sandbox.sh).

set -uo pipefail

# shellcheck source=jayos.sh
source "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/jayos.sh"

# Left out, though a suite skips for want of each. Two failed cases when
# the image had them, which is a finding of its own (docs/REVIEW.md):
#   imagemagick   tools/test-wallpaper.sh's JPEG cut inside its scan, which
#                 ImageMagick 7.1.2 decodes without the error the case waits
#                 for.
#   usbguard      with umockdev, tools/test-usbguard.sh's live run, whose
#                 daemon has no umockdev backend in Arch's build.
# The rest for their size, or because the gate's lines would move with them:
#   mise (158 MB), typst and tinymist (106 MB between them), and fwupd,
#                 udisks2 and xdg-desktop-portal-kde, with the daemons and
#                 the desktop they pull in.
#   podman, which a container does not run, and the Bibata cursor, which is
#                 the AUR's.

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
HARNESS_MOVES=(
    'firefox ^ok firefox not installed, so its policy waits for it$ => ^note installing /etc/firefox/policies/policies[.]json needs root'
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

# The list CI's container installs, as the checkout reads it from its
# installers. Run rather than sourced, so that its names and these never
# meet.
sandbox_packages() { # sandbox_packages [--source]
    local file
    file=$(ci_file) || return 2
    bash "$file" "$@"
}

# The packages the image installs for the suites rather than for the desktop:
# the list's HARNESS, read from the array itself in a shell of its own, since
# --source labels a name by the first file that names it and a harness name
# the desktop stage gains would be labelled as the stage's. gate.sh calls a
# line the box's own for a package here alone.
box_harness() {
    local file
    file=$(ci_file) || return 2
    # shellcheck source=/dev/null
    (source "$file" && printf '%s\n' "${HARNESS[@]}")
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    sandbox_packages "$@"
fi
