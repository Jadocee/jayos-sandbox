# A sandbox that runs the desktop: a container for the shell, a VM for the boot path

## The ask

Somewhere to build and run this project that is not the machine it is for — a
container or a virtual machine carrying Hyprland, Quickshell and the rest, in
which an agent can drive the shell and *see* what it drew.

The motivation is the sentence that closes `docs/REVIEW.md`'s *What has
actually been run, and what has not*: *"So a clean `install.sh --check` now
means the tree was read. It still does not mean the shell runs."*

## Status

**Partly done**: the container and its harness built, and the VM built and
reached as far as the login prompt; the VM's SSH and a `bootstrap.sh` run in
it not reached yet, and the open questions at the end not taken up. It was
JayOS's plan 24, marked so in that repository's plans index, until the
sandbox moved to a repository of its own on 2026-12-03.

**Built on 2026-11-03, and revised against what running it showed.**
`sandbox.sh` is the entry point, `sandbox/` holds the image, the
in-container session and the VM's seed, `docs/SANDBOX.md` is the guide, and
`tests/test-sandbox.sh`, which `tools/check.sh` runs, holds the harness to
its claims. Until the move they were JayOS's `tools/sandbox.sh`,
`tools/sandbox/`, `docs/development/SANDBOX.md` and `tools/test-sandbox.sh`,
registered there as `check_sandbox`. A path below that is not this
repository's own is the JayOS checkout's.

**Podman alone since 2026-11-21**, when everything moved to
Podman. The runs below until then went through the other
engine the harness also took, and are told as they ran with its name left
out: a run under it says "the other engine". The container is Podman's now,
rootless or rootful as `podman info` says, compose is `podman compose` with
podman-compose as its provider, and `SANDBOX_ENGINE` is gone
(`docs/SANDBOX.md`). The one other name kept is docker.io, the
registry Arch's official image is published to.

What ran here: a container with no GPU, under the other engine, in a cloud session's
container whose kernel has no DRM and no KVM.

- **The image built** from 35 packages, read from `bootstrap.d/80-desktop.sh`,
  the font catalogue and the harness's own list.
- **`install.sh --apply` ran end to end in it**, as uid 1000, deferring every
  root step with a note. With uwsm in the image it finished with no critical
  finding. The cold build took 9 min 59 s, and 29 s once `rust/target` was
  cached.
- **The real Quickshell 0.3.2 drew the real shell** on sway's headless output.
  `grim` captured it, the control room opened over IPC, and all 42 of its
  pages opened with no QML error.
- **The real Hyprland 0.57.0 parsed the Lua configuration** through
  `--verify-config`. It found two keys it no longer knows, which no stub
  harness here could; they are fixed (below).
- **Hyprland did not run nested**, because there is no render node here (the
  blocker below). On a machine with `/dev/dri` that is the full mode; here it
  is the shell mode, and every line the session prints says which.
- **The VM tier downloaded the pinned image** and checked its sha256. It booted
  it under TCG with UEFI, cloud-init took its seed from the CIDATA drive, and
  QMP captured the console from outside.
- **sshd never answered on TCP 22**, so `vm-ssh` and `vm-bootstrap` were not
  reached. With no login on the console, the reason was not found either.

Two defects the sandbox found in the tree, on its first runs, are fixed with
it:

- **`config/hypr/layout.lua` set `master.always_center_master` and
  `master.inherit_fullscreen`**, which Hyprland 0.57.0 rejects as unknown keys,
  so both settings did nothing. Now:
  - `slave_count_for_center_master` carries the first: 0 centres a lone window (off unless set since 2026-11-19, so a lone window fills).
  - `misc.exit_window_retains_fullscreen` carries the second. That is what the
    setting's row in the control room says it does.

  `Config.qml`'s live apply writes the same keys.
- **`install.d/40-appearance.sh` called an installed font missing.** It piped
  `fc-list` into `grep -q` under `install.sh`'s `pipefail`. With the shell's
  own fonts, fc-list writes 39 KB; grep stopped at its match and fc-list died
  of SIGPIPE, so the pipeline read as false. `bootstrap.d/80-desktop.sh` had
  the same line, hidden by a package fallback. Both are redirected now.
  `tools/test-theming.sh` ran the step without `install.sh`'s options and
  with a one-line `fc-list`, which is why it never showed. It runs the step
  under `pipefail` now, against a long list.

