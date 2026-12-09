# The sandbox

Somewhere other than the machine to build, install and run a JayOS
checkout, and to see what the shell draws. `sandbox.sh` is the one entry
point. [PLAN.md](PLAN.md) records why it is built this way, what has been
run through it and what has not.

It has two tiers:

| | the container | the VM |
|---|---|---|
| runs | `install.sh`, the compositors, the shell | `bootstrap.sh`, against a real kernel, systemd and `/boot` |
| from | `archlinux:base-devel`, pinned by digest in `sandbox/PROVENANCE.md`, with the installers' own package lists | Arch's cloud image, pinned by `sandbox/vm/PROVENANCE.md` |
| lasts | until `destroy`; `rust/target` and `node_modules` in volumes | one boot: every write is discarded (`-snapshot`) |
| you see | `grim` inside, copied out | QMP's `screendump`, from outside the guest |

## Which JayOS, and where the sandbox's files run

`sandbox.sh` is this repository's, and works on a JayOS checkout found by
one rule, `sandbox/jayos.sh`'s, wherever a verb needs one:

1. `JAYOS_TREE`, where it is set. One that holds no `install.sh` and
   `bootstrap.sh` is refused, not passed over for the next.
2. The top of the git checkout the command is run in, where that is a JayOS
   checkout: run from inside a worktree, the sandbox works on that worktree.
3. `jayos` beside this repository, the layout a clone of both makes.
4. None, and a sentence that says how to name one. A verb that reads the
   checkout, its package list or its tree -- `build`, `create`, `packages`,
   `sync` and `fullrun` among them -- refuses with it before Podman is asked
   anything; one that works on the box alone goes on without it.

The tree a box mounts at `/src` is that checkout unless `SANDBOX_TREE` names
another. A path in this guide that is not this repository's own --
`install.sh`, `tools/`, `config/`, `docs/REVIEW.md` and the rest -- is the
JayOS checkout's.

The session, the gate, the stand-ins and the states the verbs choose are
this repository's `sandbox/`, and run in the box from a copy at
`/usr/local/share/jayos-sandbox`, which the image carries. Before a verb runs
from it, `sandbox.sh` compares the copy's digest with its own and, where they
differ, delivers this repository's copy as the box's root: unpacked beside
the one there and moved into its place, so a copy that does not unpack
leaves the old one whole. A change to `sandbox/` needs no rebuild.

A box made from an image built before 2026-12-03, when the sandbox moved out
of JayOS's `tools/sandbox/`, ran these from that directory in the tree it
mounts, which a JayOS checkout no longer has. It keeps working with no
rebuild: the first verb that runs from them delivers the copy and points the
box's `sandbox-session` at it. A session that was up from before the move
holds links into `/src/tools/sandbox/` for its stand-ins, so restart it once,
with `sandbox.sh restart`.

## One run on a box at a time

Two runs on one box interleave: a `sync` rewrites the tree under an `exec`
that is reading it, a `restart` takes the shell away from a `shot`, and each
run's results are then partly the other's. So every verb that changes or
reads a box's tree or session takes that box's lock first and, where another
run holds it, says so -- *waiting for another run on jayos-sandbox to end*
-- and waits its turn. `build`, `compose-file` and the VM's verbs take none:
a run on the box does not disturb them, nor they it.

The lock is `<name>.lock` in the sandbox's cache, `~/.cache/jayos-sandbox/`
unless `SANDBOX_CACHE` names another, one for each box, and `SANDBOX_LOCK`
names another file. `sandbox.sh` holds it, and nothing the run starts does:
the verb runs as a child with the lock's descriptor closed, as `flock -o`
runs a command, so a session `up` leaves running does not keep it. A caller
needs no `flock` of its own now. One that still starts the script under
`flock -o` over the file `SANDBOX_LOCK` names holds the very lock the run
would wait on, and the run goes on under its caller's hold rather than
waiting on itself.

## The container

```bash
sandbox.sh build      # the image, with Podman
sandbox.sh create     # the container, the JayOS checkout mounted at /src
sandbox.sh install    # ./install.sh --apply inside, as you
sandbox.sh package jayos-audio   # the shell's own audio package, built from its pinned recipe
sandbox.sh up         # sway headless, Hyprland nested where it can be, a sound server, the shell
sandbox.sh accept     # the acceptance list
```

Then drive it:

```bash
sandbox.sh list               # the surfaces the shell can open
sandbox.sh open settings      # one of them; `open settings trackpad` for a page
sandbox.sh shot trackpad      # a PNG, in ~/.cache/jayos-sandbox/shots/
sandbox.sh pages              # every control room page, a PNG each
sandbox.sh surfaces           # every surface the shell lists, a PNG each and its QML errors
sandbox.sh surfaces --over photo   # the same over the tree's photograph, or --over ~/pic.jpg over another
sandbox.sh backdrop photo     # the photograph under the shell for every capture, until backdrop off
sandbox.sh audio              # the sound server's outputs and inputs
sandbox.sh audio add WH-1000XM5   # an output under a name a surface looks for
sandbox.sh audio play Spotify # a stream under an application's name; audio stop Spotify ends it
sandbox.sh network wifi crowded   # the network helpers' stand-ins; network real puts the helpers back
sandbox.sh pad dualsense      # a pad stood in for: dualsense, xbox or two; pad real takes it away
sandbox.sh walk battery       # a pad's walk through a surface, what each step did with the focus
sandbox.sh walk all           # every surface and every control room page walked, each report copied out
sandbox.sh posture tablet     # the Surface's tablet-mode switch: tablet, laptop or real
sandbox.sh game two           # suspended games stood in for: one, two, noart or long; game real takes them away
sandbox.sh cpu intel          # a CPU stood in for, for the Processor page: ryzen or intel; cpu real takes it away
sandbox.sh scene quickresume pad=xbox focus=3 armed  # Quick Resume's card, which only Hyprland brings up, as a PNG
sandbox.sh size 1760x1440     # the output's size: 2560, 3360 and 1760 by 1440 are a 5120x1440 panel's halves
sandbox.sh pointer click 900 400  # a mouse: click, hold X Y MS, scroll X Y NOTCHES, move, drag X Y X2 Y2 MS
sandbox.sh frames open 8 120  # eight captures 120 ms apart, for an animation; a geometry may follow
sandbox.sh deploy island/Island.qml   # a file of the tree's shell over the installed one
sandbox.sh restart            # down and up at the output's size, so the shell reads it
sandbox.sh logs 100           # the shell's log
sandbox.sh verify             # Hyprland --verify-config on the installed Lua
sandbox.sh verify --trace 'hl.window_rule('   # the same, and each hl.* call the Lua made that matches
sandbox.sh suites quick-resume components   # suites in the box: each one's status and tally
sandbox.sh suites --summary installers qml theming   # a line each, what it found, and a count
sandbox.sh mutate quick-resume mutations.json   # a suite over a copy of the tree, as it is, then once per mutation
sandbox.sh gate               # CI's gate for HEAD, as a fresh `ci`, compared with tools/ci/gate-baseline.txt
sandbox.sh sync               # SANDBOX_TREE made the JayOS checkout's, by content, and its HEAD where it is a clone
sandbox.sh fullrun            # sync, then apply, check and the gate, each status and the gate's lines sorted
sandbox.sh probe 60           # what the idle shell starts and spends in a minute
sandbox.sh startup            # the shell started again: its time to configuration and first frame
sandbox.sh renders 60         # frames each window drew in a minute, after startup
sandbox.sh packages           # what the image lacks of its list, which packages install adds
sandbox.sh pad input on       # a DualSense's event node for the pad daemon; then restart, and pad press south
sandbox.sh pad pulses         # the rumble the daemon uploaded, played and erased on it since the restart
sandbox.sh hyprctl binds      # full mode only
sandbox.sh doctor             # qs_manager.sh doctor, inside
sandbox.sh exec fish --version   # any command inside, in /src, as the box's user
sandbox.sh check              # ./install.sh --check inside
```

**Podman runs it, and nothing else does**, since 2026-11-21, when everything
moved to Podman. Rootless or
rootful, as `podman info` says. `SANDBOX_ENGINE`, which once chose between two
engines, is gone, and a verb refuses one still set to anything but `podman`,
naming it. The one place another name stays is the registry: the image is
built on `docker.io/library/archlinux:base-devel`, and docker.io is the
registry Arch's official image is published to, not an engine.

