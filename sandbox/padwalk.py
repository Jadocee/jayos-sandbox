#!/usr/bin/env python3
"""A pad's walk through one of the shell's widgets, with the focus read after each step.

    padwalk.py --read CMD --open CMD --close CMD --events FILE --surface FILE
               [--wait S] [--settle-wait S] [--budget S] [--json FILE] [--south-skip REGEX]
               [--leave NAME]... [--only NAME]... <id> [arg]

WHY THIS EXISTS

A pad reaches a widget's controls by direction alone (docs/features/CONTROLLER.md,
*Walking the shell's widgets*), so a control no direction leads to is one a pad
cannot use, and a step that leaves the focus nowhere, or on something with no
ring, leaves a person with nothing to see and nothing South can press. A walk
by hand in the sandbox finds these one capture at a time, and misses what a
capture cannot show. This walks every control a pad can reach, the way a pad
does -- the `move`, `select` and `back` lines jayos-osk-controller writes,
appended to the shell's event file -- and asks the shell after each step where
the focus went (Main.qml's `shell padFocus`, SpatialFocus.report).

HOW

Each read is taken once the shell says the widget has settled (`settled` in
its answer, PadSettle.qml): after an open, its frame done opening, its page
loaded, its page's own probes answered and its layout the same over the last
frames drawn; after a step, its frame still, nothing loading and no probe
out, and where any was not, its layout too. Two reads alike 0.2 s apart,
which the walk waited for before, came part of the way through the control
room's opening in the sandbox, which draws slowly, and paths from a fresh
open landed elsewhere the next time. A shell that does not say is read so
still. A probe still out after a whole settle wait is said once and waited
for no more in that walk: a page that asks a slow helper on every open would
otherwise be walked at a settle wait a step.

A page that polls asks its helper again on a timer of its own, with its
last answer still drawn, and the shell says that apart from a first answer
still to come: `polling`, where `probing` is a first. After an open, a
South or an East, which can ask, a poll is waited for as a probe is; after
a move, which asks nothing, it is the page's own and is not: one still to
answer then is the timer's, and there is always another to come, so no
wait is ever after the last of them. A page that asked every two seconds
was walked slower by what each check took, at every step it met one. The
seconds waited for probes and polls, and the moves that met a poll, are
said with the walk's own seconds.

Breadth first from the focus the widget opens with: each control reached is
a state, and from each the four directions are stepped. A state is reached
again by the steps already seen to lead there, or by the step back the way it
came, and where neither lands on it, by opening the widget again and
replaying the moves that first reached it, and the steps seen from where
those land. A state a level down is come at through what opened it: South is
pressed there once the focus is on it, and on nothing else, since a press
before the walk's can change the widget under the steps it saw. The battery
popup's Clear all emptied the notifications, every move from a fresh open
went elsewhere, a replay's South pressed whatever it landed on, and the
order menu's entries were said never reached. Then South is pressed on each
control reached but those that end something (below), and East from each.
Where South opens something inside the widget -- a menu, a list, an editing
mode -- and leaves the rest in place, what it opened is walked the same way,
a level down, with South and East from each of its controls: East there
should put it away, not close the widget. A level a press or an East put
away, with the focus back on its opener and the widget as it was, is come at
again by South there; each entry's press and East had opened the widget
again and replayed the steps to the opener, and those opens were most of
the Trackpad page's.

A menu that offers what one walked before -- the same controls with the
same words, as each of the Trackpad page's gesture chips opens the control
room's one dropdown on the same thirteen actions -- is that menu drawn for
another control. Each entry is pressed and backed out of under the first
control that opened it. Under each later one, each entry is stepped to
again, since where a menu is drawn is its opener's: a list near the foot of
a page has less room, and an entry it leaves out of view or unringed there
is a fault of that menu alone. Each is come at from the one pressed before
it, by the steps the first menu's walk saw lead there, and pressed, and what
its opener says after is read: where the first menu's presses each left its
opener saying another value, as a dropdown's chip says the value it holds,
the same press here leaves it saying the same, or it chose nothing, or
another value. An entry whose press did nothing under the first control is
said there alone: it is one control, drawn for each. East is tried from one
entry, which says this control's menu can be left. Every entry pressed and backed out of under every chip spent
the page's 900 s, and 2,700, in its menus, after every control had been
reached; one entry pressed under each later chip found only a fault of every
entry there, and each entry stepped to from each in four directions found
the list's own steps again, the first menu's.

A control is named by its type, its words, and the words of the items
around it that say their own, two at most (`row` in the shell's answer,
SpatialFocus.rowOf): a dropdown's chip says the value it holds, which the
walk's own presses change, so the notes named the Trackpad page's chips by
the action each held as the walk ended, and two chips that held the same
were one name. The setting's row says which setting it is.

A level whose controls are a list's rows has the rows the list makes as it
scrolls as well as those it made as it opened. The Trackpad page's
two-finger lists, drawn lower, made ten of their twelve rows: the walk
stepped to one of the other two and never pressed it nor backed out of it,
and never reached the first, Nothing, which it did not count either.

What it says, each a fault:

  unreached  a control in the widget no direction ever led to
  lost       a step after which nothing in the widget has the focus, or the
             focus is on something that is no control
  unringed   a step that put the focus on a control drawn with no ring
  offscreen  a step that put the focus on a control mostly out of view
  trap       a control from which no direction leads to another control
  closed     a move that closed the widget
  south      a control South does nothing on; or, in a menu like one walked
             before, a press that leaves its opener saying other than the
             same press did there
  east       East that neither closes, goes back a level nor is taken by
             anything; or, a level down, East that closes the whole widget

And as notes: East's outcomes, a hold tapped, a South not tried, South
changing the view, a slider's South (it has nothing to press), a state the
replay did not reach again, a menu walked as the same as one before, a
probe not waited for, the seconds waited for probes and polls, and the
moves that met a poll. Exit 0 with no faults, 1 with one, 2 where
the walk could not run: no shell answering, a widget that did not open, or
one that reads the pad's events itself.

WHAT SOUTH IS NOT PRESSED ON

What ends the session or the shell, and the two switches that stop the
shell reading the pad's events, after which the press that would turn one
back is never read: each says so itself, by an `ends` on the control or an
item around it, which `shell padFocus` hands on with each control
(SpatialFocus.endsOf). The walk went by their words before, and pressed the
battery popup's log-out glyph, whose words are a glyph and nothing a list
could match; and the words kept South from switches that end nothing, *Lock
key popup* and *Music on the lock screen*, each labelled by its row.
`--south-skip REGEX` leaves a control whose words match it unpressed as
well, for a walk by hand.

`--leave NAME` names a part of the widget walked elsewhere, by the objectName
of an item around it: controls under it are reached but neither walked from,
pressed nor counted, as the control room's sidebar is beside each page. It is
stepped on from only to come at what is counted. `--only NAME` is the other
way round: only what is under NAME is counted, as the sidebar is when it is
walked on its own.

The commands are given rather than built in, so that tests/test-sandbox.sh
walks a stand-in shell with the faults it knows of.
"""