## What exists to build on

The surprise, and the thing that shapes everything below: **almost all of the
test surface already runs headless, and none of it needs a compositor.**

- **Every suite, and none requires a running compositor.** The `tools/test-*.sh`
  and `ts/test/*.mjs` suites (`agents/AGENTS.md` counts them, and
  `tools/test-counts.sh` holds the count) are stub-driven by construction —
  synthetic `PATH`s built by `tools/lib/absent.sh`'s `path_without`, fake
  `$HOME`s, committed fixtures.
- **A checker binary that already walks the tree**: `jayos-check`, whose
  checks `NAMES` in `rust/crates/jayos-check/src/checks/mod.rs` lists.
- **A registered check for every suite**, each a `check_*()` in
  `install.d/build.sh` called from `build_artifacts()`, with the counted-skip
  machinery that lets a check say it could not run.
- **An IPC surface for driving the shell**: `config/common/scripts/qs_manager.sh`
  passes its arguments to `quickshell -p <Shell.qml> ipc call shell …`, and
  `open settings <page>` writes the page the control room opens on. The
  sandbox's `open` and `pages` are thin wrappers over it.

When this plan was first written there was no `.github/`, no Containerfile and
no mention of a headless backend anywhere. `.github/` holds the pull request
template now, pacman pins the toolchain through `bootstrap.d/90-toolchain.sh`
(`.mise.toml` did from 2026-10-06 to 2026-11-23), and CI is JayOS's
plan 29's (`docs/development/plans/29-ci-and-releases.md`).

## The one hard blocker is an output; the second is a render node

`config/quickshell/TopBar.qml` and `config/quickshell/Floating.qml` are each a
`Variants { model: Quickshell.screens }` at their root. With zero outputs
nothing is instantiated — no bar, no widgets, and **no error**: a blank
capture and a clean exit. So the sandbox creates one, sway's headless output,
and judges every capture by its content rather than by grim's status (more
than 0.2% of the pixels off the commonest colour, and eight colours in all).

**The second is new, and it is run evidence.** Hyprland cannot start on its own
without a seat, and nested in a parent compositor it still allocates through
GBM on a render node. With no `/dev/dri` it aborts:

```
terminate called after throwing an instance of 'std::runtime_error'
  what():  CBackend::create() failed!
```

That is Hyprland 0.57.0 nested in headless sway, in a container whose kernel
has no DRM at all, on 2026-11-03. So the session has two modes, chosen by the
device:

- **full**: a render node passed in with `--device /dev/dri`. sway headless,
  Hyprland nested in it, and the shell under Hyprland, started by the
  configuration's own autostart.
- **shell**: no render node. Quickshell straight on sway headless, drawn by
  llvmpipe. Workspaces are empty, Hyprland's IPC is absent, and the pages that
  ask Hyprland say they could not — the Trackpad page shows "Could not ask
  Hyprland".

The things that *look* like blockers are not:

- **NVIDIA is not required.** `config/hypr/nvidia.lua` gates the whole module
  on `test -d /sys/module/nvidia`.
- **The superwide is not required.** `config/hypr/monitors.lua` is one
  catch-all rule.
- **Bluetooth, camera, trackpad, controller and face unlock** all degrade behind
  `command -v` guards or hardware probes; in the sandbox the doctor lists each
  as absent.

**Fonts were the sleeper, as predicted, and also where the first defect
was.** The five the QML names are read from `font-catalogue.sh` into the
image, so a screenshot is drawn in the faces the machine has. The
appearance stage's false "not installed" is the second defect above.

One run on 2026-11-03 also showed **sway carries `cap_sys_nice` as a file
capability**, which a container's bounding set lacks, so exec refused the
binary. The image drops it with `setcap -r`.

## Why two tiers, and why that is not hedging