**It runs as you, never as root.** The container's user has your uid, so what
it writes in the mounted tree is yours. As uid 0, `install.sh` refuses to run
and `tools/test-installers.sh` counts its root-guarded blocks as skips, so
`sandbox.sh` refuses `SANDBOX_UID=0`. On a host where you are root,
it takes the uid that owns the tree, since 2026-11-27, and `SANDBOX_UID`
names another. The two modes give that uid to
the box differently. Rootless Podman maps you to it with
`--userns=keep-id:uid=<uid>,gid=<gid>`, so the tree you own is the box user's.
Rootful Podman has no user namespace to map into, and `keep-id` maps the
caller, which is root: `podman run --userns=keep-id` said `uid=0` as root on
2026-11-21, so rootful takes the uid by `--user` instead.

**Every verb inside runs as the box's user**, `jay`, by name, whatever
Podman would default to, and under a login's umask, 022. A container made
another way can default to root, and one exec as root left a root-owned file
in `~/.config` that the next `install` could not copy over ("could not copy
quickshell/", 2026-11-21). The person inside cannot give such a file back, as
only root holds CAP_CHOWN, so `install`, `up` and `restart` first give every
path under the user's home back to them as the container's root, and say
which. An exec typed by hand runs under the container's own umask, which
Podman gives every exec: 022 unless the container was made with another
`--umask`, rootless and rootful alike on 2026-11-21. The session still takes
022 from 0000 for what it starts, for a container made with that umask. The
image's own fix for an exec under 0000, a file read through `BASH_ENV`, was
for the other engine and went with it.

**The image is held to its package list.** `create`, `up` and `restart` say
which packages of `sandbox/packages.sh` the container lacks, and
`packages` lists them, exiting 1 where any is missing. `packages install`
adds them as the container's root, with the upgrade pacman needs beside
them, where the mirror can be reached, and starts the session again after
it where the shell was up through it, since 2026-11-30: a shell left running
holds the old Qt and PipeWire mapped and loads the new ones only as it first
needs them, and the one record of the box's Quickshell spinning came after
such an upgrade (below, *A pad's walk*). `build` makes the image again. Until
2026-11-21 nothing compared them: wtype joined the list on 2026-11-19 and the
image in use was built on 2026-11-16, so in every round since its seat had no
keyboard, and `up` said nothing of it. `up` says so now too.

**The runtime directory is a tmpfs**, as a login's `/run/user` is, mounted by
`create` at `/tmp/xdg-runtime`, the user's, mode 0700, exec allowed for the
pointer the session builds there. Podman's `U` option gives it to the user:
Podman refuses `uid=` and `gid=` on a tmpfs ("unknown mount option", Podman
4.9.3), and `U` mounted it `uid=1000,gid=1000` in both modes on 2026-11-21.
On the image's overlayfs `tail -F` polls
once a second, and every pad surface that reads the controller's event file
answered up to a second late. Measured in a box on 2026-11-21, from an append
to `tail -F` printing it: 508 to 629 ms on the overlayfs, 2 to 9 ms on the
tmpfs. A container made before is said by `up`, and `destroy` then `create`
give it one.

**A box of your own beside another** is `SANDBOX_NAME` and `SANDBOX_TREE`:
a container of that name, hosted by that name, over that tree. It has build
caches of its own unless `SANDBOX_VOLUMES` names a box whose caches it
shares, which spares it a cold `rust/target`, the slowest step of a first
`install`.
`destroy --volumes` refuses another box's caches. Where its tree is a copy
rather than the checkout being edited, `sync` brings the checkout's changes
into it, and `fullrun` syncs before it runs. A tree that is a linked
worktree has its git directory in the main checkout, outside `/src`, so
`create` mounts git's common directory at its own path too, and git in the
box reads the history. A box over a copy with no history failed
`tools/test-commit-format.sh` and the suites that ask git (2026-11-21).

**The tree is mounted, never cloned, and must have its whole history.**
`tools/test-commit-format.sh` reads the commit that added the commit-format
rule from `git log`, so a shallow clone is refused by name (`git fetch
--unshallow` mends one). It was `ts/test/parity.mjs`'s need until that suite
was retired on 2026-11-17.

**Root steps are deferred, as with no terminal anywhere.** `install` runs
`install.sh --apply` with no terminal, so every step that needs root says it
was put off, exactly as `update.sh`'s run does. The container is for what
`install.sh` does as you; `/etc` is the VM's.

**A change to the shell is installed, then drawn.** `install` copies the tree
into the container's `~/.config`, as on the machine. A file moved or removed
there was not picked up by the running shell until `down` and `up` (seen on
2026-11-16), so restart the session after one. A change to
`sandbox/session.sh`, or to anything else under `sandbox/`, needs neither:
the box runs the copy `sandbox.sh` delivers wherever it differs from this
repository's (*Which JayOS, and where the sandbox's files run*), so a
rebuild of the image is for its packages alone.

**An edit is deployed, then the session restarted.** `install` takes
minutes; `deploy <path>...` copies the named files of the tree's
`config/quickshell` over the installed shell's, refusing an absolute path or
one with `..` in it before it copies anything. `restart` brings the session
down and up again at the output's size, which a plain `down` and `up` reset
to 1920x1080. A restart is what makes the shell read the file: a popup a
live session had built kept its old component after the file under it
changed (the network popup's, on 2026-11-18). Quickshell reloads on the
copy all the same, and a reload reads the stay-awake switch back from its
files: `deploy` waits for the reload's "Configuration Loaded" and turns the
idle cycle off again after it, as `up` does after its start, each call read
back from the shell's `idle status` until it holds (`keep_awake`), so the box
does not lock itself ten minutes on. `up` also clears a socket a
dead sway left beside a lock nobody holds. libwayland names a compositor's
socket by the first `wayland-N` whose lock it can take, so a sway started
after one that was killed came up under the dead one's name, which `up` had
already noted, and `up` said sway did not start over a sway that had. That
happened after a container restart on 2026-11-18.

**A pointer is made, since sway's headless output has none.** Its seat has
no input device, so `swaymsg seat seat0 cursor press button5` reports
success and nothing scrolls (run on 2026-11-17): a surface could be opened
and drawn, but not scrolled, clicked or held, and a control below a page's
fold or a key's pressed state could not be seen. `pointer` sends the wlroots
virtual pointer protocol, which sway takes as a mouse, from
`sandbox/pointer.c`: the protocol's two interfaces written out by hand,
so the image needs no copy of its XML, built at its first use into the
session's state and again whenever the source is newer. Coordinates are the
output's pixels. It exits 2 with no compositor, and 1 for a verb it does not
know. `drag X Y X2 Y2 MS` presses at the first point, moves to the second in
16 ms steps and releases there, all in one run, since each run's device is a
new one and a press does not outlive it. A press and a release in place had
never shown that the island's mixer made its rows again under a held slider;
a drag did. `hover X Y MS [X2 Y2 MS2]...` rests at each point for its
milliseconds, gliding from one to the next over 120 ms, all on one device,
since 2026-11-25: a `move` ends with its run, sway sends the shell a leave
as the device goes, and a hover had ended before a shot could be taken, so
no tooltip was ever drawn. Run in the background, it holds the pointer while
`shot` takes what it is over: the control room's folded sidebar, whose
tooltip said the next page's name and stayed by the first icon.
`frames <name> N MS [X,Y WxH]` takes N captures MS apart into
`~/.cache/jayos-sandbox/shots/frames-<name>/`, for an animation that one shot
after it cannot show.

**The output takes any size.** `size WIDTHxHEIGHT` resizes sway's headless
output through the IPC socket of the sway the sandbox session started, and nothing
else's, and the shell redraws for it. Support for 16:9, 21:9 and 11:9, added on
2026-11-17, was walked at 2560, 3360 and 1760 by 1440 this
way (docs/features/MONITORS.md, *The shell on each half*). In full mode
Hyprland's output is its window in sway, which this resizes; that has not been
run here.

**It is kept awake.** The shell locks after its idle time, as on the machine,
and its lock screen wants a password no one can type in a sandbox, so `up`
turns the bar's stay-awake switch on through `ipc call idle disable`. `ipc call
idle enable` brings the idle cycle back, for a run that is about it.

**Its start and its frames are measured.** `startup` stops the shell and
starts it again as `up` does in shell mode, with Qt's render loop logging
every frame and Quickshell stamping each line, and says the milliseconds from
its exec to its configuration, to its first frame, and to the first frame
that took any time to draw. `renders [seconds]` then counts the frames each
window drew over the window, and the milliseconds they took between them,
which is what a surface at rest costs. Both were scripts the performance
rounds of 2026-11-20 kept outside the tree. The log stays on until the next
`up` or `restart`.

### What it keeps of CI's container

The box is built on the image CI's gate job runs in, Arch's
`archlinux:base-devel`, and three things about it are kept as CI has them,
on purpose, since a box that differed there would pass what CI fails:

- **No `/etc/machine-id`.** The image has none, nor has CI's container, and
  nothing the image or the session runs makes one. libdbus treats a missing
  machine ID as a failed check that ends the process asking, and
  `jayos-screensaver` ended so whenever a client asked it for the machine's
  ID: the box's full check found it, as CI's would have. A box with an ID
  would have passed over it.
- **`awk` is gawk**, Arch's, as in CI, where a host's may be another awk.
  gawk reads the escapes in a value handed over with `-v`, and three of
  `tools/test-screensaver.sh`'s cases found nothing in the box for it, a
  pattern given that way reaching gawk as an empty group; the suite hands it
  over through the environment now.
- **`rm` is coreutils' own**, with nothing in front of it, as CI's is. A host
  that puts a guard of its own before `rm` fails suites that remove what
  they made, and those pass in the box as they pass in CI.

`tests/test-sandbox.sh` holds the first: no file of the image's or the
session's makes a machine ID.

### Two modes, chosen by the device

| mode | when | what runs |
|---|---|---|
| full | `/dev/dri` holds a render node, passed in with `--device` | sway headless, Hyprland nested in it, the shell under Hyprland, as on the machine |
| shell | none does | the shell straight on sway headless, drawn by llvmpipe |

Hyprland cannot start without a render node: as a client of a parent
compositor, Aquamarine still allocates through GBM, and with no `/dev/dri` it
aborts with `CBackend::create() failed!`. In shell mode the layer surfaces,
fonts, IPC and every page are the machine's, but workspaces are empty,
Hyprland's IPC is absent, and pages that ask Hyprland say they could not.
Every line printed in that mode says so. `SANDBOX_MODE=shell` forces it.

### Sound, and the shell's own packages

`up` starts PipeWire, WirePlumber and pipewire-pulse, as the session's user
units do on the machine, and gives them two outputs, *Speakers* and
*Headphones*, and a *Microphone*: null devices, so nothing plays, and every
surface that draws a device has some to draw. `SANDBOX_AUDIO=0` leaves the
server out. `audio add <description>` adds an output under that name, for a
surface that looks for one: `audio add WH-1000XM5` brings the volume popup's
headset card, offering the headphones' setup, with no headset (`audio drop`
takes it away). `audio play <application>` plays silence from `/dev/zero`
under that application's name and icon, so the island's mixer and the
volume popup's Streams tab have streams to draw, and `audio stop` ends that
one. `audio` lists each stream's level and mute, which a drag is checked
against. `down` ends the streams with their server, and `play` trusts only a
stream the server lists: one whose server a restart took away lived on
unheard, and was said to be playing.

Those devices reach the volume popup only through `jayos-audio-state`, from
the jayos-audio package, which no container stage installs: without it the
popup says *The jayos-audio package is not installed* and lists nothing.
`package <name>` builds one of the shell's own packages -- jayos-audio,
jayos-bluetooth, jayos-sony-xm5, jayos-moonlander, jayos-video,
jayos-todoist, jayos-bitwarden or jayos-localsend, since 2026-12-08 every one
the checkout pins a release of -- from the recipe the JayOS checkout pins, as
bootstrap does and the shell's own Install builds the last five: the recipe's missing dependencies installed first, then
`makepkg` in a copy of it as you, then `pacman -U` as the container's root.
jayos-audio's first build compiles DeepFilterNet: 7 min 20 s here, on
2026-11-16. The package is kept in the cache, so a container made again installs it
without building it. `up` again afterwards.

`check` runs every command under a login's umask, 022, whatever the container
was made with: under an exec's 0000 every file a suite wrote was
world-writable, and two suites failed on it (2026-11-16). It hands the session's sound server, where it
answers, to the suites that want a real one, and nothing else of the
session's: `tools/test-volume-popup.sh`'s live leg moves levels on null
devices of its own there and puts the defaults back, and is a counted skip
anywhere no server is named.

### The network, stood in for

A container has no Wi-Fi card, no NetworkManager and no BlueZ, so the network
popup and the Bluetooth page each drew one state, *nothing here*, and their
design could not be iterated on (2026-11-18). `up` starts the shell with its
two helper directories, `QS_BIN_DIR` and `QS_PKG_BIN_DIR` (`Paths.qml`),
pointed at directories of links the sandbox session makes. Every helper is a link to
the real one, except jayos-wifi-scan, jayos-eth-status and jayos-bluetooth:
those are the stand-ins in `sandbox/standins/`. A stand-in answers from
the state `network` chose and runs the real helper where none is chosen, or
for any other verb. Nothing installed is written over, so `check` reads the
machine as `install` left it. `SANDBOX_STANDINS=0` starts the shell without
them.

| `network` | states, in `sandbox/network/` |
|---|---|
| `wifi` | `connected`, `disconnected`, `crowded` (24 networks), `empty`, `off` |
| `wired` | `connected`, `unplugged`, `absent` |
| `bluetooth` | `two` (two connected), `one`, `none`, `off` |

`network` alone says what is chosen, and `network real` takes every choice
away. The Bluetooth stand-in answers each command the popup sends with an ok
by its id, and its `daemon` waits as the real one does. A connect, a
password or a pairing reaches nothing, so whatever happens after one is read
evidence.

### A pad and a posture, stood in for

The bar's console pills, the lock's pad hints and the touch bar all follow
two things a container does not have: a pad, and the Surface's tablet-mode
switch.

- **`pad <state>`** hands `jayos-controllers`' stand-in a snapshot from
  `sandbox/pads/`: a DualSense, an Xbox pad, or both. The stand-in's
  `--watch` writes the state file every two seconds, the chosen state or the
  real helper's snapshot. Its `--events` says a pad arriving and leaving as
  the state changes, which the shell announces and reads the pad's family
  from.
  - Both are the stand-in's own whatever is chosen, since the shell starts
    each once. A watch that handed itself to the real watcher at start never
    saw a later choice, and the bar drew whatever an earlier session left in
    the file. An events stream that said nothing left an Xbox pad drawn with
    a DualSense's buttons for five minutes.
  - `pad real` takes the state away.
- **`cpu <state>`** builds a CPU's `/proc/cpuinfo` and sysfs from
  `sandbox/cpu/` -- a Ryzen 9 7950X, or an Intel i7-13800H hybrid with
  thermald and intel_lpmd installed -- which `jayos-cpu`'s stand-in hands the
  real helper as `QS_CPU_ROOT`. A cloud VM's CPU has no cpufreq, so the
  Processor page was hidden there. The stand-in is a program of its own: the
  session's helper directory links the installed helpers, and a stand-in
  written there with `>` went through the link and over the installed binary.
  `cpu real` takes the state away.
- **`monitors <state>`** gives the Monitors page displays to arrange. In shell
  mode there is no Hyprland, so `hyprctl monitors -j` answered nothing and the
  page drew no arrangement. `sandbox/monitors/` holds that answer for two
  displays side by side, a laptop with one above it, and one alone, and a
  stand-in `hyprctl`, first on the shell's PATH, gives it. What an Apply sends
  is written to the session's `net/hyprctl.log` and answered "ok". Everything
  else goes to the real `hyprctl`. `monitors real` takes the state away.
- **`posture tablet|laptop`** writes the word `hypr/tablet-mode.sh` writes
  from the switch, `on` or `off`, where the bar reads it, and `posture real`
  removes it.

### A pad's walk through a surface

**`walk <id> [arg]`** walks a surface as a pad does
(`sandbox/padwalk.py`, whose header has the whole account): the
`move`, `select` and `back` lines `jayos-osk-controller` writes, appended
to the shell's event file, and after each step the focus as the shell says it
through `quickshell ipc call shell padFocus`. That answer is
`SpatialFocus.report` as JSON: every control the walk can land on, by type,
label, place in the tree (a list's row by its index) and box, and where the
focus is, whether it is shown, which control it is or is in, and how it is
drawn, a FocusRing, a box of its own or Main.qml's ring round a pointer's
control. It changes nothing in the surface. A capture shows a ring and
nothing of a step that left the focus nowhere, so a walk by hand missed
exactly what a pad is stopped by.

- Each read is taken once the shell says the surface has settled, since
  2026-12-01: the answer's `settled`, and `waiting` where it has not --
  `opening` while its frame moves, `loading` while a Loader builds or the
  control room's page waits out its grace, `probing` while a page's own
  probe is still to answer, `stepping` while steps are still to take,
  `layout` until its controls' boxes and focus have stayed the same over
  three frames drawn (`PadSettle.qml`), the shell asking for those frames
  while a walk asks, and, last, `polling` while a page asks again with its
  last answer still drawn. After an open the walk waits for all of it; after a
  step, for all but the layout's frames, which every ring and scroll moves,
  unless the step set the frame moving, a page loading or a probe asking,
  whose answers then come in under the reads. A probe is said by any item,
  or any object an item holds, with `padProbing` true: a `Probe` says it
  while its first check is out, so every page that keeps its answer in one says it
  with no line of its own, and a page that asks a helper with no Probe says
  it on itself, as `IntegrationPage.qml`, `SecureBootReader.qml` and six of
  the control room's pages do, since 2026-12-02. A poll is said the same way
  by `padPolling`, which a `Probe` says while it asks again and the three
  pages that poll a helper with no Probe say of their own, since 2026-12-02:
  it is waited for after an open, a South or an East, which can ask one, and
  not after a move, which asks nothing, so a poll a move meets is the
  page's own timer's, and there is always another to come. Said as a probe,
  a poll held a walk of a page that asks every few seconds at what each
  check took, at every step that met one. The summary says the walk's
  seconds, and the notes what waiting for probes and polls cost it and how
  many moves met a poll. Walked so in the box at 2560x1440 with the pad's
  sounds off, since 2026-12-02, each of the thirteen control room pages
  that poll and the Troubleshoot page reaches every control it draws with
  no fault, the Security page given 1,800 s and the Troubleshoot page
  2,700 (`SANDBOX_WALK_BUDGET`), once the four faults those walks found
  were fixed (`docs/REVIEW.md`, *A chip named by its row, each entry
  pressed under each chip, and the polling pages walked*). The Trackpad
  page's device scan answered after the shell had said it settled, and moved the page
  under the walk's steps. A probe still out after a whole settle wait is
  said once and waited for no more in that walk, so a page that asks a slow
  helper at every open, as the Troubleshoot page asks the doctor, is not
  walked at a settle wait a step. No control is counted from a
  read taken before it has settled: read as the control room opened again,
  the Trackpad page's grid stood at other places in the tree, at another
  size, and each of its chips was counted twice. Before, it waited for two reads alike 0.2 s apart, which
  the box's slow drawing gave part of the way through the control room's
  opening: on the Trackpad page the paths from a fresh open landed
  elsewhere the next time, and most of the page's controls were said never
  reached, each of which steps by hand reached. `--settle-wait` sets how
  long a read waits, ten seconds unless given, and a shell that says
  nothing of it is read as before.

- From the focus the surface opens with, each control reached is walked
  from in the four directions, breadth first. A control is reached again by
  the steps seen to lead there, the step back the way it came, and opening
  the surface again and replaying the moves that first reached it. Then
  South is pressed on each control and East from each. What South opens and
  leaves the rest in place, a menu, a list or an editing mode, is walked a
  level down the same way, and come at again through what opened it, South
  pressed once the focus is on that and on nothing else, since 2026-12-01.
  A replay before it pressed South wherever its moves landed, and a press
  that changed the surface sent them elsewhere: the battery popup's Clear
  all emptied the notifications, every move from a fresh open landed on
  another control, and the order menu's entries were said never reached.
- A menu that offers what one walked before -- the same controls with the
  same words, as each of the Trackpad page's gesture chips opens the
  control room's one dropdown on the same actions -- is that menu drawn for
  another control, since 2026-12-02. Each entry is pressed and backed out of
  under the first control that opened it. Under each later one each entry is
  still stepped to, since a menu drawn lower on a page has less room and can
  leave an entry out of view or unringed there alone, and pressed: each is
  come at from the one pressed before it, in the list's order, by the steps
  the first menu's walk saw lead there, and where each press under the first
  control left it saying another value, as a dropdown's chip says the one it
  holds, the same press under a later one must leave it saying the same. An
  entry whose press did nothing under the first is said there alone. East is
  tried from one entry, which says this control's menu can be left. A menu put away by a press or an East, with
  the focus back on its opener and the surface as it was, is come at again
  by South there rather than by opening the surface again; and a menu whose
  entries are a list's rows has the rows the list makes as it scrolls as
  well as those it made as it opened, where the two-finger pinch's lists,
  drawn lower, made ten of their twelve rows, and the walk stepped to one of
  the others and pressed nothing there, and never reached the first,
  *Nothing*. Only after a step, which is what scrolls a list, since
  2026-12-02: after a press the list can hold another listing, as the file
  browser's does after Up or a folder entered, whose rows no walk from the
  level's opening comes to, and under the SSH page's *From a file* four
  rows and a breadcrumb were said never reached. Before, every entry under
  every chip was pressed and backed out of, each at the cost of an open, and the Trackpad page's walk ran out
  of its 900 s, and of 2,700, in those menus after every control had been
  reached. Pressed one after another under each later chip, as now, at
  2560x1440 with the pad's sounds off, the page's walk reached its 28
  controls in 686 s, 2,616 steps and 42 opens, where one press under each
  later chip took 641 s, 3,026 steps and 42 opens.
- Faults are a control never reached, a step that leaves the focus nowhere
  or on something hidden, a control reached with no ring or mostly out of
  view, a trap, a move that closes the surface, South that does nothing or,
  in a menu like one walked before, leaves its opener saying another value
  than the same press did there, and East that closes the whole surface
  from a level down. A control is named by its type, its words and the
  words of the items around it, two at most (`SpatialFocus.rowOf`), since
  2026-12-02: a dropdown's chip says the value it holds, which the walk's
  presses change, and the Trackpad page's chips were named by the action
  each held as the walk ended, two that held one action by one name. A
  choice's words are its name, whose Text the page draws above it: the
  walk named the Processor page's governor by its first pill,
  *Performance*, a value its own Left and Right change. Notes are East's
  outcomes, a hold tapped, a surface that walks its own actions by a
  highlight (the setup wizards), a field that takes every arrow for a
  highlight it moves (the launcher, the emoji picker), and a state the
  replay did not reach again. Exit 0, 1 for a fault, 2 where nothing was
  walked: no shell answering, or a surface that reads the pad itself (the
  quick launch, the controller's and Secure Boot's wizards).
- **`walk settings <page>`** walks one control room page. **`walk all`**
  walks every surface, the control room's sidebar once (`--only sidebar`),
  and each page with the sidebar left out (`--leave sidebar`), each report
  kept as JSON and copied to `walk/` beside the shots. A surface's walk
  stops after 900 seconds, and `SANDBOX_WALK_BUDGET` in the box's own
  environment changes that: a verb from the host does not hand it in, as
  it hands in `SANDBOX_SIZE` and the session's other settings.
- South is pressed on everything but what ends the session or the shell and
  the two switches that stop the shell reading the pad's events (the control
  room's *Controller keyboard*, the network popup's *Keyboard*), after which
  the press that turns one back is never read. Each says so itself, by an
  `ends` property on the control or an item around it, which the report
  hands on with each control (`SpatialFocus.endsOf`), since 2026-11-30: the
  walk read a list of words before, and pressed the battery popup's log-out
  glyph, which has none, while it left *Lock key popup* and *Music on the
  lock screen* unpressed. `--south-skip REGEX` adds words, for a walk by
  hand. A switch pressed is pressed again, and `settings.json` is put back
  after each surface, since a press that folded the sidebar folded it for
  every page after.
- With a pad stood in (`pad dualsense`), or every step reads as unringed:
  the rings show for a pad connected. On 2026-11-30 the box's Quickshell,
  built against Qt 6.12.0 and run on 6.12.1 after `packages install`, once
  spun on `QSocketNotifier: Invalid socket` after its sound started, writing
  gigabytes of log and then answering no IPC, so the walk was run with the
  pad's sounds off (`controllerSounds` false). Traced the same day, it did
  not come back: the same Quickshell, started afresh on the upgraded
  libraries, played the pad's sounds through a sound server restarted,
  killed mid-sound and gone, and through the default output switched under
  it; nor with an older libpipewire under the newer modules, nor on Qt
  6.12.0 with Qt Multimedia 6.12.1 on disk, where it said Qt Multimedia was
  not installed and the pad was silent. The one condition left was the
  upgrade under the running shell, which `packages install` no longer
  leaves (docs/REVIEW.md, *The pad audit's leftovers, fish 4,
  and WinBoat's repository*).

### Quick Resume, stood in for

Quick Resume's pill, tiles and card follow a game frozen in a user scope and
Steam's library, and a container has neither.

- **`game <state>`** hands `jayos-game-freeze`'s and `jayos-steam-library`'s
  stand-ins a state from `sandbox/games/`: one game, two, one with no
  cover, or one with a long name. Each game's `ago` becomes its `since` as the
  state is chosen, and each library entry's two colours become a 300 by 450
  PNG cover, so the shell has art to draw. The verb asks the shell to read it
  again at once (`quickshell ipc call quickresume refresh`).
  - The freeze stand-in answers `status` from the state and changes it as the
    real helper would: `thaw`, `quit`, and `freeze <pid> [--appid=N]`, which
    the quick launch's Suspend tile and a hold of Select call. `force-quit`
    ends nothing.
  - `game real` takes the state and its covers away.
- **`scene quickresume`** draws the card. Its screen comes up only over
  Hyprland's focused workspace, which shell mode does not have, so the verb
  copies the installed shell beside `sandbox/scenes/QuickResumeScene.qml`
  and runs that on its own over a drawn frozen frame: the game from the chosen
  state, `focus=0-3` for the button the focus is on, `armed` for Quit's first
  press, and `pad=xbox|playstation|nintendo|generic` for a pad's buttons in
  the footer. Without `pad=` the footer is the keyboard's. A name after them
  names the PNG.
  - There is no blur behind it, which Hyprland's rule gives the real screen,
    so its glass over a bright frame is not judged here.

### Glass over a photograph

The box's screen is black under the shell. sway has no `swaybg` there, and
the shell's own wallpaper is awww's, which the image does not carry. Glass
over black shows nothing of itself, so the audit of 2026-11-22 drew every
surface and every page over a photograph, through a second Quickshell on the
background layer started by hand. `backdrop` is that Quickshell, from
`sandbox/scenes/Backdrop.qml`: an image on the background layer of
every output, under the bar's zone as a wallpaper is.

- `backdrop photo` is the photograph the tree ships as its default
  wallpaper, `share/wallpapers/sunset-by-the-pier.jpg`, under CC0
  (`share/wallpapers/PROVENANCE.md`), read from the mounted tree.
  `backdrop <image>` copies a PNG, JPEG or WebP from here into the box
  first. `backdrop` alone says what is up, `status` names it, and
  `backdrop off` ends it.
- It lasts until `backdrop off` or `down`. `restart` and `startup` stop
  every Quickshell and start it again after.
- `shot`, `pages` and `surfaces` take `--over <image>` or `--over photo`
  for one capture, and put back the backdrop that was up before it, or
  none.
- A capture over an image always holds something, so `shot` says so under
  its verdict, and `accept` counts no capture while one is up.
- Run in the box on 2026-11-23 under a sway of its own: the photograph
  under a translucent pane, 95,289 colours where the pane over black had 34.

### What a check is driven with

The verbs this section names were each a script kept outside the tree
until 2026-11-19, and the lessons they taught are in them now.

- **`suites <name>...`** runs `tools/test-<name>.sh` for each in the box and
  says each one's exit status and the line its tally ends on, keeping the
  whole output under the session's state. It exits as a suite does: 0 when
  every one passed, 2 when none failed and one could not run, 1 otherwise.
  **`suites --summary <name>...`**, since 2026-12-03, is for a long list
  read at a glance, as a helper kept outside the tree printed it: for each,
  its status and the last line that says what it found -- its tally, a
  failure, a skip or why it could not run, since a suite that could not run
  prints no tally -- or its last line where none does, then one line that
  counts those that passed and names each that failed or could not run. Its
  status is the same.
- **fish 4 over `config/fish/config.fish`** runs in the box's gate, and in
  `suites terminal-shell desktop-extras devtools theming`, since 2026-12-01:
  fish, fzf, zoxide and eza are in the image's list (the JayOS checkout's
  `tools/ci/packages.sh`); before, each such run installed them by hand and
  removed them after it. install.sh installs them as root,
  which the box defers as CI does, so the box prints CI's lines less what
  those four move, and the gate sorts each as the box's: the optional
  programs' line and the terminal's tools' deferred install name them in CI
  and not in the box, and the skips of the cases that want them are gone.
  The first run by hand, on 2026-11-30 under Arch's fish 4.9.3, found
  config.fish clean and one case of `tools/test-desktop-extras.sh` that took
  the machine's own bat for its absence (docs/REVIEW.md, *The pad audit's
  leftovers, fish 4, and WinBoat's repository*). starship, fastfetch,
  tealdeer and bat, which that run had beside them, stay out: no case waits
  for them.
- **`mutate <suite> <mutations.json>`** runs the suite over a copy of the
  tree, first as it is, then once for each mutation in the file -- a list
  of `{"name", "file", "old", "new"}`, `old` occurring in `file` exactly
  once -- and says caught, missed or not applied for each. The baseline comes
  first because a suite that already fails "catches" everything: a stand-in
  that did not compile did that once. The copy shares `rust/target` and
  `ts/node_modules` with the tree, and the mounted tree is never changed.
- **`gate [ref]`** is CI's gate job for a commit (`sandbox/gate.sh`):
  the commit cloned into `/work/jayos`, `ci`'s home emptied but for the build
  caches, what the commit's lockfiles name fetched into them through the
  proxy, the job's apply, check and jayos-check with no terminal, and
  `tools/ci-gate.sh compare` against that commit's baseline. `ci` is a user
  the image makes; no script may make one. Run it in the foreground, or under
  `setsid`, never `nohup`: nohup's ignored SIGHUP reaches every suite the gate
  starts, and `tools/test-pad-setup.sh`'s case that sends one hung a run.
  It writes the lines as `tools/ci-gate.sh baseline` would to
  `/work/baseline.txt`, for a change that moves one to record them from.
  - The box is not CI's container: what the image has that CI's does not,
    and the namespaces the host gives it, move lines too. Those are the
    box's, and the baseline stays CI's. Since 2026-11-23 the gate sorts its
    differences into the two, and exits on the second alone: 0 where every
    line that moved is the box's, 1 where one is not, and 2 where nothing was
    compared. The box's own are a closed list in `sandbox/gate.sh`,
    each with its reason: the optional programs only the image installs
    (wtype), the counts of packages to install and of checks that could not
    run, a skip naming a user or mount namespace, setpriv or a cgroup, a
    check's tally of its skipped cases, and a skip CI prints for want of a
    package `HARNESS_ANSWERS` in `sandbox/packages.sh` names, with,
    where that skip was a whole check's, the check's own `ok` that the box
    prints in its place and that begins with the skip's subject: Firefox's,
    since 2026-11-27, the first check a package runs whole. And, since the
    same day, a line CI prints that such a package turns into another,
    `HARNESS_MOVES` beside it: Firefox's policy step, which waits for a
    Firefox in CI and defers its root write in the box, a pair only, under
    one label, and either half alone the change's. And, since 2026-12-01, a
    root install put off that names fewer packages in the box, the
    terminal's tools': a pair whose two lines differ only in packages the
    image installs, left out of the box's in CI's order. A count
    pair is told apart by its shape, so a change that moves one is seen in
    the two numbers printed beside it, not in the status: at none, `--check`
    says "nothing to fix" and `--apply` "everything checks out", and each
    pairs with CI's count. Anything else, a
    `fail` line or a check's problem among it, is the change's: the first run
    on 2026-11-19 found the volume popup's harness broken by that day's
    quiet-microphone hint, which no suite run since the change had covered.
    What `package` installed moves lines the list does not know, jayos-audio
    among them, so a box with one installed sorts those as the change's,
    and so does anything put there by hand: on 2026-11-27 a Zen unpacked
    into `/opt` to read its schema made the Zen policy step speak, until it
    was taken out.
  - `sandbox/gate.sh --sort <baseline> <log>...` sorts logs a gate
    left, anywhere and as anyone, through the same `tools/ci-gate.sh compare`.
  - Behind a proxy, since 2026-12-03, cargo's registry and pnpm's store are
    filled first, as `ci`, with `cargo fetch --locked` and `pnpm fetch`
    through the proxy that `sandbox.sh` hands the gate. CI's runner reaches
    the registries itself, and `arch-setup.sh`'s `as-person` drops the proxy
    with the rest of the runner's environment, so the box's apply had said
    "pnpm install failed" where CI's installs, and every suite that reads
    `ts/node_modules` skipped after it: lines no change had moved. The
    steps' own installs find everything in the caches and print CI's lines.
    A fetch that fails is said, and the steps go on to say what it left out.
    pnpm's fetch writes a virtual store and the record an install leaves
    under `ts/node_modules`, which install.sh read as an install of the
    lockfile, so it installed nothing and the build found no Rolldown: the
    gate removes the `ts/node_modules` the fetch made, and keeps one that
    was there before it.
  - It runs under a runner's umask, 022: an exec's is 0000, and the first run
    checked the clone out world-writable, which the login guard's suite
    failed on.
  - Its clone has every branch and tag `/src` holds, as CI's checkout of
    every branch has them, and `fullrun` gives `/src` the checkout's first.
    A clone of `/src` alone had this branch's history, and
    `tools/test-browser-prefs.sh`, which reads five versions of a file from
    git, found three there (2026-11-27).
- **`sync [checkout]`** makes the tree the box mounts match a checkout, this
  one by default, by content. The tree is `SANDBOX_TREE` where that is set,
  and else the one the container's record names at `/src`, which `sync` and
  `fullrun` read since 2026-11-27, where both refused until `SANDBOX_TREE`
  named it by hand: every file git tracks and every one it does not but
  also does not ignore, copied where its bytes, its link or its executable
  bit differ, and each file an earlier sync copied that the checkout has
  dropped since removed, with the folders that removal leaves empty, up to
  the tree's top, since 2026-12-03: git tracks files alone, so a crate a
  package took away stayed an empty folder in the box, and
  `tools/test-counts.sh` counted nine crates there over a checkout of
  eight. A folder the checkout has, or that holds anything, stays. Nothing
  else is removed. Its list is kept in the
  tree's git directory, where no suite listing the tree's files reads it. On
  a root host what it copies, and the folders it makes, are given to
  `SANDBOX_UID`. It is for a box over a tree that is not the checkout being
  edited, as a shared box's is: a copy of `git status`'s files alone left
  every change committed since out of the box (2026-11-22). Since
  2026-11-28 it then moves the tree's HEAD to the checkout's, as `fullrun`
  does, wherever the tree is a clone of the same repository, its HEAD a
  commit the checkout knows: a suite that reads git's history read the one
  the last `fullrun` left, and `tools/test-installers.sh` failed in the box
  over a sum a later commit added. A tree of another repository's, or one
  with no git, keeps its HEAD.
- **`destroy`** names the tree the box mounted, with the `create` that makes
  it again over that tree, since 2026-11-28: once the record is gone nothing
  remembers it, and a plain `create` mounts the JayOS checkout. `create` and
  `build` stop where the box's user would be root, since the same day; they
  printed the refusal and went on with an empty uid.
- **`fullrun [outdir]`** is the whole run a change is held to, as it was
  done by hand through 2026-11-22, in this order:
  1. `sync`.
  2. The tree's HEAD moved to the checkout's, so the gate clones the commit
     being tested.
  3. `/work` cleared, so the gate starts from a fresh clone.
  4. `./install.sh --apply` and then `--check` as the box's user with no
     terminal, the check the `check` verb's own.
  5. `gate`.

  Each exit status is printed, and the gate's differences come back sorted. The logs land in `outdir`, `~/.cache/jayos-sandbox/fullrun/`
  and the time by default: `apply.log`, `check.log`, `gate.log`, the gate's
  three step logs under `gate/` named as `tools/ci-gate.sh` labels them, and
  the lines `baseline` would write. It exits 0 where apply and check exit 0
  and every line the gate moved is the box's, 1 where either fails or a line
  is not the box's, and 2 where the gate compared nothing. It refuses a box
  that mounts another tree at `/src` before it runs anything there. It takes
  about an hour and a half: by the logs' times of the last run by hand, on
  2026-11-22, the check took 48 minutes and the gate 52.
- **`verify --trace [pattern]`** parses a copy of the installed configuration
  with `sandbox/hl-trace.lua` in front of it, which logs each `hl.*`
  call before handing it to Hyprland: what a window rule matched and set,
  not only that the Lua parsed. The installed files are left alone.
- **`probe [seconds]`** counts the processes started over the window, by
  command, and the CPU the shell and the pad daemon spent. New means not in
  the snapshot taken first: `/proc/loadavg`'s last pid is the host kernel's,
  not the container's.
- **`pad input on`** gives the pad daemon a DualSense to read: a FIFO under
  the session's state with the sysfs files it reads a pad by, handed to it
  through `QS_INPUT_ROOT` from the next restart. **`pad press`** and **`pad
  hold`** write evdev frames into it, each with its report, so a press goes
  through the daemon rather than around it. The session holds the FIFO open
  for writing while it is up: with no writer it reads as end of file at once,
  and the daemon spun on it, a whole core (`probe`: 371 ticks in five seconds,
  and 1 with a writer). `pad input off` takes it away.
- **The node is a DualSense's, rumble and all**, its product 0ce6 and
  `FF_RUMBLE` among its force feedback, so the daemon plays the keyboard's
  pulses on it (docs/features/CONTROLLER.md, *The keyboard's pulses*). A FIFO
  takes no ioctl, so `pad input on` builds `tools/lib/ff-record.c` beside
  it, and from the next restart the daemon is started with it preloaded,
  through a script in its place under `QS_BIN_DIR`: it answers `EVIOCSFF`,
  `EVIOCRMFF` and an `EV_FF` write on the node and writes each down.
  **`pad pulses`** prints what it wrote since the restart, and `pad pulses
  clear` empties it. Not uinput, whose upload protocol would hand a stand-in
  each effect: the kernel the box shares was built without uinput and uhid,
  and loads no modules. Without `cc` or the tree it says so, and the node is
  read as before.

And the container itself: **an init that reaps** is its PID 1 (`--init`,
`init: true` in the compose file), since `sleep infinity` waits on nothing and
some 7,970 zombies built up over a day of suites. **The proxy the host has
now** is handed to every exec, since one on the host's loopback can come back
on another port and the copy from create pointed at nothing. **python-numpy**
is in the image for jayos-audio's `tools/measure/measure.py`, the measurement
behind its DeepFilterNet tables, which runs here against the plugin `package
jayos-audio` installs. **qt6-imageformats** is in it for the movie widget's
WebP posters, which `accept` failed on every run without it. **libglvnd**,
which mesa brings, is named for the EGL and GLES headers
`tools/test-crt.sh` builds its harness against. And, since 2026-11-23,
**python-yaml, qt6-shadertools, dash, archinstall, swtpm, mpv and
xorg-server-xvfb**, for cases the box's full check said were not exercised
for want of each: the JayOS checkout's `tools/ci/packages.sh` says which.
And, since 2026-11-27, **firefox**, which `tools/test-browser-live.sh`
starts headless over the two browser policies and the `user.js` block. And,
since 2026-12-01, **fish, fzf, zoxide and eza**, for the cases that start a
fish (above). And, since 2026-12-03, **shellcheck**, which the checkout's
`check_shellcheck` runs over every tracked script under `./install.sh
--check`: CI's setup installed it apart from the list until then, so an image
built from the list printed a skip where CI prints an ok. And, since
2026-12-03, the box's own beside that list,
`BOX_ONLY` in `sandbox/packages.sh`: **cava, typst, tinymist, fwupd,
udisks2, usbguard and imagemagick**, for the cases the box's full check said
were not exercised for want of each, which CI's container goes without.
`sandbox/packages.sh` says what each is for, and why umockdev,
xdg-desktop-portal-kde, podman and the Bibata cursor are left out though a
suite skips for want of each: the AUR alone has the cursor. ImageMagick
came last, once JayOS's `wallpaper_prep.sh` refused a decode ImageMagick
7.1.2 only warns over; with a checkout from before that,
`tools/test-wallpaper.sh`'s cut thumbnail fails in the box, as it would on
a machine with ImageMagick. Each takes effect
at the next `build`, or in a box `packages install` is run in, and until
then `up` says what the image lacks.

**A box that does not answer** is mended where it can be, and said where it
cannot. Podman's record of a container can outlive its processes, as a
restart of the host while it ran leaves it here: Podman reads a restart from
the absence of the `alive` file in its tmp directory, `/run/libpod`, and this
host's `/run` is on its disk rather than a tmpfs, so the file outlives the
boot and the records are never refreshed. `inspect` then says running, every
exec fails with "cannot exec in a stopped container", `stop` leaves it
stopping and `start` refuses it. Every verb that runs inside asks the box to
answer first, and a stopped one is started again.

- **A record that says running, stopping or paused over processes that are
  gone** is ended, since 2026-12-01, and the box started again with its
  writable layer, its volumes and what `packages install` added. Gone means
  the container's process and its conmon both: each read from `/proc` by the
  container's full id, in its cgroup and on conmon's command line, since a
  new boot's processes take the old pids. The record is ended as conmon
  would have ended it: `137` written to `exits/<full id>` under the tmp
  directory `podman --help` gives for `--tmpdir`, which Podman reads as the
  container's exit and `podman start` then takes. That is Podman 4.9.3's
  `checkExitFile` and `handleExitFile` (`libpod/container_internal.go`) and
  `ExitFilePath` (`libpod/oci_conmon_common.go`), read; the repair was done
  by hand in an earlier round, and `tests/test-sandbox.sh` runs each state
  against a stand-in.
- **The file holds the bare number.** Podman reads it with `strconv.Atoi`,
  which refuses a newline, so an `echo 137` there failed every podman command
  over the box with "converting exit status code".
- **A record Podman cannot read**, as such a file makes it, is said in
  Podman's words, and not as a box that is missing: `podman container
  exists`, which reads no state, tells the two apart.
- **A box whose processes are there is busy, not gone**, and is left as it
  is. Where the record cannot be ended -- its processes there, its name or id
  not the box's, no exits directory, a file already in its place, a write
  refused, or no start after it -- the sentence says why, with `destroy` and
  then `create`, which keep its volumes and lose what `packages install`
  added to it.

### What `accept` checks

1. `Hyprland --verify-config` parses the installed Lua with no error.
2. `hyprctl binds` lists the number of `hl.bind` calls docs/REVIEW.md's State
   table gives (full mode only).
3. The shell is running, and answers over IPC.
4. Its log holds no QML error. An absent service, helper or file is not one.
5. `grim`'s capture holds something: at least 0.2% of its pixels in another
   colour than the commonest, and eight colours in all. A missing output is a
   capture of one colour, and grim exits 0 for it. Not counted while a
   backdrop is up, under which every capture holds something.
6. Every control room page opens with no QML error.
7. Every surface the shell lists opens with no QML error, each drawn into a
   PNG. A popup the window registry loads by URL is compiled only when it
   opens, so a type it cannot find is said nowhere until then.

It ends with `qs_manager.sh doctor`'s count of FAIL lines, as a note: a
container has no uwsm session, logind seat, user manager or hardware, and the
doctor saying so is it working.

Exit 0 when nothing failed, 1 for a failure, and 2 when nothing ran.

### What only the real shell sees

The QML harnesses here, `qmltestrunner` and the rendering box, find a QML
file's sibling types by listing its directory. Quickshell serves the tree
through its own scheme and synthesises a `qmldir` only for the root and the
directories a scanned file imports (`QmlScanner::scanDir` and `scanQmlFile`,
`src/core/scan.cpp`), so a popup the registry loads by URL can use no sibling
as a type. The volume popup's tiles passed every harness and failed here, on
the first open: *QuickTile is not a type*. They live in the root now, as the
control room's shared cards do, and `tools/test-components.sh` models the
scanner to hold every directory to it. `surfaces` is what opens each one.

## Through compose

```bash
sandbox.sh compose-file       # the compose file, printed, for the mode Podman runs in
sandbox.sh compose-file rootless   # or for a mode named
sandbox.sh compose build      # the image, by build itself
sandbox.sh compose up -d      # the container
sandbox.sh compose down
```

The file is written from `create_args` and `build_args` at every call, into
the cache, rather than committed beside them: a second copy would drift, and
the package list has to be read from the installers as the build reads it. A
flag `create_args` gains that the file cannot say stops the write. The names
are `create`'s own -- the container, its two volumes and the image -- so every
other verb works on a container compose made, and the two ways in share one
cache.

`compose` runs `podman compose`, which hands the file to a provider, and the
provider is named: podman-compose. Podman takes the other engine's Compose
plugin first wherever both are installed, and 4.9.3 here ran that plugin, from
the other engine's plugin directory, until it was told otherwise
(2026-11-21). Where podman-compose is missing, `compose` says so rather than
let Podman find the other. The file asks for no pod (`x-podman: in_pod:
false`): podman-compose puts a project in one by default, and Podman refuses
a pod beside `--userns` ("--userns and --pod cannot be set together",
rootless, 2026-11-21), so a rootless `compose up` would make no box. Read by
podman-compose 1.6.0 on 2026-11-21, both modes' files parsed, and its dry run
made the box `create` makes, with no pod.

`compose build` is `build`: podman-compose 1.6.0 leaves the file's build
network out of the `podman build` it runs (its dry run, 2026-11-21), and a
build behind a proxy on the host's loopback needs the host's network.

The settings a design round is run with reach the container, and so its
compose file, as `environment`: `SANDBOX_SIZE` is the output's size at `up`
(`SANDBOX_SIZE=2560x1440 sandbox.sh compose-file` writes it there), and
`SANDBOX_STANDINS=0` starts the shell without the stand-ins, beside
`SANDBOX_MODE` and `SANDBOX_AUDIO`. Each is set for the container's every
process, `podman exec`'s included, so `up` reads it whichever way the
container was made. Set out here instead, any of the four is handed to the
command `sandbox.sh` runs inside, since an exec takes none of the
caller's environment: `SANDBOX_SIZE=2560x1440 sandbox.sh up` came up at
1920x1080 until it was.

## The VM

```bash
sandbox.sh vm-fetch           # the pinned image, refused unless its sha256 is the pinned one
sandbox.sh vm-up              # booted, KVM where the host has it, TCG where not
sandbox.sh vm-shot boot       # the screen, through QMP, as a PNG
sandbox.sh vm-ssh             # a shell in it, as jay
sandbox.sh vm-bootstrap       # the committed tree copied in, bootstrap.sh run as a dry run
sandbox.sh vm-bootstrap --apply
sandbox.sh vm-down
```

cloud-init reads its seed from a directory QEMU presents as a FAT drive
labelled `CIDATA` (`sandbox/vm/user-data`), so no ISO tool is needed.
The seed makes `jay`, with the key `sandbox.sh` made for its cache and
passwordless sudo, since the VM's writes are discarded with it.

Three things to know before reading a VM run as evidence:

- **It is the first install, every time.** Each boot starts from the pinned
  image, so the upgrade path, a machine that already has state, is not
  exercised at all.
- **The CPU model is chosen, not inherited.** `profiles/desktop-7950x-4080.conf`
  sets `REPO_CACHYOS_ARCH="x86-64-v4"`, which needs AVX-512. Under KVM,
  `-cpu host` on that machine has it; under TCG, `-cpu max` does not.
  `SANDBOX_VM_CPU` sets the model.
- **The NVIDIA stage self-skips against virtio-gpu.** That is correct
  behaviour, and it means `bootstrap.d/30-gpu-nvidia.sh` is not exercised.

`pkgbuilds/build.sh` is never run in the VM: `pacman/PKGBUILD` reaches the
network when it is merely parsed, and the script asks for a typed sentence
before it replaces pacman (the JayOS checkout's
`docs/reference/DEPENDENCIES.md`).

### The island's progress, stood in for

The island stacks a Steam download, the launcher's installs and a file going
over Bluetooth (JayOS's `ts/src/services/IslandJobs.ts`), and a box has none
of the three: no Steam library, no install running, no device.

- **`progress <state>`** takes a state from `sandbox/progress/`: `stack`, one
  of each; `many`, five, past the three rows the island draws; `download`;
  `paused`; `installs`, one running, one building and one waiting; and
  `transfer`.
  - Its download goes to `jayos-steam-downloads`' stand-in, which the shell
    runs as its watcher and which writes it where the real watcher writes,
    `$XDG_RUNTIME_DIR/quickshell/steam/state.json`, every two seconds, for as
    long as it runs: the island drops a download whose watcher has stopped.
    The verb ends the watcher the shell started, and the shell's restart,
    three seconds on, is the stand-in's.
  - Its installs are written where the launcher's runner writes its lines,
    each `at` a day ahead: a running line the runner has not written for 45
    seconds is one the shell drops, and no runner beats here. The island
    draws them while the launcher is shut.
  - Its transfers go to the Bluetooth stand-in, which lists them in the
    state it prints. They are drawn only where a Bluetooth state is chosen,
    `network bluetooth one`, and the verb says so where none is.
  - `progress off` takes all three away.

Then `shot` draws the stack, and the badge once the island has collapsed,
eight seconds on.

## A run of CI on GitHub, read back

**`ci-lines <id> [outdir]`** runs on the host, with `gh` logged in. The id is
a run's, whose job named `gate` is taken, or the gate job's own. The job's
log is fetched, each line's timestamp and colour taken off, and the output of
the three steps `tools/ci/arch-setup.sh` records -- apply, check and
jayos-check -- cut back out of it, as the job wrote them. The JayOS
checkout's `tools/ci-gate.sh` then compares their lines with
`tools/ci/gate-baseline.txt` and writes them as a whole baseline, its header
the run's image, mirror and commit, to `outdir/gate-baseline.txt`.

GitHub serves no API for a job's summary, where the gate job writes that
block, so it could only be copied out of a browser; the logs rebuilt from the
job's log give the job's own comparison back, line for line. On 2026-12-08
it read the release `v2026.12.1` refused and the run by hand on the branch
that fixed it, whose lines are the baseline JayOS records (its
`docs/development/RELEASES.md`, *The baseline*). Exit 0 where the lines are
the baseline's, 1 where one moved, and 2 where it could not run.

## Behind a proxy

A host that reaches the network through a TLS-inspecting proxy needs it
passed on:

- `SANDBOX_CA_FILE` names the proxy's CA. The image trusts it, and so does
  node, through `NODE_EXTRA_CA_CERTS`. The VM's seed writes it into the
  guest's anchors.
- With `https_proxy` set, the build and the container share the host's
  network, since a proxy on the host's loopback is out of reach from the
  default one.
- `SANDBOX_VM_PROXY` is the proxy as the guest sees it: `10.0.2.2` is QEMU's
  user network's address for the host. `vm-bootstrap` exports it.
- `SANDBOX_BASE` names the image to build on. docker.io refuses an
  unauthenticated pull from a shared address once its rate limit is spent
  (`toomanyrequests`, met on 2026-11-16, and again on 2026-12-03 while its
  digest was read), and `mirror.gcr.io/library/archlinux:base-devel` serves
  the same official image. The Containerfile's own base is pinned by digest,
  since 2026-12-03, and a digest names bytes rather than a registry: give the
  mirror the same one, `@sha256:...` from `sandbox/PROVENANCE.md`, for the
  same base, or none for whatever it holds.

## The checks

`tests/test-sandbox.sh`, which `tools/check.sh` runs, holds the harness to
what it claims:

- the image's packages are the installers';
- it never runs as root, over the whole tree, with the render node passed
  where one exists: rootless Podman maps you to the box's uid, rootful Podman
  runs as it by `--user`, the mode is the one `podman info` says, and a box is
  made in neither where it says neither;
- Podman alone: a `SANDBOX_ENGINE` naming another engine is refused, and with
  no podman a verb says so;
- the compose file says what `create` and `build` do, under their names, with
  no pod, and is read by podman-compose, whose dry run makes the same box,
  where it is installed, and `compose` names podman-compose its provider,
  and says so where it is missing;
- `package` installs a build's missing dependencies and the package as root,
  builds as you, and keeps what it built;
- the sound server's devices are added and dropped by name, and none is
  started under `SANDBOX_AUDIO=0`;
- a blank capture is called blank, and a QML error in a page or a surface is
  called one;
- Hyprland's verdict is read the way 0.57.0 prints it;
- the pointer's opcodes are its request table's places, the protocol's nine
  in order; it builds with every warning an error, says so without a
  compositor, and is built once and again only for a newer source;
- `size` resizes through the sandbox session's sway alone, and refuses anything but
  WIDTHxHEIGHT, sending sway nothing;
- every verb inside runs as the box's user, and `install`, `up` and `restart`
  give the home back first, saying what they gave;
- `create`, `up` and `packages` say what the image lacks of its list, and
  `packages install` adds it as root;
- the runtime directory is a tmpfs Podman gives the user with `U`, in
  `create`'s arguments and the compose file's;
- a second box is named and hosted by its own name, can share another's
  caches, and cannot destroy them, and a linked worktree's git directory is
  mounted with it;
- the session takes 022 from an exec's 0000 and keeps any other, the image
  sets no `BASH_ENV`, and the session says a runtime directory off a tmpfs
  and a seat with no keyboard;
- `startup` times a stand-in shell's stamps, and `renders` counts what a log
  gains over its window;
- the VM's image is the pinned bytes, and its seed is whole;
- the PPM-to-PNG fallback gives the same picture back.

And, since 2026-11-23:

- `sync` copies what differs by bytes, link or executable bit and nothing
  git ignores, removes only what it copied before and never a path outside
  the tree, with the folders that removal empties and no other (since
  2026-12-03), keeps its list in git's directory, gives what it copies to the
  box's user as root, and refuses the checkout as its own target.
- `fullrun` syncs, moves the tree's HEAD, clears `/work`, applies and checks
  as the box's user with no terminal and gates as root, in that order,
  against a stand-in podman. It exits as it says it does, and refuses a box
  over another tree.
- The gate's sort, through the real `tools/ci-gate.sh`, calls each of the
  box's own lines the box's and the rest the change's, an answer for a
  package outside HARNESS calls nothing the box's, and every answer is a
  skip the baseline holds.
- The image carries libglvnd and mesa for the CRT harness.
- `backdrop` starts its own Quickshell over the tree's photograph and keeps
  it, refuses a missing image and a QML error, and `--over` puts back what
  was up before. The host copies an image in, and refuses anything but a
  picture before the box is asked.

And, since 2026-11-30:

- `walk`, over a stand-in shell made of a model with one of each fault,
  says each and no other, once a control, and exits 1; walks a widget whole
  to no fault and exit 0; reads a widget that takes every arrow itself as
  walking its own highlight; and examines nothing, exit 2, for a surface
  that reads the pad itself and for a shell that does not answer. It reads
  the shell's own `padFocus`, writes the event file the shell tails, walks
  the control room's sidebar once and leaves it out of each page, and puts
  back the settings a walk's presses changed. `padFocus`'s shape is
  `tools/test-pad-nav.sh`'s, under Qt. Since 2026-12-01, over a model whose
  first press empties part of it, it reaches every entry of a menu it
  opens after that, chooses each and backs out of each, and presses South
  on nothing a replay lands on but the menu's own chip. Since 2026-12-02,
  over menus that offer the same, a dropdown's rows with the focus on the
  value set among them, it presses and backs out of each entry under the
  first chip, a row the list makes as it scrolls among them, presses each
  under each later chip and backs out of one, comes back to a chip by South
  on it rather than by an open, and still finds a press that does nothing
  under the first chip, said there alone, and under later ones an entry no
  step reaches, a menu whose entries take no press and one East does not
  put away. Over chips that say the value each holds, in rows that say
  which setting each is, it names each by its row's words as well, and
  finds the one entry that takes another value under the second chip than
  under the first, and no fault where it takes the same. It sends no step
  while a probe South set going is out, and says once a probe still out
  after a whole settle wait; over a page that polls, it steps through a
  poll a move meets and counts the moves, waits for one South set going,
  and says what the waiting cost and the walk's seconds.

And, since 2026-12-01:

- A box whose record says running, stopping or paused over processes that
  are gone has `137`, bare, written to its own `exits/<id>` under the tmp
  directory `podman --help` names, and is started again and said; a box
  that answers, a stopped one, one whose process or conmon is there (by its
  cgroup or its command line, or unreadable), a record that answers as
  another container, no exits directory, a file already there, a write
  refused and a start that fails after it each write nothing more and say
  why, with `destroy` and `create`; and a record Podman cannot read is said
  in its words, apart from a box that is missing. Against a stand-in podman
  that starts such a record only once the file holds what `strconv.Atoi`
  takes, and a stand-in `/proc`.
- The gate's sort pairs a root install put off that names fewer packages in
  the box, each one HARNESS installs, in CI's order, and nothing else; and
  the baseline's own lines, logged again as a box with fish, fzf, zoxide
  and eza prints them, are each the box's.

And, since 2026-12-03, when the sandbox moved to a repository of its own:

- The JayOS checkout is found by the rule above, in its order, from each
  place it can be, and a `JAYOS_TREE` that is not one is refused. The verbs
  that read it refuse with one sentence before Podman is asked, and
  `packages.sh` and `gate.sh --sort` exit 2 with it.
- The package list is the checkout's `tools/ci/packages.sh`, or its
  `tools/sandbox/packages.sh` in a checkout from before the move, and the
  harness the gate calls the box's own is that list's `HARNESS`.
- A box runs this repository's copy of `sandbox/`: delivered whole, with its
  digest, before a verb runs from it, where the box holds another or none;
  an older image's `sandbox-session` pointed at it; nothing delivered where
  the copy is the same, or for a verb that runs none of it; and a copy the
  box refuses, or one that does not unpack, stops the verb and leaves the
  copy there whole.
- The session's two habits the machine shares: Hyprland started with no
  `-c`, on `hypr/hyprland.lua`, and a keyboard held on sway's seat before
  the shell starts.
- One run on a box at a time: a verb waits while another run holds the
  box's lock, says so, and runs once that run has ended; the lock is the
  box's own under the cache, or `SANDBOX_LOCK`; every verb of the dispatch
  is filed as one that takes it or one that does not, and one that does not
  goes on; nothing a run leaves running holds it after the run; a run under
  its caller's `flock -o` on the same file goes on; and the run a lock was
  taken for does not take it again. Where a verb that takes the lock does
  not end, the suite stops at once, a failure, rather than hanging every
  case after it.
- `suites --summary`: each suite's status and the last line saying what it
  found, a suite that stopped before its tally and one that could not run
  among them, the line that counts them, and the list's status.
- The image's base: `archlinux:base-devel` by the digest
  `sandbox/PROVENANCE.md` records, and no other `FROM`.
- No machine ID, as CI's container has none: nothing in the image, the
  session or the scripts that drive them makes one.
- The box's own packages, `BOX_ONLY`: after the checkout's list, each once
  and labelled as this repository's, and the checkout's where it names one
  too; in `box_harness`, so the gate's rules know them; every skip they
  answer and line they move one the baseline holds; and the baseline's own
  lines, logged again as a box with them prints them, each the box's.
- No engine but its own stand-ins: a Podman that refuses everything stands
  first on `PATH` for the whole run, so a check whose own stand-in is
  missing fails rather than reaching a real one, and none does; the suite
  will not start, and exits 2, where `podman` resolves to anything else; and
  a run's cache and the box's lock are under the suite's own directory,
  whatever the caller's environment names.

It starts no container and no VM.