import argparse
import collections
import json
import re
import subprocess
import sys
import time

DIRS = ("up", "down", "left", "right")
BACK = {"up": "down", "down": "up", "left": "right", "right": "left"}
# A switch pressed by the walk is pressed again, so a setting the walk turned
# is turned back: the Controller page's own switch, turned off, would stop
# the shell reading the very events the walk writes.
TOGGLES = ("ToggleSwitch", "ToggleRow")
# What has nothing to press, South on it doing nothing being right: a slider
# and a choice row are set by their arrows. A text field
# is typed into, from the pad by the on-screen keyboard, and draws its focus
# with its cursor rather than a ring.
UNPRESSED = ("GradientSlider", "ChoiceRow", "TextField", "TextInput", "TextEdit", "TextArea")
TEXT = ("TextField", "TextInput", "TextEdit", "TextArea")
# What a step can set going that its read waits out, where the shell says it
# has not settled (Main.qml's `shell padFocus`, PadSettle.qml): the widget's
# frame moving, a page loading, a page's own probe still to answer, or steps
# still to take, and then the layout what it set going makes. Not the
# layout's last frames alone, which a step's ring and scroll move on every
# step. A probe as well, since the Trackpad page's device scan answered after
# the shell had said it settled and moved the page under the walk's steps.
BUSY = ("opening", "loading", "probing", "stepping")
# A page's poll, a check made again on its own timer with its last answer
# drawn: waited for after what can ask one, an open, a South or an East, and
# not after a move, which asks nothing (the header's HOW).
POLL = "polling"
# What a read that waits after a move takes as come with it rather than the
# page's own poll: a frame that opens or a page that loads builds what may
# ask its first answer.
BUILDS = ("opening", "loading")
# The controls outside a level a walk steps on from to reach what it has
# not: enough to come at a page from its sidebar, and not so many that a
# control nothing leads to has every sidebar row walked for it.
MAX_ASIDE = 12


class NoShell(Exception):
    """The shell did not answer, or a widget did not open."""


def run(cmd, timeout=20):
    return subprocess.run(["bash", "-c", cmd], capture_output=True, text=True, timeout=timeout)


def ident(c):
    """A control by type and place: its label can change as it is used (a mute's glyph)."""
    return "%s|%s" % (c.get("type", ""), c.get("path", ""))


def focus_ident(report):
    """The control with the focus, by ident, or what has it where that is no control."""
    f = report.get("focus")
    if not f:
        return "none"
    if not f.get("inWidget"):
        return "outside:" + f.get("type", "")
    # Hidden, inside a control or not: nothing a person sees has the focus.
    if f.get("visible") is False:
        return "hidden:%s|%s" % (f.get("type", ""), f.get("path", ""))
    # A list that walks its own rows by its highlight, a candidate or not,
    # as the wallpaper picker's carousel is: a state of its own, whose rows
    # are reached through it.
    if f.get("view"):
        return "view:%s|%s" % (f.get("type", ""), f.get("path", ""))
    i = f.get("candidate", -1)
    cands = report.get("candidates", [])
    if i is not None and 0 <= i < len(cands):
        return ident(cands[i])
    return "other:%s|%s" % (f.get("type", ""), f.get("path", ""))


def is_control(i):
    return i != "none" and not i.startswith(("outside:", "other:", "hidden:"))


def is_view(i):
    return i.startswith("view:")


def lost_words(i, f):
    """Where a focus that is on no control is, said."""
    if i == "none":
        return "nothing has the focus"
    if i.startswith("outside:"):
        return "the focus left the widget, for %s" % (f.get("type") or "nothing")
    label = (' "%s"' % f["label"]) if f.get("label") else ""
    if i.startswith("hidden:"):
        return "the focus is on %s%s at %s, which is hidden" % (f.get("type") or "something", label, f.get("path"))
    return "the focus is on %s%s at %s, which is no control" % (
        f.get("type") or "something", label, f.get("path") or "the widget itself")


def row_of(path):
    """The list a control is a row of, by the place of the list's rows ("2.#7.1" -> "2.#"), or ""."""
    at = path.rfind(".#")
    return path[:at + 2] if at >= 0 else ("#" if path.startswith("#") else "")


def split(state):
    """A state's level and its control: "@a|0" is a at the top, "@a|0@b|3" b after South on a."""
    mode, _, i = state.rpartition("@")
    return mode, i