`agents/AGENTS.md` divides the installers by whether they *require* root:
`bootstrap.sh` does, across 14 `bootstrap.d/` stages; `install.sh` never does.
A container hosts the second; the first needs a kernel, systemd and `/boot`.

Three things can only be honest in Tier 2, and still are:

1. **uwsm.** It needs a systemd user session and a logind seat. The image
   installs it — `install.sh` calls its absence critical and withholds the
   reload, the first run in the container said — and never starts it.
   `uwsm finalize` never runs, so the units that wait on
   `graphical-session.target` never start, and the doctor lists them.
2. **Drop-in precedence**, a property of a booted system.
3. **The doctor's live readings** — `uwsm check is-active`, live sysctl values.

## Tier 1: the container — built

Base is plain `archlinux:base-devel`, not CachyOS. Its package list is
CI's: the JayOS checkout's `tools/ci/packages.sh` reads it from three
sources rather than writing it out again, and `sandbox/packages.sh` runs
that (it was `tools/sandbox/packages.sh` until the move):

- `bootstrap.d/80-desktop.sh`'s `CORE` array, and its `required` call;
- the families `font-catalogue.sh` marks for the shell;
- the harness's own list: sway, grim, dbus, `qt6-declarative` for qmllint and
  qmltestrunner, lua, rust, nodejs, pnpm, git, python, mesa, libxml2 and uwsm,
  each with its reason.

To that `sandbox/packages.sh` adds the box's own, `BOX_ONLY`, since
2026-12-03: cava, typst, tinymist, fwupd, udisks2, usbguard and imagemagick,
which a JayOS suite runs where they are installed and CI's container goes
without, each with its reason there, beside those left out and why.

The desktop stage's `OPTIONAL` features are left out: each turns on one
feature, and the large ones cost the image more than a screenshot gains.

```
podman (as you: rootless keep-id:uid=,gid=, rootful --user uid:gid; never uid 0)
└── sway          WLR_BACKENDS=headless, WLR_RENDERER=pixman with no render node
    ├── Hyprland  nested, where /dev/dri is passed in      (full mode)
    │   └── quickshell, from the configuration's autostart
    └── quickshell, straight on sway                       (shell mode)
```

The details the first draft listed held, and each is enforced now:

- **Never root.** `sandbox.sh` refuses `SANDBOX_UID=0`.
- **The working tree is bind-mounted, never cloned, and must be whole.** A
  shallow tree is refused: `ts/test/parity.mjs` recovered its baseline through
  `git log --all --follow` (retired on 2026-11-17; `tools/test-commit-format.sh`
  reads the rule's commit from the history now). The checkout it was first run in was shallow (705
  commits) and the refusal fired; `git fetch --unshallow` mended it (1,247).
- **`rust/target` and `ts/node_modules` are volumes.** The first because of
  the fat-LTO release profile. The second because the host's `node_modules`
  holds symlinks into the host's pnpm store.

### The harness, and how an agent sees the UI — built

`sandbox.sh` was built with these verbs: `build`, `create`, `install`,
`check`, `verify`, `up`, `down`, `status`, `open`, `list`, `shot`, `pages`,
`logs`, `hyprctl`, `accept`, `doctor`, `exec` and `destroy`. Every verb it has
now is in its header and in `docs/SANDBOX.md`. In the container
they run `sandbox-session`, which is `sandbox/session.sh`. The loop is
`open`, `shot`, then read the PNG, and `pages` does it for every control
room page.

### Acceptance — as commands, and as run

`sandbox.sh accept`, in the shell mode, on 2026-11-03:

```
ok   Hyprland 0.57.0 parses the Lua configuration: config ok
skip hyprctl binds not exercised: shell mode, no render node for Hyprland
ok   the shell is running and answers over IPC
ok   the shell's log holds no QML error
ok   grim's capture holds the shell: 1920x1080, 1337 colours, 1.63% off the commonest
ok   every control room page opened with no QML error: 42 pages, 0 with QML errors
note qs_manager.sh doctor ran, exit 1, ...
5 passed, 0 failed, 1 not exercised
```

