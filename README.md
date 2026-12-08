# jayos-sandbox

Somewhere other than the machine to build, install and run a
[JayOS](https://github.com/Jadocee/jayos) checkout, and to see what its shell
draws: a Podman container for the shell, its session and its suites, and a
QEMU VM for the boot path. `sandbox.sh` is the one entry point, and its
header lists every verb. `docs/SANDBOX.md` is the guide, and `docs/PLAN.md`
records why it is built this way, what has been run through it and what has
not.

It moved here from JayOS's `tools/sandbox.sh` and `tools/sandbox/` on
2026-12-03. Every verb, variable, image and container name and volume is as
it was there, the box still mounts the tree at `/src`, and a box made before
the move keeps working (below). JayOS's CI needs nothing here: the package
list its container and this image share stays in JayOS, as
`tools/ci/packages.sh`, and the image is built from it and a few packages
of its own.

## What is here

| | |
|---|---|
| `sandbox.sh` | The entry point, run on the host: the verbs, over Podman and, for the VM, QEMU. |
| `sandbox/Containerfile` | The image: `archlinux:base-devel`, the JayOS checkout's package list, and a copy of `sandbox/`. |
| `sandbox/session.sh` | The session in the box, run as `sandbox-session`: sway headless, Hyprland nested where it can be, a sound server, the shell, and every verb that drives them. |
| `sandbox/gate.sh` | CI's gate job for a commit, run in the box as a fresh `ci`, and `--sort` for the differences in its logs. |
| `sandbox/packages.sh` | The image's package list: the JayOS checkout's, then a few of the box's own, and the rules by which the gate calls a line the box's own. |
| `sandbox/jayos.sh` | The rule that finds the JayOS checkout (below). |
| `sandbox/standins/` | Programs that answer in place of helpers a box has no hardware for: Wi-Fi, Ethernet, Bluetooth and its transfers, pads, the CPU, the monitors, suspended games and Steam's downloads. |
| `sandbox/progress/` | The states `progress` chooses: a download, installs and a transfer, for the island's stack. |
| `sandbox/ci-lines.sh` | A run of JayOS's CI on GitHub read back: its gate's logs rebuilt from the job's log, compared with the baseline and written as one. |
| `sandbox/network/`, `pads/`, `cpu/`, `monitors/`, `games/` | The states those stand-ins answer from, each chosen by a verb. |
| `sandbox/scenes/` | QML drawn with the installed shell: Quick Resume's card, which only Hyprland brings up, and a backdrop. |
| `sandbox/pointer.c` | A pointer for the headless compositor, built in the box the first time it is asked for. |
| `sandbox/padwalk.py` | A pad's walk through one of the shell's surfaces, with the focus read after each step. |
| `sandbox/hl-trace.lua` | A prelude that logs each `hl.*` call the Hyprland configuration makes. |
| `sandbox/vm/` | The VM's cloud-init seed, and `PROVENANCE.md`, which pins its image. |
| `tests/test-sandbox.sh` | The suite: the verbs against a stand-in Podman and stand-in compositors, and the guide held to the scripts. |
| `tools/check.sh` | Everything checked, in one run. |
| `docs/` | `SANDBOX.md`, the guide, and `PLAN.md`, the plan and its status. |

## Which JayOS it runs

`sandbox.sh` works on a JayOS checkout found by one rule,
`sandbox/jayos.sh`'s:

1. `JAYOS_TREE`, where it is set. One that holds no `install.sh` and
   `bootstrap.sh` is refused rather than passed over.
2. The top of the git checkout the command is run in, where that is a JayOS
   checkout, so that run from inside a worktree it works on that worktree.
3. `jayos` beside this repository, the layout cloning both into one
   directory makes.
4. None: a verb that needs a checkout refuses, with a sentence that says how
   to name one, before Podman is asked anything.

With the two cloned side by side, nothing needs setting. Elsewhere:

    JAYOS_TREE=~/src/jayos ~/src/jayos-sandbox/sandbox.sh build

The tree the box mounts at `/src` is that checkout, unless `SANDBOX_TREE`
names another, which `sandbox.sh sync` makes match it. Where this
repository's documents name a path that is not its own -- `install.sh`,
`tools/`, `config/`, `docs/REVIEW.md` -- the path is the JayOS checkout's.

## What it needs

On the host:

- **Podman**, rootless or rootful, with **bash**, **GNU tar** and
  **coreutils**, with which `sandbox/` is packed for the box and its digest
  taken, and **util-linux**'s `flock`, which keeps two runs on one box
  apart: a verb that changes or reads a box waits its turn, and says so.
- **git**, for `sync` and `fullrun`.
- **podman-compose**, which `podman compose` runs, for `compose` and
  `compose-file`.
- For the VM: **qemu-base** (`qemu-system-x86_64`), **socat** for QMP and
  **curl** for the image; and, where they are installed, **edk2-ovmf** for
  UEFI, BIOS without it, and **openssh**'s `ssh-keygen` for the key `vm-ssh`
  logs in with.

The image brings everything the box needs inside it.

## A box made before the move

A box from an image built while the sandbox was JayOS's ran its session from
`/src/tools/sandbox/`, which a JayOS checkout no longer has. It needs no
rebuild: before a verb runs from the sandbox's files, `sandbox.sh` compares
the box's copy at `/usr/local/share/jayos-sandbox` with its own by digest,
delivers this repository's `sandbox/` there where they differ, and points the
box's `sandbox-session` at it. A session left running from before the move
holds links into `/src/tools/sandbox/` for its stand-ins, so restart it once:

    sandbox.sh restart

## Checking

    tools/check.sh

Runs a syntax check over every script, ShellCheck at its error severity where
it is installed, and every suite in `tests/`. The suite reads a JayOS
checkout, found by the rule above, and starts no container, VM or
compositor: stand-ins take their place. Exit 0 is clean, 1 is a failure, 2 is
"could not run" (no JayOS checkout, no python3) -- which is not the same
answer as clean and is not reported as one. A case a step ran past is named
in the summary, and the last line counts them.

## Licence

MIT; see `LICENSE`.