class Walk:
    def __init__(self, opts):
        self.o = opts
        self.widget = opts.id
        self.last = None
        self.mode = ""          # "" at the top, else the state South was pressed on
        self.prev = None        # (from state, direction) of the last single step
        self.paths = {}         # state -> actions from a fresh open
        self.order = []         # states in the order first reached
        self.edges = {}         # (state, dir) -> {"to", "outcome"}
        self.moved = {}         # (state, dir) -> state, where the focus moved
        self.labels = {}        # ident -> label last read
        self.rows = {}          # ident -> the words of the items around it that say their own
        self.boxes = {}         # ident -> box last read
        self.within = {}        # ident -> the objectNames around it
        self.ends = {}          # ident -> what a press ends, "" for nothing
        self.top = set()        # idents seen at the top, before anything was pressed
        self.below = {}         # mode -> idents South opened there
        self.reached = set()    # idents the focus reached
        self.faults = []
        self.notes = []
        self.opens = 0
        self.steps = 0
        self.started = time.monotonic()
        self.out_of_time = False
        self.collecting = False
        self.east_tally = collections.Counter()
        self.walked = set()                              # states walked from
        self.said = set()                                # (kind, control) said once
        self.reached_at = collections.defaultdict(set)   # level -> idents reached there
        self.opened_from = {}   # opener state -> the idents drawn before South opened its level
        self.lists = {}         # opener state -> the lists its level's controls are rows of, by place
        self.moving = False     # the last thing sent was a step, which a list scrolls on
        self.menus = {}         # what a menu offers -> the state under which it was walked whole
        self.like_of = {}       # opener state -> the opener under which the same menu was walked whole
        self.took = {}          # entry state -> what its opener said after South on it
        self.probes_late = False   # a probe outlasted a settle wait, and is waited for no more
        self.asked_s = 0.0      # seconds waited for a probe or a poll
        self.asked_reads = 0    # reads that waited for one
        self.polled = 0         # moves after which a poll was out, not waited for

    # ── the shell ──────────────────────────────────────────────────────────
    def read(self):
        for _ in range(4):
            try:
                r = run(self.o.read)
                doc = json.loads(r.stdout.strip() or "null")
                if isinstance(doc, dict) and "candidates" in doc:
                    for c in doc["candidates"]:
                        self.labels[ident(c)] = c.get("label", "")
                        self.rows[ident(c)] = c.get("row") or []
                        self.boxes[ident(c)] = c.get("box", [])
                        self.within[ident(c)] = c.get("within", [])
                        self.ends[ident(c)] = c.get("ends", "") or ""
                        # The widget's own controls are those seen while it
                        # is only walked: a list's rows as they scroll in,
                        # never what a South opened, and never what a read
                        # takes while its frame moves, a page loads or a
                        # probe is out. Read as the control room opened
                        # again, to come back to a control, the Trackpad
                        # page's grid stood at other places in the tree, at
                        # another size, and each of its chips was counted
                        # twice.
                        if self.collecting and self.mode == "" and doc.get("widget") == self.widget \
                                and not self.busy(doc):
                            self.top.add(ident(c))
                    # A level whose controls are a list's rows, as the
                    # dropdown's are, has the rows the list makes as it
                    # scrolls as well as those it made as it opened: the
                    # Trackpad page's two-finger lists, drawn lower, made ten
                    # of their twelve rows, and of the two made later one was
                    # stepped to and never pressed nor backed out of, and the
                    # other never reached and never said. Only after a step,
                    # which is what scrolls a list: after a press the list
                    # can hold another listing, the file browser's after Up
                    # or a folder entered, whose rows are another state's
                    # that no walk from the level's opening comes to, and
                    # under the SSH page's From a file four rows and a
                    # breadcrumb were said never reached.
                    lists = self.lists.get(self.mode)
                    if lists and self.moving and doc.get("widget") == self.widget:
                        self.below[self.mode].update(ident(c) for c in doc["candidates"]
                                                     if row_of(c.get("path", "")) in lists)
                    self.last = doc
                    return doc
            except (subprocess.TimeoutExpired, ValueError):
                pass
            time.sleep(0.3)
        raise NoShell("the shell did not answer %s" % self.o.read)

    def send(self, action, direction=None):
        line = {"action": action, "at": round(time.time(), 3), "pad": "dualsense"}
        if direction:
            line["direction"] = direction
        with open(self.o.events, "a") as f:
            f.write(json.dumps(line) + "\n")
        self.steps += 1
        self.moving = action == "move"
        if action != "move":
            self.prev = None

    def surface(self):
        try:
            with open(self.o.surface) as f:
                return f.read().strip()
        except OSError:
            return ""

    def after(self, n=1, extra=0.0, asked=True):
        """Read after a step, once what the step set going -- a page loading, a
        frame moving, a check it asked -- has finished, where the shell says
        (`settled`); and once something did, its layout too, which a page that
        has loaded is still making: its rows came in under reads taken as it
        loaded, at other places in the tree, and were counted as controls of
        their own. `asked` is False for a move, which asks no helper: a poll
        out after one is the page's own timer's, with its last answer drawn,
        and is not waited for, unless the move opened or loaded something,
        which may have asked it."""
        time.sleep(self.o.wait + 0.02 * max(0, n - 1) + extra)
        doc = self.read()
        deadline = time.monotonic() + self.o.settle_wait
        busy = False
        met = False
        while time.monotonic() < deadline:
            w = self.waiting(doc)
            asked = asked or w in BUILDS
            if w == POLL and not asked:
                met = True
                w = ""
            held = w in BUSY or w == POLL
            busy = busy or held
            if not (held or (busy and w)):
                break
            t = time.monotonic()
            time.sleep(0.1)
            doc = self.read()
            if w in ("probing", POLL):
                self.asked_s += time.monotonic() - t
                self.asked_reads += 1
        else:
            self.late(doc, self.o.settle_wait)
        if met:
            self.polled += 1
        return doc

    def waiting(self, doc):
        """What the shell says it waits for, but a probe or a poll once probes are waited for no more."""
        w = doc.get("waiting") or ""
        return "" if w in ("probing", POLL) and self.probes_late else w

    def busy(self, doc):
        """Whether a read is of the widget still settling: a poll keeps its last answer drawn, and is not."""
        return self.waiting(doc) in BUSY

    def late(self, doc, waited):
        """A probe or a poll still out after a whole settle wait: said, and waited for no more."""
        w = self.waiting(doc)
        if w not in ("probing", POLL):
            return
        self.probes_late = True
        self.note("probe", self.widget, "%s was still out after %g s; walked from then on without waiting for one"
                  % ("a poll" if w == POLL else "a probe", waited))

    def replay(self, actions):
        """Actions sent in runs, each South given time for what it opens."""
        run_of = []
        for a in actions:
            if a == "select":
                for d in run_of:
                    self.send("move", d)
                if run_of:
                    self.after(len(run_of), asked=False)
                run_of = []
                self.send("select")
                self.after(extra=0.35)
            else:
                run_of.append(a)
        for d in run_of:
            self.send("move", d)
        return self.after(len(run_of), asked=False) if run_of else self.read()

    def open_fresh(self):
        """The widget closed and opened again, read once it holds still."""
        # Closed again where a close brought something back: a wizard a
        # control room page opened goes back to that page as it closes.
        for _ in range(3):
            run(self.o.close)
            deadline = time.monotonic() + 3
            while time.monotonic() < deadline and self.read().get("widget") not in ("hidden", None):
                time.sleep(0.1)
            if self.last.get("widget") in ("hidden", None):
                break
        cmd = self.o.open + " " + " ".join(_quote(a) for a in [self.o.id] + ([self.o.arg] if self.o.arg else []))
        r = run(cmd)
        if r.returncode != 0:
            raise NoShell("could not open %s: %s" % (self.o.id, (r.stderr or r.stdout).strip()[:200]))
        self.opens += 1
        self.mode = ""
        self.prev = None
        deadline = time.monotonic() + 8 + self.o.settle_wait
        shape = None
        doc = {}
        while time.monotonic() < deadline:
            t = time.monotonic()
            asking = self.waiting(doc) in ("probing", POLL)
            time.sleep(0.2)
            doc = self.read()
            if asking:
                self.asked_s += time.monotonic() - t
                self.asked_reads += 1
            if doc.get("widget") != self.widget or not doc.get("candidates"):
                continue
            # Settled, where the shell says: its frame done opening, its page
            # loaded and its layout still over the frames drawn (PadSettle.qml).
            # Two reads alike said only that nothing was drawn between them,
            # which the sandbox's slow drawing gave part of the way through
            # the control room's opening.
            if "settled" in doc:
                if doc["settled"] or (doc.get("waiting") and not self.waiting(doc)):
                    return doc
                continue
            now = json.dumps([doc["candidates"], focus_ident(doc)])
            if now == shape:
                return doc
            shape = now
        if self.read().get("widget") != self.widget:
            raise NoShell("%s did not open (the shell shows %s)" % (self.o.id, self.last.get("widget")))
        self.late(self.last, 8 + self.o.settle_wait)
        if self.last.get("settled") is False and self.waiting(self.last) and ("unsettled", "") not in self.said:
            self.said.add(("unsettled", ""))
            self.note("unsettled", self.widget, "still %s after the open's wait; walked as it was" % self.last.get("waiting"))
        return self.last

    # ── states ─────────────────────────────────────────────────────────────
    def here(self):
        """The state the last read is in, at the level the walk is at."""
        if not self.last or self.last.get("widget") != self.widget:
            return None
        return self.mode + "@" + focus_ident(self.last)

    def name(self, state):
        """A state as a person reads it: the control's type and label, the
        setting it is in, and the level. A dropdown's chip says the value it
        holds, which the walk's presses change, so its words alone named the
        Trackpad page's chips by the action each held as the walk ended, and
        two chips that held one action by one name: the words of its row say
        which setting it is."""
        mode, i = split(state)
        if not is_control(i):
            text = i
        else:
            t = i.split("|", 1)[0]
            label = self.labels.get(i, "")
            text = '%s "%s"' % (t, label) if label else t
            row = [w for w in self.rows.get(i, ()) if w and w != label]
            if row:
                text += " in " + ", ".join('"%s"' % w for w in row)
        if mode:
            return "%s, after South on %s" % (text, self.name(mode))
        return text

    def left_out(self, i):
        """Outside what this walk answers for: under a --leave, or not under an --only."""
        around = self.within.get(i, ())
        if any(name in around for name in self.o.leave):
            return True
        return bool(self.o.only) and not any(name in around for name in self.o.only)

    def counted(self, i):
        return is_control(i) and not self.left_out(i)

    def reach(self, i):
        """i reached at this level, and where it is a list, the list itself and the rows it walks."""
        found = [i]
        if is_view(i):
            # The list as a control too: it is one of the widget's, by its
            # type and place, and reached under its view's name alone it was
            # said never reached, as the wallpaper picker's carousel was,
            # with the focus on it as the picker opened.
            found.append(i[len("view:"):])
            path = i.split("|", 1)[1]
            found += [ident(c) for c in self.last.get("candidates", []) if c.get("path", "").startswith(path + ".")]
        for k in found:
            self.reached.add(k)
            self.reached_at[self.mode].add(k)

    def timed_out(self):
        if time.monotonic() - self.started > self.o.budget:
            self.out_of_time = True
        return self.out_of_time

    # ── getting back to a state ────────────────────────────────────────────
    def route(self, src, dst):
        """The steps already seen to lead from src to dst, or None."""
        if src == dst:
            return []
        back = {src: None}
        q = collections.deque([src])
        while q:
            at = q.popleft()
            for d in DIRS:
                to = self.moved.get((at, d))
                if to is None or to in back:
                    continue
                back[to] = (at, d)
                if to == dst:
                    out = []
                    while back[to] is not None:
                        at, d = back[to]
                        out.append(d)
                        to = at
                    return list(reversed(out))
                q.append(to)
        return None

    def goto(self, x):
        """To state x: by the steps seen to lead there from wherever the walk
        is, again from wherever those land, and by opening the widget again.
        A widget that keeps its scroll and its lists' places as it closes, as
        the control room does, lands a replay from a fresh open somewhere
        else, and the steps from there are known. A state a level down is come
        at through its opener: out of the level, the walk goes to the opener,
        and South is pressed once the focus is on it -- never as part of a
        replay, which a press before the walk's could have sent elsewhere."""
        opened = 0
        level = split(x)[0]
        # A state reached only by a step taken from where a press or a back
        # left the focus has no steps from a fresh open: routed to, or not at all.
        known = self.paths.get(x)
        start = self.paths.get(level) if level else known
        for _ in range(12):
            cur = self.here()
            if cur == x:
                return True
            if level and cur == level:
                self.send("select")
                self.after(extra=0.35)
                self.mode = level
                continue
            goal = level if level and cur is not None and split(cur)[0] != level else x
            r = self.route(cur, goal) if cur is not None else None
            if r and len(r) <= len(known or []) + 8:
                self.replay(r)
                continue
            if cur is not None and self.prev is not None and self.prev[0] == goal \
                    and (cur, BACK[self.prev[1]]) not in self.edges:
                # The step back the way it came, which is how most of the
                # shell's rows and columns answer: seen once, it is a step
                # from here the walk need not take again.
                self.step(cur, BACK[self.prev[1]])
                continue
            way = self.as_before(cur, goal) if cur is not None else None
            if way:
                # A menu like one walked before, under another opener: its
                # entries by the steps that walk saw lead there, each taken
                # once from here and kept, so a step that lands elsewhere is
                # routed past the next time round.
                for d, want in way:
                    at = self.here()
                    if at is None or (at, d) in self.edges or self.step(at, d) != want:
                        break
                continue
            if opened >= 2 or start is None:
                break
            opened += 1
            self.open_fresh()
            if start:
                self.replay(start)
        return self.here() == x

    def as_before(self, cur, goal):
        """The steps from cur's control to goal's that the walk of the menu
        like cur's level saw, under the opener it was walked whole beneath, as
        (direction, state here) pairs; None where there are none, or the first
        has been taken from cur here already."""
        level, ci = split(cur)
        if level != split(goal)[0] or level not in self.like_of:
            return None
        like = self.like_of[level]
        # A menu that leaves the focus on what opened it, until a step takes
        # it in, starts from its opener: each opener stands for the other.
        # A step onto the opener on the way, which this names by the first
        # opener, lands elsewhere and is routed from there the next time
        # round, on the same steps.
        start = like + "@" + (split(like)[1] if ci == split(level)[1] else ci)
        r = self.route(start, like + "@" + split(goal)[1])
        if not r or (cur, r[0]) in self.edges:
            return None
        out, at = [], start
        for d in r:
            at = self.moved[(at, d)]
            out.append((d, level + "@" + split(at)[1]))
        return out

    def back_at(self, x, r):
        """After a press or an East from x, a level down: the level of the
        control that opened x's level, where that level has gone, the focus is
        back on its opener and the widget is as it was before South opened
        it, so that South there comes at the level again; else "?"."""
        opener = split(x)[0]
        level, oi = split(opener)
        now = {ident(c) for c in r.get("candidates", [])}
        if r.get("widget") == self.widget and focus_ident(r) == oi and now == self.opened_from.get(opener):
            return level
        return "?"

    # ── a step, and what it found ──────────────────────────────────────────
    def fault(self, kind, where, detail, about=None):
        """A fault; one `about` a control already said of it is not said again."""
        if about is not None:
            if (kind, about) in self.said:
                return
            self.said.add((kind, about))
        self.faults.append({"kind": kind, "where": where, "detail": detail})

    def note(self, kind, where, detail):
        self.notes.append({"kind": kind, "where": where, "detail": detail})

    def step(self, x, d):
        """One move from state x, recorded: the state it reached, or None."""
        self.send("move", d)
        r = self.after(asked=False)
        self.prev = (x, d)
        i = focus_ident(r)
        f = r.get("focus") or {}
        xi = split(x)[1]
        how = "%s from %s" % (d, self.name(x)) if is_control(xi) else \
            "%s from the widget as it opens" % d
        y = None
        if r.get("widget") != self.widget:
            self.fault("closed", how, "a move closed the widget (the shell shows %s)" % r.get("widget"))
        elif not is_control(i) and i == xi and r.get("outcome") == "" and f.get("visible", True):
            # The step was taken where the focus already was, which is no
            # control: a widget that walks its own actions by a highlight
            # of its own, as the setup wizards do. Its controls are reached
            # that way, and the walk has nothing to step on to.
            self.self_lit(i, f)
        elif not is_control(i):
            self.fault("lost", how, lost_words(i, f))
        else:
            y = self.mode + "@" + i
            if y != x:
                if not f.get("ring") and not is_view(i) and i.split("|", 1)[0] not in TEXT:
                    self.fault("unringed", how, "%s has the focus and no ring" % self.name(y), i)
                if f.get("shown", 1) < 0.5:
                    # Looked at again: a list or a grid that scrolls in an
                    # animation, as the movie browser's do, shows it a moment on.
                    time.sleep(0.5)
                    again = self.read().get("focus") or {}
                    if focus_ident(self.last) == i and again.get("shown", 1) < 0.5:
                        self.fault("offscreen", how, "%s has the focus with %d%% of it in view"
                                   % (self.name(y), round(again.get("shown", 0) * 100)), i)
        self.edges[(x, d)] = {"to": y, "outcome": r.get("outcome", "")}
        if y is not None and y != x:
            self.moved[(x, d)] = y
            self.reach(i)
            if y not in self.paths and x in self.paths:
                self.paths[y] = self.paths[x] + [d]
                self.order.append(y)
                self.queue.append(y)
        return y

    def self_lit(self, i, f):
        """The controls under a focus that takes the arrows itself, reached by its highlight."""
        path = f.get("path", "")
        under = [ident(c) for c in self.last.get("candidates", [])
                 if path == "" or c.get("path", "").startswith(path + ".")]
        fresh = [k for k in under if k not in self.reached_at[self.mode]]
        for k in fresh:
            self.reached.add(k)
            self.reached_at[self.mode].add(k)
        if fresh:
            self.note("highlight", f.get("type") or "the widget",
                      "takes the arrows itself and walks its %d control%s by a highlight of its own"
                      % (len(under), "" if len(under) == 1 else "s"))

    # ── the walk ───────────────────────────────────────────────────────────
    def expandable(self, state):
        mode, i = split(state)
        if state == self.root:
            return True
        if not self.counted(i):
            return False
        # A level down, only what South opened is walked from: the rest is
        # the level above's, walked there.
        return not mode or i in self.below.get(mode, ())

    def walk_from(self, x):
        self.walked.add(x)
        for d in DIRS:
            if (x, d) in self.edges:
                continue
            if self.timed_out():
                break
            if not self.goto(x):
                self.note("irreproducible", self.name(x), "the steps that first reached it did not reach it again")
                break
            self.step(x, d)

    def explore(self, root, wanted):
        """Breadth first from root, over what this level answers for; then, while
        any of `wanted` is unreached, on from the other controls reached -- the
        sidebar beside a page, or a level down the level above's -- the nearest
        to what is unreached first, as a pad comes at it from them."""
        def centre(i):
            b = self.boxes.get(i) or [0, 0, 0, 0]
            return (b[0] + b[2] / 2, b[1] + b[3] / 2)

        self.root = root
        self.queue = collections.deque([root])
        level = split(root)[0]
        aside = 0
        while not self.timed_out():
            while self.queue and not self.timed_out():
                x = self.queue.popleft()
                if x not in self.walked and self.expandable(x):
                    self.walk_from(x)
            missing = [i for i in wanted() if i not in self.reached_at[level]]
            near = [s for s in self.order if split(s)[0] == level and s not in self.walked
                    and is_control(split(s)[1])]
            if not missing or not near or aside >= MAX_ASIDE:
                return

            def gap(s):
                cx, cy = centre(split(s)[1])
                return min((cx - mx) ** 2 + (cy - my) ** 2 for mx, my in map(centre, missing))
            aside += 1
            self.walk_from(min(near, key=gap))

    def traps(self, states):
        if len(self.top) < 2:
            return
        for x in states:
            tried = [self.edges.get((x, d)) for d in DIRS]
            if any(t is None for t in tried):
                continue
            if any(t["to"] is not None and t["to"] != x for t in tried):
                continue
            if all(t["outcome"] == "" for t in tried):
                # Every arrow taken where the focus is: a search field that
                # walks a list or a grid by a highlight, as the launcher's
                # and the emoji picker's do, or a control that keeps them
                # all for its value. Which, the code says.
                self.note("keeps", self.name(x), "takes every arrow itself: a highlight it moves, or a trap")
            else:
                self.fault("trap", self.name(x), "no direction leads to another control")

    def press(self, x, level):
        """South on state x; a level down is walked where it opened one."""
        i = split(x)[1]
        before = {ident(c) for c in self.last.get("candidates", [])}
        hold = self.surface() == "widget-hold"
        label = self.labels.get(i, "")
        if self.ends.get(i):
            self.note("south-skipped", self.name(x), "not pressed: it ends %s" % self.ends[i])
            return
        skip = re.compile(self.o.south_skip, re.I) if self.o.south_skip else None
        if not hold and skip and skip.search(label):
            self.note("south-skipped", self.name(x), "not pressed: its words match %s" % self.o.south_skip)
            return
        self.send("select")
        if hold:
            time.sleep(0.05)
            self.send("release")
        r = self.after(extra=0.35)
        if r.get("widget") != self.widget:
            self.note("south", self.name(x), "South changed the widget to %s" % r.get("widget"))
            self.mode = "?"
            return
        if hold:
            self.note("hold", self.name(x), "a hold: South's press fills it, and its let-go ends it")
            return
        outcome = r.get("outcome", "")
        t = i.split("|", 1)[0]
        if outcome == "none":
            if t in UNPRESSED:
                self.note("south", self.name(x), "nothing to press, and South presses nothing")
            else:
                # An entry of a menu many openers share is one control: its
                # press that does nothing is said once, under the first
                # opener it did nothing under, and not again under each.
                self.fault("south", self.name(x), "South does nothing", i if level else None)
        elif outcome not in ("", "pressed"):
            self.note("south", self.name(x), "South was not taken as a step (outcome %r)" % outcome)
        if not self.kept("South on %s" % self.name(x), r):
            self.mode = "?"
            return
        after = {ident(c) for c in r.get("candidates", [])}
        new = after - before
        # A level down adds controls and takes next to none away: a menu, a
        # list, an editing mode. A page that South changes to takes its
        # controls with it, however many the sidebar beside it keeps.
        gone = len(before - after)
        if new and gone <= max(2, len(before) // 20) and level == 0:
            self.below[x] = new
            self.opened_from[x] = before
            self.lists[x] = {row_of(i.split("|", 1)[1]) for i in new} - {""}
            self.mode = x
            sub = x + "@" + focus_ident(r)
            self.reach(focus_ident(r))
            if sub not in self.paths:
                self.paths[sub] = self.paths[x] + ["select"]
                self.order.append(sub)
            self.note("opened", self.name(x), "South opened %d control%s, walked a level down"
                      % (len(new), "" if len(new) == 1 else "s"))
            # What the menu offers, by each control and its words: the
            # gesture grid's chips each open the one dropdown on the same
            # entries, which are the same rows by their place as well.
            offers = frozenset((i, self.labels.get(i, "")) for i in new)
            like = self.menus.get(offers)
            self.walk_below(x, sub, like)
            if like is None and not self.out_of_time:
                self.menus[offers] = x
        elif new or after != before:
            if new and gone:
                self.note("south", self.name(x), "South changed the view: %d controls gone, %d new" % (gone, len(new)))
            self.mode = self.back_at(x, self.last) if level > 0 else "?"
            if level > 0 and self.mode != "?":
                # What its opener says now it is put away: a dropdown's chip
                # says the value just chosen.
                self.took[x] = self.labels.get(split(split(x)[0])[1], "")
        elif t in TOGGLES and focus_ident(r) == i:
            self.send("select")
            self.after()

    def walk_below(self, x, sub, like=None):
        """What South on x opened, walked: each of its controls stepped to,
        and South and East from each; or, where `like` opened a menu that
        offered the same before and it was walked whole there, each entry
        come at from the one pressed before it and pressed, and East from
        one (sweep)."""
        if like is None:
            self.explore(sub, lambda: [i for i in self.below[x] if not self.left_out(i)])
            states = [s for s in self.order if split(s)[0] == x and split(s)[1] in self.below[x]]
            self.traps(states)
            for s in states:
                if self.timed_out():
                    return
                if self.goto(s):
                    self.press(s, 1)
            for s in states:
                if self.timed_out():
                    return
                self.east(s, 1)
        elif not self.sweep(x, like):
            return
        for i in self.below[x]:
            if i not in self.reached_at[x] and not self.left_out(i):
                self.fault("unreached", '%s, after South on %s' % (self.name("@" + i), self.name(x)),
                           "no direction leads to it (at %s)" % ",".join(str(v) for v in self.boxes.get(i, [])))

    def sweep(self, x, like):
        """The menu South on x opened, like the one South on `like` opened and
        walked whole there: each entry, in its list's order, come at from the
        one pressed before it by the steps that walk saw (as_before), and
        pressed. Where each press there left `like` saying another value, as
        a dropdown's chip says the one it holds, the same press here leaves x
        saying the same. East is tried from the first. False where the walk's
        time ran out."""
        self.like_of[x] = like
        entries = sorted((i for i in self.below[like] if i in self.reached_at[like] and not self.left_out(i)),
                         key=self.place)
        shows = len({self.took.get(like + "@" + i) for i in entries} - {None}) > 1
        first = None
        pressed = 0
        for i in entries:
            if self.timed_out():
                return False
            s = x + "@" + i
            if not self.goto(s):
                continue
            first = first or s
            self.took.pop(s, None)
            self.press(s, 1)
            pressed += 1
            was, now = self.took.get(like + "@" + i), self.took.get(s)
            if shows and was is not None and now is not None and now != was:
                self.fault("south", self.name(s), 'South left what opened it saying "%s", where the same press '
                           'under %s left that saying "%s"' % (now, self.name(like), was))
        if first is None or self.timed_out():
            return not self.timed_out()
        self.east(first, 1)
        self.note("same-menu", self.name(x), "offers what South on %s did, each entry pressed and backed out of "
                  "there: here %d stepped to from the one before and pressed, and one backed out of"
                  % (self.name(like), pressed))
        return not self.timed_out()

    def place(self, i):
        """Where a control stands in the order a menu's steps go: a list's row by
        the list and its index there, the rest by its box, top to bottom."""
        path = i.split("|", 1)[1] if "|" in i else ""
        at = path.rfind("#")
        m = re.match(r"\d+", path[at + 1:]) if at >= 0 else None
        b = self.boxes.get(i) or [0, 0, 0, 0]
        return (row_of(path), int(m.group()) if m else -1, b[1], b[0])

    def kept(self, how, r):
        """After a South or an East that left the widget open: the focus on a ringed control."""
        i = focus_ident(r)
        f = r.get("focus") or {}
        if not is_control(i):
            # Looked at again a moment later: a widget folding back into the
            # island, as the launcher does on its own Escape, hides the
            # focus with everything else before the shell says it is closed.
            time.sleep(0.8)
            again = self.read()
            if again.get("widget") != self.widget:
                return False
            i = focus_ident(again)
            f = again.get("focus") or {}
        if not is_control(i):
            self.fault("lost", how, lost_words(i, f))
            return False
        if not f.get("ring") and not is_view(i) and i.split("|", 1)[0] not in TEXT:
            self.fault("unringed", how, "%s has the focus and no ring" % self.name("@" + i), i)
        return True

    def east(self, x, level):
        if not self.goto(x):
            return
        self.send("back")
        r = self.after(extra=0.1)
        outcome = r.get("outcome", "")
        where = self.name(x)
        down = "a level down: " if level else ""
        # "closed" is the stack's own word for a close it began: an island's
        # widget folds back into the island before the shell says hidden.
        if r.get("widget") != self.widget or outcome == "closed":
            what = "opens " + str(r.get("widget")) if r.get("widget") not in (self.widget, "hidden") else "closes"
            if level > 0 and what == "closes":
                self.fault("east", where, "East closes the whole widget, not what South opened")
            self.east_tally[down + what] += 1
            self.mode = "?"
            return
        self.mode = "?"
        if outcome == "back":
            if self.kept("East from %s" % where, r):
                self.note("east", where, "back a level to %s" % self.name("@" + focus_ident(r)))
        elif outcome == "" and (focus_ident(r) != split(x)[1] or level > 0):
            if self.kept("East from %s" % where, r):
                self.east_tally[down + "taken by what is open"] += 1
                if level > 0:
                    self.mode = self.back_at(x, self.last)
        elif outcome == "":
            self.mode = split(x)[0]
            self.east_tally["taken by the control"] += 1
        else:
            self.fault("east", where, "East does nothing (outcome %r)" % outcome)

    def run(self):
        start = self.open_fresh()
        self.top = {ident(c) for c in start.get("candidates", [])}
        root = self.here()
        if not is_control(focus_ident(start)):
            self.note("opens", "the widget", "it opens with no control focused: a first step takes the first")
        self.paths[root] = []
        self.order.append(root)
        if is_control(focus_ident(start)):
            self.reach(focus_ident(start))
        self.collecting = True
        self.explore(root, lambda: [i for i in self.top if self.counted(i)])
        self.collecting = False
        tops = [s for s in self.order if split(s)[0] == "" and is_control(split(s)[1]) and not self.left_out(split(s)[1])]
        self.traps(tops)
        for x in tops:
            if self.timed_out():
                break
            if self.goto(x):
                self.press(x, 0)
        for x in tops:
            if self.timed_out():
                break
            self.east(x, 0)
        for what, n in sorted(self.east_tally.items()):
            self.note("east", "%d control%s" % (n, "" if n == 1 else "s"), what)
        # A list's row reached under one place and seen under another, as
        # its delegates are made in the order it scrolls, is the same row.
        named = {(i.split("|", 1)[0], self.labels.get(i, "")) for i in self.reached if self.labels.get(i, "")}
        unreached = [i for i in sorted(self.top) if i not in self.reached and not self.left_out(i)
                     and (i.split("|", 1)[0], self.labels.get(i, "")) not in named]
        for i in unreached:
            self.fault("unreached", self.name("@" + i), "no direction leads to it (at %s)"
                       % ",".join(str(v) for v in self.boxes.get(i, [])))
        return unreached


def _quote(s):
    return "'" + str(s).replace("'", "'\\''") + "'"


def main(argv):
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("--read", required=True)
    p.add_argument("--open", required=True)
    p.add_argument("--close", required=True)
    p.add_argument("--events", required=True)
    p.add_argument("--surface", required=True)
    p.add_argument("--wait", type=float, default=0.15)
    # How long beyond its own wait a read waits for the shell to settle.
    p.add_argument("--settle-wait", type=float, default=10.0)
    p.add_argument("--budget", type=float, default=900)
    p.add_argument("--json")
    p.add_argument("--leave", action="append", default=[])
    p.add_argument("--only", action="append", default=[])
    # Words South is not pressed on as well, for a walk by hand: what ends
    # something says so itself (the header's WHAT SOUTH IS NOT PRESSED ON).
    p.add_argument("--south-skip", default="")
    p.add_argument("id")
    p.add_argument("arg", nargs="?", default="")
    o = p.parse_args(argv)
    title = o.id + ("/" + o.arg if o.arg else "")
    w = Walk(o)
    try:
        if w.read().get("pads", 1) <= 0:
            print("  note %s: the shell counts no pad, so no ring is drawn and every step reads as unringed: sandbox.sh pad dualsense" % title)
        w.open_fresh()
        surface = w.surface()
        if surface not in ("widget", "widget-hold"):
            print("  skip %s not exercised: it reads the pad's events itself (the surface is %s)" % (title, surface or "none"))
            return 2
        if not w.last.get("windowActive", True):
            print("  note %s: the widget's window has no keyboard, so each step is walked without the controls' own keys" % title)
        unreached = w.run()
    except NoShell as e:
        print("  skip %s not exercised: %s" % (title, e))
        return 2
    finally:
        run(o.close)
    seconds = time.monotonic() - w.started
    counted = [i for i in w.top if not w.left_out(i)]
    print("walk %s: %d controls, %d reached, %d never reached, %d steps, %d opens, %d s%s" % (
        title, len(counted), len([i for i in counted if i in w.reached]), len(unreached), w.steps, w.opens,
        round(seconds), ", out of time" if w.out_of_time else ""))
    # What waiting for a page's own checks cost the walk, and how often a
    # move met a poll it did not wait for: a page that polls was walked at
    # what its checks took, a step at a time, and nobody had measured it.
    if w.asked_reads:
        w.note("probe", w.widget, "waited %.1f s for probes and polls, over %d read%s"
               % (w.asked_s, w.asked_reads, "" if w.asked_reads == 1 else "s"))
    if w.polled:
        w.note("poll", w.widget, "a poll was out after %d move%s, which ask nothing: the page's own, not waited for"
               % (w.polled, "" if w.polled == 1 else "s"))
    shown = 0
    unreached_n = sum(1 for f in w.faults if f["kind"] == "unreached")
    for f in w.faults:
        if f["kind"] == "unreached":
            shown += 1
            if shown > 12:
                continue
        print("  fault %-10s %s: %s" % (f["kind"], f["where"], f["detail"]))
    if unreached_n > 12:
        print("  fault unreached  and %d more, in the report" % (unreached_n - 12))
    for n in w.notes:
        print("  note  %-10s %s: %s" % (n["kind"], n["where"], n["detail"]))
    if o.json:
        with open(o.json, "w") as f:
            json.dump({
                "widget": o.id, "arg": o.arg,
                "controls": [{"ident": i, "label": w.labels.get(i, ""), "row": w.rows.get(i, []), "box": w.boxes.get(i, [])}
                             for i in sorted(w.top)],
                "reached": sorted(w.reached), "paths": w.paths,
                "edges": [{"from": a, "dir": d, **e} for (a, d), e in w.edges.items()],
                "faults": w.faults, "notes": w.notes, "steps": w.steps, "opens": w.opens,
                "seconds": round(seconds, 1), "probeSeconds": round(w.asked_s, 1), "probeReads": w.asked_reads,
                "polled": w.polled, "outOfTime": w.out_of_time,
            }, f, indent=1)
    return 1 if w.faults else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