The bindings check reads its number from `docs/REVIEW.md`'s State table — the
`hl.bind` calls the stub harness counts, 196 when this was written — rather
than the 191 the first draft of this plan carried, which had gone stale.

### Run again on 2026-11-16, for the volume popup's rework

The container is meant for iterating on the UI and testing it effectively.
Run under the other engine in the same kind of cloud session,
in the shell mode, it showed four gaps, each closed in that change:

- **docker.io refused the base image** (`toomanyrequests`).
  `SANDBOX_BASE=mirror.gcr.io/library/archlinux:base-devel` built it, from 37
  packages; the pacman step took them all.
- **No surface had a device to draw.** The session starts PipeWire,
  WirePlumber and pipewire-pulse now, with two null outputs and a microphone,
  and `audio add` adds an output under a name a surface looks for.
- **The volume popup reads every device through jayos-audio**, which no
  container stage installs. `package jayos-audio` built 2.0.1 from the pinned
  recipe in 7 min 20 s and installed it, and the popup drew its tiles, its
  three outputs and the headset card's offer for an output named WH-1000XM5.
- **The real Quickshell refused the reworked popup** -- *QuickTile is not a
  type* -- which `qmltestrunner` and the rendering box had passed: Quickshell
  gives a directory reached only by a URL no `qmldir` (`docs/SANDBOX.md`,
  *What only the real shell sees*). Opening it here was the only thing that
  showed it, so `surfaces` opens every one, and `accept` runs it.

Two more made the loop shorter: the image's session ran the mounted tree's
copy, so a change to it needed no rebuild, and `compose` reaches the same
container through compose (`podman compose` since 2026-11-21). Since the
move the box runs a copy of `sandbox/` that `sandbox.sh` delivers wherever
it differs from this repository's, so a change still needs no rebuild.

`sandbox.sh accept`, after jayos-audio was installed:

```
ok   Hyprland 0.57.2 parses the Lua configuration: config ok
skip hyprctl binds not exercised: shell mode, no render node for Hyprland
ok   the shell is running and answers over IPC
ok   the shell's log holds no QML error
ok   grim's capture holds the shell: 1920x1080, 9822 colours, 19.83% off the commonest
ok   every control room page opened with no QML error: 44 pages, 0 with QML errors, drawn into ...
fail surfaces: 22 surfaces, 1 with QML errors, drawn into ...
fail movies
         WARN: qs:@/qs/movies/MovieWidget.qml:1424:41: QML QQuickImage: Error decoding: https://images.metahub.space/poster/small/tt12042730/img: Unsupported image format
note qs_manager.sh doctor ran, exit 1, ...
5 passed, 1 failed, 1 not exercised
```

The failure is a finding, and left open: the posters are WebP, which Qt
decodes only through `qt6-imageformats`, and neither installer nor
`docs/reference/DEPENDENCIES.md` names that package, so a machine without it
draws no poster. Whether it joins the required set was left open.
The check of 2026-11-21, that every required dependency is
installed, settled it: `bootstrap.d/80-desktop.sh`'s feature list installs
it, `jayos-media` depends on it, and the sandbox's harness names it, so an
image built since has it, and `sandbox.sh packages install` adds it to
an older one.

`sandbox.sh check`, the whole of `install.sh --check` in the container,
ended on "14 problem(s) found, none critical, 39 not exercised", where CI's
gate finds none. Two were this change's, and are fixed: a `grep -q` under
`pipefail` in the session, and the volume popup's veils counted at four.
Three came from copying the change into the mounted tree rather than
committing it, so git did not count the new files. Two came from the exec's
umask, 0000 under the other engine, which made every file a suite wrote
world-writable: the Git page's mode, and `systemd-analyze` refusing a drop-in
anyone could write. `in_box` runs every command under 022 now.

The other seven fail the same way over `dev`'s tree in the same container, so
they predate this and are left for a run of their own:

- `tools/test-topbar.sh`, eleven cases of the volume watcher reading no
  level;
- `tools/test-focus-mode.sh`, six, the first wanting the suite's own
  `Shell.qml` and given the container's;
- `tools/test-windows-input.sh`, workspace 7's layout read as master;
- `tools/test-desktop-extras.sh`, a root-only firmware table read through a
  stand-in sudo;
- `tools/test-laptop.sh`, the services enabled once installed;
- `tools/test-qml.sh`, thirteen qmllint 6.12.0 findings -- an unused import
  and twelve lines of `id-shadows-member` -- in files this did not touch;
- `tools/test-launcher-search.sh`, the image's own Qt V4L2 and uuctl entries
  matching a search meant to find nothing else.

Neither the session's display and bus nor its sound server caused them: each
fails the same with the session down and with its environment withheld.

### A suppression that would expire

`tools/test-qml.sh` disables qmllint categories because Quickshell's own
qmltypes are not installed where it usually runs. The image installs
Quickshell, so that reason no longer holds there. Re-enabling them is a
separate change, and still not made.

**Measured on 2026-11-14, and it is not the reason that holds them off.**
qmllint 6.12.0 over the 176 files, every category on, with Quickshell
0.3.2's qmltypes taken from Arch's package on the 2026-11-09 snapshot: the
imports resolve but QtMultimedia, and the categories report 5,213
`unqualified` -- outer ids read in nested components, which want `pragma
ComponentBehavior: Bound` and required properties through every delegate --
3,733 `missing-property` on the shell's own singletons, which Quickshell
registers at run time and qmllint cannot see, 26 `incompatible-type`, the
same singletons typed `QObject`, 16 `PanelWindow` called uncreatable, and 10
`unresolved-type`. Turning them on is that refactor first, not an install;
`tools/test-qml.sh`'s comment says so.

### The island's stack, and CI's lines read back

**Added on 2026-12-08**, beside JayOS's island showing every download,
transfer and install as a row of its own (`docs/features/ISLAND.md`).

- `sandbox-session progress <state>` stands in for the three sources the
  island stacks: a Steam download through a stand-in
  `jayos-steam-downloads --watch`, the launcher's installs through their
  state file, and Bluetooth's transfers merged into the stand-in
  `jayos-bluetooth`'s status. Six states are in `sandbox/progress/`.
- `sandbox.sh ci-lines <run or job id>` fetches a gate job's log from
  GitHub, cuts out the three recorded steps, and writes their lines as a
  baseline. GitHub serves no API for a job's summary.
- `sandbox.sh package` now builds all eight of JayOS's own packages from
  their recipes, jayos-bitwarden and jayos-localsend among them.
- HARNESS_ANSWERS and HARNESS_MOVES have been pruned to the rules that
  still answer a line of the baseline. JayOS's baseline is taken from a run
  on GitHub, which installs the harness itself, so Firefox's policy step,
  PyYAML's reading and the terminal's four tools no longer differ between
  CI and the box.

What ran:

- `tests/test-sandbox.sh` holds each piece against stand-ins: 480 passed,
  with ShellCheck 0.11.0 at error severity over the 17 scripts.
- `ci-lines` ran against run 47965701305 and reproduced JayOS's committed
  baseline line for line.
- The island's screenshots came from JayOS's own Qt suites, under Qt 6.12.1
  and Quickshell 0.3.2 in a plain Arch container, not from a session in the
  box. A box session drawing the `progress` states has not run here: this
  container has no Podman box built.

## Tier 2: the VM — built, and reached as far as the login prompt

The image is a vendored asset: `sandbox/vm/PROVENANCE.md` pins
`Arch-Linux-x86_64-cloudimg-20261201.633489.qcow2` by its URL and sha256,
since 2026-12-03, and `vm-fetch` refuses any other bytes. `.gitignore` keeps
a stray `*.qcow2` out. `vm-fetch` has not fetched that release, nor has the
VM booted it: what is below ran on the one pinned before it,
`20261101.620452`.

- **The machine:** QEMU, with `-snapshot`, `-display none`, `virtio-vga`, a
  QMP socket and UEFI where OVMF is installed.
- **Its accelerator:** KVM with `-cpu host` where the host has KVM, and TCG
  with `-cpu max` where not. The CPU is chosen deliberately, because
  `REPO_CACHYOS_ARCH="x86-64-v4"` needs AVX-512.
- **Its seed:** a directory QEMU presents as a FAT drive labelled `CIDATA`,
  so no ISO tool is needed.

What ran, under TCG, on 2026-11-03:

- **The download.** 550 MB, its sha256 the pinned one.
- **The boot.** The login prompt came about 160 s in. The hostname was the
  seed's.
- **The screen.** `vm-shot` captured it as a PNG through QMP's `screendump`,
  from outside the guest.

What was not reached, and why:

- **cloud-init's final stage had not run 18 minutes after its config stage.**
  So `runcmd` cannot be relied on, and sshd is started from `bootcmd` now.
- **sshd still did not answer on TCP 22.** The only listener the console
  showed was systemd's AF_UNIX ssh socket, and with no console login the
  cause was not found.
- **So `vm-ssh` and `vm-bootstrap` have not run.** `bootstrap.sh` in the
  VM, whether a dry run or `--apply`, is still read evidence. Under KVM on a
  real machine a boot takes seconds rather than minutes, which is where to
  find out.

Three traps, still true: `30-gpu-nvidia.sh` self-skips against virtio-gpu; the
CPU model decides the CachyOS repository set; and `pkgbuilds/build.sh` is
never run, since `pacman/PKGBUILD` reaches the network when merely parsed.

## What this makes verifiable, and what it does not

**Read became executed, here:**

- QML rendered by the real Quickshell on a real Wayland compositor;
- every control room page loading;
- the Lua configuration parsed by the real Hyprland;
- `install.sh --apply` end to end, as the person, with its root steps deferred;
- the VM image's provenance, and the VM's boot to a login prompt.

**Executed only where a render node is**, and not run here yet: Hyprland
nested, `hyprctl binds` against the State table, and the shell under
Hyprland's own IPC.

**Stays read evidence:**

- the RTX 4080 and the NVIDIA driver path;
- Bluetooth, the WH-1000XM5, a camera, an IR emitter, a trackpad and a
  DDC/CI monitor;
- the helpers whose probes have never run;
- `bootstrap.sh` in the VM, until sshd answers there.

**One fidelity caveat, as predicted:** `matugen-bin`, `awww` and
`gpu-screen-recorder` are AUR packages, and the image has no AUR path. So
every screenshot is in the shell's fallback palette, with no wallpaper, and
the doctor says so ("no palette at …qs_colors.json — the shell is on its
fallback colours").

## The shape this fits

It fits one of the six shapes JayOS's plans index
(`docs/development/plans/README.md`) names for the VM image — a vendored
asset, pinned and hash-checked — and none for the rest. The second look that
index asks for chose **`tools/sandbox/`, beside the suites**, at first: the
harness checks the tree as they do, it is driven by the same people, and a
sibling repository would drift from the installers it reads its package list
from. It moved to a repository of its own on 2026-12-03, and that drift
cannot happen from here: the list is the JayOS checkout's
`tools/ci/packages.sh`, which CI reads too, so a package the installers gain
is in the next image, as it was.

## Open questions

- **An AUR path in the image**, for matugen, so screenshots carry the real
  palette. It means a build user and `jayos-aur` in the image, which
  `bootstrap.d/80-desktop.sh` has avoided for quickshell. Until then, every
  screenshot is on the fallback colours, and the doctor says so.
- **Golden-image comparison.** It would turn "the UI looks right" into a
  registered `check_*`, at the cost of binary files in the tree and a
  font-and-antialiasing tolerance. The content check `accept` makes is the
  floor it would stand on.
- **Why sshd does not answer in the VM**, which is the next step for Tier 2,
  on a host with KVM.
- **CI**, answered by JayOS's plan 29
  (`docs/development/plans/29-ci-and-releases.md`): GitHub's runners, in an
  Arch container whose packages `tools/ci/arch-setup.sh` takes from
  `tools/ci/packages.sh`, the list this image is built from, running since
  2026-11-07.
- **How much `bootstrap.sh --apply` in a throwaway VM proves** about a machine
  that already has state: every boot starts from the pinned image, so the
  upgrade path is not exercised at all.
