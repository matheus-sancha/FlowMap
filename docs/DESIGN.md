# FlowMap — Design

Why the app behaves the way it does. Cited from code by section number, e.g. `(DESIGN.md §6.4)`.
Read before changing behaviour; update in the same commit that changes it.

Status: agreed 2026-08-03 in design interview. M1–M3 built; §16 tracks what each one settled.

---

## 1. What FlowMap is

A Value Stream Mapping builder and production-flow simulator for manufacturing engineers and
planners running load-vs-capacity studies. Local-first Flutter desktop app for Windows, shipped
as a zip drop (see the `flutter-desktop-app` skill; worked example `C:\src\Chronus`).

**Scope of v1: everything.** Builder, static capacity math, and the discrete-event simulation all
ship in the first drop. Consequence: every model decision below had to be settled before build.

### 1.1 Stack

Flutter · Riverpod · Drift/SQLite · go_router · `pdf` · `archive` + `xml` (documents and `.xlsx`) ·
`window_manager`.
Feature slices `data → application → presentation`; repositories are the only code touching Drift;
all arithmetic lives in `application/` as pure functions.

---

## 2. Storage and portability

**A project is a document.** One `.flowmap` file holds one project and the plant it runs on: a zip
carrying `manifest.json`, `plant.json` and `project.json`. It is opened from anywhere — a PC, a
network share, OneDrive — worked on, and saved; sharing it is handing over the file.

**The working database is a scratch copy, not the record.** Opening a document empties every plant
and project table and loads the document whole, so what is in the database *is* what is in the file.
That is what keeps collisions impossible: `workcenter_types.name` and `shift_patterns.name` are
unique and `seedReferenceData` installs built-ins on every machine, so a merge would collide by name
on every open. `%APPDATA%` keeps only what belongs to the machine rather than to the work — app
settings, the templates folder (§10.2), the diagnostics log (§15), and stored runs.

**Opening replaces everything or nothing** (#75). The tables are emptied and filled in one
transaction, so a load that fails anywhere — a row the database refuses, a full disk, the process
ending — leaves them holding the document that was open, and that one simply goes on; an edit made in
the meantime is still there and is saved. Foreign keys stay on and are judged as the transaction
ends (`defer_foreign_keys`). Before this every row was a write of its own: a failure half-way left
half a document, put right only if the one before it could be loaded again, and the shipped example's
765 rows took 3.3 s on a disk where they now take 17 ms.

**A document with something missing opens, and says so** (#75). One can refer to a row it does not
carry, and up to 2.2.0 FlowMap could write it that way itself: a save read the tables one at a time,
so an edit landing between two of them reached the file in part. 2.2.0 opened such a file with every
row it had, checked nothing, and said nothing. Refusing it would lock somebody out of their own work,
and the transaction cannot end with a reference to nothing in it, so the reference is settled as if
the missing row had just been deleted, by the rules the schema already has: it is cleared (a
workcenter's type, a step's workcenter), or its row goes with everything below it (the orders of a
missing part). A message says that something was missing, and where the file is kept as it was.

**The file as it was is kept beside it**, as `<name> (original <date> <time>).flowmap`, before
anything is saved over it (#75). Leaving a project saves it even when nobody changed anything, so
opening such a file and closing it again used up the only copy of the rows that went, among them
orders somebody had typed. The app makes the copy, because a message asking for one is read once, by
people who cannot be walked through recovery.

- It is made once the lock is held. A file somebody else has open is not this session's to save over,
  and one in a folder that takes no new files does not open at all, having no room for its lock.
- An existing file is never written over. A copy that already holds exactly the same is the one
  named, so a file opened again before anything was saved over it, after a crash or because it is
  read-only, is kept once.
- **If it cannot be made, the file is not saved over.** The project still opens, and the message says
  so. Every save tries the copy again first, and has failed like any other if that fails. *Save a
  copy* over the project's own file waits for it too. A project left with nothing changed then leaves
  its file alone, unless somebody has deleted it, and trying to open another in vain is no change.
  The message begins with what matters to whoever reads it: their changes are not being saved.
- A file name too long for the copy's to fit in 255 bytes is cut in the copy's name.

**The project and its studies are never lost to this.** By those rules one missing cell deletes every
study in it, which in the shipped example is all three and their 250 orders, for want of a name. Where
the project, a study, a line or a cell names a plant, a shift pattern, a cell or a line that is not
there, an empty one called `?` is put in its place, under the same id, so all that belonged to it
still does. An empty shift pattern has no working day: hours are not guessed. A file broken in any
other way is refused as before.

**A save reads all the tables in one transaction** (#75), which is what stops such files from being
written: an edit is in all of them or in none, and waits the few milliseconds the read takes.

**There is no Save for the project.** Every edit commits to the database as it always has, and the file
follows a couple of seconds later; the indicator at the foot of the sidebar reads `saved 14:22` or
`saving…`. Unsaved work would be new vocabulary on every screen, for people who cannot be walked through
recovery. The one place that has it is a step open in its panel, whose fields wait for *Save step* and
are asked about before they are lost (§12.2); until then they are not in the database either. Every
write is whole, to a temporary sibling, then renamed atomically — a zipped document is only safe in a
synced folder because it is never observed half-written. When a save has failed the indicator says that
the latest changes are not in the file and that closing could lose them. It used to call them safe,
which they are only until then: closing tries once more, and what it cannot write is lost.

**A document is packed and unpacked on a background isolate** (#74). Every autosave used to turn all
the tables into JSON and zip them where the app draws, and every opening did the reverse. Only
reading the tables is still done there (40 ms for the 20,765 rows below, in a debug build), and
handing the rows over. The longest single hold on the app, for that packing alone, measured compiled
ahead of time as a release build is:

| | before | now | the whole of it, before → now |
|---|---|---|---|
| packing the shipped example (765 rows) | 3.8 ms | 0.2 ms | 3.7 → 3.0 ms |
| unpacking it | 1.3 ms | under 0.1 ms | 1.3 → 2.0 ms |
| packing 20,765 rows | 108 ms | 22 ms | 108 → 118 ms |
| unpacking them | 71 ms | 12 ms | 71 → 81 ms |

So it pays at every size, and an isolate is started for each rather than kept waiting. Nothing about
when a save counts as done has moved. The write waits for the packing as it does for the disk, so
closing waits for both. The file is compared with the one this session knows after the packing, right
before the rename. **An isolate that cannot start, fails or ends without an answer is a failed save**,
like a full disk: the state says so, the file is left as it was, the next edit tries again and
closing still ends.

**A document that cannot be put back is closed, with its work in its file** (#74). What was to replace
the open one can be in the tables before it is refused: somebody took its lock at the same moment, or
*New project* had emptied them. The open one is then read back from what its last write left. It is
unpacked on a background isolate, and where the app runs when that fails, because a held window is
better than a project gone from it. Should the tables not take it either (a full disk), it is closed
and its lock let go, and a message says that it was closed, and that its work is saved or in which
`(conflict …)` copy. After *New project* saved over that very file, only a copy is told of: the work
in the file was replaced, as the person agreed to.
Before this it stayed on screen, reading `saved`, over tables that held the other project, and what
was typed then reached no file. _Rejected: following the tables again regardless._ They may hold a
copy of the same project, under the same id, and the next save would put that one over its file.

**One project is opened at a time** (#74). Opening, *New project* and *Save a copy* each wait for what
was asked for before them, because there is one set of tables. Two at once could end with one
project's session following the other's tables and saving them over its own file. The opening screen
covers the window, so nobody has been seen to do it; random sequences of openings did. Closing does
not wait in that line: it calls off whatever has not begun, and a document that is being put back
when it is asked to go stays put away.

**The JSON carries no spaces.** Nobody reads it by eye, the indentation was a quarter of it, and
2.2.0 opens it all the same.

**The temporary file's name is used once** (#75): `<file>.<8 hex digits>.saving`. It was
`<file>.saving` for everybody, so two saves into one folder could write into the same one and rename
the mixture into place. A save that fails deletes its own. One that never ended is deleted by a later
opening of that document, the old name included, **once it is more than a day old**: it is only
litter, while one taken from under a colleague on this version or an older one fails their save. The
age is taken from the folder's clock as well as this computer's, whichever makes it younger, because
a share stamps files with its server's time.

**A file somebody else has open is tried again**, after 50, 100, 200 and 400 ms. Windows refuses to
replace an open file, and a virus scanner or a sync client opens each one just after it is written.
Three quarters of a second is short against the eight that closing waits; after it the save has
failed as any other does, the file before it is whole, and the next edit tries again.

**A file is saved over only while it is still the one this session read or wrote**, and that is asked
after the temporary file is written, immediately before the rename and again after each of those
waits, because whoever had it open may have been putting another version there. A file that is not
ours is left alone, and leaving the document keeps the work beside it as a `(conflict …)` copy. The
check may be wrong in one direction only — looking twice at a file that is ours — so (#75):

- Another length: replaced.
- The length and the modified time known: the last 64 KB are compared. The time alone would miss a
  replacement, because FAT counts it in steps of two seconds, some sync and backup tools carry it over
  from the original, and two documents a digit apart are often equally long. A zip ends with the
  checksum of everything in it, so another document has another end; and one of up to 64 KB, twice the
  shipped example, is compared whole.
- Any other time, earlier or later: the whole file is compared, with the bytes this session keeps in
  memory anyway. If it is the same, the new time is the one known from then on.

What it cannot see is damage in the middle of a longer file that leaves its length, its time and its
list of checksums alone, and saving over that repairs it.

_Rejected: a hash of the file, computed in an isolate._ It has to read the whole file, which on a
share is the part that costs; the comparison itself is about a millisecond.

**`saved` means the file has the last edit, however slow the folder is.** On a network or synced
folder a write can outlast the two-second pause, so an edit can come due while the one before it is
still being written. It waits, and everything due by the end of that write goes out in one more, not
one each. Until then the indicator stays on `saving…`: the write that just ended does not hold the
edit, so it does not get to say `saved`. Before this (#93) the waiting save took its own spent timer
for a newer save and gave way to it, so the edit reached the file only with the next one or on
close, and a crash in between lost it from the file under an indicator reading `saved`.

**Closing waits, and the wait is the point.** The close button does not end the process: `CloseGuard`
refuses it, flushes the document, releases the lock, and only then destroys the window — bounded at
eight seconds, because a close button that never closes is worse than the lock it was protecting. A
step with something typed in it is asked about before any of that (§12.2), which waits as long as the
reader takes, and *Keep editing* or a save that fails leaves the window open.
Before this (drive, 2026-09-13) nothing between the button and the exit ran `DocumentSession.close`,
so every close lost whatever was still inside the two-second debounce *and* left the lock standing
for five minutes, telling the same person on their next launch that somebody else had the file.

**Closing also waits for a document that is already being put away.** Opening or creating another
writes the open one a last time first, and *Close* in the menu does the same; on a slow folder the
window can be closed in the middle of either. There is one last write and one release of the lock,
in that order, and everyone who asks waits for them. Before this (#99) the second to ask got its
answer at once, so the lock went and the app could end with the last edit still on its way. What was
to be opened next is then not opened, because its lock would outlive the window; and opening waits
for a close in the same way, because that close still reads its last write out of the tables. A last
write that fails or never ends changes nothing about the eight seconds.

**And for one that is still loading** (#76). A document has its lock from before it is loaded, so a
window that went meanwhile left it locked for five minutes. Closing waits for the load, then closes
what it loaded, within the same eight seconds. A window closed just before or just after the load
can still leave that lock: before it, while *New project* or *Save a copy* is writing the file it is
about to open, and after it, while the document that was open lets go of its own lock.

**And for `window.json`** (§12.9), for up to two seconds. The window's place is written as it closes,
and the scale and the sidebar's collapse and width as they change, each by code that does not wait. Before this (#78)
the window could go first: with nothing open there was no document to wait for, so a window moved and
closed at once could forget its place, and an exit in the middle of the write could leave a file that
does not parse, which forgets the scale, the collapse and the width as well.

**An edit made during the last write is written too.** The document is still listened to during that
write, and an edit heard meanwhile sends it round once more — into the same `(conflict …)` copy
when that is where the work is going. An edit is heard only once it has committed, so after each
write the database is asked one thing more: it answers in order, and by then every edit already sent
to it has been heard. What is sent after that question is not waited for: an edit begun once the
last write has ended, or the write of one that reads first, outside a transaction, and is still
reading. It used to stop listening before it wrote, and an edit made in between reached no file.

**A second of that wait is redundant, and is being kept anyway — decided 2026-09-14.** Reported from
the field as *"the app is taking a little bit of time to close"*, and the reading is that `detach`
writes **unconditionally**: it captures the database, serialises the zip, reads the whole file back
off disk to compare it byte for byte, and renames a new one into place, even when nothing has
changed since the last save. On a synced or network folder the read-back and the write are most of
the delay. (Since #75 the read-back is at most 64 KB unless the file's time has changed; the write is
what is left.) `_onDisk` and `_state` already carry enough to know the session is clean, so the write
could be skipped outright.

**It is not skipped, because the comparison is also what notices the file was replaced** — the
check that turns a lost overwrite into a `(conflict …)` copy beside it, and the half of this section
that exists because two documents were emptied on 2026-09-13. Skipping the write skips that
detection, which is defensible when there is no unsaved work to lose and is still a change to the
rule above rather than an optimisation. Weighed against a wait measured in a second or two, the
wait wins for now. **Revisit only with the `app.close` → `app.closed` interval measured on a real
synced folder**, and keep the replacement check whatever else changes.

**Sharing is sequential.** A `.lock` beside the document names who holds it and when they last said
so, refreshed about every minute while it is open and **stale after five**. A second person is told
who has it and offered a read-only copy; once the stamp stops being refreshed the next person simply
opens it. Nobody has to understand locks or decide to break one, so a crash or a dropped VPN heals
itself in minutes. Concurrent editing is out of scope (§16.x, #37) — that is a server and a merge
rule, not a storage choice.

**A lock is believed only once it has been read back** (#76). Whoever finds none creates the file,
and only one can where the share honours that; some let two machines create the same file, and taking
over a stale lock is not a single step anywhere. So whoever takes it writes their name, waits 300 ms
and reads: of two who tried at once, the last to write has it and the other is told so. The document
loads during that wait, so it adds nothing to an opening that takes longer than that, and a refusal
that comes after the load puts the document that was open back, as any refusal does. A lock file
that is empty or half written is probably being written that moment, so it is read again after the
same wait; if it still names nobody, it stands in nobody's way. The wait has to outlast the few round
trips between a rival's look and the rival's write. It cannot outlast a sync client that carries the
lock to another machine in its own time: there two people can both be let in, and the replacement
check above is what keeps both their work.

**Every lock is one length, filled up with spaces to 1024 bytes** (#76). Writing a file empties it
and then fills it, so two machines taking over one lock can both empty it before either fills it.
The second name then lands on top of the first, and the end of a longer first one stayed behind it:
nobody could read that, so both were refused. At one length the last to write covers the other
whole. Any reader passes over the spaces, 2.2.0's too, which is why this and not a reader that puts
up with a tail: 2.2.0 would still have taken such a lock for none. Writing a second file and
renaming it over the lock would do it too, but Windows can refuse that while anybody is reading the
lock, and a sync client carries it as a delete and a new file. Trying again after a random wait
makes the collision rarer and the opening longer.

**A lock is refreshed and deleted only by the session that took it.** Each opening writes an id of
its own into the lock, and reads it before touching it. A laptop that wakes after somebody took over
its stale lock leaves theirs alone and stops refreshing; its own window stays open, and the
replacement check decides where its next save goes. Letting go waits for a refresh already under
way, which could otherwise write the lock back after it was deleted. A lock of its own that has gone
stale is left lying there: somebody may be taking it over that moment, the delete would land on
theirs, and a stale one stands in nobody's way. Before this, two people opening
at once both got the document, and an old holder's heartbeat overwrote the new holder's lock and its
close deleted it.

**The stamp is in UTC.** It was local time with no offset, so on a machine in another time zone a
live lock could read as stale, or a dead one as held for hours. A lock written by 2.2.0 or earlier
still says it that way and is read as this machine's local time, as before; those versions read the
new stamp correctly and pass over the id. They still take a lock without reading it back, and refresh
and delete it without looking, so beside one of them the two rules above hold only for this version.

**A document carries its plant and never its runs.** Resources are ~135 rows against ~630 of project
data, so the plant travels and a document opened anywhere produces the same numbers — which is the
whole of what makes sharing mean anything. Runs are ~489,000 rows against those 630, a factor of
**635**, so they stay on the machine that made them, keyed to the document by id (v32). A colleague
**re-runs** rather than receives, which §4.4's determinism makes exact.

**Rows travel column by column.** Tables are read with `SELECT *` and written back by the columns
that come out, so a column added to the schema is carried without anyone remembering to add it, and
a document carrying a column this build does not know is refused by name rather than silently
truncated. §2.6b caught `duplicateStudy` dropping a column twice, and a hand-written list is what
failed both times.

**The format versions independently of the schema.** `manifest.json` is read first and alone, so a
file from a build this one does not understand is refused with a sentence instead of a crash, and a
v28 document still opens on a v31 build.

_Rejected: a live SQLite file as the document._ The cheapest option by far — the same Drift schema,
almost no mapping code, no load and no save — and the only one that cannot be made safe. The file
would *be* a schema version, so opening an older one runs migrations on someone else's data; and a
sync client that catches a live `.sqlite` and its `-wal` mid-write can corrupt it, which is exactly
where these files are meant to live (`app_directory.dart`).

_Rejected: an explicit Save._ Full control over when work reaches a shared drive, at the cost of
introducing unsaved work to an app that has never had any.

_Rejected: keeping Resources local and shared._ It would have preserved more of the export/import
design, but two people on one shared document would bind to different plants, and the document could
not say whose was right — so one file could give two answers, which is the thing sharing was for.
The cost accepted instead is §2's original objection: two documents on one machine hold two copies of
the plant, and they drift.

> **This replaced the original §2, which chose one local database with explicit export/import and
> rejected file-per-project documents by name (#37).** Two of its three reasons had dissolved by the
> time it was revisited: a document carries its Resources (#24) and anything missing is matched or
> created (#23), so it is self-contained and does not leave a project referencing resources the
> receiving machine lacks. The third — a file format migrating separately from the schema — turned
> out to be the point rather than the objection.

---

## 3. Resources ↔ Project seam

Identity lives in **Resources**; period-scoped numbers live in the **Project**.

### 3.0 One word per concept

**A workcenter is a *workcenter*, everywhere.** Schema, Dart, screen, help text, exports, this file
and `HISTORY.md`. It was also called a *station* for most of the app's life — 42 uses in the English
strings against 35 of *workcenter*, and 44 of 82 source files carrying both, with `SimWorkcenter`
and `StationPool` six hundred lines apart in one file. Settled on 2026-09-12 by
[#29](https://github.com/matheus-sancha/FlowMap/issues/29).

*Workcenter* won because the expensive half was already there: every table, column and Drift row
said `Workcenter` and not one identifier under `lib/src/data` said `station`, so converging on it
cost no migration and could not touch a stored run. *Station* was shorter and more common in the
prose, and that is the whole of what was given up.

**The cost this was paying sat in the other two languages.** The translators followed the English
faithfully, so one concept became two full terms in each: *estación* (34) beside *centro de trabajo*
(25), *estação* beside *centro de trabalho*, plus a bare *centros* abbreviation in four more keys.
The Occupation screen rendered *Station* and *Workcenter* side by side. es and pt now say **centro
de trabajo** and **centro de trabalho** and nothing else — note the gender changes with the noun,
so the articles and adjectives around it moved too.

**What is *not* a workcenter.** A **machine** is a unit *inside* one: parallel capacity above one
means that many independent machines under a single workcenter (§3.1 covers when they should be a
pool instead), and *Machine Pace* / *Operator Pace* is the pacing mode of a workcenter type (§7.5).
Those uses stay.

**Studies, cells and lines are three concepts that look alike in the live plant**, which is the
other half of the same ticket. Study `Cell 2B` belongs to cell `Cell 2` and is scoped to line
`Line 2B`: it takes the word from one and the suffix from the other and is neither. The app cannot
rename a customer's data, so wherever a study is named beside a cell or a line it is written
**`name (cell · line)`** — the run filter's Studies menu and the *Run covers* chips. A study's row in
the sidebar is its name alone, because nothing beside it there is a cell or a line and the 224 px it
opens at do not hold all three (#116); its cell and line are the row's tooltip. This is not tidiness: the conflation produced a false drive finding on 2026-09-08 and had
already been written into the v2.0 map as one sentence merging a line's name with a study's
workcenter count.

| Resources (identity) | Project (per-project data) |
|---|---|
| Plant, Production Cell, Production Line, Workcenter (name, type), Workcenter Pool, Shift Pattern | Which shift pattern the plant uses, takt schedule per line, workcenter schedule periods, calendar exceptions |

**A workcenter is drawn under a set of production lines, not one.** `CLD-01` genuinely serves two
lines in a real plant, and membership is **organisational only** — it constrains nothing. Any study
of any line may target any workcenter of the plant whether it is filed under that line or not,
which is exactly what cross-line contention needs (§7.7). What membership affects is where the
workcenter appears in the Resources tree, and which line-scoped calendar exceptions reach it (§4.3).

_Rejected: a single `home_line_id`._ It shipped through M3 and was wrong: filing a workcenter under
a second line silently took it out of the first, so the tree fought the very arrangement the app
exists to analyse. Reported from the field; replaced by `workcenter_lines` in schema v7.

_Rejected: dropping line membership from Resources altogether._ Raised in the same report — if a
study names its workcenters anyway, filing them under a line looks like the same work twice. Weighed
and **kept** (2026-08-04): the duplication was really the bug above, and membership is what makes a
line-scoped calendar exception resolvable at all (§4.3). Without it that scope either disappears or
has to resolve through the studies that touch a workcenter, which couples the calendar to flow
structure. The tree also earns its keep at fifty workcenters. Membership stays optional, so a
workcenter filed nowhere is a perfectly ordinary one.

- Projects reference resources **by stable id**, so renames and type changes propagate everywhere.
- Deletion is **soft (archive)**: the row stays, disappears from pickers, and projects still using
  it show it flagged as archived rather than breaking.
- Each **simulation run additionally snapshots its inputs**, so a completed run stays explainable
  after the resources beneath it change.

_Rejected: copy-on-add into the project._ Self-contained projects can't share workcenter identity,
and cross-study contention (§7.7) requires one identity per physical workcenter.

### 3.1 Workcenter Pool

A named group of real workcenters in one plant, normally of the same type (`CNC Lathes` =
TRN-11..TRN-14). A flow step targets **either** a specific workcenter **or** a pool. An order sent to
a pool is dispatched to whichever member frees first; ties break by lowest utilization, then name
(deterministic). Capacity, operators, availability and rework come from each member's own schedule.

Pools are how two production lines genuinely compete for the same capacity.

_Rejected: pool as an N-slot capacity bucket._ Loses per-machine availability/operators and cannot
say which machine ran an order.

**A run keeps the members and gains the name.** Field feedback, 2026-08-15, from the first run driven
with two studies in it: `CLD-05` read as a loose machine, because a run's workcenters are workcenters
and nothing recorded what the reader had actually typed on the map. The members stay individual —
that is what says which machine ran an order, and it is the per-machine yardstick this section
protects — and the pool is stored beside them (§7.10) so the surfaces can put the word back.

**The Gantt groups; the Queue and Share tables label.** The chart runs down the page in flow order,
where a pool's machines already sit together, so naming the pool on each of their rows costs nothing
and its lane has somewhere to attach (§8.6). §8.1's two tables are *rankings*: their first row is the workcenter that
queued most, and clustering their rows by pool would mean the first row stopped answering that. They
name the pool beside the workcenter instead.

_Rejected: one aggregate row per pool._ Closest to how a planner speaks about it, and it needs a
summed denominator that discards exactly the per-machine reading the paragraphs above are defending.

**A workcenter may itself hold more than one order at a time** — `parallel_capacity`, one by
default. The engine gives it that many servers, and they are independent in every way that matters:
each has its own clock, its own busy total and its own memory of the last part it ran, so two units
of one machine pay changeovers separately. That is what running two orders at once *is*.

**A pool is the precedent, not the alternative**, and the arithmetic is deliberately identical: a
workcenter's units raise its capacity exactly as a pool's members do, and leave the per-machine
yardstick alone. So §8.4's occupation halves for two units while §6.1's flow equivalent still reads
one machine — which is what a pool of three already does, reporting 63 % occupation against an
equivalent of 0.99.

**Except where the operators set the pace** (§7.5). There the capacity is the crew, two units share
it, and a second one leaves both the capacity and §8.4's occupation where they were.

**Units multiply capacity and never the clock.** §7.2 measures a takt given in days on the pace
setter's *productive day*, so folding units into that figure would stretch the release cadence — and
how many machines a workcenter has is not how long its day is. Utilization's denominator does take
them, because its numerator is summed across units: counting one clock against two servers' work is
how a busy workcenter comes to report 200 %.

_Rejected: modelling it as a pool of invented members._ It needs no code at all — and it puts two
machines that do not exist into the plant, the Summary, the Queue table and every Gantt thereafter.

_Rejected: treating it as a batch process._ An oven or autoclave holds several orders in one window
and does not take twice as long for the second, which is a different model: it needs a loading policy
and a process time belonging to the load rather than to the batch size, contradicting §7.6. The
observed data decided it — HTR-02's process times scale with batch size, so it is two units.

---

## 4. Calendar engine

Everything numeric is computed against a working-time calendar. The core seam is a pure function
`advanceWorkingTime(workcenter, from, duration) → DateTime` that skips non-working time; it is
shared by the static occupation math and the simulation, and carries the heaviest test suite in
the app.

### 4.1 Shift patterns

A **Shift Pattern** is a Resources-level entity: name, cycle type (fixed weekly | rotating), an
ordered list of shifts (label, start, end, break duration, crosses-midnight flag), and the base
working weekdays. A project picks one pattern for its plant. `ABC` and `ABCD` ship as **seed data**
and are editable.

_Rejected: hard-coded ABC/ABCD enum._ Shift times change more often than plants do, and the
spec's own ABC example had 2nd and 3rd shift with identical times — a data fix, not a migration.

**A rotating pattern's shifts are time windows, not crews.** `ABCD` describes four crews
rotating through two 12-hour windows. Storing four shift rows would make the pattern worth 48
hours a day. Under a deterministic model (§4.4) which crew is on a given day changes nothing
observable, so `ABCD` seeds as two windows — `Day (A/C)` and `Night (B/D)` — and staffing both
gives exactly 24 hours of continuous coverage.

**The seeded ABC 3rd shift closes the day at 23:40–05:45.** The source specification listed 2nd
and 3rd shift with identical times, which cannot be right; seeding a duplicate window would have
counted the afternoon's capacity twice. The seed completes the 24-hour cycle instead, and is
editable like any other.

### 4.2 Staffing

A workcenter schedule period stores **one operator count per shift** in the plant's pattern
(ABC → `[1,1,1]`, or `[2,1,0]`), in the `1/1/1` notation the shop floor writes. `Shifts: 3` is
*derived* = count of shifts with operators > 0. A 0 means the workcenter is closed for that shift.

**The calendar takes a staffing *schedule*, not a fixed list.** Staffing changes between schedule
periods — three shifts in H1, two in H2 — so `WorkingCalendar` asks a `StaffingSchedule` per day
rather than holding one list. That is what lets a single `advance()` walk across 1 July and spend
the right capacity on each side of it.

_Rejected: a shift-count integer filled from the top._ Cannot express "runs 2nd and 3rd only", and
the count and the operators list can disagree about length.

### 4.3 Calendar exceptions

A project owns a list of exceptions: date or range, type `NON_WORKING` (holiday, shutdown) or
`EXTRA_WORKING` (which shifts, which operator counts), and a **scope** — whole plant | one
production line | one workcenter or pool. Base days come from the pattern; exceptions override,
most-specific scope wins.

Covers "plant closed 24–27 Dec" and "Saturday extra hours on CLD-01 only" — the latter being the
most common capacity lever there is. Rotating 24/7 patterns need no exceptions at all.

### 4.4 Losses: Availability and Rework

```
effective_process_time = process_time × (1 + rework) ÷ availability
effective_changeover   = changeover ÷ availability
```

A 10 h job on a 74 % / 3.7 % workcenter occupies it for 14.0 h of open working time.

**Availability takes hours out of the day, and setups and work share what is left** (#70). Asked how a
run should count a machine that is down 20 % of the time, Matheus chose _"Fewer usable hours per day"_:
at 80 % a day of ten open hours has eight that can be used, on whatever comes. So a process time, a
setup and a teardown are all **usable hours**, and each holds the workcenter for that ÷ availability on
the clock. A 1 h setup and 8 h of work starting Monday 08:00 are nine usable hours: the first eight fill
Monday, the ninth takes 1 h 15 min, and the order ends **Tuesday 09:15**. Until #70 a run derated the
work alone and gave 09:00, while the Summary took the loss out of the whole day (§8.4), so the two
disagreed about the same machine wherever a setup was typed.

**The loss is spread evenly over the day, not placed.** No stop is put on the calendar, so nothing says
at which hour of Monday the two are lost.

**It is counted once in every unit a setup can be typed in.** `days` is the workcenter's productive day,
open hours × availability (§6.1), so `1 day` of setup at 80 % is eight usable hours, which take the ten
open ones: one whole day of the calendar, whatever is lost. Dividing here is not a second charge, because
the multiplication only said how many usable hours were typed. At 100 % nothing is divided and nothing
moved.

_Rejected, and it stood from v17 to #70: a setup is literal, an hour however bad the uptime (§7.6)._
Then a machine down 20 % of the time loses none of it while it is being set up, and the Summary, which
takes the loss out of every open hour, could never agree with a run.
_Rejected: the engine's rule on the Summary too, with only the work derated on both._ It makes them
agree as well, but it leaves availability meaning one thing for work and another for setups.

**The simulation is deterministic**: same inputs always produce the same output, so two scenarios
differ only by what was changed, and a run is one pass rather than N replications.

_Rejected: stochastic breakdowns and rework._ Needs replication counts, seed management and
confidence intervals on every metric, and makes two runs of the same study disagree — unacceptable
when the output is a headcount decision.

---

## 5. The flow graph

### 5.1 Topology — linear spine

A study is an ordered sequence: `Supplier → [step | inventory]* → Customer`. A step targets a
workcenter or a pool. All demand parts share the step order; a part that skips a step has a blank
process time in that column. Parallelism comes from pools, not branches.

_Rejected: DAG with converging branches._ Forces part-specific routings (the flat demand table
breaks), join synchronisation, and branch-aware lead-time roll-up.
_Rejected: rework loops._ Double-counts against §4.4 and leaves theoretical lead time with no
closed form.

### 5.2 Symbols

- **Semantic** (on the spine, carry data, feed every calculation): Process step, Supplier, Customer
  — and the **queue on the link into each step**, which is not a node (§7.3).
- **Decorative** (free-placed annotation, never affects numbers): shipment truck, supermarket,
  kanban post, production-control box, information arrows, kaizen burst, operator icon, text note.

Kanban *rules* live in the study's release settings (§7.3), not in the kanban icon — drawing
documents intent; the number that drives the engine is typed where it can be validated.

**The arrow is the queue, and the queue type chooses it.** Every link on the spine is drawn from
something stored where it could be validated — the study's WIP cap, and the discipline on the queue
in front of the step the link runs into:

| Drawn | When | Why that is honest |
|---|---|---|
| **Push** — hatched shaft, with the inventory triangle beneath it | no discipline is set | Material moves downstream whether or not the next step asked, and piles up where it lands. The hatching *is* the mark of a push; the triangle says how much is standing there. |
| **Pull** — bare shaft | no discipline, and the study has a CONWIP cap (§7.3) | A release that requires a completion is a pull system. It is study-wide, so it reaches every link. |
| **A channel** — two rails, the rule's word between them, a tick in and a solid triangle out | the queue is set to FIFO, LIFO, EDD or SPT | Someone decided the order that queue comes off in, and a sequenced lane is what that is. |

**One channel shape for four rules, labelled.** The FIFO symbol already *is* a channel with `FIFO`
written in it, so `LIFO`, `EDD` and `SPT` in the same channel extend the convention rather than
inventing three glyphs — and nothing can be misread as a standard symbol meaning something else.
_Rejected: a colour per rule._ Cheap and legible on screen, and §13's PDF on a shop-floor wall is
often greyscale, where colour carrying meaning alone does not survive.

**Push and pull share a shaft; a channel does not.** This section used to say all three were one
shaft told apart by what went inside it, and the drawing followed: a hatched arrow with a divider
line and the word written above. That was a principle invented to describe an implementation. A
reader of a real value stream map recognises a FIFO lane as a *channel* — a fixed width, so it holds
a sequence rather than a pile; an entry mark and an exit mark that differ, so it has a direction —
and none of that is available to an arrow. So the channel is its own figure, and the two that
genuinely are variants of one shaft remain variants of one shaft.

**A link that carries a queue is drawn six tenths as wide as a process box** (#117): 100 to a box's 168.
It was as wide as a box, so that `FIFO CTG-01` fitted under it and every rung of the ladder came out
equal. Over seven steps that took half of the map, and the boxes, which are what is read, had to be
smaller for it. All that stands under a link now is **the amount**: which queue it is, and that it can
be set, are in its tooltip. The channel keeps its word, and that and the amount are what the width is
for. _The cost:_ the rungs are no longer equal, a link's being as narrow as the link. The last link, into
the customer, is narrower still: not a workcenter, no queue, nothing to make room for. _Rejected: sizing
the ladder independently of the map._ Rungs would be equal at any gap width, but a rung that does not sit
under the box or link it measures reads as the wrong one's time.

**The ladder alternates strictly, and a queue rung is drawn even when it is zero.** That is what makes
the comb regular; a queue holding nothing has a real answer rather than no answer. A link whose queue
is null contributes zero — an unbound step has no floor space, and the *second* link into a workcenter a
flow visits twice was already counted at the first — which is what keeps the rungs summing to the
footer's lead time (§17.4). The first build overlapped a queue's rung with the process rungs either
side by half a gap, and `LeadTimeLadderPainter` draws its riser at each rung's `left`: the path
doubled back 32 px at every queue, which is what made the teeth stubby and misplaced on the field's
first look at it.

Its stroke is 1.2 px, the same weight as the factory, the inventory triangle and the pool badge,
for the reason §1.7 gave the badge: a symbol drawn in a different weight reads as pasted onto the
map rather than part of it. **The channel, its word and the arrows grow with the text of the map**
(§5.4), all by one factor, so the shapes are the ones they were and only their size follows. The word is
the exception: it is set at 14 between rails that are still 18 apart, where it was 8, because at 8 it
would be the one text on an opened map under 11 px. The channel drops its label rather than overrunning
its own rails when a gap is narrower than the word. No link of the map is. Nothing is drawn over it
either: the control that adds a step stands above it (§5.3).

- **The kind belongs to the arrow's destination.** A queue forms in front of a workcenter, so it is that
  workcenter's discipline the channel describes. The last link runs into the customer, which is not a
  workcenter and has no queue, and falls back to the study's own kind.
- **An unset rule draws a push, not a FIFO.** The engine takes an undisciplined pile in arrival order
  because something has to be first, so "does this queue behave as FIFO" would be true everywhere and
  a channel on every link would say nothing. A stored rule is a decision; an absent one is not.
- **A queue beats the cap on the link it marks.** The cap describes the flow, the queue describes one
  line in it, and the more specific of the two is what gets drawn.
- **A shared queue is drawn once.** Two steps of one flow on one workcenter have one floor space between
  them, so the triangle and its figure go on the first link into it — and the lead-time ladder counts
  it once. The *discipline* still marks every link into that workcenter: what is deduplicated is the
  stock, not the rule.

_Rejected: a push/pull/FIFO picker per link, storing nothing._ Total freedom to draw the current
state as it really is, including flows the engine cannot run — but it creates a second source of
truth about the flow, free to disagree with the engine, which is exactly what §5.3 exists to prevent.
What §7.3 does instead is make the link the place the *stored* queue is edited, so the picture and
the engine read one row.

**The printed map labels rather than redraws.** `flow_pdf.dart` builds its map from the `pdf`
package's own widgets so text stays selectable and the document stays vector; it does not replay
`VsmSymbols`' paths, and a comment there claiming otherwise has been corrected. A pull link says
`PULL` and a channel writes its own word — the same word the canvas puts between the rails, so the
two drawings of one map read alike — and a push says nothing, because a caption on every arrow is
noise.

### 5.3 Layout

Semantic nodes are **auto-laid-out** left-to-right from their sequence. "Moving" a node means
dragging it to a new position in the order. Decorative icons are freely placed at stored x/y.

**A step is added at the end by *Add step*, over the map, and anywhere else on the link it goes into**
(#117). A link shows a `+` while the pointer is over it or the keyboard is on it, and at rest it shows
nothing. There was a round `+` on every link at all times, drawn over the channel, so the one thing a
sequenced lane has to say (§5.2) could not be read. It is always in the tab order and named by the step
it goes in front of, since neither a keyboard nor a screen reader has a pointer to find it with. While a
step is being dragged every link shows one, and the whole link takes the drop.

**A link knows the stored position it stands at, not its place in the row.** A flow made before queues
belonged to steps (§5.5) keeps its old inventory rows, so the positions of what is drawn have gaps in
them, and a step added or dropped by counting boxes landed links away from where it was put.

Sequence is the single source of truth, so the lead-time ladder, the PDF and the calculations can
never disagree with what is drawn.

_Rejected: free placement._ The most common source of wrong VSMs is a node drawn third that is
fourth in the routing.

### 5.4 Process box fields

Nothing on the box is typed except **Changeover**. Everything else is derived:

**A box costs one order, not one piece** (§7.6). Process times are stored per piece, and the map
multiplied by nothing — so an order of ten read a tenth of what the engine charged it, and the map's
lead time could not be compared with any figure a run reports. It now shows
`pt × batch × (1 + rework)`, divided by the crew where the operators set the pace (§6.1), and the
**changeover is in the lead-time ladder** rather than being a figure on the box that fed no total.
Reported from the field as *"I'm adding setup and breakdown
time, but it's not changing the LT of the workcenter"*, which it did not.

- **The batch comes from the demand, and is overridable.** A field on the toolbar beside the part
  picker opens on the batch that part's orders actually use — the most common one, ties to the larger
  — so the map reconciles with a run without being told to. Typing over it is the lot-sizing
  experiment §7.6 says Batch Size exists to be; emptying it hands the question back to the demand
  table. Absent under the flow equivalent, whose dummy part is one piece by definition (§6.1).
- **Availability is applied once, and not here.** The engine works in open-clock hours and divides by
  availability to get there; the map works in *productive* hours throughout and divides each rung by
  a productive day. Dividing here as well counts the loss twice — §6.2 already said so, and the
  equivalence tests caught this making exactly that mistake.
- **What the three figures now are.** The map's `Process time` is Σ `(work + changeover)` — the same
  quantity §7.9 walks, plus the changeover §7.9 excludes because it depends on what ran before. The
  gap between the map and a run's actual lead time is therefore the **queueing**, which is the one
  thing a run exists to measure. The map's lead time additionally carries the days-of-stock in its
  queues, which a run charges nothing for (§5.5).

| Field | Source |
|---|---|
| Process time | selected data source: Flow equivalent \| one part \| all variants weighted by demand mix, × batch |
| Availability, Operators, Shifts | that workcenter's project schedule for the displayed period |
| Occupation | required hours ÷ available productive hours for the period |

**A box shows four rows until all of them can be read, and then all of them** (#117). The four are
`C/T`, `C/O`, `Avail.` and `Occ.`: how long an order takes there, how long a change takes, and how much of
the workcenter there is and is used. The rest are Takt C/T, Equivalent, Operators and Shifts, which is
eight in all under a demand source and seven under the flow equivalent, which has no Equivalent (§6.2).
Eight rows on a map fitted to a 1440 px window were about 6 px high.

- **The threshold is 11 px on the screen**, which is a zoom of 88 %. All the rows are set at 12.5 and the
  four at 22, so the four can be read down to 50 % and the map never opens under that (§12.2). The levels
  are `FlowDetail` in `flow_layout.dart`, and what is in the box is all that changes between them. A box
  is one size at both, so a zoom never moves a step from under the pointer.
- **The four are short labels and their times are hours and minutes**, `173:24`, cut rather than rounded:
  a minute that has not been reached is not claimed. The seconds and the other rows are a zoom away. A name
  too long for the box is whole in its tooltip.
- **A process time of the step's own keeps its `*`** (§6.1.1), and an overloaded workcenter its colour.

**The box whose step is open under the map (§12.2) has its title bar inverted** (#118): ink, with the name
written on it in the ground's colour. One at the most, and none while the panel is closed. It is the one
thing on the map that is filled, and it moves nothing: the bar is the same size, and so is what is in it.
The printed map has none.

_Rejected: a border or a tint round the open box._ A border is what a problem draws (§11), and the palette
has no accent to tint with (§12.11).

_Rejected: a box that grows for its rows._ The ladder and every box after it would move at the threshold.
_Rejected: five or six rows._ At the size of the four, six make a box a third taller, on every map there is.

**Notes are the exception to "nothing is typed".** A node carries free text — what a walk of the
current state found here, a problem or an opportunity — and it affects no number. It was stored and
carried through the repository from M2 and editable from nothing, the same shape the supplier and
customer names were in (§17.5); reaching it cost a text field.

- **A marker on the box, the words in the tooltip.** A box is sized for eight data rows and a
  finding is a sentence, so the box says only that there *is* one. A finding nobody can see is a
  finding nobody acts on, which is why the marker is not itself hidden behind the hover.
- **A problem still wins the tooltip.** §11's problems are reasons the map cannot be trusted yet;
  a note is the reader's own writing, and outranks only the box's description of itself.
- **The PDF prints them as a list under the map**, named by the box each belongs to, and omits the
  heading entirely when nothing has been written. A 140pt-wide box cannot hold a sentence, and a
  current state is printed precisely so the findings can be read beside the drawing.

_Rejected: notes as free-placed annotations on the decorative layer (§5.2)._ `FlowAnnotations`
already has a `note` symbol and is still unreached, but a sticker near a box is not a note belonging
to it — it cannot travel with the node when the sequence is re-ordered, and nothing could list "every
problem in this study" without guessing from coordinates.

Hence the period navigator (`Aug 2026`) and the timeline selector in the toolbar. A schedule edit
redraws the map.

### 5.5 The queue in front of a step

**It is not a node.** An inventory used to be a second kind on the spine, between two boxes, with its
own name, discipline and capacity — so two studies whose flows both reached CLD-05 had one each, and
the engine simulated two floor spaces where the plant has one. §7.3 is the correction: a queue
belongs to what a step *targets*, is keyed `{projectId, targetId}`, and is drawn on the link into the
box rather than in a slot of its own. `FlowNodeKind.inventory` stays parseable because the rows stay
(§7.3's fold), and nothing constructs one: `StudiesRepository` lost its writers with the model.

**Every step has one**, including a target nobody has configured — which is an unlimited pile with
nothing standing in it, and is what gives the connector something to click before the first edit.

Two modes:

- **QUANTITY** — N pieces, displayed as days = `N ÷ batch × takt of the current period` (classic VSM
  "days of stock"; re-reads correctly when takt changes).
- **DURATION** — a fixed wait (24 h cooling, 2 days transport) in working or calendar time.

**A pile is counted in orders, because a takt is one order's** (#69). One slot releases one order
(§7.2) and one takt covers all of it (§6.2.1), so twenty pieces made in tens are two takts of stock.
They used to be twenty. Half an order is half a takt: the pile is a measure of time, not a list of
orders, so nothing is rounded up.

**The batch is the average of the study's orders**, pieces ÷ orders over its whole sequence. The pile is
not the selected part's, which the figure must not follow when another is picked; it is not the toolbar's
either, which asks what a lot *would* cost; and the run has neither, while its §7.9 walk counts the same
pile. So the map and the run read one figure off the study's sequence. Where every order is one size it
is that size, and a study with no orders reads one piece, which is what every study read before.

_Rejected: the most common batch_, which is what a box is costed for (§5.4). A pile drains through large
orders and small ones, one a takt, so what it lasts is how many orders it is and the average is the only
batch that says so for the study's own mix. The most common one also jumps: eleven orders of one and ten
of ten are 111 pieces, which it reads as 111 takts, and with one order more of ten it reads 120 pieces as
12. The average says 21 both times. _The cost:_ it takes a pile to hold the study's own mix, and nobody
has said what is really in it.

_The team's reading, not the field's answer._ Matheus settled that one takt covers a whole order; that a
pile therefore drains an order at a time follows from it, and nobody has put it to him by itself. Undoing
it is `stockDuration` in `takt_balance.dart`, which every surface asks.

**In simulation a buffer costs nothing to pass through.** The figure on it is an *observation of a
current state* — what is standing between two workcenters today — and how long an order really waits is
the question a run exists to answer. Imposing the observed figure as a delay makes a run partly a
restatement of what was typed into it, and charges the order twice over: the fixed wait, and then
the queue at the next workcenter anyway. So an order passes straight through and waits, if it waits, in
that workcenter's queue, where the engine measures it and the Queue table reports it.

The figure keeps its two real jobs, neither of which is the engine's: the **lead-time ladder on the
map**, which is read off the flow rather than off a run, and the **days-of-stock** a current-state
VSM exists to state. Both are unchanged.

**§7.9's theoretical lead time counts it, and the engine's not counting it is the point of the
pair.** This paragraph once said the opposite — that theoretical had to exclude stock so it could
stay a floor under a run, citing cell 2B's 35.1 theoretical days against 25.8 actual as proof of
a defect. §7.9 overturns that: theoretical is a **standard** describing the plant as it stands,
including the pile in front of the machine, and a run beating it is a finding rather than an error.
What the engine must not do is *delay* an order for that stock, which is what this section is about
and is unchanged.

#### 5.5.1 The flow's two ends

**A study carries an inbound and an outbound figure, and neither is a queue.** Every queue belongs to
what a step targets; the ends have no step to stand in front of, so they belong to the *study* —
`studies.inbound_stock` and `outbound_stock`, in pieces, added by the v19 migration ahead of this
surface (§16.20). They draw as triangles under the supplier and customer symbols and they convert to
days exactly as a quantity queue does, `pieces ÷ batch × takt of the period on screen` (§5.5).

**Nothing dispatches out of them.** §7.2 releases orders on a takt rather than pulling from a rack,
so an inbound pile that gated releases would be a mechanism the engine does not have — and inventing
one inside a surface round is precisely what §7.3 refused when it parked the supermarket. The
consequence, stated so nobody has to rediscover it: **the ends are a map figure and do not reach the
run.** §7.9's theoretical walk counts the queues and not these, so for a part that visits every step
the map's lead time exceeds the plan's `Theoretical LT` by whatever is standing at the two ends.

**That is a sixth difference between the map and the plan, and it is a deliberate one.** §7.9 lists
the five that were closed and the one that is accepted, and this is now beside it: the map answers
*what does this value stream cost door to door*, which is the question a current-state VSM exists to
answer and which includes the goods-in rack. The plan answers *when will this order be done*, and no
order waits behind that rack because nothing in the model makes it. When the two are compared on a
part that visits every step, the gap is the end stock and it is checkable. A part that skips one opens
a second gap, the changeover and the stock the map still counts at that box: §7.9's seventh
difference.

**Null and zero are different answers**, which is the whole reason the columns are nullable. Null is
*nobody has counted* — no triangle, no rung, and a map that looks exactly as it did before the
feature existed, which is §5.2's rule that the map draws decisions rather than defaults. Zero is
*someone looked and the rack was empty*, which is a finding, so it draws both. The end triangle
therefore parts company with a queue's: a queue is in front of every step whether or not anyone has
thought about it, so its triangle has to mean *stock stands here*; an end pile exists only once it
has been counted, so its triangle means *this was counted* and the figure says what the count was.

**Each end borrows the productive day of the box beside it**, because an endpoint is not a workcenter
and has none of its own. It matters only where the takt is stated in `days`, where it is the unit
conversion rather than a claim about the endpoint (§6.1.1), and the adjacent workcenter is the honest
lender: raw material drains at the rate the first box consumes it, and finished goods pile at the
rate the last box makes them. An empty flow has nothing to borrow from, so a takt in days cannot be
resolved and the pile lands at zero — the same answer a queue in front of an unbound step gives.

**Both live on the endpoint's dialog, with its name.** One tap on the factory symbol sets what this
end of the line is called and what is standing there. _Rejected: a separate affordance on the
canvas._ It would have to be drawn on every map, including every map that has never counted an end
pile, to be discoverable at all. _Rejected: the Study Settings tab._ It is where the study's other
scalars live, and it is not where a planner is looking when they think about the rack by the door
— the same argument §7.3 made for editing a queue on the map rather than on Capacity.

`StudiesRepository.setFlowEnd` writes the two columns of one end and leaves everything else absent.
`updateStudy` deliberately does **not** carry them: it writes every field it is given
unconditionally, so each of its six callers reads the whole study back and passes it through, and
`flow_tab.dart` already carried a comment about the bug that shape caused when an endpoint rename
nulled the opposite endpoint. A seventh field on that method would be a seventh chance to repeat it.

_This replaced "an order simply waits that long between steps."_ It survived until the model was
driven against a real plant, where six buffers named `FIFO CLD-07`, `FIFO HTR-02`, `FIFO HBM-06` and so
on held every order for a fixed 14 days of a 39.8-day lead time whether or not the next workcenter was
free. The names are the tell: what was being modelled was the queue between workcenters, and a queue is
an outcome.

_Left open: a genuine process delay._ Cooling, curing and transport really do take their time
whether or not the next workcenter is free, and nothing now expresses that — a 24 h cooling rack is
modelled as free. It needs a per-node switch saying which of the two a buffer is, and the day a
plant has one is the day to add it.

**The queue carries a discipline** (§7.4) **and a capacity in orders**; when it is full the workcenter
behind it has finished an order it cannot put down, and stops. That is what the names on a real map
mean — `FIFO HBM-06` is not a three-day delay, it is a channel with a rule and a floor space.

**Where it is edited: in the step's panel under the map** (§12.2), as *Queue before* the workcenter the step
targets. Choosing the queue type is part of putting a workcenter on the map — *"when a workcenter is added
the user must select the type"* — so it belongs in the panel that adds the workcenter. Clicking the channel
opens that same panel. The section **names the target and says the queue is shared** by every step that
feeds it, which is the answer to the complaint that started §7.3 and is not something a reader should
have to discover.

This reverses one round of its own history: the queue was editable on the connector alone, on the
argument that a planner setting a FIFO capacity is looking at the map when they think of it. That
argument still holds and is why the channel is still a click target; what it got wrong is that a
queue is not an afterthought to a step, it is part of describing one.

- **Push is a type, and the default.** The picker always shows a value, so adding a workcenter is
  always a conscious choice, and `rule` stays null for a push — no schema change, and §5.2 keeps its
  rule that a channel means somebody decided something. Supermarket is listed and disabled (§7.3).
- **The section follows the target picker.** Repointing a step from CLD-11 to CLD-07 reloads the
  fields from CLD-07's row — including one another study wrote, which is then *shown* rather than
  overwritten. What the heading names is what Save writes. On insert the section is absent until a
  workcenter is chosen, because a step that names no workcenter has no floor space in front of it.
- **The row is written only when a queue field changed.** A step is opened to change its times
  far more often than to retune a floor space, and the row is shared — five targets on the real
  database are reached by both studies. Writing on every save would let one study revert another's
  capacity by saving a time, with neither of them seeing it. A target nobody has described
  therefore keeps no row at all.
- **The queues are handed to the panel, not fetched by it.** The canvas is already watching them —
  it cannot draw a channel otherwise — so the answer is on screen before the click.

_Rejected: editing it on Capacity beside the workcenter schedules._ Same key, same scope, same tab, and
it would put everything about a workcenter in one place — but reading a rule on one surface and setting
it on another is the split §6.4 has just finished undoing on the Flow toolbar. _Rejected: keeping it
on the connector as well._ Two write paths into one shared row is how the two come to disagree
(§12.6).

**The working-time switch did not come across.** A fixed wait on an inventory node could be declared
wall-clock or working-time; `project_queues` stores no such flag, so every fixed wait is a calendar
wait and a quantity is takt-derived and therefore in the workcenter's own hours. That is the honest pair
— cooling and transport really do run through a Saturday — and inventing the column inside a re-model
is what the paragraph below already declines to do.

**Blocking is after service.** A workcenter cannot know whether the lane ahead will have room until it
has something to put down, so it finishes and then waits. While it waits it is neither idle nor
working, and that is what carries a jam backwards up the line. The held time is recorded per step
and per workcenter and kept **out of `busySeconds`**: a blocked workcenter is occupied and producing
nothing, and folding the two would make utilization report the jam as output (§8.3).

**When a full lane gives up an order, the room goes to whoever has been blocked longest** (#71), then by
workcenter id. It used to go to whichever workcenter had been loaded first, so an order finished on
Tuesday could pass one finished on Monday and nothing on screen could say why (§4.4). It is by the wait
and not by the lane's rule: the rule says who is served from the lane, and these orders are not in it yet.

**A full lane at the head of the flow sends a release slot out empty**, with its own reason. There
is no workcenter behind it to block, so the only thing that can be held back is the release itself —
and §7.2's slots are strict, so the slot is spent rather than deferred. Kept distinct from the WIP
cap's reason on purpose: one is a policy set for the whole flow, the other is the floor running out
in one place, and counting them together would say "the line was held back" without saying by what.

**Capacity is its own column, not `inventory_quantity`.** That figure means *N pieces standing here
today* — an observation — and the correction above is precisely that an observation must not be read
as a rule. They would share a unit and mean opposite things. Null capacity is unlimited, which is
what every lane was before.

_Rejected: capacity-limited buffers that block upstream_ — **reversed.** The original objection was
that it couples the engine, can deadlock, and needs blocking-time metrics to be interpretable. The
third is answered above. The second does not arise on §5.1's spine: it is linear with no branches
and no rework loops, so the last workcenter always has an unlimited sink ahead of it and a blocked
chain always drains from the head. The rejection was written against a general graph.

---

## 6. Equivalency

### 6.1 Flow Equivalent

A dummy part whose process time at each step equals **one takt of that workcenter's own capacity**:

```
FE_pt(W) = takt × open_hours_per_working_day(W)
open_hours_per_working_day(W) = union of staffed shift windows, breaks removed
```

**Takt is stored as a value plus a unit, never as a canonical duration.** "3
days" cannot be reduced to seconds without saying whose working day is meant,
and the answer differs per workcenter: a 3-day takt is 68 h at a workcenter open
22:40 a day and 26:24 at one open 8:48. Both are "one takt of that workcenter's own
capacity", which is the comparison this method exists to make. Hours, minutes
and seconds are literal and resolve identically everywhere
(`TaktPeriodSpec.equivalentAt`).

**Availability is deliberately absent from the capacity figure.** It is applied
exactly once, in §4.4's effective process time; derating the open hours as well
would count the loss twice.

**Availability is part of capacity; rework is not.**

```
productive_hours_per_working_day(W) = open_hours_per_working_day(W) × availability(W)
FE_pt(W)                            = takt × productive_hours_per_working_day(W)
```

Availability is a property of the workcenter's capacity, so it is in the hours per
day. Rework is a loss on the work a **part** requires, so it attaches to demand
part process times instead (§6.2) and never moves the equivalent.

The worked reference — ABC three shifts at 74 %, takt 3 days:

| | |
|---|---|
| open hours per working day | 22:40 |
| productive hours per day | 22:40 × 0.74 = **16.77 h** |
| equivalent process time | 3 × 16.77 = **50.32 h** |
| a demand part at 55 h, 3.7 % rework | 55 × 1.037 = 57.035 h |
| that part's lead time here | 57.035 ÷ 16.77 = **3.40 d** |
| that part's equivalent | 57.035 ÷ 50.32 = **1.13** |

**The ladder measures days in productive days** — it divides by the same 16.77.
That is why availability cancels for the equivalent and one takt reads as
exactly `3.0 d` however bad a workcenter's uptime, while a real part at 57 h reads
`3.40 d`. The box, the ladder and the footer totals all read the one figure, so
PCE stays a ratio of like with like.

**At an operator-paced workcenter a demand part's time is divided by the crew** (#132). A process time
there is one operator's work (§7.5), and a takt, a rung and a run's step are all the workcenter's clock.
So what a box shows for a part, and the ladder and the footer after it, is how long the workcenter is
*held*:

```
labour × batch × (1 + rework) ÷ crew
```

On two shifts of eight hours, with nothing lost and a takt of 2 days, 72 h of labour and a crew of three
hold it for **24 h**, which is 1.5 days of a 2-day takt. The box used to show the 72: the map read that
step as over its takt while the run fitted it in, and its lead time came out longer than the run's own
theoretical one (§7.9) with no queue to explain it. `FE_pt` is not divided, because no crew makes a takt
shorter. Nor is a changeover, which holds the whole crew for as long as it takes (§7.5). Machine-paced
steps read as they did.

**The crew is the one the working day opens with**, on the first staffed shift of the schedule period
being viewed. A run reads the crew where the work starts and holds it for the whole job (§7.5), and the
map has no instant for a job to start at: it is one generic day (§7.9), and an order on it begins when
that day does. Where every shift has the same crew, which shift is read makes no difference. Where they
differ, the map and a run agree on a step that begins as the day opens, and part on one a run begins
later, under another crew. In a pool it is the first member's, as the box's day is.

_Rejected: the average crew over the period_, which the Summary charges a changeover at (§8.4). It is
the right figure for a month of orders spread over the shifts, and that is what the Summary adds up. A
box is one order, no run works one at 2.4 people, and it would miss the run's lead time wherever the
shifts differ, on the first step too.
_Rejected: the crew at the first instant of the period._ That is midnight, so on three shifts from Monday
to Friday it would be the night shift's in a month that begins midweek and the early shift's in one that
begins on a Sunday.

### 6.1.1 Process Specific Takt Time

A flow step can carry its own takt — its **Process Specific Takt Time**, which
is what the field is called on screen (`flow_nodes.equivalent_value` +
`equivalent_unit`, null = follow the line's takt; the columns keep their
original names, since renaming them would cost a table rebuild for nothing).

This is a property of the **yardstick, not the workcenter**: an inspection that
genuinely takes a fraction of a takt would otherwise make the equivalent claim a
full takt there, dragging every real part's equivalence at that step toward zero
and skewing the balance measure. It is stated as an absolute value with a
[TaktUnit], where `days` means productive days of that workcenter — so `1 day`
equals one takt-day, and a step overridden to the takt's own value reads
identically to one left alone.

Stored per **flow step**, not per workcenter: the same workcenter is not worth the
same share of a 1-day line and a 4-day one, and a duplicated study must be
rebalanceable without disturbing the original. Overridden steps are marked on the
map, because a reader comparing two boxes has to know one is not measured in
takts.

_Consequence, accepted deliberately:_ an absolute override does not follow the
takt, so a step overridden under a 3-day takt keeps its value when July's takt
becomes 4 days, and its share of the equivalent shifts.

**A quantity buffer still uses the line's takt**, never a downstream step's
override: stock drains at the rate units leave the line.

**Overlapping shifts count once.** The seeded ABC pattern has A running to 15:13
and B starting at 14:26 — a 47-minute handover overlap, 7 minutes of it after
A's break is taken off the end. A workcenter is a single server (§7.5), so the
open time is the *union* of its staffed windows, not their sum. ABC with all
three shifts staffed is therefore 22:40 a day, not the 22:47 the three net
windows add up to.

**The union is taken on the 24-hour circle**, so a night shift that overruns the
next morning's start is counted once too — see §17.3.

_Rejected: a project-level hours-per-day constant._ A 1-shift and a 3-shift workcenter would get
the same equivalent, hiding exactly the imbalance the method exists to expose.
_Rejected: 1 day = 24 h calendar._ The equivalent would say nothing about capacity consumption.

### 6.2 Part equivalence

```
eq(part, W)    = part_pt(W) ÷ FE_pt(W)          per workcenter / process type
eq(part, flow) = Σ part_pt  ÷ Σ FE_pt           whole flow
```

`part_pt(W)` is the **stored per-piece time with that workcenter's rework charged
against it** — `55 h × 1.037 = 57.035 h` in §6.1's worked reference — **and divided by
the crew where the operators set the pace** (#132). `FE_pt` is a takt of the
workcenter's clock and the stored time is one operator's work, so without the crew the
two sides are in different hours: the 72 h of §6.1's bench read 2.25 takts of a
workcenter that does them in 0.75. It is the crew the box is divided by, so the boxes,
the flow's equivalent, MM3 (§6.3) and the demand takt (§8.2) are one figure. Availability
is not applied here a second time: it is already in `FE_pt`'s productive day, and
the ladder divides by the same day, so it cancels exactly where it should.

**`eq(part, flow)` is a ratio of sums, never a mean of the per-step ratios.** The
two differ the moment the steps are unequal, and only the ratio of sums answers
the question the measure exists for — how many takts of the *whole flow's*
capacity this part consumes. A part that is twice as slow as the takt on a
half-hour inspection has not made the flow 1.5× harder.

**`Σ part_pt` is work and nothing else: a changeover is on neither side of the ratio.** `FE_pt`
holds none, and what ran before an order is not a property of its part (§7.6). The footer once
divided its own `Process time`, which counts the changeover (§5.4), so it read higher than the boxes
above it and than MM3 (§6.3) wherever a step had a setup or a teardown. It now sums the same work
they divide.

**A step the selected part has no process time for is a blocking error** (§11),
not a zero and not a quiet fall-back to the takt. The yardstick is still computed
there, because it is a property of the workcenter and the reader may need it; what
is missing is the part's own number, and the map says so.

The two data sources that read this:

- **One part** — that part's own times, with the part named in the toolbar and in
  the printed map's header. The equivalence appears on every box and, summed, among
  the figures over the map.
- **All variants weighted by demand mix** — `Σ(pt × pieces) ÷ Σ pieces` at each
  step, over the orders with a need date **inside the viewed period**. Weighted by
  *pieces*, not by order count, because process times are per piece (§7.6). A
  part that skips the step is left out of the denominator too: averaging its
  absence in would claim the workcenter is faster than any piece passing through it
  ever is.

A step targeting a pool reads the **pool's** cell (§3.1, §9), never that of the
member standing in for it on the map.

### 6.2.1 The takt rebalances a run of like machines

*Field: "If I change the takt time I need to rebalance the operations of the workcenters, otherwise
it will be unbalanced. The app should identify workcenters of the same type, then rebalance the
process time according to the takt time, topping the first workcenter at the takt time and leaving
the rest, under or over, to the last workcenter of the same type in the sequence."*

**Consecutive steps sharing a workcenter type are one balance group.** A run of adjacent cladding
operations shares the work; cladding again after heat treat is a different operation and a new group.
Adjacency is what makes the rule physical — work cannot move across an intervening furnace, so it
must not move across one here either. A group of one is not a group and keeps what was measured at
it, which is what leaves every flow of unlike machines behaving exactly as it did before this rule.

**The type is the identity.** Types are user-defined and free to create, so a plant needing model
precision makes `CNC Lathe — Mazak` and `CNC Lathe — Haas` two types, rather than the schema gaining
a second identity axis whose blank default would balance everything together. A workcenter with no type
is in no group **and breaks the run**, for the same reason a furnace does: nothing says it is like
its neighbours.

**And the run has to be told when a type is edited.** `simRunInputProvider` watched the schedules,
the flow and the demand and nothing of the plant, so typing `Cladding` onto CLD-04 left the
assembled input cached and Simulate re-ran the plant as it stood *before* the edit. Harmless while a
type was an icon on a box; load-bearing the moment a balance group is formed on one. The map was
right the whole time — `flowViewProvider` has always watched the workcenters, the pools, the
membership and the types — so what this produced was **two surfaces reading one plant and disagreeing
about it**, which is the failure §12.6 names from the other direction. The watch is deliberately not
a gate: a project still loading is `assembleRun`'s own empty case, and returning early on it would
blank the readiness panel while the stream warms up. **#73 found one more on the list**: the project's
queues, so a rule or a capacity set on the map waited for some other edit before a run used it.

**A pool step is in no group.** Its members are interchangeable and it is one target with one queue
(§3.1), so *"the first workcenter and the last of the same type in the sequence"* names nothing
inside it.

```
measured   30   30   30      takt = 40
derived    40   40   10      fill each to its own takt, remainder on the last
```

**One takt covers the whole order, however many pieces it holds** (#69). Asked *"For an order of 10
pieces, does one takt cover the whole order?"*, Matheus answered **"Yes, the whole order"** (decision
card, 2026-12-23). It is what §7.2 already did, one slot releasing one order, so what a group shares is
the *order's* work: the times of its pieces, added up. Ten pieces at 30 h a machine, with a takt of 40 h:

```
one piece     90 h of work      40   40    10
ten pieces   900 h of work      40   40   820      never 400  400  100
```

The run used to compare one piece with the takt and multiply the split by ten, so the first machine was
given ten takts of every order. The map split the ten together all along. The last machine now shows what
a lot of ten really asks of the group, which is the thing worth seeing.

**Rework is charged after the split, once, at each member's own rate.** A member fills to the work that
fits in its takt with rework on top, `takt ÷ (1 + rework)`, and is then charged `× (1 + rework)`, so the
first of the group reads exactly one takt, except at an operator-paced one, below. At 3.7 % the three
above hold 38.57, 38.57 and 12.85 h of work and read 40, 40 and 13.33 h. The map used to charge it into the measured time *and* take it out of the
cap, so its first machine read 38.57 h and the rework of the whole group sat on the last, while the run
gave it 40.

**What is split is labour, so a crew's fill reads less than a takt** (#132). The split does not look at
the crew, on the map or in a run: a member is filled to one takt of one operator's work, and three people
hold the workcenter for a third of a takt to do it. Each then divides by its crew, so they agree, and the
box shows that third. Its caption leaves out the sentence that says the fill uses one whole takt, and its
tooltip still names the labour that was measured there, as the demand table holds it.

**The map, the Summary and the run ask one function.** `balancedOrderWork` in `takt_balance.dart` is given
what one piece measures, what one takt of capacity is worth, the rework and the batch, and does every
scaling itself. Its callers each scaled first, in their own way, and that is how one rule gave three
answers; the Summary did not split at all and read the measured times (§8.4). A parity test holds the
three together, on the cases above and on random flows.

**Each workcenter fills to its *own* takt**, which is one takt of its own capacity (§6.1) and therefore
worth more clock at a three-shift workcenter than at a one-shift one. A step with a Process Specific
Takt Time fills to that (§6.1.1), on the map and in the run: the run read the line's takt there until
#69. The last is the workcenter allowed to be under or over: under when the group has slack, over when
it is the bottleneck — and either way the overflow is visible at the end of the run rather than smeared
across it where nobody would see it.

**So the last member reports a standing of its own, and reads a sentence of its own.** It holds a
remainder rather than a fill, and the caption written for a fill says the content shown *"uses one
whole takt"* — true of every workcenter that filled, false of the one that did not. Driving §9.5 read it
on HBM-12 at `Filled to 165.2 h of 90.7 h`, which is two takts and a bit. The split is untouched;
what changed is that `balanceStandings` now says which of the two a workcenter earned, and the over case
says the thing worth telling a planner: **the group needs more than its workcenters have.** Over is
judged on the *charged* content against one takt, because rework is what the workcenter pays on top. The
box holds it already, so the caption compares the box and charges nothing again (#69).

**Levelling the group instead was put to the field on 2026-08-29 and declined.** Filling the first
member pins it at 100 % occupation by construction, which on cell 2D left CLD-04 at 100 % across
its whole active window while CLD-11 ran at 33 %; levelling would have read 89 % and 43 %. **The rule
is a description of how the cell runs**, not a simplification of it, and the field's words above
stand. `TODO.md` §11 carries the numbers it was judged on.

**The split is derived, never written.** What is stored is what was measured at each workcenter, exactly
as before; the group's work content is the sum of those, and the split is computed against the takt in
force. Change the takt and the balance follows with no action, which is the whole ask. It is also
§5.5's rule applied a third time — **never overwrite an observation with a rule** — because a written
split would be stale the moment takt moved, and a later takt change would leave the old one in place
silently, which is the unbalanced line this exists to prevent.

**No schema step was needed, and that is worth stating** because the round that specified this
assumed one. The per-workcenter cells the demand table already holds *are* the measurement, and their
sum *is* the group's work content. Nothing new is stored.

**The map and the engine balance against different takts, and that is correct.** The map and the
Summary use the **viewed period's** and the engine uses **the one each order opened under** (§7.9).
They call the same function — `takt_balance.dart`, pure and shared — so they can differ by their takt and never by
their arithmetic. That file exists precisely because §7.6 is the record of what two copies of one
rule cost.

_This paragraph used to end "the engine the run's (§18.3 keeps a run at one cadence)", and that was
the defect rather than the design._ A run has as many takts as its releases reach; the map shows one
period at a time. The two agree exactly when the period being viewed is the one an order opened in,
which is worth knowing before the map and a bar are read against each other.

**The split is therefore resolved per takt, not per run.** `SimStep.balancedWork` is keyed
`takt → part and batch → duration`, filled at assembly for every figure the line's schedule states and
every lot the study orders, and the engine looks up the takt the order carries. **Keyed by the
figure**, so two adjacent periods both stating `4 days` are one key and not a change — the rule `TaktScheduleSpec.changeAfter` already
applies to the map's own caption.

**Where the two figures live.** `FlowStepView.processTime` is the *derived* share and
`measuredProcessTime` is the observation. The derived figure lands in the field every consumer
already reads — the box, the ladder, the footer, PCE, the printed map — because a rule that put it
anywhere else would need each of those to remember to ask, and one that forgot would be §7.6's drift
again. In the engine the share rides on `SimStep.balancedWork`, keyed by **part and batch**: two parts
of one flow legitimately balance differently, and so do one piece and ten of the same part, so it is an
order's work and never a figure per piece. Keying by target instead would collide on a flow
that visits one machine twice in a row.

**A rebalanced box is marked**, on screen and on paper. What it shows is the group's work split
against the takt rather than what was measured at that workcenter, so a reader comparing the box with
the demand grid would otherwise find two numbers and no explanation. The screen's mark carries a
tooltip naming the type and stating what was measured there; the printed map has the mark alone,
because a map on a wall cannot be hovered.

**Settled: the demand grid shows the measurement.** This was left open when the round was specified —
the derived figure, the measured total, or both. The grid is where the number is *typed*, and a cell
that shows a figure other than the one entered into it is a cell that argues with its user. So the
grid is the observation and the map is the derived split, and the mark on the box is what tells a
reader the two are answering different questions.

**Only workcenters with positive work are members**, and this paragraph replaces one that said the
opposite. **A zero is how a plant says a part does not route through a workcenter** — every part on the
real database carries an explicit cell for every workcenter in its flow, some of them zero — so a member
with no positive time is left out of the pot and keeps its zero. It is left out **transparently**: it
is the same operation, so the members either side of it still balance with each other.

_This was got wrong and shipped._ The first version read a zero as an unmeasured member of the group
and gave it a share, on the reading that inside a group the work belongs to the group. Against
cell 2D, `PN-1043` stores 0 h at HBM-09 and 146 h at HBM-12, and the map showed **94.3 h at
HBM-09** — ninety-four hours of work on a machine the part never visits, and eighty-nine taken off the
one that does it. That reasoning is right for a *blank* and wrong for a *zero*, and nothing
distinguished them.

**A blank still blocks.** `StepProblem.noProcessTime` means what it meant before this section
existed: a step the selected part has no time for is a blocking readiness error (§6.2, §11). The two
are different statements — a blank is an unanswered question and a zero is an answer — and the
correction is that the balance now takes only positive times, so the per-step rule never had to be
weakened at all.

**A group is therefore two or more workcenters that each have work.** `HBM-09 = 0, HBM-12 = 146` is one
member, so it is no group and HBM-12 keeps every minute of it.

**A workcenter can be pinned out of its group** (§7.7.4). `flow_nodes.balance_disabled`, nullable, and
**null is off — rebalancing is on by default**, so no study already in the tree changes and no
backfill is needed.

**Per step, not per workcenter**, and the argument is §7.6's own: it is this line's use of the
workcenter, and a duplicated study must be re-tunable without disturbing the original. Cell 2B, 2C
and 2D share four workcenters between them, so a flag on the machine would change three studies from a
screen showing one. Group membership is a *flow* fact anyway — whether a workcenter's work can move
depends on what is beside it, which differs per study by construction.

**A pinned workcenter is transparent, not a wall.** With `A B C D` all one type and C pinned, A, B and D
still balance across it. It is the same operation and only its content is fixed, so walling the group
there would stop D sharing for a reason nobody asked for and nothing on screen would say. That is
what parts a pin from an **untyped** workcenter, which has to be a wall because nothing says it is like
its neighbours at all.

_Academic on the current plant and worth saying:_ every group on the real database is exactly two
workcenters, and at two members a pin and a wall give the same answer. This is a decision about what the
rule means.

**The switch is always visible in the step's panel, greyed with a reason where it cannot apply.** The
round this came from began with an evening spent unable to find out why a workcenter was not being
rebalanced, and all three reasons are things the app knows: *the workcenter has no type*, *no
adjacent step shares its type*, *this part has no time here*. `balanceStandings` returns them from
the same walk that computes the split, so a caption can never disagree with the figure on the box.

_Rejected: hiding the switch where it cannot apply_ (§2.1's rule for the same-part percentage). It
saves a row or two in a group of the panel that can scroll, and it leaves all three reasons
silent — which is exactly where the round started.

**A workcenter that is not participating gets no mark on the map.** Marking every non-participant would
put a glyph on seven of cell 2D's nine boxes and say nothing. The user has told the app to leave
the workcenter alone and the map obeys quietly.

_Worth knowing, and it follows from the rule rather than qualifying it:_ **the split can empty a
workcenter out of a part's routing.** Where a group's whole work content fits inside one takt, the first
workcenter takes all of it and the rest derive zero — on 2D, `PN-1106-2` has 15 h stored at HBM-12
and the map shows 0 h there. That is "top the first workcenter at the takt" working as specified,
and it means a derived zero and a stored zero look alike on the map while meaning different things.

**A step the map cannot cost takes no share.** With no schedule in the period its box is a dash
(§11), so there is nothing to put a share in; its neighbours share without it, and its own readiness
problem says why. (The run meets it differently: a like machine nobody has staffed at the study's first
slot has no takt of capacity, so it keeps none of the work and its neighbours do it.) Where the *takt*
cannot be resolved there is no cap to fill to at any of them, so the
split would be an invention and the group is not balanced at all.

_The cost, stated plainly:_ a workcenter's process time inside a group stops being what the map shows
for it. The formula owns that, and a planner who wants CLD-05 at forty minutes because that is what
fits has nowhere to say so. The day that is wanted is the day a per-workcenter override arrives, and it
will need a "measured beside chosen" pair on the grid — which is exactly the shape this section
rejected for the map, and would be right there for a different reason.

_Worth knowing:_ **the flow equivalent is a fixed point of the balance.** Under it every step costs
one takt of its own capacity by construction (§6.1), so measured and cap are the same figure at every
member and the split returns what it was given. Its dummy part is one piece and pays no rework, so none
is taken out of the cap either; until #69 it was, and the first boxes of a group read less than their
takt and the last one more. A map that is not showing a real part therefore reads
exactly as it did before this rule existed — not by a special case, but because there is nothing to
move.

### 6.3 MM3 — sequence smoothness

**Centered** moving average of 3 over the equivalence of the demand sequence: `(prev + current +
next) ÷ 3`, blank at both ends. (Verified against the spec's worked example: 1.11, 1.01, 0.97.)
Closer to 1.0 = better balanced.

Computed per selectable scope — whole flow, or one process type / workcenter, with the highest
total-process-time workcenter preselected, a crew's work divided by the crew (§6.2). Shown as a table
column plus a line chart against the 1.0 reference, with configurable warning bands (default ±10 % amber, ±20 % red) and a headline
smoothness figure. The user reorders manually and watches it improve.

_Rejected: automatic resequencing._ That is a scheduling optimiser with its own objective function
and constraint set; it is not in the spec, and a suggestion that violates a need date is worse than
no suggestion.

As built:

- **The measure runs over orders, and batch size multiplies the equivalence.** One takt slot
  releases one order (§7.2), so an order of ten pieces genuinely loads the flow ten times as hard
  as one of one, and lot sizing is exactly a lever this measure should respond to (§7.6). With
  batch 1 throughout it reduces to the per-part equivalence of §6.2 and reproduces the spec's
  worked example exactly. The source spec does not say; confirmed in the field (§18.7).
- **A blank cell is a skip, not a hole** (§5.1): it contributes nothing to the numerator and the
  part is still measurable. Only a part with no time *anywhere in scope* has no equivalence, and
  its row is blank rather than zero.
- **Both ends are blank, and so is any window with a missing neighbour.** A mean over two of the
  three is a different statistic wearing the same column heading. The chart breaks its line across
  such a gap rather than bridging it, because a line drawn across a gap claims a value nobody
  measured.
- **The headline is the mean distance from 1.0**, shown as `±4.2 %`. A mean rather than a worst
  case: one awkward order in two hundred is not what the measure is for, and a maximum would make
  every sequence look equally bad.
- **The chart is drawn, not charted.** One polyline, one reference line and two shaded bands do not
  justify a charting dependency to keep current.

---

## 7. Simulation

### 7.1 Engine

Discrete-event: a priority queue of timestamped events (order released, step started, step
finished, buffer expired) advanced in absolute time, every duration added through the §4 calendar
function. Cost scales with events, not horizon length. Runs on a background isolate, and so does
everything a run reports that needs the plant's calendars: the open time of every month (§8.4.1) and
each order's theoretical lead time (§7.9) are walked as the run ends and come back on its result.

### 7.2 Order release — strict takt slots, no skipping

Release slots are generated at takt intervals from the study start date. At each slot the engine
looks at the **head of the user's sequence only** and releases it if:

1. material delivery date ≤ slot time, **and**
2. orders currently in the flow < kanban WIP cap, **and**
3. the lane at the head of the flow, and the **pacemaker's** lane, both have room (§5.5).

Otherwise the slot is recorded **EMPTY** with the reason, and the head waits for the next slot. No
reordering.

**Why the pacemaker's lane and not just the first.** Lean injects the schedule at the pacemaker, so
"may another order start" is really "can the pacemaker take one" — and gating there makes the
constraint govern the line directly rather than through a chain of blocked workcenters propagating
backwards, which on cell 2B is four workcenters deep. The entry lane is checked as well because
nothing upstream of it can be blocked on its behalf. Both are no-ops until someone types a capacity.

The user's sequence is the thing under study — the app must not silently repair a bad one.

**How fast slots come round, as built.** A cadence needs one workcenter's clock. The engine is handed a
resolved interval and the id of the workcenter whose open time it is measured in; slots then walk that
calendar, so a 3-day takt is three *working* days apart rather than 72 hours.

**Measured on the pace setter's open day, not its productive one.** §6.1's "a takt in days means
productive days of a workcenter" is about *work content* — what fits in a takt, which availability
derates. When the next slot opens is a question about the clock, and the clock the engine walks is
the open one. Resolving the cadence against the productive day made the two disagree by exactly the
availability: on cell 2D a 4-day takt at 83.2 % came round every 3.33 working days instead of 4,
releasing an order **15 h 13 min sooner than any workcenter filled to that takt could take one**. Since
§7.4 fills the first workcenter of a like-machine group to exactly one takt, that workcenter is critically
loaded by construction and the deficit had nowhere to go — sixty orders stacked it into a 55-day
queue at CLD-04 while the last workcenter of its own group ran at 22 %. The two days are carried
separately on the resource context so neither can stand in for the other.

**Which workcenter that is, as built.** The study may name its pacemaker; the default is the step whose
work content across the whole demand is largest, ties broken by position (§4.4). It became a choice
rather than a derivation when it gained the second job above: a gate that moves to another machine
because someone edited a batch size, and tells nobody, is a gate nobody can reason about (§18.8). A
named pacemaker that is no longer in the flow falls back to the derivation rather than failing the
study — a deleted node should not read as a broken study.

**The fallback is told, and the choice is kept** (#55). It used to be silent: the study held one
pacemaker, the run used another, and nothing on screen said so.

- **Readiness warns of it** (§11), naming the study. The run is still allowed, at the figures
  *Automatic* gives.
- **Study Settings shows the stored choice by name, marked as no longer in this flow**, and never as
  *Automatic*. Where the workcenter or pool itself was deleted there is no name left, so it says that
  instead. An archived one still has its name, and one a step still points at still paces the run.
- **Nothing clears it but the reader choosing another, or *Automatic*.** Putting the step back makes
  the choice count again and ends the warning. _Rejected: clearing it on the edit that removes the
  step_, which would lose a setting to a step taken out and put back.

The field offers only what the flow's steps reach, because any other target would be a pacemaker the
run ignores.

The workcenter is the **busiest step by work content across the whole demand** — `Σ (part_pt × batch)`
at each step, over every order in the sequence. Deliberately not §8.2's occupation-based bottleneck,
which is the right answer to a different question: occupation is *per period*, and a run spans years.
This one needs no period and cannot change under the run's own feet. Ties break by position, so two
runs of the same study cannot disagree: a step's position is unique within its study (§5.1), where a
workcenter's id is not, because a flow may visit one machine twice.

**A takt period says how often orders open in it**, so the takt is resolved for every period the
line states and the slot walk reads the one in force at each slot (§7.9). An order takes the takt it
opened under and **keeps it the whole way down the plant** — a step it reaches in June is still worth
what it was worth in March.

**That is what §18.3 always meant, and this replaces a misreading of it.** *"Changing a takt mid-run
is impractical"* forbids re-cadencing work **already in flight**, which nothing here does. It was
read as *"a run has one takt"*, which is a different claim: it made every run resolve `taktOn` at the
derived cold start and froze it, so a line stating 4 days to March and 5 from April ran the whole
year at 4 and no run could reach the second period at all.

**An instant no takt period covers has no cadence, and a line with no cadence opens nothing.** The
study looks again at the start of the next period; where there is none, it stops releasing and its
remaining orders surface as §7.8's *"N orders were never delivered"*. That is what
`WorkcenterScheduleSpec` already does one level down — a workcenter whose schedule has run out is
closed, not still staffed as it last was — and it is why the takt is not carried forward instead:
§9.2's rule is that forgiving is not guessing.

**Readiness asks the same question, at each study's own start** (#64, #84), and it is one rule
wherever that start falls. A study is blocked only where the engine would open nothing for it: no takt
period covers its cold start (§7.8) **and** none begins before the run gives up.

- **Before the first period, or in a gap**, the study is ready and its first order opens when the
  next period begins. The exception is a period that begins past the run's guard (§7.8): the run
  would stop first, with nothing opened, and call it demand over capacity.
- **Past the last period** there is nothing to wait for, so it is not ready: *"No takt period covers
  the day this study would start."*

It is judged on the start and not on the need date, because an order needed in a gap or after the last
period may well open inside one, and on the study's own start rather than the run's, because a run's
clock may begin months before that line does. The takt a study states as its first (§7.10) is read at
that same start. Where no study of the run has a start, because no first order could be made by its need
date, the run opens nothing whatever period begins later: a study is then judged on that need date.
A study with no start of its own beside one that has one is put at the run's start, and judged from its
first order's material date where that is later, since no slot before it can open anything; a takt that
covers that day but has no slot left after it still passes, and the study then opens nothing.
Readiness used to carry the last takt forward where the engine did not, so a study past it passed, ran,
and released nothing; and it asked for a takt at the run's start, so a study the engine would have run
was refused.

**The working day behind a takt in days is read at the study's first slot** (#84): its own start, or the
first day of the period it waits for. One reading serves the study's whole run, so a workcenter whose
shifts change later keeps the day it had there. **A gap between slots is never zero.** Where the pace
setter has nobody on shift at that slot, the first day after it that has a crew sets the gap; where none
ever has, its slots fall on the wall clock and a day is a calendar day. A gap of nothing opened every
order at one instant, and with the head of the sequence waiting for its material the run stayed at that
instant and never reached the guard (§7.8). Only the gap looks ahead for a crew. What a workcenter can
*do* in a takt is still nothing where nobody is on shift, so a balance (§7.4) gives it no share there.

**A takt period covers its last day to the end.** Periods are typed as days, inclusive at both ends;
the engine compares instants. So the assembler hands it the midnight that *closes* the last day, and
an instant belongs to a period from its first midnight up to that one, not including it. Handing over
the last day's own midnight dropped every later slot of that day: between two periods the day went
by with nothing opened, and on the last period the cadence ended a day early. **Runs stored before
this keep what they computed** (§7.10); only a new run opens those slots.

**Such a slot is not an empty slot** (§18.5). An empty slot is one that came round and went unused;
here the cadence is gone, so none came round. The check is made when the slot **fires** rather than
only when the next one is booked, because an interval measured inside a period can carry a slot past
its end.

### 7.3 Kanban — study-level CONWIP cap

One optional number per study: maximum orders open in the flow at once. A release requires a
completion. Default off (unlimited), so a first run shows raw demand-vs-capacity behaviour.

_Rejected: per-buffer kanban card counts._ Re-opens §5.5, can deadlock, needs starvation
diagnostics.

### 7.4 Dispatching

Ties break by (arrival, **need date**, sequence #) so shared-workcenter contention is reproducible.
The middle key was the study's priority until v28 dropped it (§16.24).
Four rules: **FIFO** by arrival, **LIFO**, **EDD** (earliest need date) and **SPT** (shortest
processing time) — "what if we dispatched by due date" is exactly the experiment this app exists to
run.

**The queue in front of a workcenter keeps the rule, and there is no run-level rule left** (§7.3, v19).
`project_queues.rule` is it, keyed `{projectId, targetId}`; unset reads as FIFO, which is what a shop
floor does. One place a dispatch decision is made, and the map draws every one of them.

This is the third position this section has held, and the two moves were not the same mistake. The
first build put the rule on the *workcenter*, which governed a queue the reader could not see it on. The
second moved it onto the **lane** — the inventory node in front of the step — which was right about
where a discipline belongs and wrong about what a queue is: a node on one study's spine, so two
studies through CLD-05 had one each. §7.3's re-model keeps the argument and fixes the key.

- **A queue has exactly one comparator**, because there is exactly one queue per target and every
  step feeding that target reads it. The ambiguity a workcenter-level rule could not resolve — a machine
  that is a candidate for its own step and for a pool's — does not arise: the pool is a target in its
  own right and carries its own queue.
- **A machine that faces two queues takes the head of each by that queue's own rule, then chooses between
  the heads** (#71). When every queue it serves is on one rule, that rule chooses: between two EDD queues
  it takes the earliest due, and two SPT queues run as one. Unset counts as FIFO. When the rules differ,
  neither may speak for the other's order, so the heads go by arrival, need date, sequence, id. The engine
  used to compare every order in both by the rule of whichever it was looking at. Under one rule that was
  right, and it is unchanged. Under two, the answer could turn on the order they had queued in, and a
  shortest-first queue could see its 2 h job run before its 1 h one.
  **An empty queue counts too**: "every queue it serves" is every one a flow in the run gives it, whoever
  is standing there. So the answer is read off the settings before the run and holds all through it, and
  which of two orders goes first never turns on a third. _Rejected: only the queues with an order waiting._
  Beside two EDD queues, a FIFO one would switch the machine between due date and arrival each time it
  filled or emptied. The cost: one FIFO queue among them is enough to end due date between the other two.
- **Every lane is kept in its own order as orders come and go**, and an event looks only at the
  workcenters it could have given something to do: one that finished, one whose shift opened, and those
  a lane of theirs gained an order. Any other idle workcenter had nothing waiting when it was last looked
  at, or is shut with its wake booked. §14 has what that is worth.
- **The run records what each workcenter dispatched by**, in `simulation_run_workcenters.queue_type`
  and `queue_capacity`, copied in for §7.10's reason. A run read back next month still says what each
  workcenter did after the queues have been retuned, and M5's comparison can say *which* queues differed
  rather than only that something did.

**What a run is labelled with follows from that.** The runs-history row, the run line and the Excel
stamp read the date plus the queue type **when every workcenter shared one**, and `mixed` otherwise —
and when it is mixed the Overview and the stamp list each workcenter, because `mixed` alone says
the run is not one thing without saying what it is. A full breakdown does not fit a menu row or the
one line above the results, so those two stop at saying that it is, the line in a sentence.

- **One fold, read three times.** `RunQueues` derives both the one-line label and the breakdown from
  the same list of workcenters, so a menu row reading `FIFO` over a header reading `mixed` is not a
  state the code can reach — and the history query joins the workcenters in with the run list rather
  than asking per row.
- **The takt on that row is the run's *sequence*, not its first figure** (§7.9). `taktSequences`
  folds each study's orders into the takts it opened under, in order and distinct only where
  consecutive; `taktLabelForValues` renders one shared sequence as `4 days` or `4 → 5 days`, and
  anything else — three regimes, or two studies that disagree — as `mixed`. **Ordered, because
  `4 → 5` and `5 → 4` are different runs** and a set could not tell them apart.

  **The menu reads the orders, not a summary of them.** A first-and-last pair on the study row would
  keep the menu's query trivial and give the label its own copy of the fact, which can only agree by
  being written correctly where a query agrees by construction — the same argument that put one fold
  behind `RunQueues`. It is a **second query rather than a third join**: the takt lives on the orders
  now, and a run has hundreds of those against a handful of workcenters, so joining them would multiply
  the cartesian by the demand. Run in step with the listing, since a run's header row and its orders
  are written and deleted together.
- **`simulation_runs.dispatch` stays on the schema and stops being written.** The 35 runs made before
  v19 really did dispatch the whole plant by one rule, and reading it as the fill-in for a workcenter
  that recorded no type is the only thing it is still for. A v19 run writes it empty, which parses to
  no rule at all rather than to FIFO: a workcenter with nothing recorded is left out of the run's
  account of itself, because a run's job is to say what it observed. Widening the column to nullable
  would rebuild the table, and §16.11 is the record of what that costs.
- **A queue type the build has never heard of drops that workcenter and opens the run.** The same
  fallback rule the rest of §7.10's enums have, one level gentler: a list of runs that cannot be
  opened at all is a worse answer than one run that names one workcenter fewer.
- **The dispatch dropdown in the Simulate popover has gone**, with the run-level rule it set. So has
  the `dispatchOverrides` line on the run header, which counted overrides of a rule that no longer
  exists.

_The cost, and it is real._ §0's confounder run compared a whole plant under one rule against
another by turning one knob; that becomes an edit per workcenter.

_Rejected: FEFO as a fifth rule._ It was asked for by name, and for this line the expiry that
matters *is* the need date — so it is EDD under the name the floor uses, and no expiry column is
stored. A real shelf life, independent of when the customer wants it, would be a column and a fifth
rule; nothing has one yet.

_Rejected: `resolveDispatch`, and the flattening of pool rules onto members._ It existed to give one
machine one comparator when the rule was a property of the machine. With the rule on the queue the
question does not arise, and the whole function went.

### 7.5 Operators

A workcenter is a **single server** by default: one order at a time. Parallel capacity is modelled
either by putting several workcenters in a pool or by raising the workcenter's own
`parallel_capacity` (§3.1), which gives it that many independent servers. **Operators Needed** is
computed from load (required hours ÷ productive hours per operator) and compared against
Allocated — the "6.7 operators required" figure.

**Machine-paced and labour-paced are different, and this section used to deny it.** It said *"a
shift with 0 operators is closed; any count ≥ 1 runs identically"* and rejected operators as
capacity because *"two operators on one CNC do not double its output"*. The second sentence is
true and the first does not follow from it: a CNC is **machine-paced** and its crew only opens the
shift, but a spray booth, a bench, an inspection table and a weld workcenter are **labour-paced** —
the crew is the constraint, and adding to it is how the work goes faster. On the live plant that is
about half the types. The claim was corrected by the field, which crewed CTG-01 from 1/1/1 to
3/2/2 and watched nothing move.

**The two levers, which this section had let run together.** *Orders at once*
(`parallel_capacity`) is how many orders run **side by side** — parallelism, independent servers,
each paying its own changeover. *Operators per shift* is how many people work the orders that are
there, and it makes them go **faster**. Three people on one part is not three parts at once.

**The model carries it since v30.** A workcenter type is **Machine Pace** or **Operator Pace**, and
at an operator-paced one the crew on shift does two things.

**It enlarges the room.** The workcenter's monthly capacity is counted in **operator-hours** — each
shift's open time weighted by the people standing in it — where a machine-paced workcenter's is
workcenter-hours × units. Both are *resource* hours; the resource differs. Adding a person to a bench
adds capacity, which is what the field asked for and what "capacity" has to mean at a workcenter whose
capacity is people.

**And it makes the workcenter finish sooner**, as a fourth term in §4.4's arithmetic:

```
effective = per_piece × batch × (1 + rework) ÷ availability ÷ operators
```

**The work itself does not shrink.** A process time is **one operator's labour content**, so a step
*stores* what the crew between them spent while `processStart → processEnd` brackets how long the
workcenter was held. Three people hold a bench for four hours and spend twelve, and §10.3 draws the
twelve against a capacity counted in operator-hours — counting workcenter-hours against operator-hours
would divide the crew out twice.

*Utilization is untouched* (§8.3). Its numerator is how long the machine was **held**, so its
denominator stays workcenter-hours: it asks a question about the machine, and gets the machine's clock
on both sides. Occupation asks whether there is enough resource, and gets the resource's.

Every type defaults to Machine Pace, so nothing moved when this shipped.

**A changeover holds the whole crew, whatever its size** (#68). Setup and teardown are not divided by
the crew: `1 h` is an hour of the workcenter whoever is there, as it is at every other workcenter, and
1 h 15 min on the clock where 80 % of it can be used (§4.4). While it lasts nobody on the crew can start
the next order, because the workcenter is a single server, so it spends that time once per person: an
hour and a crew of three give three operator-hours. That is what a run stores and what the Occupation
grid and the Summary weigh against a capacity in operator-hours. It was stored in workcenter-hours and
added to operator-hours, which understated it by the crew: a bench of three doing nothing but
changeovers all month read 33 % occupied and could not have taken another order.

So at an operator-paced workcenter with one unit, work and changeover together are the crew × the time
it was held, and occupation is the share of its open time that is spoken for, as it is at a machine.

_Rejected: setup takes one person, and the others are free._ The clock is the same, and occupation
would then count hours as room that no order can use. It is right only where the rest of the crew
works somewhere else meanwhile, which needs the shared operator pool rejected below.
_Rejected: the crew shares the setup, as it shares the work._ It would make every setup already typed
at such a workcenter shorter by the crew, and move the dates of every run.

**The crew is read where the work starts and held for the whole job**, exactly as availability is,
and for the reason §4.4 gives for availability: a rate that changes mid-process is a different
engine. A job beginning at 22:00 under a two-operator night shift is costed at two even if it runs
into a three-operator morning. The capacity side is weighted the same way and by the same walk, so
the two agree: on the live plant CTG-01 at `3/3/2` reads **17,742 h → 48,992 h** of capacity, a
factor of 2.76 rather than 3, because the shifts are 8:48, 8:34 and 5:25 and the smallest carries
the smallest crew.

_Rejected: operators as parallel capacity._ Still rejected, and now for the right reason: three
people on one part is not three parts at once. It is the same part, sooner.
_Rejected: a shared operator pool across workcenters._ A second contended resource class with its
own assignment policy; nothing in the spec asks for it.

### 7.6 Batching and changeover

```
changeover = teardown_owed + setup            … × same_part% when the part repeated
occupancy  = (changeover + part_pt × batch_size × (1 + rework)) ÷ availability
```

**Process times in the demand table are per piece.** An order of batch 10 occupies the workcenter
for ten times the tabulated time, so Batch Size is a real lever for testing lot sizing. Like machines
side by side are the exception: they share the order's work, so each of the first ones takes at most one
takt of it whatever the batch, and the last takes the rest (§6.2.1).

_Rejected: process time per order with batch size as metadata._ Correct only for one-piece-flow
heavy fabrication, and it makes the Batch Size column inert in every calculation.
_Rejected: overlapping/piece transfer._ Multiplies event count by batch size and stops an order
being a single object moving through the flow.

**A changeover has two halves.** Setup rigs the workcenter for the order that is arriving and teardown
strips it after the order that left. Both are optional and both are per flow step.

This reverses a standing rejection — *"a separate batch-independent setup component alongside
changeover: more faithful to a real routing, but it adds a second time field per step **and a rule
for how setup and changeover interact**"* — and it reverses it by removing the reason. There is no
interaction rule: the two halves are one operation, charged together, discounted together. What was
rejected was bolting a second concept beside the first; what this does is say the first was always
two things.

**Teardown is charged with the next order's setup, not at the end of the order that incurred it.**
Setup looks backwards — *was the previous order the same part* — and the engine already knows the
answer. Teardown looks **forwards**: a workcenter is only stripped because something different is
coming, and when an order finishes the engine has not yet picked what follows. So the workcenter
**remembers the teardown it owes** and settles it when the next order arrives. No lookahead, no
clairvoyance, and the result is what a changeover physically is: strip the last job, rig the next.

**The last order at a workcenter never pays its teardown.** Correct rather than omitted — nothing waits
on it, so charging it would push the run past its final delivery for something no figure reads.

**A repeat pays a percentage rather than nothing.** `same_part%` is per step, defaults to 0, and
governs `setup + teardown` as a pair. Zero is exactly what this app did before v17, so an upgraded
study behaves identically until a number is typed into it; 100 % is the other end, where batching
buys nothing at all. Each half carries its own step's percentage, which matters only when one
workcenter is the target of two steps — then each is governed by the step that specified it rather than
by whichever happened to arrive second.

_Rejected: teardown charged after every order regardless of what follows._ Right if the time were
really a clean-out that happens whatever comes next, and it needs no debt on the server. But then
teardown is not the opposite of setup — setup would be free on a repeat while teardown was not, and
ten identical orders would pay ten teardowns.
_Rejected: a second percentage for teardown._ A strip-down and a rig-up need not survive a repeat by
the same fraction, so it is more faithful. But they are always charged together under one rule, so
the second number would only ever move with the first, and nobody has a figure for it.

**No previous order counts as *not the same part*.** An empty workcenter at cold start is set up for
nothing, so the first order of a run pays in full. This reverses the old behaviour, and what it buys
is that the rule has no special case left: setup is charged unless the part repeated, in one
sentence.

**Setup and teardown are a value plus a [TaktUnit], resolved at the server.** `days` means that
workcenter's **productive** day, exactly as it does for takt (§6.1) and for the Process Specific Takt
sitting beside them in the same editor (§6.1.1) — one kind of day per dialog (§17.4). They are not
reduced to seconds at assembly, because a step may target a **pool** and a pool's members do not
share a working day: `1 day` of setup is ten hours at one machine and twenty-four at another, and
picking a representative member would be inventing a workcenter.

**Availability derates the changeover as it does the work** (§4.4, #70). Both are usable hours, and the
workcenter is held for longer than either by the share of its day it loses: a 90-minute setup at 74 %
holds it for 121.6 minutes. Rework is not charged on it, because it is a loss on the work a *part*
requires (§6.1).

_This was so before v17, was turned round there and is turned back here._ v17 let a setup be typed in
productive days, argued that dividing by availability would then count the loss twice, and made every
setup literal: the 90 minutes took 90. That is right if a day of setup is meant to be over in eight hours
of the clock at 80 %. It is not: a day of setup is a day, eight usable hours held for the ten that are
open.

**What a setup's hours mean, everywhere they are shown.** On a step, on the map and in the Summary they
are **usable hours**, as typed. A run stores and draws the time the workcenter was **held**, in open
hours, for the setup and for the work alike (§7.10), so the two add up to the length of the bar less the
hours it was shut (times the crew, where the operators set the pace, §7.5). The grid's `asked ÷ open`
and the Summary's `required ÷ available` are then one fraction for the same setups, the first with
both sides ÷ availability (§8.4).

**Every run made under v17's rule with a setup below 100 % availability would come out different today**,
and longer at the workcenters that have one. They keep what they have (§7.10).

Running like-with-like is therefore genuinely cheaper and the sequence has a real cost, which is
what makes §6.3 worth optimising. The whole batch moves to the next step together.

**§8.4's occupation charges repeats the same way**, over the orders due in the period, or the
Summary and the run would describe the same plant differently — the failure §8.5 and §2.2 both exist
to prevent.

### 7.7 Run unit and contention

A run takes the set of selected studies (**at most one per production line**) and builds **one**
resource model of the plant — each workcenter and pool exists once regardless of how many studies
point at it. Each study releases on its own takt slots into that shared model, so line A's orders
genuinely delay line B's. Results are reported per study and rolled up per plant.

### 7.8 Initial state and horizon

**Cold start**: the plant is empty at the study start date (= first order's need date − that part's
theoretical lead time (§7.9) − the study's **start buffer**).

The buffer is a deliberate margin on top of the derivation, in **calendar days**, zero by default.
Slippage accrues on a wall calendar — a week late is a week late whether or not the plant was open —
and the theoretical walk already returns a wall-clock instant, so the cold start stays one
subtraction on one clock (§17.4). It is subtracted outside the walk rather than inside it, because
the walk is the standard the plan reports and has to stay comparable with what the run observes
(§7.9); a margin someone chose is not part of what the flow costs.

**It is one lever, not one per order.** The cold start is derived from the *first* order and every
later one releases on a takt slot from there, so a 10-day buffer moves every release 10 days earlier
and gives the whole sequence the same margin. Worth saying because the formula reads as if it were
per order.

**It still aims at the need date's first instant**, though an order delivered at any hour of that day is
on time (§8.5.1, #70). That is the figure a planner can add up, start + theoretical lead time = need
date, and the hours after it are a day in hand rather than a day to plan away. Aiming at the end of the
day would start every study a day later and move every date in it, for a rule about how a date is judged.

**One cold start per study, not one per run.** A run may carry several studies and each is a line
with its own flow, its own first order and its own need date, so each is walked back to its own
start. The run's clock begins at the earliest of them, because it has to begin somewhere, but a
study whose own cold start is three months later **does not release until then**.

This was `min()` across the studies, with every study's first slot scheduled at that one instant —
the per-study figure was computed correctly and discarded a line later. The damage was not only
cosmetic. A study released three months early delivers three months early, so its float reads as
slack that does not exist and OTD is flattered; worse, its orders occupy **shared workcenters** for
three months of simulated time they would never have been there, competing for capacity with the
study that legitimately started. Measuring real contention is the whole purpose of a run (§7.7), so
a multi-study run was reporting queueing that could not happen.

The run ends when every order in every selected study is delivered,
with a hard guard (≈5× the horizon implied by demand) that aborts and reports "demand exceeds
capacity — N orders never completed" rather than looping forever.

**A run can also run dry, and that is not a completed run** (#66). A line whose takt schedule ends
opens nothing more (§7.2), and an order waiting at a workcenter that never opens again has no event
left to move it. Lines that cross can also block each other for good, each workcenter holding a
finished order the other's full lane has no room for. Nothing fires the guard: the events simply end
with orders outstanding. So `SimRunResult.completed` asks for both, no abort **and** every order
delivered, and the banner that states an abort states this too: *"N orders were never delivered, and
the run had nothing left to do"*. The banner lists those three as things to check rather than naming
one, because the run doesn't know which it was; detecting the mutual block and naming its
workcenters is #88. Such a run read as complete before, and the page showed only a low on-time
figure. **It is read off the orders, not stored**, so a run stored before this says it on reopening.
_Rejected: an abort reason of its own._ Nothing was aborted, and only new runs could carry it.

### 7.9 Theoretical lead time — one walk, two answers

**Two questions are asked of this walk and they want different contents**, so it
accumulates two figures in one traversal:

- **`elapsed` — when an order has to start.** Counts the step work, the changeover each step
  charges, and the stock already standing in each queue, walked on the real calendars. This is the
  production plan's `Theoretical LT` column and what the cold start is walked backwards from —
  **not** the map's footer, which is a different measure (see below). Stock is spent on the **wall
  clock**: a pile stands in front of the machine over the weekend too.
- **`workingTime` — work content.** Step work only, no changeover and no stock. It is computed and
  reported nowhere; see the warning below before giving it a consumer.

**Theoretical LT is a standard, not a floor.** It is what an order takes if it flows through the
plant as the plant stands today — waiting behind the stock that is really in front of each machine,
and paying a full cold changeover at every step it visits. A run charges **neither** (§5.5 for
stock, §7.6's repeat discount for changeover), so **an actual lead time shorter than the theoretical one is a
normal result**, not a defect: the flow beat the standard because the standard assumed a queue the
run did not have.

This overturns what §7.9.1, §8 and §8.5 each used to assert — *"1.0 is the queue-free minimum"*,
*"theoretical can never exceed actual"*. That claim was false in both directions and it was written
down in three places, all agreeing with each other and none agreeing with the code, which is why an
inverted efficiency formula survived in the app for as long as it did. **Where a floor is wanted,
`workingTime` is the figure that can bear the weight** — it excludes stock, but it also excludes
changeover, which a run *does* spend, so it is not a floor either without adding the changeover
back. Nothing needs one today. Do not reintroduce the claim without deciding which of the three
spans it is about.

**A step the part skips is not walked.** A blank or a zero is a step the engine passes over without a
queue, a server or a changeover, so the standard charges it nothing either: no work, no setup, no
teardown, no stock. Both walks used to go on charging the last three at a zero, and refused to cost
the order at all at a blank. The first put an order with a two-hour setup on a step it goes around at
3 h against the 1 h a run took — an efficiency of 300 % that no flow had earned — and began the study
that much too early. The second left the order out of the efficiency, and left a study whose *first*
order has a blank with no cold start of its own. The skip is judged under the order's own takt, since
§6.2.1 may empty a step at one takt and fill it at another.

**Rates are read at the instant the step's work begins.** Availability, rework, the crew (§7.5) and
the productive day a changeover in `days` resolves against are all read once the stock is waited out
and the workcenter is open, which is where the engine reads them. They used to be read at the end of
the step before, commonly a closed hour, and no crew stands in a closed hour: a labour-paced
workcenter with three people was costed at one.

**Going backwards the start is the unknown, so the walk asks every stretch it could be in.** A rate
changes only where a shift begins or ends and where the date turns. Between two such points a step
costs one figure, so the starts that end it in a given span of time are themselves a span. The walk
goes back in three passes:

1. **The last start that can be on time**: step by step from the need date, the latest arrival that is
   done by then. If a workcenter has no open time left to do its step in, no start is on time and the
   study has no cold start of its own. Nothing else is looked at.
2. **A start that is on time.** The one above is walked forward. If it ends exactly on the need
   date it is the answer. If it is late, the walk tries further back, doubling the distance.
3. **The best one.** Whatever is better ends after that start does, and no later than the first pass's
   start would with every step held for the longest its schedule's worst figures allow. That span is
   carried back step by step, and no further than those same longest holds. Each span left at the front
   of the flow is walked forward once, and the one that ends closest to the need date is the answer.

**Its work is bounded, because it runs where the app draws**: assembling a run comes before the
isolate that §14 gives the run itself, and happens again after an edit. The first pass is one look back
per step, of ten years at most; the second is under twenty forward walks; the third is one pass, over
at most 1,000 spans a step. _Rejected: the third pass alone, over a day before the need date, then two,
then four, up to ten years._ A first workcenter with no schedule yet, which is any project half set up,
sent every span in ten years through the other steps before it learnt there was no start: over a minute
for four steps.

_Rejected: one start per step, its rates read near the end and then again wherever that puts the start,
until the two agree._ Two crews can send that back and forth past a third that fits: with four people on
days, two on lates and one on nights, twenty hours of labour due at 04:00 went between 08:00 and 23:00
and settled for 08:00, fifteen hours early, when 18:00 is exact. And settling one step at a time can be
**late**. A step that ends early hands the next one over early, and if a smaller crew stands there at
that hour the order ends after its need date.

**Stock is counted once per target, at the same step in both directions.** Two steps of one flow on
one workcenter share a floor space, and the map dedupes it the same way — charging it twice is the
doubling §7.3 exists to undo. The step it is charged at is the **first the part visits**, in flow
order, to reach that target — a run never stands an order in the queue of a step it skips — and
`coldStartDate` walking backwards must use that same step rather than the first one it happens to
meet, which is the last in flow order.

That is not pedantry. Stock is spent on the **wall clock** and work on the **calendar**, so moving
a two-day jump from the front of a flow to the back changes which weekends the following work
crosses. Charged at opposite ends, the two walks disagreed: for a flow `A → B → A` with two days of
stock at A, the forward walk made 5 Jun → 10 Jun while the backward walk made 10 Jun → 4 Jun. The
first order's start date and its stated lead time then do not add up to its need date — visible on
row 1 of the production plan, and it shifts the release of every order in the study behind it
(§7.8). **The invariant, and it is worth a test:** walking forward from `coldStartDate(need)` lands
exactly on `need`. It is the only thing that would have caught this.

**It holds wherever any start lands there**, and this said *"it holds for any flow"* until crews were
read properly. What is guaranteed, for any flow: the walk ends; the order it starts is never late; it
ends exactly on the need date if a start exists that does, and it is then the latest such start; and
where none exists the order is early by as little as it can be. The last two would give way past those
1,000 spans, where a closer start could be missed; the order would still not be late. No flow tried
came near it: the most was 560, for ten steps of a hundred hours of labour each, with every crew and
rate changing monthly. No start ends on the need date when:

- **A rate drops.** Take 06:00–16:00, a crew of three to Friday and one from Monday, and fifteen hours
  of labour. Begun on Friday it is five hours, so the last of those starts, just before 16:00, is done
  just before 11:00 on Monday. The next start there is, Monday 06:00, is fifteen hours and done at 11:00
  on Tuesday. For a need date from 11:00 on Monday up to 11:00 on Tuesday the answer is the last instant
  of Friday's shift. An earlier need date, Monday 10:00 say, has an exact start on Friday afternoon.
- **A workcenter is shut** at the instant it would have to finish or begin: the need date itself, or
  the hour that stock spanning a weekend counts back to.

**The map and the plan deliberately answer different questions**, and §17.2 already said so before
this section briefly claimed otherwise. The map is a **generic** view of a flow: the calendar's only
job there is to say what a day is worth in this period (`open hours × availability`), so the map's
lead time is work content in **working days** and does not depend on which weekday you happen to be
looking at. The plan is a **specific order on specific dates**: its Theoretical LT is an elapsed
span in **running days**, so it legitimately varies row to row — five working days released on a
Monday span 4.7 days and the same five released on a Thursday span 6.7, because one crossed a
weekend. Both are correct; they are different measures and are labelled as such.

What must **not** return is the state that produced the field's 48.8-against-23.3 complaint, which
was five differences at once under two labels both printed as `d`. Four of them stay closed: map and
plan both include queue stock, both include the full changeover, both apply rework, and both land on
the same day count despite the map working in productive hours and the engine in open ones (§17.3).
The fifth — the map shows the toolbar's batch, the plan each order's own — is accepted and known.
**A sixth was added deliberately when §5.5.1 landed**: the map counts the stock at the flow's two
ends and the plan does not, because nothing dispatches out of those piles and the engine never sees
them. So the map's lead time exceeds the plan's `Theoretical LT` by exactly the end stock, for a part
that visits every step. **A seventh follows from the steps a part skips**: the map draws the whole flow
and counts the changeover and the stock at each of its boxes, and the plan walks the part's own route.
Converted to the same unit, with the ends taken off and on a part that skips nothing, the two should
agree to within the calendar's weekends — which is a cross-check worth a test so they cannot silently drift again.
**It has one since #132** (`operator_paced_test.dart`). Until then the map showed an operator-paced step's
labour where the walk charged the time the workcenter is held. **An eighth is left from that**: where the
shifts carry different crews, the map reads the one the day opens with (§6.1) and the walk the one on shift
when each step begins.

### 7.9.1 The original statement

```
theoretical_LT(part) = Σ_steps (part_pt × batch ÷ availability × (1 + rework))
```

walked through the working calendar so it lands on real dates. **Excludes queueing** (the point of
the measure) and **excludes changeover** (it depends on what ran before, so it is not a property of
the part). Used for both the study start offset and the Lead Time Efficiency denominator.

**Everything from here down is history, and §7.9 supersedes it.** It is kept because the reasoning
was sound against the question being asked at the time, and because knowing an argument was made
and then overturned is worth more than a clean page. What it says that is **no longer true**:

- The measure **includes** inventory and **includes** changeover today. It is a standard describing
  the plant as it stands, not a bound on a run (§7.9).
- `coldStartDate` **does** count the stock, and must, or the start date it produces will not
  reconcile with the lead time the plan reports for the same order.
- Lead Time Efficiency is **`theoretical ÷ actual`** and its denominator is the actual lead time,
  not this walk (§8.7). This paragraph naming this walk "the denominator" is the origin of the
  inversion that shipped.

The original argument, unedited: *"**Excludes inventory**, which it counted until §5.5's buffers
stopped delaying a run. This figure is only meaningful as a **floor** under what a run observes — the
gap between the two* is *the queueing — so it can count only what the engine can also charge.
Counted here and not there, cell 2B reported 35.1 theoretical days against 25.8 actual ones, an
efficiency of 0.73× where §8 says 1.0 is the queue-free minimum."*

The 2B numbers are real and the arithmetic is right; what was wrong was calling 0.73 a defect. Read
the current way round it is **137 %** — that cell ran better than a standard which charged it for a
queue it did not have to stand in. That is a finding, not a bug.

Flow-equivalent lead time (`takt × steps + inventory`) is kept as a separate footer reference — the
mockup shows both (6.0 vs 9.0 working days). **That one keeps its inventory**, because it is a
statement about the map rather than a bound on a run.

### 7.10 What a run stores

The frozen input snapshot, **one row per order-step** (queue start, process start, process end,
workcenter actually used, changeover incurred, wait time), and the computed aggregates. ~4k rows
for 500 orders × 8 steps. Makes order Gantts, queue histories, bottleneck evidence and "why was PN2
late" into queries rather than re-runs. Two runs can be compared side by side.

**Everything a report needs is copied in, never joined to.** No row here points at a study, a part
or a workcenter with a foreign key, and the names travel with the rows — that is what keeps a run
readable after the plant beneath it is re-scoped, renamed or deleted, which is exactly when someone
goes back to ask what last month's run said. Three groups of it, and all three were added because
something could not be answered without them:

- **Per order**: part number, and since v12 the customer's project, batch number, batch size and
  material date, and since v13 the part's description — §8.5's plan cannot be printed from a join
  that may no longer resolve. Also each order's theoretical lead time (§7.9), stored rather than
  recomputed because the walk needs the plant as it was.
- **Per workcenter**: name, busy and open time. Open time is a property of the calendar rather than of
  anything an order did, and it is what makes utilization different from occupation (§8.3).
- **Per workcenter, since v18: the pool it was dispatched through** (§3.1), id and name both. Nothing
  said which of a run's machines belonged together, so a pool of three read as three loose workcenters
  and its lane had nowhere to attach but one of them (§8.6). **Resolved when the run is written, by
  `simWorkcenterPools`** — reading the plant's membership at open time would regroup every historical run
  the day a machine moves pools, which is the drift this whole section exists to prevent.

  **A workcenter may sit in several pools**, so there is not always one answer: `{poolId,
  workcenterId}` is the membership key, and with two studies in one run line A can reach CLD-05
  through `CLD Pool` while line B reaches it through `All Lathes`. **Exactly one pool is a grouping;
  none or several is a label** — the id is null in both the other cases and the name survives
  carrying what it served, so a workcenter standing on its own says why rather than merely standing
  there. Null is *ungrouped*, never *every pool*, which is the rule below applied a third time.
- **Per override**: the workcenters that dispatched by something other than the run's rule (§7.4).
  Without them the header would report one rule for a run in which three workcenters used another.
- **Per step, since v17: what the changeover cost** in seconds, not merely that one happened, and
  once per person at an operator-paced workcenter since #68 (§7.5). The bool was enough while the
  answer was all-or-nothing; a repeat charged at a percentage (§7.6) is
  neither incurred nor not, and the run is the only place the setup rule can be checked against what
  it actually did. `changeover_incurred` survives beside it, because a run made before v17 can
  answer that and can never answer the seconds.
- **Per step, since v21: what the *work* cost**, in seconds, changeover excluded. The step's own
  start and end bracket that work on the **calendar**, so their difference carries every night and
  weekend it crossed — 76 hours of work reads 148 hours wide across a normal week. That is the right
  figure for drawing a bar and the wrong one for asking what a workcenter was *asked to do*, and
  §6.2.1's balance moves exactly that between two like machines: without this column the split a run
  actually used could not be read back off it at all. Nor recomputed — it needs the batch, the
  availability and the rework as they stood.
- **Per study, since v17: the cell and the production line** it sat in, ids and names both. §12.1's
  combined view filters by them, and this is the rule's own consequence — the study may since have
  moved or been deleted, so the filter cannot go and ask. **A cell or line filter is a study filter
  one level up**: workcenters belong to a *plant*, not to a cell, so workcenters are never filtered this
  way — the studies narrow and their workcenters follow.
- **Per study, since v20: the takt it ran at** — the value a human typed, its unit, the interval it
  resolved to against the pace setter's productive day, and the date of the next takt change falling
  inside the run's span. **The takt at that study's first release**, since §7.9 made the takt the
  order's rather than the run's — what a run spanning a change actually ran at is read off its
  orders, and `next_takt_change` is the boundary it crossed rather than a caveat about one it
  ignored. The schedule it was read from lives in the project and may say something else tomorrow.
  The typed figure and the resolved interval are both kept because neither survives the other once a
  schedule moves: one is what a reader recognises in the history picker, the other is what actually
  spaced the first slots.

**A run is written once and not read back** (#72). Simulate builds the run it shows from the rows it is
about to write, cut to the second and put in key order as the database would give them back, through the
same code that opens a stored run. So what is on screen the moment a run ends is what opening it
tomorrow shows, and there is one implementation of every figure still.

**An order's stay in a lane is on its step, and only there.** The step names the lane, and its queue
start and process start are the two ends of the stay. `simulation_run_lane_visits` held a second copy of
each, about as many rows as the steps themselves, and nothing read them. Since #72 it holds only what the
steps cannot say: an order still standing in a lane when the run ended. A run stored before that keeps
its rows, and the ones that ended are passed over.

_Rejected: backfilling a run stored before a column existed._ It would make one run a hybrid of two
moments, which is the one thing the copy-in rule exists to prevent. A blank says "this run did not
record that", which is true.

---

## 8. Metrics

Per the spec: delivery float (end of the need date − actual, §8.5.1), average float per order, OTD
(on-time ÷ total), average lead time per part number, lead-time efficiency (**theoretical ÷ actual**, §7.9, §8.7),
sequence evaluation (§6.3), operators allocated vs needed (§7.5), empty-slot count (§7.2).

### 8.1 Bottleneck

Primary ranking: **Occupation** = required ÷ available productive hours per workcenter per period —
available before any simulation, so the Summary flags constraints from static data alone; > 100 %
is a hard constraint. After a run, workcenters are also ranked by total queue hours and by share of
total lead time contributed. The sentence under the squares (§8.1.3) names one bottleneck; the table
shows both rankings, because their disagreement is itself diagnostic — high queue at a low-occupation
workcenter means a sequencing problem, not a capacity one.

### 8.1.1 The two rankings, as built

`RunMetrics` ranks workcenters by **queue time** and, separately, by **share of the flow's total
time**. They are computed apart and both kept, because §8.1's whole point is that their disagreement
is the diagnostic — the second ranking would be redundant if it were derived from the first.

**Both tables name a workcenter's pool beside it and neither groups by it** (§3.1). A ranking's first
row is its answer, and clustering a pool's members together would mean the top row was no longer the
workcenter that queued most — so the pool is a suffix on the Workcenter cell, on one line because a
`DataTable` row is a fixed height. The Gantt does group, because flow order has already put a pool's
machines together and it has no ranking to lose (§8.6).

- **What an order spent at a workcenter is queue + processing + blocked** (#66). Blocked is the order
  held after its work because the lane ahead was full (§5.5), and with it the three add up to the
  order's whole lead time. Leaving it out ranked a jammed workcenter below ones that cost the flow
  less, in the one ranking that exists to show it. It is read off the steps, so on a filtered view it
  is the slice's, where the Queue table's Blocked column is the whole run's (§12.1). A workcenter
  still holding an order when the run stops has that time on the step as well as on its total. An
  order still *waiting* then has no step, so its wait is in neither ranking.
- **A tie in either ranking goes by name, then id**, so a list cannot reorder itself between two reads
  of one run.
- **OTD counts over every order, not the delivered ones.** An order that never came out is not on
  time, whatever its need date says. Averaging float over the delivered ones alone, on the other
  hand, is right: an undelivered order has no float, and inventing one would flatter the run.
- **Float is slack, so positive is early.** It was `delivered − need date` through M4, which made an
  over-committed sequence report `average float +230.7 d` — seven months of apparent room to spare,
  meaning the exact opposite. Float has meant time in hand since long before this app, and §8.5's
  production plan puts the figure in front of exactly the reader who reads it that way. Defined once
  on `SimOrderOutcome.float`, which every other figure sums, so the plan's column and the
  Results page's own figure cannot point opposite ways. What it is measured to, and what counts as on
  time, is §8.5.1's.
- **Lead-time efficiency is `theoretical ÷ actual`, shown as a percentage** — above 100 % means the
  flow beat the standard, below means it queued more than the standard allows (§8.7). This bullet
  said `actual ÷ theoretical` and the code matched it, which is how a metric shipped reading upside
  down. Each order's theoretical figure is walked from **its own release instant**, so the
  comparison is the same order in the same plant, not an average against a fixture — and both sides
  of the ratio are averaged over the **same** orders, which they were not (§8.7).

### 8.1.2 The per-part table, as built

Filed here rather than under a heading of its own because §8.1.1 already covers the two tables
beside it on the Simulation tab, and the three are read together.

`Part Number | Study | Orders | Delivered | On time | Average LT | Average float`, one row per
**part**, sorted by number.

- **Per part, not per part number.** `DemandParts` is unique on `{studyId, partNumber}` (§16.15), so
  a part number identifies a part only inside its study. A run spans studies (§7.7), which means two
  lines' `PN2` can both appear — two parts with their own routings and process times, and two rows
  that read identically. `PartMetrics` therefore carries `studyId`, and the sort breaks its ties on
  it so the pair land adjacent and in the same order on every read.
- **The Study column appears only when the run carries more than one.** §8.5's rule for the plan's
  section headings, for the same reason: on a single-study run every row holds the same answer, and
  a column of it says nothing the tab has not already said in its header. The names are the ones the
  studies had when the run was made (§7.10), so a study renamed since still reads as the one that
  ran.

_Rejected: keying the table on the part number and merging._ One row per number reads the way people
talk and never repeats itself — but it would average two different parts' lead times into one figure
and report it under a name that means neither. §16.15 moved the customer project off the part
precisely so that a part number would mean one part; merging here would undo that in the reporting.

### 8.1.3 The answer first

**The Overview opens on the share of orders delivered on time, once, and at 1440x900 everything a
reader comes for is above the fold** (#119). The figure used to be on the page twice, in the banner of
the finished run and in a card above every tab, in the size of a section title and under a row of
filters, and it said nothing about how many orders that was. Now, top to bottom: the figure and how
many orders were late, a square for every order, the bottleneck in a sentence, and six key figures in
a row. The tables follow as they were. No figure changed: all of them are read off the same
`RunMetrics`.

- **Late is every order not on time, one that was never delivered included**, as §8.1.1 counts it, so
  the two numbers beside the squares always add up to all orders. How many never came out is the
  *Delivered* figure's to say, and the card under the row above it says why.
- **One square is one order up to 500 orders.** Beyond that a square stands for `orders / 500`, rounded
  up, and the legend says for how many: more squares than that push the key figures off the screen and
  are too small to tell apart. **Each half is rounded up on its own**, so one late order in two thousand
  still has a square. The squares are therefore a picture and the numbers beside them the statement.
- **On time is a filled square and late an outlined one**, in `FlowStatus`' good and critical, so the two
  are told apart without colour as well. The proposal drew them in black and red; good and critical are
  what on time and late are drawn in everywhere else in the app. To a screen reader the block is one
  image named by its three counts, not five hundred of them.
- **The bottleneck is a sentence with two links**: the Gantt, filtered to that workcenter, and the
  Occupation grid. The card it was in named the workcenter and left the reader to find it again. The
  link sets the Workcenter filter and leaves the others alone, so the view stays the slice being read,
  and the filter is named beside the *Filter* button, where *Clear* undoes it.
- **A filter no order matches says so in words.** Zero of zero orders is not 0 % on time.

_Rejected: the answer above all five tabs_, where the card was. The four other views are charts and
tables that need the height, and the figure is beside *Results* in the sidebar on every one of them.
_Rejected: a bar or a ring for the share._ It says the percentage a second time; the squares say how
many orders that is.

### 8.2 Demand takt

Two rows on the Summary, per takt-schedule period, with a month/quarter view toggle:

- **Raw** = available working time ÷ orders with a need date in the period.
- **Equivalent-adjusted** = available time ÷ Σ part-equivalents due in the period, each × its batch.

Both compared against the line's configured takt. The raw figure is what a visitor expects; the
adjusted one is what actually matters under a mixed part mix.

**Available time here is always on the clock**, also where the busiest workcenter is operator-paced and
its row in the table is in operator-hours (§7.5). A takt is the time between two orders, and the
configured one is resolved against that workcenter's working day, so operator-hours over orders would
show a crew of three a takt three times too long. The sentence under the demand takt says so, because
the row below it shows the other figure.

**And it is one machine's** (#70), also where the busiest target is a pool or a workcenter of several
units, whose row adds all of them up. The configured takt it is read against is one machine's: it is
resolved at the pool's first member, and so are the box and the flow equivalent (§6.1). A pool of three
used to give three machines' hours over the orders, so the demand looked three times as easy to meet as
it was. The machine is that same first member, so the two figures always describe one and the same; if
it has no hours in the period there is no demand takt, rather than one of zero. The sentence under the
figure says it is one of several.

Asked whose hours set the demand takt when the bottleneck is a pool of machines, Matheus chose _"One
machine's day"_ (decision card, 2026-12-24). _Rejected: the whole pool's time._ That is the rate of the
pool, three machines each on a 3-day takt sending out an order a day, and it would be read against a
configured takt that is one machine's. A workcenter of several units is a pool by itself (§3.1), so it
follows the same answer.

**An equivalent includes the rework**, and it is §6.2's, by the same function MM3 calls (§6.3, #70). The
Summary had a sum of its own that left the rework out, so it said the demand was worth fewer takts than
the sequence chart did for the same orders, and the adjusted takt read too long.

**And the crew divided out where the operators set the pace** (§6.2, #132). The available time above is on
the clock, so the work it is divided by has to be as well. While it was labour, a crew of three made every
order worth three times the takts it takes, and the adjusted takt read three times too short.

### 8.3 Capacity glossary — three distinct terms

| Term | Kind | Meaning |
|---|---|---|
| **Availability** | input | fraction of open time the machine can run (74 %), on the workcenter schedule |
| **Occupation** | static output | required hours ÷ available productive hours for a period |
| **Utilization** | simulated output | busy time ÷ open time observed in a run |

Both denominators are **unit-hours**: a workcenter with `parallel_capacity` 2 has twice the available
time and twice the open time, because both numerators are summed across its units (§3.1). The exception
is Occupation where the operators set the pace: its hours are **operator-hours**, on the Summary and on
the grid alike, and units do not multiply them (§7.5).

Occupation and Utilization differ whenever sequencing or starvation gets in the way. Defined once
in an in-app glossary and translated consistently across en/es/pt.

### 8.4 The Summary, as built

```
required   = Σ (order's work at the step × (1 + rework))      its balanced share where it has one
           + changeovers × changeover
           + repeats × changeover × same_part%
available  = open time across the span × availability
occupation = required ÷ available
```

- **Availability appears once, in the denominator**, for the work and for the changeovers (§4.4, #70).
  Both are left in the usable hours they were typed in and compared with the usable hours there are.
  Applying it to both sides is §4.4's oldest trap and would square the loss.
- **The grid says the same with both sides on the clock** (§8.4.1): a run stores how long a setup and the
  work held the workcenter, each ÷ availability, against the hours it was open. So the hours differ, 20 of
  setup here being 25 there at 80 %, and the percentage does not. They used to part wherever a setup was
  typed below 100 %, because a run did not charge the loss on it. **That holds where orders reach the
  workcenter in their sequence.** The Summary counts changeovers down the sequence and a run in the order
  the work arrived, so where one order has overtaken another, as after a pool or a workcenter of several
  units, they may charge different setups, and then the percentages differ too.
- **A run of like machines is loaded with its balanced shares** (§6.2.1, #69), order by order: each
  order's own part and batch, at the viewed period's takt. The Summary used to add up the measured times,
  so it ranked machines by a split neither the map nor the run makes, and could name the wrong one of a
  group as the bottleneck. A step the balance empties for a part is not a visit, so it pays no changeover
  there, as in a run.
- **In operator-hours where the operators set the pace** (§7.5, #68). There `available` weights each
  open hour by the crew on it, and a changeover counts once per person, exactly as the run's grid
  counts both, so the two give one occupation for one load.
  The Summary used to divide one operator's
  hours of work by the workcenter's open time, so a bench with a crew of three read three times too
  busy, could be named the bottleneck for it, and then set the pace the demand takt is measured at.
  Where shifts carry different crews the Summary charges a changeover at the period's average crew,
  because which shift it falls in is something only a run knows. In a pool it charges the average over
  the members, a machine-paced one counting as one, because which member takes an order is the run's to
  say as well. The tooltips on the row's hours name the unit.
- **Ranked by target, not by step.** Two steps of a flow may visit the same workcenter, and the
  workcenter has one calendar and one set of hours: its load is the sum of both visits, and both
  process boxes report that same figure. A `×2` on the row says why.
- **Changeover is charged, because the sequence is known.** An order pays in full when the order
  before it *at that workcenter* was a different part, and the step's `same_part%` of it when it was
  the same (§7.6) — walked over the whole sequence, so the first order of the month is compared with
  the one that really preceded it rather than starting the month clean. Only the very first order of
  a sequence has nothing before it, and that counts as a change, which is the engine's own rule.
  **Each visit is charged at its own step's percentage**, because two steps at one workcenter need
  not agree.
- **A changeover is paid only at a step the part visits, and a zero is not a visit.** A blank and a
  zero both say the part does not go there (§6.2.1), and the engine skips the step for either.
  Only the blank was read that way here, so a part with a zero was charged setups at a workcenter it
  never reaches and broke the repeat between the orders either side of it. The test is per step, so
  at a workcenter visited twice a part that takes one of the two passes pays for one.
- **A pool is measured against the whole pool.** Four lathes are four lathes' worth of hours,
  because an order goes to whichever frees first (§3.1). The first version read every pool figure
  off its first member, so a full pool of four reported four times the occupation it had —
  reported from the field. `FlowStepView.capacityInPeriod` sums the members, and operators are
  summed with it.

  **The flow equivalent deliberately still measures one machine.** `FE_pt` is one takt of a
  *machine's* capacity (§6.1) because the dummy part is one piece, and one piece runs on one lathe
  however many there are. The two figures answer different questions and only one of them was
  wrong.
- **A workcenter with no open hours is not the bottleneck.** Its occupation is a dash: a division by
  zero dressed up as "infinitely busy" would rank a shut workcenter first and hide the real
  constraint.
- **A part due here with no process time is counted and flagged**, not treated as free. Until it is
  entered the required hours are an understatement, and the table says so rather than looking
  merely quiet.
- **Operators needed is occupation restated in people**, and deliberately so. A workcenter is a
  single server (§7.5) — a second operator on one CNC does not double its output — so the only
  honest meaning of "operators needed" is the crew the current pattern would have to become to
  carry this load. Headcount is what makes it actionable. *Note the CNC in that sentence:* at an
  operator-paced workcenter (§7.5) the crew genuinely is the throughput, and the same formula gives
  the crew that would carry the load. It was too high by the crew there for as long as the occupation
  under it was.
- **Available working time for the demand takt is the bottleneck's.** A line is a set of workcenters
  with different calendars and no single figure of its own; the constraint is what sets the pace,
  so its hours are the ones demand has to fit into, and the configured takt is resolved at that
  same workcenter so all three figures are in the same hours. Confirmed in the field (§18.8).
- **The Summary shares the map's period navigator.** A user who steps the Flow tab to `Sep 2026`
  and then opens Summary is asking about September; a second period control would be a second
  answer to the same question.

_Rejected: the mockup's naming ("Utilization 100 %" on the box)._ It conflates an input with an
output, and the inconsistency becomes permanent once it is in three `.arb` files and every PDF.

### 8.4.1 The Occupation grid — workcenter × month

**A grid *and* a chart, switched**, since v2.0's phase 5
([#9](https://github.com/matheus-sancha/FlowMap/issues/9)). #9 concluded the stacked bar should be
deleted and it was; **the field then said it was wanted adjusted rather than removed**, which
settles it — that is what a drive is for, and it outranks the ticket. The grid is the default, and
everything below is why; the chart keeps the process / rework / changeover split, which exists
nowhere else, and the shape of a month read against the one before it. Both read the same
`workcentersInView`, so they cannot disagree about which workcenters are being looked at.
The question it answers:

> **Which workcenter is over capacity, in which month, and by how many hours?**

The plant-level question is answered too, but as one row rather than as the
figure.

**The live database is the argument.** Across the three stored runs that could
draw the old chart at all, the aggregate bar **never once broke its capacity
line** — peak 87 % — while single workcenters reached 149 % and seven of seventeen
were over in one month. The figure the view was built around could not report the
finding the view exists to find; a small red `7` floating above an 87 % bar was
carrying the whole signal. Two of the four stack segments were hairlines
besides, at 3 % and 2 %.

**One filter model, in two classes**, and this is the part worth reading twice.

*Structural* — studies, cells, lines, workcenter type, workcenter — **choose the
workcenter set, so demand and capacity move together.** A cell always reads
*everyone's* demand at that workcenter over that workcenter's **full** capacity.
Filtered to one line, CLD-01 still reads 99 % because another line is also on
it. **A filter chooses what you look at; it never shrinks what a machine was
asked for.** *Rejected: narrowing demand to the filtered line's own orders* — no
single line is ever over 100 %, so the view would stop finding overloads the
moment anyone filtered, which is how the chart got into that state. This is also
what retires the grey `other` segment: once the workcenter set *is* what the filter
selects, there is no "outside the filter" left to draw.

*Order-level* — projects, parts, order numbers — **cannot choose workcenters, so
capacity is untouched.** They highlight and dim: the cell keeps the plant's
number and its band, and a fill along the base is the filtered orders' share of
it. *"HBM-06 is at 100 % and 80 of it is yours"* — reschedule. *"HBM-12 is at
147 % and none of it is yours"* — escalate. Same colour, opposite action, and
the chart had nothing that told them apart.

The period is neither: it narrows the **columns**, and capacity with them.

**The two workcenter filters are in the *Filter* panel** (§12.1), not on this view. They were
`OccupationWorkcenters`, owned here and reaching nothing else — so narrowing to one
workcenter narrowed a chart while the Gantt and the queue tables went on drawing
the whole plant. Every surface whose rows are workcenters obeys them now; the plan
and the float matrix are per-order and per-part and ignore them, exactly as
§12.1's whole-run caveat already handles figures a filter cannot reach.

**Two groupings and three units**, both switched above the grid; the old pivot is
retired into the per-line grouping, so there is one figure at one grain instead
of two at two.

| | |
|---|---|
| per workcenter | one row per workcenter: all demand at it ÷ its capacity that month |
| per line | one row per line: **everyone's** demand at the workcenters that line depends on ÷ those workcenters' capacity — arithmetically identical to filtering to that line, so the bands carry over |
| `%` | `147%` |
| `hours` | `733/499` — asked of ÷ open |
| `gap` | `-234` h |

The hours restore what a percentage drops: one month carries 3,296 h of capacity
and another 9,384, and a ratio makes a ramp-up month look like a full one. It is
§15's rule that a derived figure expands to show its inputs.

*Known cost of the per-line grouping, accepted:* on the live plant the three
lines read 79–82 % every month, because they share four of their workcenters. It
separates them only where they do not overlap. *Rejected: the line's own demand ÷
all capacity in view* — rows would sum to the plant row exactly and read as a
clean decomposition, but they would be *shares* rather than occupations, so the
bands would be meaningless.

**The PLANT row appears only when nothing has narrowed the workcenter set.** Once a
line or a type is chosen, a total across what is left would be a partial wearing
the plant's name.

**Capacity is the plant's, not the run's** (phase 9). The monthly rows a run
writes span **each workcenter's own schedule**, and cover **every workcenter the plant
has scheduled** rather than only the ones the routings reached. Occupation is
demand against capacity, and a denominator clipped to its own numerator cannot
draw a plant with room to spare: a workcenter open all March and idle until June
used to begin in June, and a machine nobody routed to had no row at all. The grid
therefore goes **ragged** — a workcenter whose schedule stops a year earlier is
*blank* past it rather than zero, which is this section's own distinction between
nobody has said and said zero. The schedule's last day counts whole, up to the midnight that closes
it, so it holds 23 or 25 hours when the clocks change on it.

**Blank is for a month with nothing in it, never for load with nowhere to go.** Orders still queue at
a workcenter in a month it is shut, or past the end of its schedule, and dropping those cells took
the load out of the row and out of the row's TOTAL while the TOTAL row went on counting it. The rows
stopped adding up, and the overload a shutdown causes was the one the grid could not show. Such a
cell is drawn. It has no ratio, because there is nothing to divide by, and it is **over by
definition**: the red band whatever the thresholds are, `>100%` under `%`, and the hours and the gap
as they stand (`40/0`, `-40` h). It ranks above every ratio, both in the order the grid arrives in
and when a month is sorted. §8.4 keeps a dash for a shut workcenter because the Summary's ranking
picks one bottleneck; this grid picks nothing, so it has no real constraint to hide.

**So a month with load is a column, whoever has capacity in it.** The columns run from the first
month to the last in which any workcenter in view has capacity or was asked for work, and skip none
between: a quiet month left out would put the overload beside a month it does not follow. They were
read off the capacity alone, so where every schedule in view ended together the months after it had
no column and their load left the rows and TOTAL alike, on exactly the runs §11.1 warns about. The
period then narrows them, as it narrows any other. The chart has the same columns, from the same
function (`occupationMonths`): there such a month is a bar over a capacity line at zero, marked
`>100%`, and in the report's chart it is drawn in the error colour like any other month over its
capacity. A month's capacity is stored as an instant and matched to its column by calendar month, so
a run opened further east than it was made keeps it. Opened further west, each instant falls in the
month before, and the capacity still reads one month early.

**A sort is by a month, not by a position** ([#94](https://github.com/matheus-sancha/FlowMap/issues/94)).
The period and the granularity (§12.8) both move the columns, so the grid remembers the month it was
sorted by and finds its column again. It used to remember the column's number, and narrowing the
period either sorted by a different month without saying so or read past the last column and drew
nothing. When the sorted month is not a column, no heading carries the arrow and the rows are in
their default order, worst first; the sort comes back with the month. A quarter, a semester or a year
is another column even where it starts on the same day as the sorted month, so changing the
granularity never moves the sort onto one.

A workcenter with **no schedule in any project is left out entirely**: it is
*unmodelled*, not idle, and a row of zeroes would invent a machine nobody has
said anything about. On the live plant that is 24 of 42 workcenters; 18 are
scheduled and 17 of those carry work.

*Two consequences, both accepted.* The monthly rows **no longer sum to the
whole-run open time** — utilization's denominator (§8.3) is what the workcenter was
open for while the run was on the clock, and the two spans stopped being the same
span. And a TOTAL column over the whole schedule reads far lower than one over
the run's own months (68.4 % → 28.5 % on the live plant), because months with
real capacity and no demand join the denominator; §8.4's TOTAL is a ratio of sums
over *what is shown*, so one drag of the period slicer restores it.

**The schedule horizon is computed over the workcenters the run *uses*, not the ones
it can draw** — and this is the trap the phase was mostly about. §11.1's horizon
is the *minimum* of each schedule's last end date, so admitting an idle workcenter to
the resource model in order to give it capacity rows would drag the horizon back
to wherever that machine happens to stop. On the live plant the one idle workcenter
ends 2026-12-31 while all seventeen busy ones end 2027-12-31, so the tail warning
would have started firing on runs with nothing wrong with them. Capacity is
written for the workcenters that are **open**; the horizon answers for the workcenters
the run **used**.

**Bands are the project's own two thresholds** (v29), defaulting to 85 and 100 —
the float matrix's shape, on the same settings card. 100 because a workcenter asked
for more than it has open is over by definition; 85 because a month that close
has no room for the changeover the next order brings. *Rejected: a third `idle
below` threshold* — owning a machine nobody loads is a real finding, but it is a
fourth colour and a third setting for a question this view was not asked.

**What is kept from the chart.** Work is bucketed by `queueStart`, never
`processStart` (§10.3): work the engine scheduled can never much exceed capacity
or it would not have been scheduled, so bucketing by when it *ran* hides the
overload that caused the queue. A run before v25 offers no grid rather than an
empty one (§10.2) — 144 of 150 stored runs are in that state, so the message is
the common case rather than the edge. And changeover and rework stay *inside* the
number (§7.6): a cell omitting them would disagree with the Summary.

**The centring fix dissolved rather than being made.** The capacity line was
drawn per column across each column's full width — deliberately, because capacity
is a step function — and that is what read as disconnected segments. With the
chart gone there is no line to centre.

**One named loss.** A line's own share of a workcenter is not on the **grid**, because cell and line
are structural and do not dim — only project and part show a share. The chart's pivot was the one
place that number lived, and the chart still has it.

*#9's other named loss no longer applies*: the process / rework / changeover split was to have gone
with the stack, and the stack stayed.

### 8.5 The production plan — orders over time, and the slots that made none

**Empty release slots are rows.** The plan was the orders that survived §7.2's gate, so a study
spending eight of twenty-three slots waiting for material read as a plan with gaps nobody could see.
A slot now takes its own row where it happened, carrying the moment and **which gate held the line** —
awaiting material, the WIP cap, or a full lane. "8 empty slots" is not something a planner acts on;
which gate is.

- **Ordered by date, not by sequence.** For the orders alone the two are the same list — §7.2
  releases strictly from the head and never reorders — but a slot has a date and no sequence number,
  and only a timeline can say where it belongs. An order that never released has neither and sorts
  last, where a null would otherwise sort it first.
- **A slot row is mostly blank**, which is the honest shape: there is no order to describe. It fills
  the Order Start column, because that is the moment it happened.
- **Filters: a slot is kept by its study, an order by its own id.** A part or an order-number filter
  cannot speak about a slot — narrowing to a part would otherwise silently claim the line never
  stalled — so those drop them; a study or cell filter keeps them.
- The Excel export carries the same rows, for the same reason the table does.

### 8.5.1 The columns

`Order | Part Number | Description | Project | Batch Number | Batch Size | Need Date | Material
Date | Order Start | Order End | Takt | Theoretical LT | Actual LT | Efficiency | Float`, a section
of the Simulation tab's results.

**Takt introduces the three figures it explains, rather than sitting among the dates** (§7.9). An
order's work at each workcenter is the balance's split of its group against the takt it opened under, so
two rows of one part with different Theoretical LTs differ *here* first — and a reader scanning for
why finds the cause immediately left of the effects. It cost Float one more column of scroll, which
§12.6 already names as the thing this table is closest to losing.

**Blank on a run stored before v22**, which held one takt throughout and says which on the Overview.

- **A reading of a stored run, not of the demand.** It reads `simulation_run_orders`, so its dates
  cannot disagree with the run that produced them and opening an earlier run from the history menu
  opens its plan with it. Four of its columns are the copy-in §16.13 added for exactly this, and
  Description is §16.14's.
- **Description is capped and ellipsised, with the whole string on hover.** Free text with no
  length limit in a table that sizes each column to its widest cell: uncapped, one long description
  widens that column for every row and pushes Float off the right edge. The same answer §5.4 gave a
  node's notes, so the app has one way of putting long free text in a narrow place. It identifies
  nothing — two parts may share one (§16.14) — so nothing is lost by not reading it in full.
- **Both lead times, theoretical first.** Theoretical is the stored §7.9 walk from this order's own
  release — **including the queue stock and a full changeover at every step the part visits**, which is
  what makes it a statement about the plant as it stands. Actual is Order End minus Order Start, read off the
  outcome rather than stored, so it cannot come from a different subtraction than the tab's average
  lead time. Both are wall-clock from the same instant and in **running days**, so they are directly
  comparable. Both render through the same formatter the Overview's key figures use for the same two
  figures, so §17.4's one-kind-of-day rule holds by construction rather than by care.

  **Theoretical may exceed actual or fall short of it**, and either way round is a real reading —
  see §7.9. This bullet asserted the opposite (*"theoretical can never exceed actual"*) and was one
  of the three places the floor claim was written down.

- **Theoretical LT varies row to row, and that is the measure working.** It is an elapsed span, so
  it depends on which weekday the order released: five working days of content span 4.7 days from a
  Monday and 6.7 from a Thursday, and a shutdown moves one row by a fortnight. Since releases come
  one takt apart they drift through the week, so the column oscillates even with the capacity
  untouched. The alternative — a fixed standard per part, in working days, identical on every row —
  was considered and **rejected for this table**: a planner reading a plan wants to know when *this*
  order will be done, and that includes the weekend it is about to cross. The fixed-standard reading
  is what the **map** gives (§7.9), which is why both exist.

- **Lead Time Efficiency per order** sits beside the pair: `theoretical ÷ actual` for that row, as a
  percentage. This is §8.7's warm-up made visible — the figure among the Overview's key figures excludes
  the warm-up orders, and this column is where a reader sees the ramp those orders form rather than
  having it silently averaged away.

_Rejected: a column for actual − theoretical._ It only restates the pair, on a table already
scrolling horizontally. _Superseded: the same rejection once covered the ratio._ It was reinstated
per order when §8.7 established that a single run-level ratio hides a warm-up ramp that changes
meaning with the length of the run.
- **Order is the sequence position, 1-based** — the number the demand grid's row header shows, and
  not a works order number. §9.1's decision that FlowMap carries none of those still holds; Batch
  Number is what a planner matches against their own paperwork.
- **Order Start is release into the flow** (§7.2), which is stored per order. **Order End is the
  last semantic step** (§18.1) — the moment production finishes, which is why it is not called
  Delivery: nothing here models shipping, and a column headed Delivery invited the reader to think
  it did. It pairs with Order Start, and the two together are what the order's actual lead time is
  measured across. Float is slack, positive early, taken from `SimOrderOutcome.float` so the column
  and the tab's average float cannot point opposite ways.

  The **metrics keep the customer's vocabulary**: `On-time delivery` and `Delivered 31 of 33` both
  compare against the need date, which is a promise to someone outside the plant, and OTD is what
  that measure is called everywhere. Only the column moved, because only the column was naming an
  instant rather than a promise. `SimOrderOutcome.delivered` and the stored column keep their names
  too — renaming them would be a migration for a word.
- **An order is on time if it ends on its need date, at any hour of it** (#70). Asked whether an order
  delivered at any hour of its need date counts, Matheus chose _"Yes, any time that day"_. A need date is
  a day, and is stored as that day's first instant; comparing with the instant called an order due on
  the 10th and ended at ten that morning late. It is late from 00:00 on the 11th, in the local time the
  dates are typed and shown in.
- **Float is measured to the same midnight**, so it changes sign where an order becomes late: ended at
  10:00 on the need date is 14 h in hand, and 00:00 the day after is zero and late. Every float is one
  day more than it was. _Rejected: leaving float at the day's first instant._ An order on time would show
  a negative float, in the red the plan keeps for late ones.
- **One rule for every place that judges a delivery**: the on-time share and the late count, per run, per
  part and in Compare, the report's late orders, the plan's red, the workbook's float. Where whole
  days are shown, on the Delivery Float matrix, a cell counts **dates**: 0 is delivered on the need date,
  1 the day before, −1 as soon as it is late. Float cut to whole days would read 0 for an hour late as for
  an hour early. The averages under the cells count the same way: 0 is a mean anywhere in the need date,
  and the midnight that ends it is −1. A late order's cell reads what it did; one that was early by part
  of a day reads that day too. The colours of the cells stay the project's own
  thresholds: red at 0 or below by default, which is an order with nothing left and not a late one, so a
  plant that wants red to mean late sets −1.
- **What does not judge a delivery still works from the date itself**: the cold start (§7.8), and the
  earliest-need-date rule, which only compares one date with another (§7.4).
- **One section per study, rows in sequence order.** A study is one production line and a plan is a
  line's plan. §7.2 releases strictly from the head with no reordering, so within a study release
  order *is* sequence order — "over time" needs no sort that could disagree with the Order column,
  and no Study column is needed. The heading appears only when a run carries more than one.
- **A run stored before v12 shows dashes in four columns, and before v13 in a fifth.** It did not
  record them, and that is what a blank says. Backfilling from today's demand would make one run a
  hybrid of two moments. A dash in Description is doubly ambiguous — it may equally mean nobody
  typed one — and that is tolerable precisely because the field identifies nothing.

_Rejected: a flat table sorted by start date across studies._ It shows the true interleaving of the
plant, which §7.7 exists to model — but it answers "what does the plant do next" when the person
holding the printout runs one line.

### 8.6 The Gantt

Y is the workcenter, X is time, the bars are orders — **one chart for the whole run, all studies
together**. **The chart itself needs no new data**: `simulation_run_steps` already keeps a
workcenter, a queue start, a process start, a process end and a changeover flag per order-step, which
is what §7.10 says that storage exists for. The one column a later round did have to add is not
geometry at all — it is a figure the card states and the bars cannot carry, and it is below.

All studies together is deliberately the opposite of §8.5's per-study sectioning, and for a stated
reason: the plan's rows are orders and an order belongs to one line, but **a workcenter is shared**.
Splitting per study would draw a workcenter idle during hours it was in fact running another study's
order, which is the one thing §7.7 exists to model.

- **A bar is the workcenter committed to an order** — `processStart → processEnd`, **closed hours
  included**. A step ends at `calendar.advance(now, occupancy)`, so a two-open-hour job started on a
  Friday afternoon reaches Monday morning. That is the same wall-clock span the plan's Order Start
  and Order End are measured across and the same one §8.3 calls occupation, so the tab has one
  meaning of a duration rather than two.
- **A workcenter's bars take a sub-row each, and the band is as deep as the workcenter was busy.** A pool
  still reaches the run as several candidates (§3.1), so three cladding machines are three rows;
  what this answers is one machine with more than one unit.

  _This sentence used to read "bars tile without overlapping: every workcenter is its own server."_
  That was true when it was written and **§3.2 made it false**, by letting a workcenter hold more than
  one order at a time — and nothing came back to the chart, so two concurrent orders were drawn on
  top of each other. Found by looking at it, on an HTR-02 set to two units. It is worth keeping as an
  instance of the hazard §2.5 names from the other direction: a premise recorded as a principle
  outlives the implementation that made it true.

  **The depth is derived, not stored.** `simulation_run_workcenters` keeps no unit count and §7.10
  forbids joining back to the plant to ask, but the overlap is already in the steps — so the depth a
  workcenter needs is the depth it was observed to use. A two-unit workcenter that never held two orders
  at one instant draws one deep, which is the honest reading: the chart shows the run, not the
  plant.
- **A gap means "not running" — closed and starved alike.** Splitting a bar at closed time would
  need calendars a stored run does not have; `simulation_run_workcenters` keeps a total open time
  and nothing finer. How much of a gap was even available is answered by the workcenter's utilization
  and open time in the Queue table, which is where that question belongs.
- **Queue spans are not drawn on a workcenter's own row.** One workcenter can hold dozens of orders at
  once — the real run has 4487 days of queue at HBM-06 — and drawing those there would smear the row
  solid over the bars underneath. Queue is reported per workcenter in the Queue table, per order by
  §8.5's two lead-time columns, and per step in the hover card.
- **A lane gets a band of its own, immediately above the workcenter it feeds**, so the chart reads down
  the page the way the line runs (§5.5). Orders **stack** inside it and the band is as deep as the
  lane is, so a full lane is something the reader sees rather than infers from a gap in the row
  below it. They are drawn in the part's own colour but washed out and outlined, never solid: an
  order waiting must not read as one running.

  **This is what makes drawing a queue affordable at all**, and it is the premise the rejection
  above did not have. A capacity bounds the band's height by a number the user typed, where a
  workcenter's row is bounded by nothing.

  **A lane is placed by the step it feeds, not by its stored position.** `SimLane.position` is a
  place on one study's spine, and the chart merges every study into one set of workcenter rows (§7.7),
  so a spine position cannot become a row index without the join to the flow §7.10 forbids. What the
  run does keep is which lane each step waited in, and `queueStart → processStart` is the stay
  itself. **A lane no step ever
  names is not drawn**: no order passed that point, so the run holds nothing that says where it sat,
  and an invented position would put a band between two workcenters it may never have joined.

  **What it is placed above is the step's *target*, not a machine** — the pool where the step named
  one, the workcenter otherwise. This sentence used to read "a lane fed by a pool sits above the first
  of that pool's machines, which is where the ordering has already put the busiest of them", and it
  was wrong twice over: the code took whichever member happened to pull an order out of the lane
  first, and even the intent was wrong, because a lane feeds a pool rather than a member of one. The
  band landed on an arbitrary machine, which is what made that machine look detached from its
  siblings. It now sits above the pool's members as a group, carrying the pool's name (§3.1).

  **A target carries a list of bands, not one.** This was a map keyed by workcenter, so a second lane
  feeding one workcenter silently overwrote the first — and two studies both stepping on one pool, each
  with a lane in front of it, is exactly how that arises (§7.7). One FIFO left the chart with nothing
  on screen saying it had, which is worse than drawing it in the wrong place: a band drawn wrongly is
  a misread, a band not drawn is a run the reader cannot ask about. Both defects came back from the
  same field report on 2026-08-15 and are one fix.

  **A capped lane is drawn at its capacity; an uncapped one at how full it actually got.** The empty
  slots of a capped lane are its headroom, and hiding them would make every capped lane look full. An
  uncapped lane has no rule to draw, only the observation §5.5 is careful to say is not one — so the
  depth is capped, and the band says when it is drawn shallower than the lane went. An order the
  guard caught still standing in a lane leaves no step at all, and is carried separately: dropping it
  would draw the lane emptiest at exactly the moment a jam is the finding.

  **Bands are therefore not a uniform height**, which is the one thing this cost elsewhere. Anything
  that had been dividing a row index back out of a rect's top now takes it from the layout, which
  knew it already.
- **Rows are in flow order** — the first workcenter of the routing on the first row — so an order is
  read diagonally down the chart the way it is read left to right along the map (§5.1). Built from
  steps, so a workcenter that never ran has no row.

  **The run stores no node positions**, because §7.10's rule is that a run joins to nothing and the
  flow it was made from may have been edited since. So the order is derived from the steps: §5.1
  makes a study's topology a linear spine, so one order visits its workcenters in exactly the routing's
  order, and the order it visited them in *is* the routing. Measured from `queueStart` — when the
  order arrived, not when it got served — or a workcenter that made everything wait would float up the
  list. A workcenter shared by two studies takes the **earliest** position it holds in either, since
  §7.7 gives it one row whichever line is being read.

  **`RunMetrics.workcenters` breaks the ties**, so workcenters at one position in the routing — a
  pool's three machines (§3.1) — still come out busiest-queue first and in the same order twice
  running.

  **A pool sorts as a group, and the group sorts where its busiest member would have.** Its members
  have to stay adjacent or the label they share would run down some of them and not the rest — and a
  machine can hold two routing positions, which is what would otherwise split one. So a group takes
  the earliest routing rank and the best Queue rank any member holds, and the members keep the Queue
  order underneath it.

  _The first attempt ordered groups by name_, which was simpler and threw away the Queue ranking for
  every workcenter **not** in a pool: an ungrouped workcenter is its own group, so ranking groups
  alphabetically ranked those workcenters alphabetically. Ranking by the best member's Queue position
  instead makes the sort identical to the old two-clause one wherever no pool is involved, which is
  the property worth having — a run with no pools in it must draw exactly as it did before.

  **The pool travels on the rows it names, rather than on a heading above them.** A `GanttPoolGroup`
  band carried no bars, answered no hover and took no band fill, and that is exactly how it read: an
  empty lane between the axis and the first thing with bars. *"It looks like there is a pool lane,
  then a fifo, then the cladding."* A band that belongs to nothing looks like a band with nothing in it,
  so it is gone and every member and every lane feeding the pool is labelled `Cladding pool · CLD-05`
  instead. The band union is a workcenter or a lane, which is what this section said it was before the
  heading was added.

  **The label column is measured, not fixed**, and the pool is what gets cut when it must be. The two
  halves are separate `Text`s in a `Row`: the name is inflexible and is laid out first at the size it
  needs, the prefix flexes into what is left. A pool name is free text — the real plant's is
  `Cladding pool - Cell 2B/C` — and against a fixed 168 px with one trailing ellipsis it consumed the
  column and dropped the machine name, so five rows of a pool read identically and the one word
  telling them apart was the one that had been cut. `ganttLabelWidth` measures the widest label the
  chart actually has and clamps it between 168 and 260 px: below that a short-named plant keeps the
  column it always had, above it a pathological name cannot eat the chart. **Measured once per chart,
  not per build** — `build` runs on every hover, and the width cannot change with the pointer.

  _The prefix is dimmed and a size smaller, and keeps its row's own slant_ — italic over a lane,
  upright over a workcenter — because it repeats down every member of the pool while the machine is what
  the reader is looking for, and because the row has to read as one label rather than two fragments
  that happen to be adjacent. That is the same distinction the column already drew between a lane and
  a workcenter, applied one level in.

  _This reversed the first decision, which was that rows follow the Queue ranking outright so the
  bottleneck is the first row read._ It survived until the chart was driven against a real plant,
  where it turned out that a Gantt is read as a flow and a ranked chart makes an order's path
  zig-zag. The bottleneck is still ranked, in the Queue table, which is where a ranking belongs.

#### Geometry, in `gantt_chart_builder.dart` and `gantt_layout.dart`

Pure, widget-free and under `application/`, in **two functions rather than one**: `buildGanttChart`
resolves rows and bars in `DateTime` terms — the join, once per run — and `layoutGantt` turns that
into rects and a content size, once per zoom. Geometry is then testable without constructing a whole
run and the join without a pixel. This is §5.2's precedent, which moved arrow geometry into
`layoutFlow` for the same reason; the Gantt has strictly more geometry than the arrows did.

It takes a result and its metrics rather than a `StoredRun`, which keeps the file out of the data
layer and its tests out of a database.

- **X-only zoom, fitted once per run.** A map has no intrinsic scale and refits itself on every
  viewport change (§12.2); a time axis does have one, so a wider pane keeps its pixels per second
  and simply shows more days. No refit rule and nothing to track about whether the reader has
  zoomed.
- **Zoom bounds are absolute, ×2 a press.** The floor is the whole run across the pane — there is
  nothing past it, so zoom-out disables there — and the ceiling is **one hour across the pane**,
  stated in time so it means the same on a two-week run and a two-year one. A relative
  `clamp(0.2, 3.0)`, which is what the canvas used until #140, was tried against the real run and
  fails on the arithmetic: 6.3e7 seconds in a 900 px pane is 1.4e-5 px/s, so even at 3× a one-hour
  step is 0.15 px and no zoom reaches a state where a bar is real. ×1.25 a press would take thirty
  presses to cross that range; ×2 takes ten.
- **One axis row, with labels that stand alone.** The finest unit whose ticks land ≥ 90 px apart,
  from hour / day / week / month / quarter / year, **aligned to the calendar** — month starts,
  Mondays, the top of the hour, never "every 30 days from wherever this run began" — so a date sits
  under the same label at every zoom. The function returns instants and a granularity and never sees
  a `BuildContext`: dates follow the user's setting and clock readings are 24-hour, which is
  §12.4's split.
- **Only the visible ticks are built**, which is why they are not part of the layout. At the ceiling
  a two-year run is sixteen million pixels wide and carries seventeen thousand hourly ticks, and
  §16.9 measured local `DateTime` construction on Windows at ~13 µs — building them all would cost a
  fifth of a second on a zoom press to throw away all but the ten on screen. A scroll listener asks
  for the range it can see.
- **Bars get a 2 px floor**, so a step of a few hours is never invisible at whole-run scale: drawn
  true it would be a fraction of a pixel, and a row would read as idle during hours it was running.
  The floor lives in `layoutGantt` rather than in the painter, so **the rects the hover picks against
  are the rects that were drawn** — which is the whole argument for the file. `layoutGantt` counts
  the floored bars, so the view's "indicative at this zoom" note appears and goes away on a number
  out of the pure function rather than on a permanent disclaimer, which would be a lie at the
  ceiling where every bar is drawn true.
- **Changeover is a leading-edge stroke above a 6 px bar, not a hatched prefix.** A prefix has a
  width, and `simulation_run_steps` stores only the bool — the setup is folded into the occupancy
  and never recorded — so a reader measuring that prefix against the axis would be measuring an
  invention, and on a 2 px bar it would be the whole bar. A line cannot imply a duration. Below the
  threshold the mark is omitted rather than faked; the hover card says it at every scale. A colour
  change between adjacent bars is **not** the same fact: §7.6 decides changeover by the batching
  rule, so the two can disagree in both directions.
- **Hit-testing takes the whole row band, and is exact horizontally.** A bar at the floor is two
  pixels wide and a reader aiming at it is aiming at its row; asking them to hit 18 px of height as
  well would make the thinnest bars — the ones most in need of a hover card — the hardest to ask
  about. Horizontally it is exact because bars tile: a tolerance either side would make two adjacent
  bars both answer for the boundary between them.

_Rejected: golden-image tests for the painter._ They would catch the class of defect §12.6 and §5.2
say only rendering finds — at the cost of the first golden infrastructure in the repo, and goldens
that churn on any font, theme or locale change across three languages and two brightnesses. §15's
golden scenarios are committed *numbers*. So: exhaustive pure tests on the join, the layout, tick
selection, the floored count and the hit test; widget tests for the view; then it is driven by hand.

#### The view, in `gantt_view.dart`

Its own view rather than a section of the results (§12.1), and **nothing in it decides a position**,
nor in the `gantt_*.dart` widgets and painter beside it: it reads the layout, paints it, and hands the
pointer straight back to `barAt`.

- **A real scroll view, not drag-to-pan.** §12.6's rule is that a wide thing must scroll *and say
  so*, and a bare drag re-creates the complaint that rule exists to answer — nothing on screen would
  say how much run is off either edge. So the chart is a `CustomPaint` inside `HorizontalScroll`,
  which gains an optional controller for it: the window start **is** the scroll offset, so there is
  one answer to where the reader is, and zooming about the pane's centre is a matter of moving it.
  Labels are frozen outside the scroll view; the axis is inside it, so it pans with the bars.
- **The pane is repainted on scroll, and that is deliberate.** The axis and the bar culling both
  need to know which slice of the content is on screen. Rebuilding on the offset is what makes "only
  the visible ticks are built" true at run time rather than merely possible, and it is what lets the
  painter skip the bars outside the pane — at §14 scale a run carries 20 000 of them and at most a
  screenful can be seen. The layout itself is cached per zoom, so scrolling never re-measures a bar.
- **Zooming holds one point of the pane still**, so the instant under it is still under it
  afterwards; anything else lands a zoom into a sixteen-million-pixel run somewhere the reader was
  not looking. The **buttons hold the centre**, because a press says nothing about where the
  reader's attention is; **ctrl-scroll holds the pointer**, because it says exactly that. Zoom-out
  is dead at the floor and zoom-in at the ceiling, both read off `ganttScaleBounds`.
- **Ctrl-scroll zooms; a plain wheel is untouched.** §12.6's rule against hijacking the wheel stands
  — the chart sits inside a vertical scroll, and a pointer parked over a tall one would strand the
  page below it. Ctrl-scroll is a different gesture, claimed by nothing else in the app and the one
  every other timeline a planner uses is zoomed with. A notch steps ×1.25 where a button steps ×2: a
  press is expensive and has to cross four orders of magnitude in ten of them, while a notch is
  cheap and gets spun several at a time.

  The listener has to sit **inside** the two scroll views, not around them. `PointerSignalResolver`
  gives the event to whoever registers first and registration runs innermost-outwards, so an
  ancestor would lose to the `Scrollable` beneath it and the chart would pan while it zoomed.
  Registering is also what stops both scroll views acting on the same notch — exactly one handler
  wins.
- **The content carries a gutter below the last row** for the horizontal scrollbar. The bar pins to
  the bottom of a scroll view exactly as tall as its content, so without it the bar lies across the
  last row's bars: reaching for the scrollbar means reaching through them, and hovering that row
  means reaching through the scrollbar. Found by dragging it. `barAt` returns nothing in the gutter,
  so the two never both answer.
- **The hover card is one widget, not one per bar.** That is the whole objection to a `Tooltip`
  here: it carries a fixed message, so naming the bar under the cursor that way would mean 231
  widgets on the real run and 20 000 at §14 scale. One card, positioned at whichever bar is under
  the pointer, and `IgnorePointer` so it cannot take the hover away from what it is describing. It
  is **anchored to the bar rather than followed to the cursor** — it then moves only when the answer
  changes, and it is easier to read for standing still. It names the order, the part, the workcenter,
  the span, the committed duration, the wait before starting, and the changeover at every scale
  including the zooms where the mark on the bar is omitted for want of room.

  **It states the work beside the committed span, because the span cannot be read back into it**
  (§6.2.1, v21). The committed duration is elapsed, so it holds the closed time the bar crossed — a
  workcenter given a bigger share of its group's work and one that merely ran over a weekend draw the
  same width. That made a rebalance visible on the map and invisible in the run of it, which is the
  one place a planner goes to find out what a change actually did. The work is the figure the balance
  moves; the card carries both, and the difference between them is the plant's own closed time.

  **A run made before v21 omits the line rather than showing a zero.** A step whose part does not
  route through its workcenter records zero work on purpose (§6.2.1), so a blank standing in for one
  would read as a routing the part does not have — §7.10's own rule that a blank means *this run did
  not record that*, arriving where the two readings are furthest apart.

  **And under the work, the takt that set it** (§7.9, v22). Two bars of one part are different widths
  because their orders opened under different takts and the balance split the group's work
  differently for each — so the card carries the cause directly beneath the effect, which is where
  the question is asked: the reader is looking at *that bar*, wondering why it is not the one above.
  Read off the plan by order id, like the project and the description, because it belongs to the
  order rather than to what it is standing in. Omitted rather than dashed on a pre-v22 run, which
  held one takt throughout and says which on its header.

  It also names **the study, on a run that has more than one**. A part number identifies a part only
  inside its study (§16.15) and an order number is a position in *one* study's sequence, so on a
  two-study run `Order 1 · PN1` names two different orders and the study is what tells them apart —
  §8.1.2's rule for the Parts table's Study column, applied to the card for the same reason.

  And it names **the customer project and the part description** (§7.5). Both come off the Production
  Plan (§8.5) rather than through `buildGanttChart`: neither is ever drawn on a bar — a bar has room
  for a part number and an order number and no more — so routing them through the layout would put
  two label fields into a file whose subject is geometry, and `ProductionPlanRow` in front of an
  `application/` library that is careful to have no data layer in it. The view reads them off the
  slice's plan, keyed by order, which is how the plan is keyed and which answers both: the project
  belongs to the order (§16.15), and the description arrives on the same row.

  **Absent is not blank.** `customer_project` arrived in v12 and `part_description` in v13, so an
  older run has no answer — and 11 % of live orders genuinely have no project. The line is omitted in
  both cases rather than labelled with an empty value, which would read as a project called nothing.
  A stay in a lane is asked the same two questions as a bar, because they belong to the order rather
  than to what it is standing in front of.
- **A card, not a painted box**, which is a departure from how the bars are drawn and earns it: the
  text is then localized, themed and findable by a widget test, at no cost to the argument above.
- **Tapping a bar follows its order** (§7.5). Every other bar and every other stay fades back, and
  the order's own gain the stroke the hover already uses — so one order's path down the plant reads
  at a glance instead of being swept for. An order is on the chart many times over, which is the
  whole point: one bar per workcenter it visited, one stay per lane it waited in.

  **What is remembered is an order id, not a hit and not an order number.** Not a hit, because the
  bar that was clicked is one of many and the others are the answer. Not a number, because that is a
  position in *one* study's sequence — on a two-study run it names two different orders and would
  light both.

  **A dimmed bar loses its label and its changeover mark as well as its fill.** They are the detail a
  reader reads a bar for, and at full strength over a washed-out fill they would be the loudest thing
  on a chart whose subject is elsewhere. The fill keeps the part's hue, so the plant stays legible as
  shape and colour while one order is legible as text. A stay is already drawn at 0.30 rather than
  solid, so it fades to a smaller number and drops its 1 px edge — otherwise every dimmed stay would
  still be outlined.

  **Tapping the order again clears it, and so does tapping no bar.** Both are wanted: a reader who has
  found what they came for reaches for the bar in front of them, and one who has lost the thread
  reaches for the space around it. A zoom or a lane toggle **keeps** the selection, because the order
  is still on the chart; a different run or a narrowed filter clears it, because it may not be.

  The gesture sits **inside both scroll views**, beside the ctrl-scroll and for the same reason: the
  position it reports is then in the content coordinates `barAt` answers in, with no offset to
  subtract back out.
- **What a gap means is on screen.** A gap is a workcenter not running — closed and starved alike — and
  this chart cannot tell the two apart, because splitting a bar at closed time would need calendars
  a stored run does not have. The line above the chart says so and names the Queue table as where
  "how much of that gap was open at all" is answered.

#### Colour by part

The app's first categorical palette, in `common/part_palette.dart`: eight fixed colours, assigned by
a part's position in the run's sorted part list, so one run always colours the same way and adding a
part to the plant never recolours a run that has not changed. Past eight it wraps.

- **One set, the same in both themes.** `app.dart` sets no `themeMode`, so the app follows the
  system and both surfaces are real. A screenshot taken in light mode therefore names the colours a
  reader sees in dark, which two tuned sets would have given up.
- **All eight sit at one luminance (≈0.165), and that is the whole constraint.** A hue clears 3:1
  against a near-white surface *and* a near-black one only inside a band of roughly 0.13 to 0.28
  relative luminance. These were solved to the middle of it: every fill clears at least 3.5:1
  against all four surfaces they sit on — page and card, in each brightness — and white clears
  4.5:1 on all eight, which is why every `onFill` is white.
- **So they are separated by hue, not by lightness**, at ≥ 35° around the wheel, and none of them is
  a low-chroma colour. This is not a preference. At one luminance the only axes left are hue and
  chroma, and the first draft's brown and olive were desaturated oranges that collapsed onto
  vermillion and gold.
- **The palette is a tested artefact, not a list of hexes.** `part_palette_test` asserts the contrast
  against all four surfaces, the label contrast, the hue spacing and the saturation floor. Writing a
  hex down says nothing about any of them, and the field is where the failure would otherwise show
  up. The first draft's collapse was caught by the test rather than by looking.

**The Parts table is the legend, and the chart carries a strip.** A swatch in the table's Part
Number cell, taken from the row's own position — which *is* the part's position in the sorted list —
so the swatch and the bar cannot come from two different lookups. It is defined there, beside that
part's orders, on-time and lead-time figures, so the reader learns the mapping while reading the
numbers. The strip under the chart is the same list in the same order, because the Gantt is its own
view (§12.1) and the table is not on it; it names the study beside the part number when the run
carries more than one, which is §8.1.2's rule for the table's Study column.

_Rejected: rotating hue off the seed colour._ Never runs out and always in the app's family — but
adjacent hues stop being distinguishable past six or seven parts, and adding a part recolours a run
that has not changed.

_Rejected: colour by study._ Fewer colours to pick, and it shows contention at a shared workcenter.
Within one study — the common case — every bar is the same colour.

_Rejected: colour by part number rather than by part._ `DemandParts` is unique on
`{studyId, partNumber}` (§16.15), so two lines' `PN2` are two parts; merging them would give one
colour to two routings. §8.1.2 is the other half of this decision.

### 8.7 Lead Time Efficiency, and the warm-up it has to survive

```
LTE = theoretical ÷ actual,  as a percentage
```

**Above 100 % is good.** The order crossed the flow faster than the standard, because it queued less
than the flow expects. Below 100 % is worse: more queueing than the standard allows for. That
direction is the whole reason a planner reads it, and it is the direction the field states it in.

**It shipped inverted.** The code computed `actual ÷ theoretical` and rendered it as `0.73×`, so a
flow running *well* displayed a *low* number and there was no unit on screen to give the reading
away. It survived because §7.9.1, §8 and §8.5 all described the reciprocal and all agreed with each
other (§7.9). Displayed as a percentage now, so the direction is legible without a tooltip.

**Both figures must come from the same orders.** Actual was averaged over the delivered orders and
theoretical over the ones that could be walked, and an order that delivered but could not be walked
— a step bound to a workcenter since removed from the model — landed in one average and not the
other. A ratio of two means over two different populations is not a ratio of anything. Only orders
carrying both figures count toward either.

#### The warm-up

**The plant starts empty, so the first orders cannot be compared with the later ones.** Theoretical
charges every order for standing behind the stock that is on the floor today; the run starts with
empty queues and never charges that stock at all (§5.5). The head of the sequence therefore meets a
plant nothing has queued in yet and scores far above 100 %, and the queues only build up as the run
fills.

The damage is not that early orders score well — they genuinely ran fast. It is that **the headline
average then depends on how many orders are in the run**: a ten-order run is mostly warm-up, a
five-hundred-order one barely notices it, and the same plant scores differently in each. A figure
that moves with the length of the run cannot be compared between runs, which is what a headline
metric is for.

**So the headline excludes the warm-up, and the plan shows every order.**

- **Warm-up is every order released before its own study's first delivery.** Until one order has
  crossed the whole flow, no downstream workcenter has seen contention at all, so those orders are not
  measuring the same plant the rest are. Defined off the run's own numbers rather than as a fixed
  count, so it scales with the flow instead of needing a tuning knob.

  **Per study, not per run**, for the same reason §7.8 gives each study its own cold start: a study
  is a line with its own flow, and a line that begins three months later fills its own pipeline
  then, not when the earliest line filled its.

- **A run that never fills its pipeline reports no efficiency at all.** If every order released
  before the first delivery — a handful of orders, or a sequence released faster than the flow can
  clear — nothing settled and the figure is a dash. That is the rule working rather than a gap: a
  number computed over warm-up orders and labelled the same as one computed over settled ones is
  exactly the incomparability this exists to remove. Real runs fill within the first lead time and
  are unaffected; the per-order column carries every row either way.
- **It is a heuristic and it under-corrects**, which is worth stating plainly: queues keep growing
  after the pipeline fills, so the orders just past the cut still score a little high. It is the
  cheapest rule that removes the run-length dependence, and the per-order column is what makes the
  residual visible instead of hidden.
- **Only LTE excludes them.** Average lead time, float and OTD count every order, warm-up included.
  Those are facts about orders a planner promised to someone; LTE is a ratio against a standard, and
  only the ratio is distorted by comparing against a standard the early orders were never measured
  against.
- **The per-order column carries no exclusion** (§8.5.1). A planner should be able to see the ramp
  and judge it, and a column that silently blanked its first rows would be the same hiding in a
  different place.

_Rejected: seeding the queues with their stock at run start._ The faithful answer — the stock really
is on the floor on day one, and a run that modelled it would need no warm-up rule because it would
charge what the standard charges. It is a different simulation, not a correction to this one: it
reverses §5.5, and it needs answers this model does not have (is that stock processed, does it
consume capacity, whose orders are they, what is their sequence). Worth doing on its own terms one
day; not worth folding into a calculation fix.

_Rejected: comparing actual against a stock-free theoretical instead._ It removes the warm-up
distortion completely, because an empty plant *is* the queue-free case, and it costs the meaning the
field asked for: above 100 % would no longer read as "less queue than the flow expects" — there
would be no expectation to beat.

---

## 9. Data entry

One editable grid per table with keyboard navigation and multi-cell TSV paste from Excel. File
upload accepts `.xlsx`/`.csv` and opens a **mapping step** (their columns → our fields; workcenter
columns matched by name, unmatched listed) then a **validation preview**: bad dates, unknown part
numbers, negative times, need date before material date — row by row, accept or cancel. Nothing is
written until accepted.

Process times are stored **keyed by the step's target**, so adding a step to the flow adds an empty
column and removing one hides the values without destroying them.

### 9.1 The grid, as built

- **Every column is text.** A dropdown for the part or a date picker for the need date would read
  better in isolation and would make that column unpasteable — and pasting a block out of the
  planner's spreadsheet is how this data actually arrives. What a cell means is decided by the
  parser behind it: `parseDurationInput` accepts `30:00:00`, `1.5h`, `90min`, `2d` and a bare
  number in hours; `parseDateInput` accepts ISO in every locale and the locale's own form second.
- **A typed cell and a paste are the same operation** — a 1×1 block and a rectangle. There is one
  commit path, so a rule proved for one holds for the other.
- **The grid is no longer only the demand tables.** The takt schedule and each workcenter's schedule
  are entered the same way since field feedback that re-tuning a takt cost a round trip through a
  dialog. `DataGrid` already had everything that needs — keyboard navigation, per-keystroke
  validation, frozen columns and the Excel paste — so the cost was a parser per column, and the
  paste is worth more than the inline editing was.
- **What a block means lives in a pure function, not in the widget.** `demand_paste.dart` for the
  demand tables and `schedule_paste.dart` for the two schedules: each returns a list of writes, so
  which rows append, what an unreadable cell means and how a block merges over what is already there
  are unit tests rather than widget ones. §1.6's precedent — what an edit *is* should be assertable
  without pumping a frame — and it earned its place immediately, since neither schedule tab had a
  widget test at all.
- **An unreadable cell changes nothing around it.** The grid is already showing the user why it is
  refused, and rewriting the rest of the row around it would write a value nobody typed — §11's one
  intolerable failure, arriving from the editing side rather than the import side.
- **A new row is complete from the moment it is touched.** Typing into the blank row at the bottom
  creates a real period carrying the suggestions the dialog used to offer: the day after the last
  one ends, running to the end of that year, and — for a workcenter — one operator per shift, fully
  available, with no rework. The alternative was a half-built period held in widget state until it
  had every value, which puts a row on screen that does not exist and cannot be deleted. Appending
  several rows staggers them rather than stacking every one on the same suggested start.
- **Forgiving in, canonical out** (`cell_parsers.dart`). A unit cell takes `days`, `d`, `días`,
  `dias`, `horas`, `min` or `s` and redisplays in the UI's own language; availability takes `74%`,
  `74` or `0.74` and redisplays as `74 %`; a comma is a decimal point, because two of the three
  languages shipped write it that way. **The unit parser is deliberately language-independent**: a
  planner pasting an English spreadsheet into a Portuguese UI is the case paste exists for.
  Forgiving is still not guessing (§9.2) — `weeks` is refused rather than assumed, because this app
  has no such concept and inventing one silently is how a figure ends up wrong by a factor of seven.
- **The reading of a block is a pure function** (`planPartsWrite`, `planSequenceWrite`) that returns
  what the block *asks for*; the repository resolves part numbers to ids and writes it in one
  transaction. Which rows append, which renames are refused, what an emptied cell means: all unit
  tests, none of them widget tests.
- **A blank cell is not a zero.** A part that skips a step has no row in `part_process_times` at
  all, and clearing a cell deletes the row rather than storing `0`. This is §11's rule in the one
  place a user can most easily trip it.
- **Batch Number is a label, and the only column that can never be wrong.** It is the planner's own
  identifier for a batch of a part — free text, no uniqueness, blank allowed, and nothing downstream
  matches on it. It sits between Project and Batch Size, the order §8.5's production plan reads in,
  which moved the three columns after it along by one: a paste block anchored by habit at the old
  Batch column now lands on Batch Number. `demandBatchSize` was relabelled from `Batch` to `Batch
  size` at the same time, because two adjacent columns both reading "Batch" is the ambiguity in
  miniature.
- **The last row of each grid is blank and appends.** Typing a part number into it adds a part;
  pasting a block onto it adds as many parts as the block has rows. A row with no part number, or
  an order row with no part and no need date, is skipped — never defaulted.
- **Keyed by the step's target, and a pool is a target.** Pool members are interchangeable (§3.1),
  so a part has one process time at `CNC Lathes`, not one per lathe. Two steps targeting the same
  workcenter are two columns over one stored value, and a total counts it twice — which is correct,
  since the part passes twice.
- **A demand part belongs to a study, not to a project.** Its process times are keyed by that
  flow's own step targets, and §10.2 leaves demand out of a template by default. Duplicating a
  study deep-copies its demand, so a scenario can be re-sequenced against the same orders (§6.3).

### 9.3 What identifies a part

A part number identifies **one part** inside a study. The unique key is `(study, part number)`, and
the customer's project — their programme or contract — is a label on the **order**, because what a
project describes is what a batch is *for*, not what the part is.

- **Everything that matches a part matches on the number alone.** The paste planner, the import's
  part lookup and the sequence grid's validation all fold through `partKeyOf`, which is the one
  place that spelling lives.
- **The Project column lives only on the sequence**, beside Batch Number, and is a label like it:
  nullable, unkeyed, blank allowed, and nothing downstream matches on it. Two orders of one part may
  name different projects, which is the case the old model could not represent at all.
- **It is not the FlowMap project the study sits in**, and never was — §3's project is a plant plus
  a shift pattern.
- The Parts grid is therefore `Part Number | Description | one column per step | Total`.

_Rejected, and reversed in v14: project **and** number together identifying a part._ The argument
was that a part number is the id of a part and different clients' projects legitimately order the
same one, so `PN2 on Project C` and `PN2 on Project D` were two parts with their own process times and
their own places in the sequence. The field disagreed. A part number means one part: the process
times are a property of the part, not of who ordered it, and making the project part of the identity
forced a planner to type `PN2` twice — and to maintain two sets of times — to say that one part goes
to two programmes. It also put a Project column on the Parts grid that was empty in every real
database, because nobody was using it the way the model assumed.

The reversal is not free, and §16.15 records what it cost: a database that *did* carry twins has to
keep both, since each has its own times and merging them would silently give every order of one the
other's numbers.

### 9.2 The import, as built

Pick, map and preview live in one dialog, because they are one decision: a mapping is only
judgeable against what it produces, and a preview with no way back to the mapping is a dead end.

- **An unmapped column is left alone, never cleared.** That is the one way an import differs from a
  paste: a paste's blank cell is a deliberate erasure, and a file that does not carry a column has
  said nothing about it. A mapped column is present in the row; an unmapped one is absent.
- **Nothing is guessed by position.** Headings are matched case- and punctuation-insensitively,
  against the destination's own name first and then a short synonym list (`WO`, `SKU`, `Qty`,
  `Due date`). A workcenter column is found by the step's own title. A column that cannot be placed
  is listed for the user; a file whose columns happen to be in our order is not evidence that they
  mean what we think.
- **A required column with nothing mapped disables Import entirely.** Every other problem is
  reported row by row, worst first, by the **line number in the user's own file** — a preview whose
  problems are on page four is a preview nobody reads.
- **An ambiguous heading is not evidence either.** `Batch` and `Lot` on their own name a column of
  quantities exactly as often as a column of lot identifiers, and now that both destinations exist,
  guessing wrong writes someone's batch number into Batch Size — silently, in every row. Neither
  claims them: Batch Size answers to `batch size`, `lot size`, `qty`, `quantity`, `size`, and Batch
  Number to `batch number`, `batch no`, `batch id`, `lot number`, `lot no`, `lot id`. A bare one
  lands in the unmatched list for the user to place, which is this section's rule about position
  applied to names.
- **Blocking versus warning follows §11.** An unknown part number, an unreadable date or time, a
  duplicated part, a batch size of zero: skipped. A need date before its material date: imported and
  flagged, because it is real data that is simply late.
- **Every imported order appends.** An import is a batch of new orders, not an edit of the sequence;
  replacing it implicitly would destroy work nobody asked to lose.
- **The reader normalises before anything else sees the file.** A spreadsheet date arrives as ISO
  (a spreadsheet date has no locale of its own, and guessing one is how `03/08` becomes the wrong
  day); a duration cell arrives as `HH:MM:SS`; a CSV's delimiter is sniffed from the header line,
  because a European Excel writes `;`; a UTF-8 BOM is stripped and cp1252 is decoded rather than
  thrown on, since a `Gehäuse` that raises an exception is a row nobody can fix.
- **A workbook is read as the program that wrote it shows it** (#63, `xlsx_reader.dart`). Excel,
  LibreOffice and Google Sheets write the same sheet in different ways, so this covers shared, inline
  and rich text, the 1904 date system, a cell that does not say where it is, and a sheet pointed at by
  any path inside the file, `./` and `../` included. A formula gives the value it last came to; one
  that was never calculated gives its text, which the preview flags where it wants a number or a
  date, since a blank would pass for a skipped step. `[h]:mm:ss` gives hours past 24, so a process
  time of `55:00:00` arrives as one and not as a day in 1900. An error value arrives as its text
  (`#N/A`).
- **A file that cannot be read says which way**: the wrong type, not a workbook (an old `.xls` and a
  password look the same from here), damaged, or too large. The limits are 100 MB unpacked, checked
  before unpacking, and five million cells: past those a small file could take all the memory.
- **It is read on a background isolate** (#74), with the window covered as an export covers it (§13).
  Compiled ahead of time as a release build is (§2), two thousand rows of fifteen columns held the
  app for 152 ms and now hold it for 2, and twenty thousand for 1.4 s and now 11 ms.

---

## 10. Studies, templates, scenarios

### 10.1 Cardinality

A study is scoped to exactly one (cell, line) pair; a project may hold **several per line as
scenarios** ("current state", "with 3rd shift on CLD-01"). Each carries an include-in-simulation
flag; the project enforces at most one flagged per line before a run. This is what makes
duplication meaningful and gives run comparison something to compare.

### 10.2 Templates

A template stores the flow structure (step order, inventory nodes and modes, changeover values,
decorative layer, release/kanban settings), with each step recording the source workcenter's
**name and type** rather than its id. Applying it opens a **binding step**: exact name matches
auto-bind, the rest are picked from the target plant filtered by type; unbound steps block
simulation. Demand is excluded by default, with an "include demand parts & sequence" checkbox at
save time.

Duplication *within* a project is a deep copy with ids intact — no binding needed.

---

## 11. Readiness and validation

Every study shows a **live readiness panel** splitting issues into:

- **Blocking errors** — a step with no bound workcenter; a date in the demand horizon not covered
  by a workcenter schedule period; a study with no takt to open its first order at (§7.2);
  overlapping schedule periods; a part with no process time at a step it must visit; a demand row
  referencing an unknown part.
- **Warnings** — occupation > 100 %, need date before material delivery date, unusually large
  changeover, a chosen pacemaker that is no longer in the flow (§7.2).

Simulate is disabled while any error stands; each error deep-links to the offending field.

**Gaps are never silently defaulted.** A zero that should have been a number is the one bug this
app cannot afford.

### 11.1 The tail past the last schedule period

A gap *inside* the demand horizon (first to last need date) is a blocking error — a real data hole.
Time *after* the last defined workcenter schedule period carries forward, flagged as a run warning:
*"12 orders finished after 31/12/2026 using the last defined schedule."*

**The takt is the exception, and since §7.9 it does not carry forward at all.** A line with no takt
period covering an instant has no cadence there, so it opens nothing: the study waits for the next
period and stops for good where there is none. Carrying the last takt forward would be a guess about
what the planner meant, which §9.2 forbids, and it would make the takt table the one schedule in this
app that outlives its own last row. **Readiness follows the same rule** (§7.2): a study that would
start past its line's last takt period is a blocking error, not a run with nothing in it, and one that
would start in a gap waits for the next period as the engine does.

**That failure has its own record on the run**, because this warning cannot carry it:
`simulation_run_studies.cadence_ended_at` (v22), stated in the header by study, with the date and how
many orders never opened. The warning below compares the run's **end** against the horizon — and a
run that stops releasing early may well end *before* the horizon with this silent, while a third of
its sequence never opened.

Without this, an overloaded plant becomes unsimulatable exactly when the simulation is most
informative — and the user cannot know how far to extend their periods until they have run it.

**The horizon is the earliest of each schedule's own last date, not the latest.** Past the first one
to run out, at least one schedule is being carried forward, and a figure is only as defined as the
least-defined thing that produced it. Taking the maximum would report a run as covered to whichever
workcenter happened to have the longest schedule.

**It is stored on the run** (`simulation_runs.schedule_horizon`, §16.17), because how far the
periods reach is a fact about the plant and §7.10 forbids a stored run joining back to one — so a
run that could not say this would drop its own caveat the moment the reader reopened it, which is
exactly when they are most likely to quote the figures. **The date and not the count**: how many
orders finished past it is derivable from the stored orders, and keeping both would let the two
describe different sets.

**The engine carries it without reading it.** Past the horizon a schedule is simply carried forward,
which is what `PeriodSchedule` already does; the run's job is to say that happened, not to behave
differently. Null on any run made before v16 and on a plant with no periods, which reads as no
warning rather than as everything being past it.

---

## 12. UI

### 12.1 Shell

**One sidebar on every screen, and one header row over a project** (#116). Everything there is to go
to is in the sidebar, 224 px wide until its edge is dragged (below), top to bottom:

- the mark, the name and the control that collapses the sidebar;
- the open project's name, which is a menu: *Project settings*, *Calendar exceptions*, *Save a copy…*,
  *Close project*;
- **Studies**, with *New study* beside the heading. A study's row carries a mark when a run takes it,
  its line as a tooltip, and a menu with *Duplicate*, *Save as template* and *Delete*;
- **Results**, with the last run's on-time delivery beside it, and **Compare**;
- at the foot *All projects*, *Study templates*, *Resources*, *Settings*, then the save state and the
  scale.

With no project open the middle three are absent and *Resources* is disabled, because the plant is the
document (#37).

The header is 56 px: the path (project, then study or *Results*), the tabs of the place, the period
where it governs what is on screen, and **Simulate, the one filled button**. A study's tabs are
**Flow · Capacity · Demand · Summary · Study settings**, a run's **Overview · Production plan · Gantt ·
Occupation · Delivery float**. When the three do not fit in one row the tabs take a second one; the
path and Simulate never move. **The Flow view's own row gives way too**: it has the figures with the
takt caption, then *Showing*, the batch, *Add step* and *Export PDF* (§12.2), and takes a second line, and
a third, when the sidebar has left it too little, which is a small window at 150 % or beside a sidebar made
wide, and sooner in Spanish or Portuguese. Resources uses a hierarchical tree (Plant → Cells → Lines → Workcenters,
plus Pools and Shift Patterns). All routes deep-linkable via go_router.

**Why it replaced the rail, the studies pane, the switch and the strip of tabs.** They were four
pieces of navigation around one screen: a rail of places, then an app bar with the project's name,
then a `Study | Simulation | Compare` switch, then a strip of tabs, with a pane of studies beside the
last two. Each was argued for on its own below, and together they put two columns to the left of a
map and three rows above it, so the reader chose *which kind of place* before choosing the place. Now
a click in the sidebar is a place, and the header says what there is to see of it. At 1440 x 900 the
map starts 57 px below the top of the window. **No location changed**: `router_walk_test.dart` opens
every one and names its screen.

- **Results opens the whole run**, because the figure beside it counts the whole run. The switch used
  to arrive filtered to the study being left; the notice of a finished run still does, and the
  filters are one click from either.
- **Coming back from Resources, Settings or another place at the foot returns to the view that was
  left**, Demand if it was Demand. Choosing a study from inside the project opens it on Flow, as
  below.
- **About is a page of Settings, and the scale stays at the sidebar's foot.** About is opened once a
  drop, to say which build is running, and its location is still `/about`. The scale is a property of
  the window and has to be reachable from the screen it made too small.
- **Calendar exceptions is a section of Project settings**, scrolled into view. It is not a location of
  its own, so there is nothing new in the URL.
- **An icon alone always says what it is**, in a tooltip and to a screen reader. `shell_test.dart`
  asks every control in the sidebar and the header.

_Rejected: the rail kept, and the studies in a menu._ The studies are what a planner moves between all
day, and a menu makes each move two clicks.

The rest of this section is the record of how the pieces came to be. Where it says *rail*, *studies
pane*, *app bar* or *mode*, this shell has taken their place, and what each argued for still holds
unless a note says otherwise.

**That last sentence was not true until v2.0's phase 3, and this is the record of it** (#7). The
study's tabs were a `TabController` and the run's views a `setState` segmented button, so **six
screens had no URL at all** while this section claimed every route was deep-linkable and
`STRUCTURE.md` said *"no screen reachable only by tapping through"*. Ten locations replace those two
in-memory indices:

```
/projects/:p/studies/:s/{flow,settings,capacity,demand,summary}
/projects/:p/simulation/{overview,plan,gantt,occupation,float}
```

**A slug, never an index.** An index in a URL breaks the moment a tab is inserted, and a stored
window position outlives any such edit — the app reopens where it was left. An unknown slug falls
back to the first tab rather than throwing, for the same reason: reopening where you were is worth
more than being strict about how you got there. `workspace_tabs.dart` holds both enums and
`workspace_tabs_test.dart` holds the round-trip.

**A bare `/studies/:s` and a bare `/simulation` redirect to their first tab** rather than rendering
a sixth thing — and the simulation redirect carries `?study=` across, or arriving from a study would
drop the filter on the way in.

**Both redirects are guarded on the bare path, and the guard is load-bearing.** A route-level
redirect in `go_router` fires for the route's own **sub-routes** as well as for the route itself, so
an unguarded one here caught `/studies/:s/settings` on its way past and sent it back to `/flow` —
every tab in the app changed the URL and snapped back within the frame. `state.uri.path != bare`
returns null, which lets a child match through untouched.

*The way it went unnoticed is worth recording too.* §15's breadcrumbs log
`routeInformationProvider.value`, which is the location **asked for** rather than the one resolved —
so the drive's route trace showed five results tabs being reached while one was ever shown. **A log
of intentions is not a log of outcomes.** `router_redirect_test.dart` asserts the rendered body
rather than the location, because the location was the one thing that looked right. Every link written before phase 3 still works, which is why the
sidebar's study link is left pointing at the bare location: it lands on Flow, which is the reset
`_StudyTabs.didUpdateWidget` used to arrange by hand.

**Two modes of one project, not two places.** *Superseded by #116: Results and Compare are lines of
the sidebar, and the header shows the tabs of one place at a time, so the two strips still never meet.*
A `Study | Simulation` switch sits above whichever
strip is showing, so the study strip and the results strip can never both claim to be *"the tabs"* —
the fault a flat nine-tab strip had when it was driven and rejected. Flow stays a study tab: the map
is what you edit, the Gantt is what you read. *Rejected: "Define vs Read", moving Flow beside the
run's views.*

**Three modes since v2.1: `Study | Simulation | Compare`** (#26). The two above were settled after
four driven rounds, and the third reopens that deliberately: comparing is neither editing a study nor
reading one run. Compare is one location (`/projects/:id/compare`) with no tabs.

**It compares two studies of one cell and line, each at its latest run**, which is #26's own rule.
For a morning on 2026-09-13 it compared two *runs* instead, because across 165 stored runs #26's
pairing matched nothing; driving it, the developer restored studies — the question a planner brings
is *which version of this line is better*. **The cost is accepted, not argued away**: no line in the
live plant has two studies, so Compare opens empty and says how to make a pair (duplicate a study,
flag the copy, simulate). Each side is **the study's slice of its run** through `filterRun`, never
the whole run: at most one study per line is flagged, so the two are always in different runs, and
each run also carries every other line's orders. Top to bottom: cell and line, the two studies, **the
verdict** (on-time delivery over all orders, as the Overview counts it), a warning if the builds
differ, **Studies Difference** (takt with its unit, WIP cap, start buffer, each workcenter's dispatch
rule — not the release interval, which is derived from the takt and only repeated it), **the
figures**, coloured by *better* rather than *larger*, and **occupation, total and per workcenter
type**. Every table is headed by the two study names, not *Before* and *After*, which implied an
order in time that two versions of a line do not have.

**Occupation is the Occupation grid's rule, over one window for both.** Each side is the grid grouped
by type and narrowed to the workcenters its study used, so a machine still carries *everyone's*
demand in that run over its capacity (§10.3): it answers *how loaded was the plant this version ran
in*. Both sides are measured from the earlier first release to the later last delivery of the two
studies, so neither is diluted by months only the other worked. On the live plant, 2B against its
copy reads 58.4 % → 58.5 % in total: one line's change is small against three lines' load, which is
the true answer rather than a quiet table.

**A run is named by its studies and when it was made**, `Cell 2B · 13/09/2026 15:30`, in the runs
menu and in Compare alike. It was the date, the dispatch rule and the takt, so every live run read
`FIFO — by arrival`: a caption naming nothing anyone had chosen, missing the one fact that tells runs
apart at a glance.

**The results are five tabs**: Overview, Production plan, Gantt, Occupation, Delivery float. The
destination is *Results* and its first tab is *Overview*, deliberately not the same words, so the way
in and the first thing inside never read as one thing. **Above every one of them is one row**: which run
this is, what it is filtered to, *Filter*, and *Earlier runs*, because they describe *the run* rather
than a view of it. What qualifies every figure is under that row, and only when it applies: an
incomplete run, a run past the last schedule, a takt that changes or runs out inside it. The on-time
figure was up there too, and is the Overview's alone since #119 (§8.1.3); so are what the run ran at
and, when they differ, each workcenter's dispatch rule, which are read once and took a line or two
from every chart. *PDF report* is in the header beside *Simulate*, where it was not a sixth thing to
fit in the row, and is disabled while there is no run.

**Readiness is a strip under the header**, whenever any study cannot run, naming each study and its
first problem. It replaces `_RunSettingsButton` — a badge over a panel, two clicks from the disabled
button it explained. *Rejected: putting it in Simulation mode above the run*, which reads well and
puts the reason a button is disabled one click from the button, the exact fault this section
recorded when the panel sat on a tab the reader was not looking at. The button's tooltip still names
the first thing in the way: a tooltip is a sentence, the strip is the list.

**A study that runs with a warning gets its own amber band there** (#55), under the red one when both
show, because Simulate is still enabled and a line under the red heading would read as a reason it is
not. The one warning so far is a lost pacemaker (§7.2). A study that cannot run says only why.

**The period control is hidden rather than greyed** on the three tabs it does not govern. *This
reverses this section's own "dimmed rather than hidden, so the strip does not jump"* — the strip no
longer carries the results link, so there is nothing left to jump, and a permanently dead control is
worse than an absent one.

**What still does not ride in the URL: the results filters, bar `?study=`.** This section argued the
other six should stay view state and phase 3 left that argument standing — a date range in a URL is
a bigger thing than the one filter you navigate *from*. The plan's `By study | Combined` choice is
the same kind of thing: a way of reading one tab, not a place.

**Study Settings gathers what is not on the map.** Its name, the line it sits on, whether it takes
part in a run, its pacemaker, its start buffer, its WIP cap and its priority. Three of those were on
the study's sidebar menu, two were a `Run settings` dialog, and **two were reachable from nothing at
all** — `wipCap` and `priority` have been stored and read by the engine since M3 and listed in §17.5
ever since, and §3.3b said outright that they belonged with the others and were waiting for the round
that needed them. That round is this one, and gathering them closes two §17.5 entries.

*Priority did not survive being reachable.* Giving it a field is what made it examinable, and v28
deleted it outright (§16.24): it sat below arrival in the fall-through, so it could not expedite
anything, and nobody had ever moved it off the default. The cap stays.

The dialog is removed rather than kept beside the tab, for §12.6's reason: two ways to set one field
is how the two come to disagree. **Every field writes when it is left**, so there is no draft to lose
and nothing to cancel out of — and an unreadable value puts back what was stored rather than writing
a guess, which is the rule the schedule grids already follow. The line is shown and not edited: a
study's line decides which takt schedule it reads (§6.1), so moving one would silently repoint every
figure on the map.

It is also where §3.8's map-only flag goes when that is picked up, which is half of why the tab is
worth its place now rather than later.

**`Takt` is `Flow Takt`**, because the tab beside it is now `Study Settings` and one-word `Takt` read
as a setting rather than as the schedule it is.

**A workcenter type carries an icon** from a fixed library, and workcenters are drawn with their
type's glyph in the tree and the pickers — a lathe and a furnace told apart at a glance in a list of
fifty. Stored as an **enum name, never a codepoint**: Flutter's icon tree-shaking removes every
glyph the compiler cannot see referenced, so an `IconData` built from a stored number is a blank box
in release and correct in debug. `workcenterIconGlyph` is an exhaustive switch of `const Icons.*`,
which the compiler does see, and which cannot gain a member without gaining a glyph. Naming a type
guesses its icon until the user picks one by hand.

**The sidebar collapses** to 56 px of icons, each with its name in a tooltip; the studies become a menu
behind one of them, and the save state and the scale stay in sight. A property of the window rather
than of the project, so it is kept with the window (§12.9) and does not follow the user to another
machine.

**Its right edge is dragged to make it wider or narrower** (#138), from 176 to 420 px, and a double-click on
the edge goes back to 224. The field asked for it: how much of a study's name has to be read is the reader's
to say, and so is how much of the map they give up for it.

- **It follows the pointer, and nothing is animated on the way.** Pulled past a limit it stops there, and
  moves again when the pointer comes back to where it stopped.
- **A scroll over it moves nothing** (#143). A touchpad's two fingers drag as a pressed button does, and a
  scroll down the screen drifts sideways: 10 px of drift made the sidebar 10 px wider, and was written. So the
  edge takes a mouse, a touch and a stylus, and a touchpad only with its button pressed.
- **A double-click may be unsteady**: two presses, with no more than 300 ms from letting go of the first to the
  second, and neither going further than 6 px from where it began. Each moves the edge by what the hand did, and
  the second puts it back to 224. A press that went further was a drag, whatever came before it. It costs
  something: two deliberate nudges of up to 6 px within 300 ms also put the width back to 224 px. One longer
  drag, or a pause between the two, does not.
- **8 px of the edge take the pointer**, the hairline and 7 px of the sidebar's own margin, so no row and no
  scroll bar of the screen beside it loses any. Over them the cursor is the left-right resize cursor.
- **The keyboard reaches it with Tab, after everything else in the sidebar**, and the left and right arrows
  move it 16 px. A screen reader is told its name and its width. The sidebar is a group of its own in the tab
  order for this: an edge as tall as the window is beside everything in it, and would have put it all on one
  line.
- **An arrow from a row of the sidebar goes past the edge to the screen.** The edge is the nearest thing to the
  right of every row, so the arrow would have stopped on it and the next one resized the sidebar.
- **A window with too little room draws it narrower, and does not change what was chosen.** The screen beside
  it always keeps the 508 px that the smallest window at 150 % leaves beside 224 (§12.10). So any window
  at 100 % allows the whole 420, and the smallest one allows 370 at 125 % and no more than 224 at 150 %. The
  chosen width is back as soon as there is room for it. _Rejected: 420 in every window_, which left the
  smallest one 313 px at 150 %, where the Flow view ran up to 174 px over, and at 125 % up to 27 px in
  Spanish and Portuguese.
- **A name with no room for it ends in an ellipsis and says all of itself in its tooltip**, above whatever the
  tooltip already said. The app's own name at the top is one of them: at 176 px it is 10 px short. One that fits
  has none of its own, or every row pointed at would repeat itself.
- **Dragging it does not collapse it**, however far. Collapsed there is no edge to drag, and opened again the
  sidebar has the width it had, and its edge is lit only if the pointer or the keyboard is on it then.

**Simulate is in the project's header, not on a view of the run.** A run spans studies and belongs to
the project (§7.7), so it should not require being on one of ten tabs to start.

- **Pressing it never moves the reader.** A run takes a second or two on a background isolate
  (§7.1); being thrown out of a half-typed sequence cell to watch it is worse than not seeing the
  result the instant it exists. The spinner stays on the button, and a **snack bar** says that the run
  has finished, with one action that brings you to it.

  **It used to be a banner under the header that stayed until it was dismissed** (until #119). Four
  seconds is too short to read a figure you asked for, and the banner carried the figure. Now the
  figure is beside *Results* in the sidebar on every screen of the project,
  so the notice only has to say that the run is over, and a bar that pushes the page down until it is
  closed was in the way of the very results it announced.

  Two details: **on the results there is no *Results* action**, because it would be answering a question
  already answered; and **a failed run offers none either, and its notice stays until it is closed** or
  the next run starts. Outside the results a failure can be read nowhere else. Pressing *Simulate* is
  not yet a run: whoever goes back to a step that is not saved (§12.2) has made none, and the notice stays.
- **The disabled tooltip names the first thing in the way, and the study it belongs to.** §11's
  readiness panel is on a tab the reader may not be looking at, so the reason travels with the
  button. One reason rather than all of them: a tooltip is a sentence and the panel is the list.
- **The Simulation tab keeps the rest** — the rule to dispatch by, the runs already made, the
  readiness panel and the results. Only the trigger moved.

**The project's whole run is a destination in the sidebar**, *Results*, under the studies, and
selecting it replaces the tabs. A run spans studies (§7.7), so it sits beside them rather than inside one; a
route rather than an overlay, because a filtered view and a run's history are both things worth
sending someone a link to, and because the window should reopen where it was left.

**All the filters are behind one *Filter* button** (#119): studies, cells, lines, workcenter types,
workcenters, projects, part numbers, order numbers and the period. They were a bar of nine controls
above every tab, mostly set to *all*, and at 1440 px wide the last two were past its right edge. What
they do has not changed, only where they are.

- **The words beside the button say what is filtered**, so a narrowed view never looks like the whole
  run: the name where one thing is chosen, the count where several are, *All studies, all parts* where
  nothing is. A study goes by its bare name here, since with its cell and line (#29) it left no room
  for the months after it; the tooltip has both, and all of what is cut. The words are cut at 280 px,
  and sooner where the row is short of room: **they give way before the row takes a second line**,
  which pushed the answer down in Spanish and Portuguese for whoever came from a study. At 1440 px the
  row is one line in the three languages, in every date format and whatever the run dispatched by. A
  run whose workcenters differ says so there in two words in Spanish and Portuguese, *Reglas mixtas.*:
  as a whole sentence it took their room, and with ISO dates in Spanish a second line. *Clear* stands
  beside them whenever anything narrows the run, which on arrival is the opening period (§12.8).
- **The panel stays open while filters change** and the page behind it follows each one, because a slice
  is usually found in more than one step. A press beside it or Esc closes it, and Esc gives the focus
  back to the button. _Rejected: a dialog with Apply_, which hides the page it is changing.
- **Behind the panel lies a barrier, not a tap region.** Its pickers open menus and its months open a
  calendar, all outside the panel's edges, and a press in one of those must not close it.

**Cells and lines are study filters one level up**:
workcenters belong to a plant rather than to a cell (§7.10), so they narrow which studies are in view
and the workcenters follow. The period selects orders by **need date**, the only one of an order's dates
that is never blank — so an order the run never completed still appears in its period, and §7.8's
abort case is exactly what a planner filters to find. Filtering by delivery would drop those and make
every filtered view optimistic.

**Simulate is once, in the header.** The run's own view carried a second one until two buttons for one
action, 200 px apart, was what the field reported on opening it. The rule stands that starting a run
must not require navigating somewhere first, and the header is on every view of the project. **The one
exception is a project with no run** (#119): the page then says so and offers *Simulate* under the
sentence, outlined, since there is nothing else on it to read. It is gone with the first run, and is
not offered while a study cannot run, where the strip says what to do instead.

**A study's Simulation tab is its slice of the project's run, never a run of the study alone.**
§7.7 builds one resource model of the plant so that line A's orders genuinely delay line B's; a solo
run would answer a different and always-optimistic question, and the two would then disagree with
nothing on screen saying which was which. `run_filter.dart` reads one `StoredRun` through a
`RunFilter`, so the study tab and the combined view cannot report different numbers for the same
study.

**Order-level figures follow the filter; workcenter-level figures do not, and the view says so.**
Counts, on-time, lead times, float, the plan and the Gantt all recompute over the slice, because
every order carries its own dates. Utilisation cannot: its denominator is `openSeconds`, stored as a
run total, and rebuilding open time for a subset needs each workcenter's calendar — which §7.10
deliberately does not store and which is the exact cost that got §3.5 dropped. So the workcenters keep
describing the whole run and are labelled as doing so.

Two rules that only writing it settled, both of which had already gone wrong once:

- **Naming no study means every study, not no study.** Resolving the set from `run.studies` and then
  requiring membership emptied an unfiltered view of a run whose study rows were absent. A null set
  means *do not narrow*, kept distinct from an empty one, which means *narrowed to nothing*.
- **A run made before v17 matches no cell rather than every cell.** Its `production_cell_id` is null
  (§16.18), and treating a blank as a wildcard would make a filtered view silently describe studies
  nobody asked for.

**Three more filters, and they narrow *within* a study** (§7.5). Customer project, part number and
order number join the studies, cells, lines and period — so a slice can now hold some of a study's
orders where before it held all of them or none. Everything downstream follows unchanged, because
they narrow the same set of orders the period already did.

- **Their options come from the run, not from the plant.** Studies, cells and lines are structure and
  are offered before a run exists; these three are values the run recorded, so the controls have
  nothing to offer until there is one. That is the right dependency rather than an awkward one:
  offering a part number the run never made would be a filter that returns nothing and looks broken,
  which is §7.10's argument for a run joining to nothing, read from the other end.
- **The project is read off the plan and the part number off the metrics.** Only the plan carries a
  customer project (§8.5); the metrics always carry a part number and are what the existing part-name
  mapping already reads, so neither takes a source it does not have to.
- **`(no project)` is a value, not a gap.** 11 % of live orders have none, and offering the eighteen
  real names while silently dropping those orders from every one of them would hide a ninth of the
  run. It is offered only when the run actually has such an order. An order the plan cannot answer
  for is read as having none, so a project filter on a pre-v12 run selects nothing and `(no project)`
  selects all of it — both true, neither inventing a project.
- **One order number names one order per study, and the field says so.** The sequence is dense per
  study (§16.15), so `5` is order five of each; every 190-order run stored has each number twice.
  Combining with the Studies filter is what narrows it to one, and the helper text appears only while
  more than one study is in view. It is **typed rather than picked** — a 190-entry menu is a list to
  scroll, not a filter to use — and anything unparseable is dropped rather than refused, because a
  half-typed `5,` means five while the comma is being typed.
- **Empty slots are deliberately not narrowed by them.** A slot is a release opportunity nobody took:
  it carries a study and an instant and no order, so there is no part to match and no project it was
  for. Narrowing them would mean inventing which part the slot *would* have carried.
- **All three are in `FilteredRun.signature`**, or a chart would keep drawing the slice before last —
  the run id and the studies are unchanged by every one of them.

**A lane is kept by the steps that name it, not by its study.** A queue belongs to the workcenter it
stands in front of since v19 (§7.3), so `simulation_run_lanes` writes one row per *target* and stamps
it with only one of the studies that share it — on the real run eight of ten lanes carry one
study's id and two carry the other's. Filtering by study therefore took most of the queues away, which the field
reported as *"when filtering one study, I can't see the cladding pool queue"*. A step records the lane
the order actually waited in and is the same thing the band is placed by, so a lane is in the slice
exactly when an order in the slice queued there. Open stays follow their order, since an order the
guard caught leaves no step to be kept by.

**And a stay takes its study from the order, not from the lane**, for the same reason one level on:
the card names the study on a multi-study run, and a shared queue's row would have labelled every
order the other line put in it with the wrong one.

**Every picker offers what could still narrow what is on screen** (§7.6). Two field complaints are
one rule: the Cells and Lines menus listed every cell and line in the *plant*, most of which no study
had ever used, so most entries selected nothing; and choosing a study left the Part numbers menu
offering parts that study never makes. Both are a menu describing something other than the thing
under it.

- **Read off the run, not off the plant.** §7.10 records each study's cell and line on the run
  precisely so a filter keeps working after the plant is re-organised, and the run's studies are by
  definition the ones that have a simulation. The filters read neither `studiesProvider` nor
  `plantLinesProvider` any more. It also means the study names in
  the menu are the ones the run recorded rather than the ones the project has today.
- **Before a run exists there is no *Filter* button**: the page says nothing has been run, and a menu
  of things that cannot narrow it would be describing the plant.
- **Each picker ignores its own selection and honours every other.** That is what keeps a
  multi-select usable — ticking `Project A` must not make `Project B` vanish from the menu it was
  ticked in — while still letting a study narrow the parts beside it. The standard faceted-search
  rule; narrowing by *all* filters instead leaves every menu holding exactly what is already ticked.
- **One pass over the orders, not one `filterRun` per picker.** This runs on every keystroke in the
  Orders field and `filterRun` re-summarises the whole run; §14's target is 2000 orders.
- The order-number field's *"repeats in every study"* warning counts the studies the **other** filters
  leave in view, so it says how many orders a number would actually match.

**A slice fixes its signature when it is taken.** `FilteredRun.signature` was a getter reading back
through its `RunFilter` — and the results page keeps one long-lived `Set` per control and mutates it in
place, so a slice taken *before* an edit saw the edit through its own filter and recomputed to the
identity of the slice that replaced it. Any cache comparing old against new then found them equal and
kept its old answer: the Gantt drew the slice before last while every table beside it moved. Only the
study segment escaped, because `studyIds` is built fresh by `filterRun` rather than read through —
which is why the three §7.5 filters appeared to work *only* when a study filter was also touched. A
snapshot's identity has to be fixed at the moment the snapshot is taken; anything else is not a
snapshot. The page copies its sets as well, so a filter never shares its caller's mutable state.

**The results view is not keyed on the slice.** It was, so that a new slice would discard the zoom
the Gantt holds — but it discarded the *view choice* with it, and a reader filtering while reading
the Gantt was dropped back onto the tables at every keystroke. The key was also unnecessary:
`GanttView.didUpdateWidget` already compares `slice.signature` and refits its zoom and drops its hover
and selection. The state that must not survive a new slice is discarded by the widget that owns it,
which is where that decision belongs.

**The Gantt's rows can be narrowed to the workcenters alone.** The lane bands are what make the chart
read as a queue; without them it reads as a flow, which is the other thing a reader comes to it for.
A parameter to `buildGanttChart`, so `barAt`, the hover card and the floored-bar count all follow —
nothing in the view decides a position, which is the third time §8.6's pure-geometry split has paid
off. It is view state like the zoom, not a stored preference: a setting that silently hid rows would
be a chart lying to whoever opened the app next.

**A run has two views of it, switched by a segmented control**: Results and Gantt (§8.6). What sits
*above* the control is what describes the run rather than a view of it — the timestamp and dispatch
line and the incomplete-run banner — so those stay put across the switch and only the
body beneath them changes. The Gantt then takes the full body height, which is what removes the height
cap, the second vertical scrollbar and the nested scroll it would have needed as one more section
under the production plan.

Held in an `IndexedStack`, so switching to the results and back returns the zoom the reader left
rather than refitting the chart under them. Both views read the same `StoredRun`, so opening an
earlier run from the history menu opens its Gantt with it — §8.5's rule for the plan, applied again.

This is why the tab's body stopped being one scrolling `ListView`: a child of a list cannot take the
viewport's height. The readiness panel stays above the switch, because it is about the *next* run
rather than the one being read.

**Where round-one's settings live, as built.**

- **A lane's rule and capacity** are on the inventory node's editor, below its figure and above its
  label, separated by a rule. The figure is an observation of today and these two are decisions about
  the future — the same distinction the schema makes by giving capacity its own column (§16.16).
- **A workcenter's parallel capacity** is on the workcenter editor, beside its type. That dialog gained
  a scroll view with it, for the reason the step and inventory dialogs already had one.
- **A study's start buffer and pacemaker** are a `Run settings` item on the study's menu in the
  sidebar, beside Rename and Duplicate. A dialog rather than a panel: neither is read while working,
  both are set once and left, and the Flow tab already carries everything that *is* read while
  working. `wipCap` and `priority` are still stored-but-unreachable there (§17.5) — they belong in
  the same dialog and were left for the round that needs them. *`priority` was reached in M5 and
  deleted in v28* (§16.24).
- **Blocked time** is a column in the Queue table, beside utilization rather than folded into it: a
  workcenter at 40 % and blocked half the run is a different plant from one at 40 % and idle, and only
  the first is fixed downstream (§8.3).

### 12.2 Canvas

Each node is a real Flutter widget positioned by the layout engine in a `Stack`; connectors, the
sawtooth lead-time ladder and the VSM symbol shapes are `CustomPaint`. `InteractiveViewer` gives
pan and zoom. Hit testing, hover, tooltips, focus and keyboard
navigation come free from the widget layer. A **separate renderer** draws the same layout model
into the `pdf` package, so exports are vector and text-selectable rather than screenshots.

**Material flow between nodes is a push arrow**, not a hairline: a striped shaft that spans the
whole gap, with a barbed head. That is the VSM convention for material that is pushed rather than
pulled, and it is what `drawPushArrow` has always been named for — the first implementation drew a
plain line under a doc comment promising the shaft.

**One row over the map has its figures, and what can be done with it** (#117): Takt, Process time, the two
Lead times and Process efficiency, then *Showing*, *Add step* and *Export PDF*. The figures are the answer
and the map is how it was come to, and they stood along the foot of the screen, under everything else.
They are the same figures, off the same view; where this document says *the map's footer* it means them,
and the printed map still has them at its foot. The export was an icon, and says what it does now.

- The row is one line at 1440 px in all three languages, and takes a second where there is less room or
  more to say: a small window at 150 %, a batch beside a part, a month whose takt changes.
- **Zoom out, zoom in and fit are three small buttons in the map's bottom right corner**, each named for a
  screen reader and in a tooltip.

**The map opens as large as shows all of it, and never too small to read** (#117). `fitScale` stops at the
zoom where the four rows of a box (§5.4) are 11 px high, which is 50 %. The example's cell 2B, seven steps,
is whole at 57 % in a 1440 × 900 window. A flow too long for that opens at 50 % from its first step, and is
panned: whole and unreadable, it says nothing about itself. A map with room to spare stands in the middle
both ways, and no fit goes over 100 %. The fit is made with the first frame, not after it, so the map is
not seen at one size and then another.

**The lowest zoom is the one that shows the whole map**, and no more than 100 % (#140): `wholeScale`. It is
never above the zoom a map opens at, so zooming out always comes back to it. Where the map opened whole the
two are the same. The example's cell 2D opens at 50 % and goes on out to 41 % in a 1440 × 900 window, too
small to read and the only way to see all of it. The wheel, a pinch and the buttons stop there alike,
whatever the window or the step panel has done to the canvas since.

**At the lowest zoom, zooming out brings the whole map back.** Part of it can be out of the canvas there:
under the step panel, or dragged past the edge. A press on *Zoom out* then moves it back in, as the wheel does,
and the button is greyed only when the zoom is the lowest and all of the map is in the canvas. The Gantt chart
greys its own at the whole run (§8).

- **It was the edges that stopped it.** `InteractiveViewer` was given 200 px round the map as the limit of a
  drag, and it will not zoom out past where that fills the canvas in *both* directions. A flow is wide and low:
  cell 2B is 420 px high, so the wheel went no lower than 95 % on a map that had opened at 57 %, and its
  smallest turn in jumped there. The viewer has no edges now, and the canvas keeps the 200 px itself.
- **The 200 px are the map's own**, so on the screen they are as large as the zoom makes them. A map can be
  dragged that far past the canvas each way, up and down as well as along. The viewer let a map less high than
  the canvas move only along while the map and its 200 px were lower than the canvas. Zoomed in far over the
  step panel, 200 px can be more than the canvas is high, and the map can be dragged off it: *Fit* brings it
  back.
- **A zoom keeps the point under the pointer, or the centre for a button, where it is**, up to that limit. At
  the lowest zoom the whole map is in the canvas wherever the pointer was: zoomed in over one end of a flow
  and out over the other, it would otherwise come back with an end cut off.
- **A map smaller than that stays that small.** The canvas can grow round a view the reader zoomed out, and
  zooming out then never makes the map larger. Nor does it undo a small zoom in there: until the map is past the
  lowest zoom, zooming out leaves it the size it is. Once zoomed in past the lowest zoom, it stops there again.

**A zoom is written into all three axes of the transform.** The fit left the third at 1, and Flutter reads
a transform's zoom as the largest of the three. So every map fitted under 100 % read as being at 100 %, and
the first press of zoom in went from there.

**The map refits itself when the space it has changes** — the sidebar collapsing,
reopening or being dragged wider (§12.1), the window being resized or maximised, a step being added to the flow. It opened fitted
already; it now stays fitted.

- **Only while the view is still the canvas's own.** The transform installed by the last fit is
  kept and compared against what the controller holds. Once they differ the user has zoomed or
  panned, the view is theirs, and moving the sidebar must not discard a deliberate zoom onto the sixth
  step of a flow — which is the same complaint `_zoomBy` was written to answer, arriving from the
  other direction. Pressing Fit installs a new transform and hands ownership back.
- **Compared, rather than tracked through gesture callbacks.** `InteractiveViewer.onInteractionEnd`
  fires for a bare tap that moved nothing, so a single tap on the canvas would otherwise be enough
  to stop the map ever fitting again.
- **The decision is `shouldRefitCanvas` in `flow_layout.dart`**, not a condition inside `build` —
  the same reason the arrow kinds moved there (§5.2): it can then be asserted without pumping a
  frame, and it is worth asserting, because one of its clauses is a **loop guard**. Fitting calls
  `setState`, which rebuilds, which asks again; at an unchanged size the answer has to be no, or the
  canvas fits forever and the app hangs rather than merely misdraws.
- The sidebar collapses over 160 ms, and is dragged a pixel at a time, so the refit runs at each width
  along the way and the map follows it rather than snapping after it.

**A step is edited in a panel docked under the map, and not in a dialog** (#118). A click on a box opens it,
as do a click on the queue in front of one (§5.5), *Add step* and the `+` on a link (§5.3): it is the one
form there is for a step. The dialog it replaces stood over the map, so the neighbours of the step being
changed were hidden while it was, and it was one long column that scrolled in any window. Under the map the
whole flow stays in sight, and every figure moves where it is read when the step is saved.

- **It takes its room from the map, which refits to what is left** by the rule above and can still be
  panned and zoomed. The panel is 58 % of what is under the figures and never more than 452 px, so in
  a 1440 × 900 window the example's cell 2B is still whole at 57 %. That is what its longest group needs with
  a name of one line in its heading; where the name takes two, the groups scroll to the last field. It does
  not change height from one step to the next: a map that moved at every *Next* could not be followed.
- **The open box is kept in sight.** A fitted map that is longer than its window is panned as far as the
  box and no further, and is as it was once the panel closes. A view the reader chose keeps its zoom, and
  moves only when another step is opened or when the panel takes the room the box stood in.
- **In the smallest window the row over the map scrolls away for it** (§12.10). The map and the panel are
  given 344 px between them, which is about what there is at 150 %.
- **Its fields are in groups side by side**: *Step*, *Changeover*, *Queue before* the workcenter, and
  *Calculated for* the period. That last one is read only and has every row of the box (§5.4), from the same
  `stepRows`, whole and at reading size whatever the zoom. Four in a row where each has 216 px, and
  otherwise two or one, never three and one. A field's name is over it and not in its border, where a name
  too long for the field is cut. For the same reason what is chosen from a list goes on to another line where
  it is too long for one, in the field and in the list: a dropdown gives it one, and cut a pool's name off.
- **`<` and `>` go to the step before and after**, and are greyed at the ends. Beside them, *More* has *Move
  earlier*, *Move later* and *Delete*, which the dialog had at its foot. A move goes past the step drawn
  next to this one. The dialog's went one stored position along, which in a flow that keeps its old
  inventory rows (§5.3) was often one of those, and then nothing on the map moved.
- **A new step has no place in the flow yet**, so its panel says which step it goes in front of and has none
  of that, nor anything calculated.

**What is typed waits for *Save step*.** A step's times and its
queue are one decision, and writing each key as it is typed would redraw the map through every figure on the
way to the right one. *Save step* writes them once and closes the panel. It is outlined, since the view's one
filled button is Simulate (§12.11). *Cancel* and Escape put down what was typed, as they did in the dialog.

**The step and its queue are written in one transaction**, so either both are stored or neither is. They are
two rows in two tables, and were two writes: when the second failed, the first had been made.

**A save that fails says so and changes nothing.** The panel stays open with what was typed in it, to be tried
again, and a message at the foot of the window says that the step could not be saved, in place of whatever a run
said there (§12.1): behind the notice of a failed one it would wait until that is closed. Whoever was waiting to
go on does not. The dialog closed whatever happened, which lost what had been typed; and a panel that stayed open
in silence would look like a button that does nothing. That it can be pressed again is also why the write had
to be one: a new step stored without its queue was added a second time.

**Anything else that would lose it asks**: another step, a new one, the panel's `X`, any other place in the app,
the *Results* of a finished run's notice, a copy of the study or of the project, closing the project, closing the
window. **So does what is made from the
study**: *Simulate*, *Export PDF* and *Save as template* read what is stored, and would run, print or keep
figures older than the ones on screen without a word. After *Save step* each of them has what was just saved;
where the step saved is one that cannot run, there is no run and the strip under the header says why. The
answers are *Save step*, *Discard* and *Keep editing*, and Escape is the last. Fields that are as they were
loaded, put back to it included, are nothing to ask about. What cannot be saved, a word where a number goes, can
be put right or discarded.

- **The question is `UnsavedEdits`, which the panel holds while it is on screen**, so the router, the window
  and the project menu ask without knowing what about. The router asks before every move (`onEnter`) and not
  on leaving the study's route: a project opens on its own page, which shows its first study's map and stays
  under any study opened from it, so to go from there to another study leaves no route.
- **The map under another page has no panel**, for the same reason. Two would be two forms for one step, and
  the one out of sight could answer for the other.
- **A change made elsewhere shows in a panel nothing is typed in**, and does not write over what is.

_Rejected: a panel at the side._ The map is wide and low, and the height is what it has to spare.
_Rejected: saving each field as it is left_, as the grids do. The queue is shared with other studies (§5.5),
and a step on its way from one workcenter to another would write the wrong one's.
_Rejected: keeping the dialog for a new step._ Two forms for one thing is how the two come to disagree
(§12.6).

### 12.3 Undo

**Not built yet.** There is no undo for an edit: one to the flow or to a grid is put right by hand, a step saved
from its panel (§12.2) included. What follows is the design for it.

Flow and grid edits inside an open study will go through **command objects that know their inverse**
(add/remove/reorder step, edit field, paste block, delete rows). The stack will be in memory for the
open workspace and discarded on close; writes will still hit the DB immediately, so nothing is unsaved
but a step open in its panel, which *Save step* writes as one edit (§12.2). Resources edits and
destructive project actions will **not** be undoable — they use confirm dialogs, as they do today, the
right trade for infrequent deliberate operations.

### 12.4 Units, dates, locales

All durations stored as **integer seconds**, except the three that cannot be: takt, a step's Process
Specific Takt and its setup and teardown are a **value plus a unit**, because `days` means a
workcenter's productive day and there is no workcenter to ask until one is named (§6.1, §7.6). Process
time, changeover and takt carry a display unit
(d/h/min/s) — a 3-day takt reads `3 d`, a 30-hour process time reads `30:00:00`. Inputs accept
`1.5h`, `90m`, `30:00`, `2d` and normalise on commit. Dates are stored as local dates — a shift
calendar is inherently local.

**Dates follow the user's setting, defaulting to the locale.** Day/month/year, month/day/year or
ISO, chosen on the Settings screen and kept in `app_settings`. It was *dates follow the locale*
until a planner on an en-US machine read `8/10/2026` and had to work out which month that was.

- **Independent of the interface language, deliberately.** English UI with Brazilian dates is a real
  combination and is not reachable through a language picker.
- **It reaches the parser in the same change, because the two are one contract.** `date_input.dart`
  formats and parses through a single `DateStyle`; a display format moved on its own would make
  every date field reject what it had just shown. **ISO is accepted on input whatever the setting**,
  since it is what exports and half the spreadsheets in circulation produce and it cannot be read
  two ways — and a pinned format also still accepts what the locale would have written, because that
  is a string the app itself produced a moment earlier.
- **And it reaches the Excel export**, as a number format on the date columns (§13.1). The pattern is
  *derived* from the same `DateStyle` the screen renders with rather than listed per setting, so the
  file and the app cannot disagree — including under the default, where the pattern is whatever
  `intl` chose for that locale and no table in this repo could have known it.
- **Clock readings do not follow it.** They are 24-hour everywhere, which is this section's standing
  split, and the Gantt's axis keeps its month names (`Jan 14`): a tick is not a numeric date field,
  and `14/01/2026` under every tick is worse.
- **Reached through a scope, not a provider read per site.** Almost nothing that renders a date is a
  consumer — the hover card, the run line and the plan table are plain widgets deep inside painted
  or scrolled trees — so one `Consumer` at the root installs `DateStyleScope` and everything below
  reads it the way it reads `Theme`.

Localised en / es / pt, mirroring Chronus.

### 12.5 The read-only tables are centred

Header and cells sit in the middle of their column in the result tables — the production plan, the
queue and share-of-flow rankings, the per-part table and the occupation table. `numeric: true` is
gone from them.

**Two of the original seven are no longer result tables at all.** The takt and workcenter schedules
became editable grids (§12.6), which put them back under `DataGridColumn.numeric`'s rule rather than
this one: a column you *type* into wants its ragged left edge, because scanning for the value that
is wrong is what that edge is for. The takt table was also the one deliberately left stretching to
fill its card, and that exception goes with it.

- **The editable grid keeps its right-aligned numerics.** `DataGridColumn.numeric` exists because
  you *type* into those cells and scan a column of process times for the one that is wrong, and a
  ragged left edge is what makes the outlier visible. That is a different job from reading a
  finished figure, so the two families deliberately differ rather than being made uniform.
- **How it is done depends on whether the column has a declared width.** Six of the seven do, since
  §12.6, and centre inside it — `ResultColumn` carries the alignment and `result_table.dart` applies
  it. The takt table is the exception: it stretches to fill rather than declaring widths, so it
  keeps `centredColumn` / `centredCell` / `centredText` from `common/centred_table.dart`. Either way
  it is a wrapper rather than a flag, because Material offers start or end alignment and no third,
  and doing it inline at forty call sites would leave forty chances to forget one.
- **Action columns are not centred.** The takt and workcenter schedules end in edit and delete
  buttons under a blank heading. Those are not data read down a column, and the takt table stretches
  to fill its card, so centring would strand them mid-cell away from the row they act on. In a
  declared-width table that is `ResultColumn.centred: false`.
- **The mechanism is tested, because it is a fact about Flutter rather than about this app.** A
  `DataTable` sizes each column to its widest participant and lays every cell out at that width, so
  a `Center` inside one expands to the column. That holds for tables of two columns or more; with a
  single column the column is stretched to the full table width, the heading does not participate in
  the stretch the way a cell does, and the two stop agreeing. `centred_table_test.dart` uses two and
  also covers the stretched case — which is now the takt table's own case rather than a hazard the
  other six could still meet, since a declared width is a width whatever else is in the column.

### 12.5b Which tables sort, which pair, and which reorder

Three rules, all of them settled by [#10](https://github.com/matheus-sancha/FlowMap/issues/10) and
all of them narrow on purpose.

**A surface sorts unless its row order is itself data.**

| sorts | does not — the order *is* the data |
|---|---|
| Queue ranking, Share of flow — §8.1's one question read two ways, and re-ranking is what you go there to do | Production plan, *by study* — the order is that study's release sequence |
| Parts table, Summary table | Float matrix — row *r* means rank *r* in that column |
| Occupation grid — workcenters by a month, worst first | Every editable grid — sequence order is the record |

*Rejected: every read-only table sorts.* Simpler to state, and clicking a heading on the plan or the
matrix produces a table that looks fine and says something false.

**The production plan's combined view sorts, and that is the rule rather than an exception to it.**
By study, a section's rows are one study's release sequence and that order is the record. Combined
has no such order to destroy: three studies release on three independent sequences, so there is no
single sequence across them and whatever order the rows arrive in is already a presentation choice.
Start Date ascending is its honest default. #7 and #10 do not disagree; the tab holds two surfaces.

**Sorting lives in one widget**, `SortableResultTable` in `result_table.dart`, rather than in each
of the five call sites — which would otherwise be five copies of the same toggle and five chances to
get it subtly different. Four of its rules are worth stating because all fail quietly:

- **A new column starts ascending** rather than inheriting the previous column's direction, or the
  first press sorts it the way nobody asked and the second press is the one that looks like it
  worked.
- **A column whose sort key is null does not sort and shows no arrow.** A heading that reorders
  nothing is worse than one that cannot be pressed.
- **Rows that tie keep the order they arrived in**, in both directions. The rankings settle their own
  ties (§8.1.1), and Dart's `List.sort` undoes that past thirty-two rows.
- **A sort is by a column, not by a position** ([#98](https://github.com/matheus-sancha/FlowMap/issues/98)).
  The parts table drops its Study column when a filter leaves one study (§8.1.2), so each of its
  columns carries an id and the sort is kept on that. It used to be the column's number, and the
  filter moved the sort one column along without saying so. While the sorted column is not shown, no
  heading carries the arrow and the rows are in their default order; the sort comes back with the
  column, as the Occupation grid's does with its month (§8.4.1).

**And one hazard the parts table has that the others do not.** Its swatch is the Gantt's legend
(§8.6), keyed on a part's position in `metrics.parts` — so handing `_PartSwatch` the *displayed* row
would recolour every part the moment a heading was pressed, and the legend would then disagree with
the chart it is the legend for. The rows are paired with the index they arrived with. Any future
sortable table carrying a positional value has the same trap.

**Two tables pair when they are one question read two ways.** Everything else is full width and
stacked, and the pair collapses to stacked under 1100 px, where two half-width tables are two
cramped ones. §8.1 says the queue ranking and the share of flow are exactly that, and their
disagreement is itself the finding. *Stated honestly:* across the whole app that is the only instance
today, so this is a rule inferred from a single driven case — narrow enough to be checkable, and it
says what would qualify next.

**Reordering is one table's behaviour, not a capability every grid grew.** `demand_orders` carries a
`sequence` column and nothing else does — `demand_parts` has none and its row number is a display
index; takt and schedule periods are ordered by date. So `DataGrid.onReorder` is optional and exactly
one caller passes it.

- **Drag by the row-header number.** It is already a frozen 44 pt slot showing the position, so
  making it the handle leaves every cell undraggable, which is what keeps text selection inside a
  cell working.
- **The trailing `+` row is excluded** through `reorderableRows`. It has no sequence to move, and
  dropping a real row past it would ask the repository to place something after a row that does not
  exist.
- **Where a row lands is `(pointer travel + whatever scrolled underneath) ÷ row height`, rounded.**
  Two terms, because edge auto-scroll changes the offset without the pointer moving at all — a
  target computed from travel alone would ignore every row that passed by underneath. The fixed
  `itemExtent` §12.6 declares is what makes that arithmetic exact rather than a hit test.
- **Auto-scroll is a timer, not a scroll per drag event.** Dragging order 130 to position 3 crosses
  127 rows, the case a drag is worst at, and scrolling only when the pointer *moves* makes the reader
  jiggle it to keep going.
- **Move up / Move down stay.** A drag is best at *"put this over there"* and worst at *"nudge this
  one slot"*, which is the opposite of what the menu is good at — and it is the only path for a
  reader who cannot drag. *Rejected: typing the target position into the header* — better for the
  127-row case and cheaper, but it turns a one-slot nudge into typing.

The data layer needed nothing: `moveOrder(studyId, from, to)` already did an arbitrary insert with a
two-pass rewrite to dodge the unique-per-study collision.

### 12.6 A wide table scrolls, and says so

Every read-only table except the takt schedule is a fixed-height pane: the heading holds still, the
body scrolls under it, and both scrollbars pin to the pane's edges. `common/result_table.dart` and
`common/horizontal_scroll.dart` hold it; `DataGrid` uses the second of those for the same reason.

The starting point was a real defect and not a missing feature. All seven tables *already* sat in a
horizontal `SingleChildScrollView` — what none of them had was a way to drive it. A plain wheel has a
vertical job everywhere (rows in the grid, the page on the Simulation tab), Flutter flips a wheel's
axis only while Shift is held, mouse drag-to-scroll is off by default on desktop, and the one
`Scrollbar` in the tree was given no controller, so it held no position to drag and faded in only
*while* scrolling — which is the thing that could not be started. With fifteen workcenters on the
parts grid, or fifteen columns on the production plan, the table simply read as cut off.

- **The bar is always visible while there is something to reach, and it is draggable.** Both are
  stated rather than inherited: `thumbVisibility` needs a controller of its own, and Material makes a
  scrollbar a read-only indicator on Android and a control elsewhere. This is the whole answer to
  "there is no way to scroll", so it is a control on purpose.
- **The wheel is deliberately untouched.** Hijacking it would strand the vertical scroll the pane
  sits in: park the pointer on a production plan and the tables below it could never be reached.
  Shift+wheel keeps working for anyone who knows it; the bar is for everyone else.
- **The pane is bounded, because a bar at the foot of a thousand rows is a bar you cannot get to.**
  `resultTableMaxHeight` is 360 px, and it is one constant so that the Simulation tab has a single
  answer to "a section taller than it is useful" rather than one per section — the Gantt, when it
  lands, is the next thing to take it. It only bites once the content reaches it, so a five-row table
  shrink-wraps and looks exactly as it did.
- **Except where the page's own scroll is enough, and then `maxHeight: null`.** A bounded pane inside
  a page that already scrolls puts two vertical bars a few pixels apart, one moving the table and one
  the page, and nothing on screen says which is which. The occupation table is the case: a row per
  workcenter is long enough to reach the cap but short enough that the page can simply carry it. So
  it is unbounded, and sits last on its tab — it is the one section there whose length is not known
  in advance, and above a short fixed card it would push that card off the bottom behind a scroll.
  The rule this leaves: bound a table whose length the data decides without limit, let the page carry
  one whose length the plant decides.
- **`fill: true` widens the columns when the window has room to spare.** Declared widths keep a
  heading over its own column; they do not oblige a six-column table to leave the right-hand third of
  a wide window empty. It only ever widens — when there is less room than the widths ask for they
  stand and the table scrolls, because shrinking to fit would put back exactly the squeeze the
  declared widths exist to prevent. Every column scales by the same factor, so the proportions a
  reader learns in one window are the ones they meet in the next.
- **The heading is pinned, so it is two `DataTable`s over one declared width list.** Material sizes a
  column to its widest participant, so two tables agree only if handed the same width — which is why
  `ResultColumn` carries one and why the heading cell and every body cell are built through the same
  helper. The plan has four adjacent date columns; a label over the wrong column is a misread, which
  is worse than a heading that scrolls away. The gutters are set to nothing so that
  `ResultColumn.width` describes the column it names — `DataTable`'s defaults would put 672 px of air
  into a fifteen-column plan.
- **The vertical bar sits outside the horizontal scroll view**, holding the inner controller. Nesting
  alone cannot pin both bars: inside, the vertical bar lands on the *table's* right edge, which on a
  wide table is off screen. The cost is that its track then spans the heading too, and Material's
  `Scrollbar` does not expose `RawScrollbar.padding` — it falls back to the ambient `MediaQuery`, so
  the inset is handed to it that way and the real one restored underneath.
- **Four facts are tested, because none of them has a compiler behind it**
  (`result_table_test.dart`): every heading sits over its own column, the heading holds still while
  the body scrolls, it tracks the body sideways, and each bar drags its own axis. The third is not
  redundant — a heading placed outside the horizontal scroll view would pass the second and be wrong.

**Not the takt table.** It fits, and §12.5 stretches it to fill on purpose; declared widths would end
that stretch for no gain. The app therefore has two read-only table shapes, which is a real cost and
is written down rather than left to be discovered.

**The parts grid freezes its part number** (`DataGrid.frozenColumns`), because a bar you can drag is
not on its own an answer to fifteen workcenters: the grid is ~2 500 px wide, and scrolling out to the
twelfth workcenter takes with it the one column that says which part the row you are typing into belongs
to. The row header goes with it.

- **Two lists, kept equal.** The frozen cells sit outside the horizontal scroll view — that is what
  makes them frozen — so they cannot be rows of the same list as the cells inside it. Each pane
  pushes the other, so the wheel works over either; a re-entrancy guard is what stops that being a
  loop, and the follow clamps rather than trusting the extents equal.
- **Row height and heading height are declared, for the reason column width is.** The frozen pane
  carries the row header and the scrolling one the row actions, and an `IconButton` is 48 px where a
  cell is 44 — so the two panes drifted four pixels further apart with every row down the grid, which
  is invisible at the top and unusable by row ten. `itemExtent` also makes the two lists' scroll
  extents identical rather than merely similar. The heading has the same problem from the other end:
  a column with a `helper` under its title is two lines where one without is one.
- **A cell keys its focus node by absolute column**, so Tab crosses the seam without knowing there is
  one. That was true before the split and is what made the split cheap.
- **The sequence grid does not freeze anything.** Six columns fit, and a second scroll position that
  cannot disagree beats one that merely does not.

### 12.7 How a field explains itself

Field feedback: *"dial back with the explaining text for each feature. It's too much, when needed
add a mouse hover tooltip instead."* The app had **two** conventions and this unifies them — the
flow footer's metrics were already help-on-hover with no affordance at all, while every form field
carried a permanent `helperText` two or three lines deep, so a dialog of six fields was mostly prose.

**The rule is about what the text does, not about where it goes.**

- **Help that restates its own label is deleted, not moved.** Moving it to a tooltip only hides the
  fact that it was never earning the space. `Shown instead of the workcenter code` under a field
  labelled *Label*, and `Free text, on this node` under one labelled *Notes*, are the shape of it.
- **Help that carries a definition a wrong answer depends on keeps an affordance** — a tappable `ⓘ`
  in the field's `suffixIcon`, from `common/help_icon.dart`. What `days` means on a step (§6.1.1),
  that a project's plant cannot be changed later, that a setup is typed in the same usable hours as a
  process time (§4.4), that a pool exception is saved per member.

Fourteen fields kept one, four lost theirs, and **no `helperText` remains in the tree** — the point
is a consistent amount of noise, so it was swept in one commit rather than a dialog at a time. A
half-swept app is louder than either end state.

`TooltipTriggerMode.tap` as well as hover: it costs nothing on a desktop mouse and is the difference
between discoverable and not for anyone driving this on a touchscreen at the line side, which is
where a current-state walk actually happens.

_Rejected: every `helperText` to a bare `Tooltip` on the field, matching the footer's metrics._ One
convention everywhere and maximum quiet — but with no affordance nobody hovers, so the definitions
would be gone rather than moved, and the `days` ambiguity §17.4 exists to prevent would be
discoverable only by accident.
_Rejected: deleting all of it._ It forces every label to stand alone, which is a real discipline.
But no label can make `days` unambiguous.

**Settings picks the same side of it.** The date format was four `RadioListTile`s and an explanatory
paragraph — most of a screen for one setting with four values. It is a dropdown with the sample
carried **inside each item** (`Day/month/year · 15/08/2026`), so the preview that made the list worth
reading survives the collapse and still describes the current choice when closed; the paragraph is an
`ⓘ` beside the heading, because it defines what `Locale` means and the label does not.

### 12.7b How a surface explains itself

§12.7 swept the fields in one commit and held — one `helperText` left in the tree, nineteen `ⓘ`.
The complaint came back anyway: *"Clean the app, there is too much explanation and random text."*
It was pointing at the sibling §12.7 never covered — **a surface's standing prose**, the
`bodySmall`/`outline` paragraph pinned above a table or a chart, attached to no field and painted
on every visit. Fifteen of them, worst first at 352 characters over the Gantt with no `maxLines`.

**The test is §12.7's, with one word changed.** A field is something you fill in, so its half reads
*a definition a wrong **answer** depends on*. A surface is something you read, so its half reads
**a definition a wrong *conclusion* depends on** — which covers a figure whose units are not
guessable *and* two tables misread as redundant, with no third category to remember.

- **Prose that restates the heading, the columns or the picture is deleted, not moved.** *One row
  per workcenter, one bar per order* describes what the Gantt visibly is. *Workcenters of this type
  are drawn with it* restates what picking an icon does. *Reorder on the Sequence tab and watch it
  flatten* describes something you can watch.
- **What survives goes behind a tappable `ⓘ` beside the name of the thing it explains** —
  `common/help_icon.dart`'s `namedHelp`. A results tab hangs it on its label in the strip, a
  section on its `titleSmall`, a group on its tile title, a field on its `suffixIcon` as before.
- **A surface with no name on screen is the defect, not the case for a caption.** The Occupation
  thresholds had no heading, so their paragraph had to introduce itself; it has one now
  (*Occupation bands*) and the paragraph is behind it.
- **The test is applied per sentence, not per string.** Most captions were half restatement and
  half definition, so moving one whole would have hidden the half that never earned its space —
  exactly what §12.7 warns a tooltip does. The Gantt's 352 characters were cut to 174 before they
  moved; the plan's 234 to 198; three Demand captions lost a paste hint apiece.

**Conditional prose is exempt.** Text that appears only when its condition holds has already
justified itself, and its condition *is* its relevance test — the schedule-tail warning, the
whole-run caveat on utilisation, the note that a queue is shared. The complaint is about what is on
screen every visit; a warning seen once a year is exactly when the words should be in front of you.

**And an affordance is not an explanation.** *Paste a block from Excel with Ctrl+V* was inside two
captions, which is why they read as tacked on: it answers *how do I drive this*, not *what does
this mean*. It is one key now, shown above either Demand grid **while that grid is empty** — the
only moment the question is live. Pasting a block across rows and columns is not what every grid
does and nobody tries it unprompted, so it is kept rather than deleted.

_Priced and accepted:_ a definition behind an `ⓘ` is absent from a screenshot, which is how this
project's findings travel, and unreachable by keyboard on some of these surfaces. It is read when
learning a surface, not when reporting one. *Rejected: a dismissable popover that survives a
screenshot* — a second mechanism beside a working one, for a case that is not how these are read.
_Rejected: a length cap in place._ It is a budget, not a judgement: a caption that restates its
heading survives as long as it is short, and the count never falls.
_Rejected: deleting every caption._ §12.7 already refused the field-level version of this, and the
float matrix is the surface-level answer — its rows are *ranks within a month*, so rank 3 in
January and rank 3 in April are unrelated orders, and no heading can say that.

**Random text, which was three things and not one.** *Prose wedged among controls* — the production
plan opened its toolbar `Row` with a two-line paragraph, so a caption, a segmented button and an
export button read as one line of chrome; that `Row` is controls only now. *The same claim twice in
different words* — the workcenter editor and the add-existing dialog each argued that a workcenter
belongs to the plant, so neither read as authoritative; they share one key. *Left-over strings* —
**41 of 592 ARB keys rendered nowhere**, across three locales, and are gone. (`flowQueueName` is
kept: three tests assert the absence of the field §7.3 removed, and the key is how they name it.)

### 12.8 What a period matrix is columned by, and what slices it

Field feedback: *"Change the date filter to date filter slicer and add next a dropdown filter with
(Year/Semester/Month)."* Two controls, and they turned out to govern different things.

**The granularity was already in the app.** `PeriodGranularity` — month, quarter, semester, year —
has driven the Flow map's period navigator since §12.1, with `startOf`/`endOf`/`shift`, a semester
defined as a **calendar half**, and all four labels translated in three locales. It moved to
`common/` rather than being reinvented: a plant whose Flow map steps a quarter at a time and whose
Occupation grid cannot show one would be two apps. The field asked for three values; the app has
**four**, and quarter is the one that actually reads.

**Only what aggregates follows it.** The Occupation grid and its chart coarsen because their cells
*sum* — a quarter's demand over a quarter's capacity is a figure a month cannot show. The float
matrix sums nothing: its rows are ranks within a column (§12.5b), so coarsening only re-pours the
same orders from 12 columns of 28 into 1 of 250, and §10.4's own rule that *rank 3 in January and
rank 3 in April are unrelated orders* gets worse rather than better. It stays monthly.

- **A coarse cell is a ratio of sums, never a mean of ratios** — #14's arithmetic for the TOTAL
  column, for its reason. On the live database this is not a rounding argument: the whole-plant
  figure is **68.384 % at every granularity** taken as a ratio of sums, and **64.8 / 66.9 / 67.5 /
  67.2 %** taken as a mean of ratios, wrong by up to **3.58 points**.
- **The date filter stays monthly and the fold happens after it.** Folding first drops a period
  whose first day falls before the range — ask for February onward while reading quarters and Q1
  vanishes, taking February and March with it. A period is in view when *any* of its months is.
- **The chart folds identically to the grid**, because since #16 it *is* the grid's header: one bar
  directly above its own row of cells. Two foldings would put a bar over the wrong figures, and
  nothing in the suite renders a pixel to catch that — so a test asserts the two column lists are
  equal at all four granularities.

**The cost, measured and accepted: coarsening hides overload.** The view exists to find a workcenter
asking for more than it has, and the live database's worst workcenter reads **148.5 % in a month,
128.2 % in its quarter, 118.9 % in its semester and 101.8 % in the year**. Averaging a bad March
against a quiet April is what a wider column *is*. Month therefore stays the default, and the
control is a dropdown rather than a segmented button so the coarse values are a deliberate reach
rather than one tap away.

**The granularity is a view setting; the slicer is the filter.** It sits beside the Occupation
view's grouping and unit switches — the other two things that rewrite these columns — and like them
it is local state and stays out of the URL, which §12.1 reserves for `?study=`. It is deliberately
*not* among the shared filters: it would be inert on four of the five results tabs, and a control
that visibly does nothing is worse than one that is not offered.

_Rejected: putting it among them and hiding it off the Occupation tab._ §12.1 already took
this the other way for the study-side period control — *"a control that vanishes makes the strip
jump"* — and arguing both sides on one screen is worse than either.
_Rejected: a granularity on `PeriodMatrix` itself._ It has two callers and only one obeys this, so
the widget would carry a control the other must switch off; it takes a `columnLabel` callback
instead and goes on knowing nothing about which caller it draws for (§12.5b).

#### The slicer

It is the last of the filters in the *Filter* panel (§12.1), its two months above the track.

**A range slider over the run's own months**, replacing `showDateRangePicker` — and the reason is a
defect. The modal picked *days* while the button beside it printed only year and month, so choosing
15 January to 20 February read back as `2026-01 → 2026-02`: a control accepting precision it never
showed. Snapping to whole months makes it say exactly what it takes, and month is the resolution
every surface downstream buckets by in any case.

**The stops are `runMonths` — the union of the run's need-date months and the Occupation grid's own
columns, which are its capacity months and the months it has load in (§8.4.1).**
They are not the same span: on the live database the widest run's orders run December 2025 to
December 2026 while its capacity runs October 2025 to December 2026, so need dates alone would put
two months of real capacity beyond the left end of the slider and make them unreachable on the
Occupation grid. Real runs are **10–13 months** of orders (median 12) and **15 months** of capacity,
so this is a slider of twelve to fifteen stops rather than one of four hundred and fifty days. The
load months matter where overdue work outlasts both the need dates and the schedules: without a stop
there, the opening range below ended before that work and hid it.

- **The whole span is *no filter*, not a filter matching everything**, so `isWholeRun` stays true
  and every surface that asks whether anything narrowed keeps its answer.
- **The empty range is now unreachable.** Two date pickers could express a range no month falls in;
  a slider whose stops are the run's own months cannot. `occupationUngraphable` therefore keeps its
  single meaning — *this run predates v25* — instead of acquiring a second one.
- **A one-month run shows no slicer at all.** `RangeSlider` asserts on `min == max`, and the only
  range such a run can express is the one it already has.
- **It opens on first release → last delivery, not on the whole span** (#31, v2.1). Schedules grew to
  three years while work stayed at fifteen months, so the live run's 36 stops held **21 months of open
  capacity and no work** and the slider opened 58 % empty. The stops are unchanged; only the opening
  selection narrows, once per run, and Clear goes to the whole span. The Clear button and the
  whole-run caveat therefore show on arrival, and so do the months beside *Filter*, which is true:
  the view *is* narrowed. An aborted run with no order both released and delivered opens on the whole
  span. _Rejected: stops following the demand_ (unreachable capacity months, the defect the union
  exists for) and _need dates for the opening range_ (work starts three months before the first need
  date).

_Rejected: day resolution over the span._ ~450 stops in a panel is less than a pixel a day, so
nobody lands on a chosen date by dragging and the label would have to become the real control.
_Rejected: a sparkline of orders per month behind the track._ It reads well, and it is a chart among
the filters — a new painter, with nothing in the suite rendering a pixel, landing unverified.


### 12.9 Where workspace chrome remembers itself

Field feedback: *"When I click to the simulation it is opening the side pane, keep the same state as
it was."* `_sidebarCollapsed` was a plain `bool` on `_ProjectWorkspaceScreenState`, and switching
mode is a `go_router` navigation to a *different route* — so the screen was rebuilt and the flag went
with it. **The last piece of in-memory UI state phase 3 did not convert** (§12.1).

**It is the sidebar's collapse since #116.** The studies pane and the modes are gone (§12.1), and the one
sidebar is on every screen, so its collapse is asked of all of them. It is the same choice of the same
reader, so it keeps the pane's key in the file, `studiesPaneCollapsed`: whoever had put the pane away
finds the sidebar put away. The paragraph below is the record of the pane.

**The pane is Study-mode chrome.** Before deciding where the collapse lives, the question underneath
it: in Simulation mode the pane was a study picker whose taps navigated *out* of Simulation mode,
duplicating a job the results' filters already do with a multi-select. It is not shown there —
so a collapse is not discarded so much as never asked of a pane that had no business being on
screen. **Project Settings keeps it**, deliberately: that destination has no mode switch, so the
pane is its only way back to a study, and removing it there would strand the reader on the back
arrow to the projects list.

**The collapse lives in `window.json`, beside `maximized`.** That file exists because window chrome
is not domain state and would otherwise cost a schema migration for every field, and a collapsed
pane is exactly that class of thing: a layout choice made once that a reader expects to still hold
tomorrow. `WindowGeometry.save` therefore **merges rather than overwrites** — the file has two
writers now, and a plain write on the next window move would have dropped the pane key silently, a
fault reportable only as *"it forgets, sometimes"*.

**One change at a time** (#78). Merging is a read and then a write, and nobody waits for either, so
two changes asked for together each read the file before the other had written it, and the last one
put back a file without the first. They queue now, and the sidebar's read waits its turn too, so
it never finds a file half written. The window's place and the scale are read once, in `main`
before the app is drawn, and don't queue.

**So does the width it was dragged to** (#138), as `sidebarWidth`, beside the collapse and apart from it, so
that a sidebar put away and opened again is as wide as it was. One width for the app, not one for each project
or display. It is written when the pointer lets go, not at every pixel on the way, or when the sidebar is
collapsed in the middle of a drag, which is the last there is to hear of that one. A file from before it, or
one where it is not a number, opens at 224 px, and a number past the limits is brought inside them.

_Rejected: a session-scoped provider._ It fixes what was reported and nothing more; the `maximized`
flag next door does not reset every morning and neither should this.
_Rejected: `?pane=collapsed` in the location._ §12.1 reserves the URL for `?study=` — the one filter
you navigate *from* — and §12.8 re-affirmed that a view setting stays out of it.

**Failure is always *not collapsed*.** A missing, corrupt or hand-edited file opens the app with the
whole sidebar showing. Hiding it because some json could not be parsed would be the app
losing a control for a reason nobody on screen can see.

#### The window opens where the caption can be reached — as built (field report, 2026-09-14)

Field report: *"when I open the app the minimize, expand and close buttons, it's not appearing — I
had to open a new application and divide the screen and put FlowMap to the side to be able to see."*

**The cause is arithmetic, not the window plugin.** `defaultSize` is `1600 × 1000` **logical**
pixels and was handed to `WindowOptions` and centred without ever being compared to the screen.
Windows' own *recommended* display scaling on an ordinary 1080p laptop leaves a work area of
`1536 × 824` at 125 % or `1280 × 680` at 150 %, so the default was **taller than the screen** — and
centring something taller than the screen puts its top edge above the screen:

```
top = (680 − 1000) ÷ 2 = −160
```

The caption bar, and with it the minimise, maximise and close buttons, sat 160 px above the desktop.
Snapping the window to one side is what the reporter found, and it works because snapping resizes
to the work area and drags the caption back down.

**So the displays are read before the size is chosen, not after.** `fitSize` shrinks the default to
the work area and `defaultBoundsIn` centres by arithmetic, with the offsets floored at zero rather
than by `windowManager.center()` — the call that cannot know the window does not fit. **The canvas
minimum still wins over the screen**: below `1100 × 700` the VSM canvas and the demand grids cannot
lay out (§12.2), so on a work area shorter than that the window hangs off the **bottom**, where the
caption is still reachable. Overflowing downwards is a cost; overflowing upwards is a trap.

**A restored frame gets one correction and no others.** Windows will not let a caption bar be
dragged above the top of a work area, so a stored frame sitting there was never parked — it was
computed, by the defect above, and then persisted by the ordinary blur write. `withCaptionOnScreen`
pushes such a frame down and **touches nothing else**: hanging off the left, the right or the
bottom, and straddling two displays, are all positions a reader reaches on purpose and can undo by
hand, and §12.9's existing `isOnSomeDisplay` deliberately allows them.

_Rejected: clamping a restored frame fully inside one work area._ It would undo deliberate parking
and break a window straddling two displays, to fix a case the user can already reach by dragging.
_Rejected: lowering `minimumSize` to fit a 680 px work area._ That is a claim about what the canvas
needs, not about what the screen has, and it belongs to §12.2 rather than to a window-placement fix.

**Nothing here renders a pixel to test.** Where a window lands is arithmetic over two rectangles, so
`window_geometry_test.dart` asserts it with no display and no plugin — which is the point, since the
machine the suite runs on is not the machine that had the bug.

#### The study a mode switch comes back to

*The switch is gone (#116), and the rule it settled is what the sidebar marks as the open study:
`selectedStudy` still takes both ids. It is no longer `@visibleForTesting`, because the sidebar calls
it.*

**A second defect, unreported, found under the first.** Two ids reach this screen and only one is a
path parameter: Study mode carries the study in the path, Simulation mode in `?study=`. `selected`
read only the path, so crossing into Simulation quietly made it *the first study in the list* — and
since the mode switch navigates back to `selected`, a reader who went from study B to the run and
straight back arrived at **study A**. No error, no message, and the correct id sitting in the URL
the whole time. `selectedStudy` takes both and prefers the path; it is extracted and
`@visibleForTesting` because the round trip is a property of three arguments and needs no widget
tree.

#### One strip remembered and the other forgot

The sweep this ticket asked for found the same fault twice more, and a cause: **the results tabs are
an `IndexedStack` and the study tabs were a `switch`.** All five results tabs stay mounted, so their
grouping, unit, granularity, sort and lane toggles have never been lost; only the current study tab
existed, so the VSM map's zoom and pan (`_fitted`, `_lastViewport`) re-fitted itself and Demand's
`Parts | Sequence | MM3` went back to Parts on every trip to another tab. The study strip is an
`IndexedStack` too now.

**The cost is real and accepted**: the VSM canvas, the demand grid and the summary build on every
study open rather than on first sight. That is the bargain the results strip already made, and one
strip remembering while the other forgets — with nothing on screen saying why — is the quiet
inconsistency this map keeps finding.

_Not changed: which tab a mode returns to._ §12.1's *"the location is the memory, and coming back to
a mode by way of the switch is a fresh arrival at it"* still holds. What is fixed is state *within*
a tab, not which tab is showing.

### 12.10 The app scales, by being told the window is a different size

Field complaint: *"when using a smaller screen the app is too cramped."* The screen in question is a
**14" laptop**, which at 1920×1080 with Windows' default 150 % scaling is **1280×720 logical
pixels** — against a `minimumSize` of 1100×700 and a `defaultSize` of 1600×1000 that such a machine
cannot open at all (§12.9 tells the other half of that story). The answer is one app-wide scale the
user sets, and `AppScale` is the mechanism (#47).

**The tree is told the window is `size / scale`, and the result is drawn back through a box that
scales it.** At 80 % a 1280×720 window lays out as 1600×900. **Every hardcoded pixel in the app
therefore multiplies for free**: §12.6's 110–150 column widths, the Gantt's `_labelWidth`, the
`maxWidth < 1100` branch on the Simulation overview, each one-off `SizedBox` — none of them are
touched, and each behaves as it does on a large monitor. That is the whole reason a change this
broad is an audit rather than a rewrite.

_Rejected: scaling the design tokens._ Multiplying `Space`, the text theme and `visualDensity` is
crisper to reason about and reaches only the values that go through `tokens.dart` — leaving every
stray literal fixed, so the conversion of those literals *becomes* the work. `tokens.dart`'s own rule
says a value not on a scale is wrong, and this section does not disagree; it declines to make that
cleanup a precondition for the laptop fitting.

_Rejected: changing the window's device pixel ratio in `windows/runner`._ Not a public Flutter API,
native C++ in a Dart-only codebase, and it composes with real display scaling in ways nobody can
test on one machine.

**It is a `FittedBox`, and the reason is hit testing rather than layout.** The obvious build —
`Transform.scale` with an `OverflowBox` inside it to loosen the tight constraints that arrive from
`MaterialApp.builder` — draws perfectly at 70 % and leaves **only the top-left corner of the app
answering the mouse**. `RenderTransform` deliberately does not bounds-check itself; the
`OverflowBox` within it does, and its own size is the *real* window while its child is larger, so
every tap past 1280×720 in child space is discarded before it reaches anything. A screenshot cannot
show that and neither can reading the build method — `app_scale_test.dart` caught it, and holds both
directions, because a scale below 1 lays the app out larger than the window and a scale above 1 lays
it out smaller.

**`filterQuality` is left null, deliberately.** Passing one pushes the child through an image filter,
which is the bitmap blur this must not have. Left null it is a layer matrix, so text and vectors are
rasterised at the final on-screen scale: measured at 0.8, glyph stems are clean and a 1-px
`VerticalDivider` is still one unbroken device pixel.

**At 100 % the widget is not in the tree at all** — no `MediaQuery` override, no scaling box, no
layer. A feature nobody has switched on costs nothing, and the default path is the one that shipped.

**A value nobody chose cannot make the app unreachable.** The scale is clamped, and NaN is turned
into 1.0 rather than clamped, because NaN compares false against every bound and would paint an
empty window with no error — on a machine belonging to someone who cannot read a stack trace. This is
`window.json`'s *type-tested rather than cast* rule (§12.9) applied to a number rather than a field.

**The window and the tree now disagree about their size, and that is correct.** `window_manager`'s
minimum, `WindowGeometryObserver`'s saved bounds, `screen_retriever`'s work areas and the native
caption bar all describe *the window*; this describes what is drawn inside it. Nothing in `lib/`
reads `MediaQuery.size` — every layout decision goes through `LayoutBuilder` constraints — so there
is no place where the two numbers can be compared and confused. What the minimum and default sizes
should *become* is a separate question and is not answered here.

**The scale sits inside `CloseGuard` and outside `StartupGate`.** Inside, because `CloseGuard.build`
is `widget.child` and its listener registers in `initState`, so a scale that threw while building
would take the guard with it — and a window that cannot flush the open document is the one failure
that stack exists to prevent. Outside the gate, because the startup *error* screen is the thing most
worth being able to read on a small laptop.

**The steps are 70 / 80 / 90 / 100 / 125 / 150, and they were walked rather than argued** (#49). On
the Demand grid at 1280x720 — the densest surface in the app — 100 % shows six and a half of nine
columns and scrolls both ways; 90 % fixes the height and still clips a column; **80 % is where the
grid stops scrolling altogether**; 70 % adds a per-row delete column and about a quarter of the width
in dead space. **60 % shows the same content as 70 %, only smaller**, which is why the floor is 70
and not lower. The ceiling is 150 % because zooming *in* answers a different question — not *will it
fit* but *can I read it*.

**A step is absolute, never relative to the display scaling Windows has already applied.** 80 % is
80 % of the design size on every machine and 100 % is always the app as drawn. _Rejected: dividing
Windows' scaling out_, so that a step means the same amount of content on any display: on a 14"
laptop at 150 % it makes 100 % mean 67 % — the app not at its design size on the very machine this
is for — clamps 70 % at the guard rail, and lands the two useful steps at 53 % and 60 %, past the
floor this walk established. What that rule reaches for is a **default chosen from the screen**,
which keeps the number meaning one thing; that is §12.9's file's business and is settled with the
store.

**There is no Reset.** 100 % is a step in the list, so a Reset item would be a second control writing
a field that already has one — §12.6's rule, arriving where the two cannot even disagree. _Rejected:
Reset meaning fit-to-window_, which would put a second *fit* in the app beside the VSM canvas's own
Fit to Screen, meaning something different, and would have to guess at a content size the app does
not have.

**The chosen scale lives in `window.json`, and the reason is ordering rather than taste** (#48). A
scale read from `app_settings` — where Language, Theme and Date format live, and which needs no
migration to gain a key — could not be applied until the database was open, so every launch would
draw at 100 %, wait out a 178 MB open and whatever migrations it needs, and then snap the whole app
to size. A json file beside it is readable with plain `dart:io` in `main`, next to
`WindowGeometry.restore()`, so **the first frame is already right**. §12.9's *window chrome is not
domain state* is why the file was already there to put it in, and `studiesPaneCollapsed` is the
precedent; the file now has a third writer and still merges rather than overwrites.

*Whether it travels was never a live question*: `flowmap_document.dart` excludes `app_settings` from
every `.flowmap` — *"`app_settings` is the machine's, not the document's"* — so both candidate
stores were machine-local already. A scale is a property of the screen in front of you, and carrying
one to another machine inside a document would be a bug in either.

The value is **seeded into the `ProviderScope` from `main`**, not read by a provider once the tree is
up. The sibling `SidebarCollapsed` starts at a default and corrects itself when the file
arrives — a sidebar that appears and then collapses is a small wrong; an app that does it is every
launch changing size. Setting a scale is optimistic in the same way the collapse is: the app moves now
and the write follows, because making the whole tree wait on a file write is worse than forgetting
by tomorrow.

**A first run measures the screen rather than assuming 100 %.** The work area divided by
`WindowChrome.comfortableSize` — 1600x900, which is not a fourth opinion but #49's walk written
down, since 1280x720 at the 0.8 it measured *is* 1600x900 — smaller axis wins, snapped **down** to a
step, and never above 1.0. *That height is 840 rather than the 900 the walk implies, and the taskbar
is why* (#50): #49 was run in a 1280x720 **window**, while what this measures is the **work area**,
about 48 px shorter on the same machine. At 900 the height term dragged the target laptop to 70 % —
one step below the answer that was actually measured, and the one #49 rejected as a quarter of the
width in dead space. Rounding up would pick a scale the screen was measured as too small for,
and scaling *up* on a large monitor would be guessing at a preference rather than solving a fit
problem, which is how a setting earns a reputation for meddling. So a 14" laptop opens at 80 % and a
1080p desktop at 100 %, and **a stored value always wins thereafter** — docking and undocking never
silently moves a scale someone chose. Measured once per display, on the launch that finds nothing
stored for it.

**One scale per display, chosen at launch** (#56). With one scale per machine, a laptop that first
ran docked opened at the panel's 100 % on its own 14" screen — the cramped case this section exists
for — and the first-run measurement read the *primary*, which on a docked laptop is the monitor even
when the window restores onto the laptop. So `window.json` holds a `scales` table keyed by
`Display.id`, which on Windows is the monitor's PnP DeviceID and survives docking; `Display.name`
(`\\.\DISPLAY1`) renumbers and would not. At launch the scale is read for the display the window is
about to open on, by the rule `restore` places it: the display the stored frame covers most, or the
primary when it lands nowhere. **A display never seen is measured, not handed the last scale used**,
because the last one used is the other screen's. Picking a step writes it for the display the window
is on at that moment. The single `scale` a file from before holds is adopted by the first display it
is read on and removed. _Rejected: switching live when the window is dragged to another display_,
which resizes the whole app under the pointer mid-drag and moves the window's floor with it — the
next launch is soon enough. _Rejected: keeping one scale and only fixing the primary_, which leaves
every docking laptop re-picking its scale by hand.

A hand-edited value that is not a number is treated as absent, which is §12.9's rule for the
geometry fields; one that is a number is clamped. Neither can stop the app opening.

**The control is the percentage at the foot of the sidebar** (#51), beside `SaveIndicator` and for the
argument #37 wrote there: *"where it is always visible and never in the way … belongs to the window
rather than to any one screen."* The sidebar is the only chrome every screen has, so the scale is
reachable from All projects and Settings as well as from a study, and it is nowhere near the VSM canvas's
own zoom buttons in its bottom right corner — two zoom controls stacked in one corner is how a reader
comes to zoom the wrong thing. `SaveIndicator` shrinks to nothing when no document is open, so on the
opening screen the scale stands alone there. Collapsed, the sidebar keeps both, one above the other.

**The number alone, with no icon.** It shares one line with the save state, which has an icon of its
own, and a second glyph beside the figure would be decoration. The cost is real and is paid on hover
rather than permanently: it is the one bare number at the foot and it sits beside a time, so it carries a
tooltip instead of an icon that would explain it to everyone forever. It is written with
`NumberFormat.percentPattern`, so it is `80%` in English and `80 %` in Portuguese and Spanish rather
than a convention invented here (§12.4).

**The window's floor moves with the scale, downwards only** (#50). §12.9's 1100x700 exists because
the canvas and the demand grids cannot lay out below it — and that is a statement about what the
*tree* sees, which the scale now changes. So the minimum becomes `1100x700 x min(scale, 1)`: at 80 %
an 880 px window already gives the tree its 1100, and **FlowMap can finally be half of a 1920
screen**, which was one of the cases that opened this effort. Measured: at 100 % the window still
clamps a 960x600 request to 1100x700, and at 80 % it accepts 960x600 with the whole workspace intact.

*Zooming in does not raise the floor, and the `min(scale, 1)` is that clause.* Proportional in both
directions is the tidier rule and was rejected on a number: at 150 % it would demand 1650x1050, which
is larger than the entire screen of the 14" laptop this effort exists for, so zooming in would have
to either fail or drag the window out from under the reader. Someone who zooms in has asked for
bigger text and accepted seeing less of the model; that is a choice, not a fault to correct. The one
case that does move the window is a reader who shrank it at 70 % and then picks 100 %: the floor they
are now under is re-applied and the window grows, because a window quietly overflowing its content is
worse than one that moved because they told it to.

**A view never gets less than the smallest window leaves it with nothing above it** (#116). The strip
of what cannot run takes its height from the view, and at 150 % the
smallest window has none to give: Production plan ran 22 to
34 px over under it, depending on the language. So the view has a floor, that window's height at
the largest scale less a header on two rows, 355 px. Where less than that remains, the strip
and the view scroll together under the header, and one turn of the wheel shows the whole view. The
banner of a finished run took height the same way until #119; its snack bar lies over the view and
takes none. Everywhere else there is nothing to scroll. The map keeps its wheel, which zooms.
_Rejected: a lower floor for each view_, ten numbers to keep true for the sake of a few pixels'
scrolling. _Rejected: the view alone scrolling under a fixed strip_, which would never show more of it
than the strip had left. `workspace_notices_test.dart` opens every view under it, in the three
languages.

**A wide sidebar does not take that room either** (#138). What the smallest window at 150 % leaves beside a
sidebar of 224 px, 508 px, is the least any screen is known to lay out in, so it is what the sidebar's width is held to
(§12.1). The smallest-window tests run at the widest sidebar each window allows, as well as at 224 and
collapsed.

**`defaultSize` does not change.** 1600x1000 is how large a window to *open*, and `fitSize` already
shrinks it to the work area; the floor was the thing that was wrong. On a 1280x672 work area the
700 px minimum used to win, leaving a window 28 px taller than the screen — §12.9 accepted that
knowingly so the caption bar stayed reachable. That machine now opens at 80 %, where the floor is
560, so the window is simply 1280x672 and the trade is no longer needed.

**The scale is read before the window is placed**, which is why `main` reads it ahead of
`WindowGeometry.restore` rather than beside it: the scale decides the minimum, and the minimum
decides what the default may be fitted into.

**Driven at both extremes in a 1280x720 window** (#52,
`HISTORY.md` §12): seventeen checks over every screen produced **one** layout failure —
Occupation's header squeezes its grid at 150 % (#54). **Fixed without unpinning anything that
fits**: below a pane height of 360 the controls stop being pinned and the pane scrolls as one, so they
leave with the grid but stay directly over the rows they reorder, and the legend moved into the
scroll beside the chart it keys, which it should always have been. Nothing else needed touching, which is the
claim at the top of this section holding up: `run_overview.dart`'s `maxWidth < 1100` branch,
`result_table.dart`'s column widths and the Gantt's label width were never edited and never
misbehaved, because none of them can tell anything changed. **Clipping is not breakage**: the
header's tabs run out of room at 150 % and scroll, because
they were made scrollable long before there was a zoom. The row above the results wraps, and the
*Filter* panel is as tall as the window leaves it and scrolls.

**Windows' own Text size is divided out, at every scale** (#58). The embedder reads
`TextScaleFactor` from the registry and follows it live, and passed through it multiplied with the
app scale, so 150 % at 150 % drew text at 225 % (#57, `HISTORY.md` §12). It is the
opposite of the app scale: it grows the text and not the box the text sits in. So the Flow footer lost
every value, the canvas's step boxes lost rows, and every Delivery Float cell overflowed, with
the same pixel counts at every app scale. Capacity, Demand, the Plan and the Gantt clipped part
numbers and dates **with no error at all**, which no console sweep can find. **Bigger text in FlowMap
is 125 % or 150 % from the control at the foot of the sidebar**, which keeps every proportion #52 proved
and is always in view. `AppScale` therefore sets `TextScaler.noScaling` even at 100 %, where the
rest of it leaves the tree. *Rejected: honouring it everywhere but the canvas* and rebuilding the
boxes to grow. That fixes the overflows and keeps the silent clipping. *Clamping it was also rejected*:
it is the same breakage by fewer pixels. The canvas had a reason of its own, too: its PDF is drawn with no text
scale, so a scaled step box would disagree with the page it prints.

**It is shown at 100 %, and this section's own rule is what decides it.** *"A permanently dead
control is worse than an absent one"* is why the period control is hidden on the tabs it does not
govern — and here it resolves the other way, because this control is never dead and, with no
keyboard shortcut and no Settings row, hiding it at 100 % would make the scale unreachable rather
than merely tidy. **Its layout does not change with the scale**: everything scales together, so in
the tree it is always the same number of logical pixels in the same sidebar, and only its physical size
moves — which is the thing #49's walk already judged.

### 12.11 The look: palette, type and shape

FlowMap wears the **MS Engineering Labs** design system, in light and in dark (#115). The field's
complaint was that the app did not look modern, and most of what dated it was Material's stock
dressing: surfaces tinted towards an accent, pill-shaped buttons, and dialogs with 28 px corners.

`design/tokens.json` is a copy of the system's token file, version `1795899932-4ce8`. The values are
written out in `lib/src/app/tokens.dart`, `theme.dart` puts them in Material's roles, and
`theme_test.dart` reads the file and fails when the two part. The file is not loaded at run time: a
theme has to exist on the first frame.

**Settings offers follow Windows, light and dark**, and neither theme is the lesser one. Every screen is
opened in both by `both_themes_test.dart`.

#### Palette

| Token | Light | Dark | Where |
|---|---|---|---|
| `ground` | `#F6F7F8` | `#0F1113` | the page |
| `surface-1` | `#FFFFFF` | `#16191C` | cards, dialogs, menus, outlined buttons |
| `surface-2` | `#ECEEF0` | `#22262A` | inputs, the chosen one of a set, a dropdown's list |
| `line` | `#D6DADE` | `#2C3136` | hairlines and borders |
| `ink` | `#0F1113` | `#F6F7F8` | text, and the one filled button |
| `ink-muted` | `#58616B` | `#9AA3AD` | secondary text, plain buttons, the map's lines |
| `focus` | `#0F1113` | `#F6F7F8` | the focus ring |
| `danger` | `#B3261E` | `#FF8A80` | errors and destructive actions |

- **Every colour is written and none is derived.** A scheme generated from one accent tints every
  surface towards it, and its secondary hues end up carrying meanings nobody chose. A neutral page
  leaves colour to the things that mean something by it: `FlowStatus`, `OccupationRamp`, the part
  palette and `danger`. None of the first three moved with this change, and neither did the mark.
- **One filled button a view**, ink on ground, and it is the thing the view is for. The rest are
  outlined, or plain text in the second grey. The `+` a link of the map shows is outlined for that
  reason, and fills only while a dragged step would land there.
- **What is chosen is filled with `surface-2`**: a study in the sidebar, a destination, one of a
  `SegmentedButton`'s. There is no accent to write it in.
- **A caution is written in `FlowStatus.warning` and a problem's band is `FlowStatus.critical`**, through
  the scheme's `tertiary` and `errorContainer`. The design system has no token for either, and these
  two states already had a colour everywhere else.
- `ink` and `ink-muted` both clear 4.5:1 on all three surfaces in both themes, which is tested. `line`
  does not and is never text. The system's `steel`, `signal` and yellow are not used: they are for
  graphics and the brand's own logo, and light text contrast is what they fail.
- The page behind a dialog is dimmed to the 54 % it always was, not to the system's `overlay`.

#### Type

**Inter, for every word and number, and it ships inside the app** (`assets/fonts/InterVariable.ttf`,
one variable file, with its licence beside it): FlowMap runs offline, and a font fetched on first use
would be a font missing on a shop-floor machine. A `TextPainter` inherits no theme, so the ones in the
charts and the map name it themselves. A character Inter lacks, such as the `⇄` of a balanced step,
comes from the platform.

The token file's font list names Science Gothic first. The system's README gives it to the words
*MS Engineering Labs* alone, and they appear nowhere in FlowMap, so **Science Gothic is not shipped**.

| Token | Size / line | Weight | Material roles | Where |
|---|---|---|---|---|
| `display` | 64/60 | 600 | `displayLarge` | the share of orders on time (§8.1.3) |
| `h1` | 40/44 | 600 | `displayMedium`, `displaySmall` | nowhere yet |
| `h2` | 28/34 | 600 | `headlineLarge`, `headlineMedium` | a date picker's date |
| `h3` | 20/28 | 500 | `headlineSmall`, `titleLarge` | screen and dialog titles; the figures over the map, at 600 |
| `body` | 16/24 | 400 | `bodyLarge`; `titleMedium` at 500 | form fields but the step panel's, list rows, section titles |
| `small` | 14/20 | 400 | `bodyMedium` | running text, table and grid cells, the step panel's fields |
| `data` | 14/20 | 500 | `labelLarge`, `titleSmall` | buttons, tabs, table headings |
| `label` | 12/16 | 500 | `labelMedium`, `labelSmall`; `bodySmall` at 400 | captions, the sidebar's heading and foot |

- **Running text is `small`, not `body`.** The system is written for pages that are read; this is a dense
  desktop tool whose screens are mostly tables, and 16 px would cost it rows.
- **`label` is only a size here.** The system sets it in spaced capitals in a monospaced face, for
  eyebrows. Captions under figures need the step and not the costume.
- **Figures are tabular from `body` down**, on the text style rather than table by table, so no column can
  forget to ask. Titles keep proportional figures.
- The labels inside the drawn charts keep their own sizes, 8 to 10 px. They are part of a drawing's
  geometry, not of the page. **So are the map's words, and there the size follows the zoom**: 22 or 12.5 on
  the drawing, so that what is on the screen is 11 px or more on any map as it opens (§5.4).

#### Shape

- **Square unless it is a control or a card**: 2 px on buttons, inputs, menus and tags, 6 px on cards and
  dialogs. A chart's mark, a swatch and a matrix cell have none. A bar in the Gantt keeps the 1 or 2 px it
  is drawn with.
- **No shadow and no elevation tint, anywhere.** Two layers are told apart by a step in the surface and a
  `line` round the upper one. A `DropdownButton`'s list can have no border, so it takes the raised step.
- **The focus ring is 2 px of `focus`, 2 px clear of a button's edge.** A field thickens its own border
  instead: grid cells stand closer together than a ring would need. A `SegmentedButton`, such as Demand's
  *Parts | Sequence | MM3*, has no ring: its focused segment shows only Material's faint tint, and so does
  a tab. **A row of the sidebar wears its ring inside its edge**, with the menu on a study's row: the rows
  touch, and the list would cut off a ring that stood clear. **The sidebar's own edge has a line and no
  ring**: 2 px of `focus` over the hairline, with the keyboard on it, under the pointer and while it is dragged.
- **Material's switch keeps its round track.** It has no shape to set, and one stands in the app.

#### Motion

The app's own durations are 120 to 200 ms, on a curve that does not overshoot. What is dragged, the sidebar's
edge, is under the pointer and has none. A page fades in and a menu
opens, each in 160 ms. The ink ripple is off, being over half a second of it; what is pressed still
darkens.

Three things keep Material's own timing, outside that range:

- **A dropdown's list, 300 ms.** It cannot be set.
- **A change of tab, 300 ms**: the underline's slide, which does not stretch, and the pages under
  Resources. Each tab controller could be given a duration, and none is.
- **A snack bar, 250 ms.** Each call could be given a duration, and none is.

A `DropdownButton`'s shadow and a `PopupMenuButton`'s timing have no theme either, but each call can say
them, and `theme_test.dart` fails one that does not.

---

## 13. Exports

- **PDF — VSM map**: vector, text-selectable, honouring the current data-source and period
  selection, with the footer metrics band.
- **PDF — study report**: map, takt schedule, workcenter schedules, demand summary, occupation and
  operator tables.
- **PDF — simulation report**: input snapshot summary, OTD/float/lead-time metrics, bottleneck
  ranking, late-order list.
- **Excel**: any grid in the app, plus per-order simulation results for pivoting.

All exports stamped with app version, project/study name and run timestamp.

**Each is built on a background isolate** (#74), and three rules come with that:

- **Every date is worded before anything is sent**, and so is the way round an Excel date goes, so a
  workbook's cells are made first and only packed there. `intl` keeps its date names in a global, and
  an isolate has globals of its own, where no language is loaded and any date is an error. _Rejected:
  loading them there too._ Flutter replaces them with its own while the app runs, so the file could
  spell a date in a way no screen does. Durations and words need no such names: the flow map's are
  worded where they are drawn, from the same `AppLocalizations`.
- **What is sent is named**, never whatever a closure happens to have around it: a `BuildContext`, a
  provider or a database handle cannot cross. The fonts are loaded first and go along as bytes,
  because an isolate has no asset bundle.
- **The window is covered until the file is ready to be named.** The app stays awake, so a second
  click would land and ask for a second file. Half a second in, a bar says that the first one did,
  with words under it, because a bar alone tells a screen reader nothing.

The simulation report of the shipped example held the app for 64 ms and now holds it for 4, its flow
map for 9 and now 1, and a plan of 2,000 orders for 62 and now 15, all in a debug build.

### 13.1 The production plan, in Excel — as built

`.xlsx`, one sheet per study, a header row, §8.5's fifteen columns, built from the same `StoredRun`
the table renders — so the file and the screen cannot disagree about what the run did (§7.10). A
planner merges it into their own system, which no PDF allows.

- **Dates as dates and durations as durations**, never the strings the screen shows. A column of
  `9.1 d` sorts `1.2 d` after `10.4 d` and pivots into nothing, and being able to do arithmetic on
  the other side is the whole reason this is a spreadsheet rather than a printout. Need date and
  material date are dates with no time of day, because none was ever entered for them; Order Start
  and Order End carry the instant, which is *more* than the table shows — fifteen columns leave no
  room for a clock and a file has no such constraint, so the two agree about the moment and the file
  says more of it.
- **And each of them carries a number format**, taken from §12.4's `DateStyle`. A typed cell with no
  format is rendered by whatever the *viewer's* Excel defaults to, which is how a column of genuine
  dates reaches a planner reading `45 872` — so being typed correctly was necessary and not
  sufficient. The pattern is derived from the same object the screen renders with, so the file says
  the date the way the app that produced it does; the two Order columns append `hh:mm`, 24-hour.
  A blank cell is left unformatted, since giving it a date format would claim it holds a date.
- **A duration is a number of days, not a clock reading.** Excel's own duration is a fraction of a
  day shown as a clock reading, and a clock starts again at 24 — so a thirty-hour lead time would
  read `06:00:00`, silently a day short, in a column meant to be averaged. Every figure in these
  three columns runs to days. A day is 24 hours, which is what §17.4 calls a day for a headline
  figure, and the unit is in the heading because a column has one where `formatAdaptiveDuration`
  picks one per value. Not rounded: the value is the stored seconds ÷ 86 400, shown in the format
  `0.00`. Order numbers and batch sizes are shown in `0`.
- **A value the run did not record is a blank cell, not the dash the table shows.** A dash says
  "this run predates the column" (§16.13) to someone reading; in a column about to be pivoted it is
  text, and text in a number column is what turns the pivot into a mess. Blank is the same statement
  in the file's own language. An empty string goes the same way, so the two ways of saying nothing
  do not both appear in one column.
- **Written by the app itself** (#63, `xlsx.dart`), as the only kind of sheet it has to write. The
  package that did it, `excel`, was last released in 2024 and held `pdf`, `archive` and `xml` at old
  versions. Column widths are left at the spreadsheet's default, as they always were.
- **The stamp is its own sheet**, carrying the build label, the generation timestamp, the project
  name, the run label and any dispatch overrides (§7.4). Above the header it would put the header in
  row 2 and break exactly the pivot the export exists for. It also maps each study to the sheet it
  went to, which is not decoration: a sheet name is capped at 31 characters and cannot carry
  `: \ / ? * [ ]`, so two long study names can reach the workbook shortened and near-identical, and
  the stamp is the only place the full name survives. Duplicates are suffixed rather than dropped.
- **The button sits beside the plan**, not on the tab's chrome: the plan is one of several tables on
  that view, and a project-level export button would not say which one it takes.

_Rejected: a PDF of the plan._ §13 reserves PDF for the full simulation *report*, and a standalone
plan PDF pre-empts a document that does not exist yet. Thirteen columns landscape is tight in any
case.

_The Gantt does not export._ A chart spanning months has to be paged across sheets or scaled to
illegibility, and it is the hardest of the three to print well.

---

### 13.2 The two PDFs, and what they share — as built (v2.1, #27, #33)

**One header, one embedded font, one geometry.** Both PDFs open with `pdfHeader` — the mark, the
title, what it is of — and close with the build stamp. The mark and every VSM symbol are traced
through a `VectorPen`, which the canvas and the PDF each implement, so the printed map and the
screen share their shapes rather than approximating each other.

- **The VSM PDF drew no symbols before this**, and generating it and inflating its content stream
  showed why: 0 image XObjects, 0 curves, the material-flow arrow was the character `>`, and the
  inventory triangles `▽`/`▲` did not draw at all, because the document declared **Helvetica under
  `WinAnsiEncoding`, not embedded** — which also dropped the em dash, silently. Accented Latin
  survived, which is why the trilingual text never showed it.
- **Roboto is embedded, with DejaVu Sans as the fallback** for the two characters Roboto lacks and
  the app prints: `⇄`, the balanced mark, and `→`. They were found by checking every rune of all
  three ARB files against the fonts, and that check is a test, so a new string with a character
  neither font has fails the build instead of vanishing from a page.
- **The simulation report is §13's list plus the occupation chart**: the headline and metrics card,
  the inputs (span, studies with WIP cap and start buffer, mixed dispatch rules), the ranking by
  queue time, the chart on `chartScaleFor`'s scale, and every late order worst-first — an order that
  never delivered ahead of any late one, because §8 counts it as late and a list that dropped it
  would be shorter than the headline. It reports **the slice**, as the plan's Excel button does.
  Demand is one colour on paper, because a greyscale printer cannot keep four segments apart; a
  month over its capacity is drawn in the error colour.

_Rejected: rasterising the canvas._ It reverses §13's vector choice. _Rejected: a font alone._ It
fixes the dropped characters and leaves the symbols typed. _Rejected: the float matrix in the
report._ Its rows are ranks, ragged per month and not comparable across them.

### 13.3 The first data load — as built (v2.1, #33)

**No splash, because there is no gap.** `main()` never opens the database and the window stays hidden
until its first frame. The wait that exists is the first query — opening the file, copying it aside,
migrating — and it is the one moment that can fail. `StartupGate` asks that query once, before any
screen does: nothing for 700 ms, then the mark and *Opening your data…*, and on failure a screen with
**three actions and no stack trace** — open the data folder (the log and the pre-update copy are
both there, and the copy is named), copy the details, try again. _Rejected: a Restore button_, for
#28's reason, which is stronger on this screen.

## 14. Scale target

Design target: one plant, ~50 workcenters, ≤10 studies of ~10 steps, ~500 parts, ~2000 orders over
a 1–3 year horizon. A run is well under a second; grids need only ordinary lazy lists. The
simulation still runs on a background isolate so the UI cannot freeze, as do saving, opening (§2),
importing (§9.1) and exporting (§13). Treat 4× these numbers as
the "must not fall over" ceiling.

**Measured, on `tool/engine_bench.dart`** (#71, 2026-12-23): 2000 orders through 10 steps, each a pool
of 5 workcenters, released faster than one of the pools can take them, so about 600 stand waiting on
average. Compiled, on Linux; medians, except that the 129 s was run once:

| | before #71 | after |
|---|---|---|
| 2000 orders | 10.0 s | 0.34 s |
| 8000 orders, the ceiling | 129 s | 0.75 s |

Nearly all of it was looking for work: every free workcenter was held against every waiting order after
every event. Each lane now keeps its own order (§7.4), so the cost follows the events again (§7.1).

**What was left was mostly the monthly capacity** written at the end of a run (§8.4.1), which follows the
workcenters and the years they are scheduled for, not the orders. It is all local `DateTime`, so it is
dearer where those are: with `TZ` unset, Linux looks the zone up again for each one. #72 took most of
that out (§16.9), measured old beside new on 2026-12-24:

| | zone | before #72 | after |
|---|---|---|---|
| capacity, 50 workcenters × 20 years | `TZ=UTC` | 1.4 s | 0.06 s |
| | `TZ` unset | 6.0 s | 0.16 s |
| capacity, 50 workcenters × 3 years | `TZ=UTC` | 0.22 s | 0.01 s |
| | `TZ` unset | 0.91 s | 0.04 s |
| 2000 orders, the whole run | `TZ=UTC` | 0.33 s | 0.19 s |
| | `TZ` unset | 1.2 s | 0.6 s |
| 8000 orders, the whole run | `TZ=UTC` | 0.62 s | 0.69 s |

The whole run now also walks every order's theoretical lead time, which used to follow it on the
isolate the app draws on. At 8000 orders that costs a little more than the capacity gave back. Windows
has not been measured.

**The result tables are the exception to "ordinary lazy lists", and knowingly so.** A `DataTable`
builds every row, so a 2000-order production plan constructs 2000 rows to show the seven that fit
§12.6's pane. That was true before the pane existed; what the pane changes is that it now *looks*
lazy. Left alone deliberately: real runs are tens of orders. It was also left because the run that
would produce 2000 of them missed the target above, so the engine that feeds the table came first; that
half is done.

---

## 15. Correctness

- Pure-function tests for the calendar (shift boundaries, midnight crossing, breaks, exceptions),
  equivalency, occupation and theoretical lead time, each with hand-computed expected values.
- **Golden scenarios**: small studies whose complete simulation output is committed as a fixture,
  so any engine change that moves a number fails loudly.
- **In-app explainability**: every derived figure expands to show its inputs and formula —
  `Occupation 112 % = 1 340 h required ÷ 1 196 h available`. This is what lets an engineer defend a
  result in a meeting, and what makes a wrong input findable in the field where no one is watching.
- **A live-data check whose claims survive being used.** `live_db_check_test.dart` runs by hand
  against a copy of the real database, and its per-version claims accumulate rather than being
  replaced. The trap it keeps falling into is asserting a fact about *the moment a migration ran* —
  "no stored run claims a takt", "every zero-changeover node still has a null setup" — which stops
  being true the first time somebody uses the feature that migration shipped, and then fails as
  though the schema were broken. Twice now (§16.21, §16.22). **The durable form is the ordering**:
  every run that answers a new column is newer than every run that does not, which ordinary use can
  only reinforce and which only a backfill can break.
- **A provider container where the question is *when*, not *what*.** A repository test calls
  `assembleRun` and gets the right answer; it cannot say whether the app would have asked. The caches
  in between are hand-written watch lists, and a watch list is correct the day it is written and
  silently short a year later — which is exactly how a workcenter's type came to reach the map and
  not the run (§6.2.1). So a `ProviderContainer` over a real in-memory database, an edit written
  through the ordinary repository, and the cache asked whether it noticed. Two rules it costs to
  learn and cheap to state: **an unlistened provider is never recomputed**, so a container test with
  no `listen` passes whatever the wiring does; and a provider fed by a stream **answers empty
  first**, so a starting state has to be settled for exactly as the state under test is.

---

## 16. Build order

| Milestone | Contents |
|---|---|
| **M1** ✅ | Resources, shift patterns, calendar engine + its test suite. Everything downstream is wrong if this is. |
| **M2** ✅ | Project, studies, flow canvas, takt & workcenter schedules, PDF map export. |
| **M3** ✅ | Demand grids, Excel import, flow equivalent, MM3, Summary/occupation. |
| **M4** | Simulation engine, run storage, metrics, bottleneck views. |
| **M5** | Reports, run comparison, templates & binding, polish, drop. |

Every milestone ends in an app that runs and does something useful, so the model is validated
against real data long before the engine is written.

### 16.1 M1 as built

Shipped in M1: the app shell (left rail, four destinations, two of them placeholders), the
diagnostics log and its three error channels, window geometry persistence, the Drift schema at
`schemaVersion` 1 with its seeds, the Resources area (plant tree, pools, shift patterns,
workcenter types), and the calendar engine with 76 tests.

The calendar's public surface — the seam everything downstream calls:

| Member | Answers |
|---|---|
| `openTimePerWorkingDay` | nominal capacity of an ordinary day (§6.1, occupation) |
| `intervalsStartingOn(date)` / `openTimeOnDate(date)` | that day's shifts and their capacity |
| `isOpenAt(t)` | is this workcenter running at that instant |
| `nextOpen(from)` | when work could start |
| `openTimeBetween(from, to)` | capacity in a window (occupation, utilization) |
| `advance(from, work)` | when `work` of open time finishes (lead time, simulation) |
| `retreat(until, work)` | when `work` of open time would have to begin (added in M4; nothing in the app calls it since the cold start moved to `stretchesBefore`) |
| `stretchesBefore(until)` | the open time before `until`, latest first, cut where a rate can change (§7.9's cold start) |
| `openWindowFrom(from)` | the open window containing or following `from` (§7.1's dispatcher, M4) |

`advance` and `nextOpen` throw `StateError` rather than looping if the calendar can supply no
open time within ten years — the simulation's abort guard (§7.8) depends on that failing loudly.

### 16.2 M2 as built

Schema v2 (migrated in place on an existing v1 install), the project layer, the study workspace,
both schedule editors, the VSM canvas and PDF export. 144 tests.

The seam that joins M1 to project data is `ProjectCalendars` — the only place a `WorkingCalendar` is
built from a project's data. (The two shift-pattern screens build one from the pattern alone, to show
what it is worth.) It joins the plant's shift pattern, the workcenter's staffing over time,
and the project's exceptions narrowed to that workcenter. (Shipped as one read of the database per
workcenter; §16.25 reads the project's once.)

Decisions taken while building it:

- **A workcenter's line is where it is drawn, not what owns it.** The resource tree is
  Plant → Cell → Line → Workcenter, but studies on different lines must be able to share a
  workcenter (§7.7). So the plant owns it and the line is a filing arrangement; deleting a line
  leaves its workcenters on the plant rather than destroying them. (Shipped as a single
  `homeLineId`; §16.7 replaces it with a set.)
- **Supplier and Customer are fields on the study, not nodes.** They carry no data and take part in
  no calculation, so a row for each would be a row that can only ever be renamed.
- **Calendar exception ranges are expanded to one row per day** on entry, so every lookup
  downstream is a map hit rather than an interval search.
- **`CalendarExceptions.scopeId` is `''` for plant scope, not null.** SQLite treats NULLs as
  distinct in a UNIQUE constraint, so a nullable column would have allowed two plant-wide
  exceptions on the same day — the exact duplicate the key exists to prevent. Caught by a test.
- **The PDF re-renders the same `FlowView` through the `pdf` package's own layout**, rather than
  replaying canvas pixel geometry. Same model, same numbers, but it page-breaks and keeps text
  selectable, which a transplanted pixel layout would not.
- **`Occupation` shows a dash until M3.** It needs demand to divide into capacity; a zero would be
  read as "idle".
- The data-source selector offers all three sources but disables the two that need the demand
  table, so the shape of the choice is visible from the start rather than appearing later.

### 16.3 Schema v3, from field feedback

- **A workcenter has one name, not a name and a code.** Both fields were filled with the same
  value in practice, and every picker showed it twice. `workcenters.code` is dropped by a table
  rebuild; the name is what the process box is labelled with.
- **"Add existing" puts a workcenter under a line in the tree.** A plant-unique name meant the
  only way to show `CLD-01` under a second line was to invent a second name for it — which read
  as "I can't use the same workcenter in two flows". The workcenter still belongs to the plant and
  any study could always target it; this makes that visible instead of implied.
- **Never call an extension getter through `dynamic`.** The footer read `takt.unit.name` off a
  `dynamic`, and `Enum.name` is an extension, so it resolved statically and was absent at runtime:
  the flow screen greyed out the moment a takt was saved. Unit labels now come from exhaustive
  switches the compiler checks (`common/unit_labels.dart`), with a regression test. The
  diagnostics log caught this one exactly as §15 intends — a release build shows a blank panel and
  nothing else.

### 16.4 Schema v4, and the second grey window

- **A fixed inventory wait stores its unit** (`flow_nodes.inventory_unit`), so `2 days` reads back
  as `2 days` rather than `48 h`. Unlike a takt, this `days` is a plain 24 hours — resolving it
  needs no workcenter — so it is a separate enum (`DurationUnit`) from `TaktUnit`, which makes the
  two meanings of "day" impossible to confuse. Changing the unit in the editor converts the number
  rather than reinterpreting it.
- **Never put a `Spacer` in `AlertDialog.actions`.** Actions lay out in an `OverflowBar`, which is
  not a Flex, so a `Flexible` child throws `_OverflowBarParentData is not a subtype of
  FlexParentData` on mount — the node editors were a blank grey dialog. Move and delete now live in
  the dialog's *content*, which is a Column.
- **The node dialogs are pumped in a widget test.** Both UI crashes so far were mount-time failures
  invisible to unit tests and silent in a release build. The test caught a third defect on its
  first run: both dialogs overflowed vertically and now scroll.
- **A guarded `addColumn`, exactly as DATA.md predicts.** The v2 step's `createTable(flowNodes)`
  builds from the *current* definition, so a v1 database arrives at the v4 step already carrying
  `inventory_unit` and the plain `addColumn` failed the whole upgrade. It is guarded on
  `from >= 2`; the next column added to `flow_nodes` needs the same guard.

### 16.5 Schema v6, the demand table

Three tables, additive, so the migration step is unguarded `createTable` at any starting version —
unlike the two `addColumn` steps above, which a v1 database reaches with the column already present.

- `demand_parts` — part number and description, unique per study.
- `part_process_times` — `(part, target) → seconds`, **per piece** (§7.6). The primary key is the
  pair; there is no id, because a cell has no identity beyond which part and which step it is.
  `target_id` carries no foreign key, for the reason `calendar_exceptions.scope_id` does not: it
  points at a workcenter *or* a pool, and one column cannot reference two tables.
- `demand_orders` — the sequence, dense and zero-based like the flow spine, with batch size, need
  date and an optional material date.

Decisions taken while building it:

- **Deleting a part deletes its orders through the repository, not the cascade.** The foreign key
  would have left holes in the sequence, and a sequence with holes is one the release slots (§7.2)
  cannot walk and MM3 (§6.3) cannot average over.
- **`demand_orders` has no notes column.** It was written and then removed before it shipped:
  nothing writes it, the order number already carries "their own reference", and §17.5 is the
  argument against keeping a field ahead of the UI that would justify it.
- **A Drift stream inside a widget test leaves timers pending.** Disposing a `StreamProvider` over a
  Drift query schedules a zero-duration timer, and the test binding asserts on `!timersPending`
  after the tree comes down — the test hangs rather than failing. The Demand tab's mounting tests
  override the providers with plain values instead; what the writes do is proved against a real
  in-memory database at the repository level, where there is no `fakeAsync`.

### 16.5.1 Schema v9, from field feedback

- **An order has no order number.** It shipped in M3 and was work for nothing: a simulation
  identifies an order by the row it is, the planner already holds a works order number in their own
  system, and retyping it bought nothing any calculation reads. Dropped by a table rebuild, guarded
  on `from >= 6` for the reason §16.4's guards exist — the v6 step builds `demand_orders` from the
  *current* definition, so an older database never had the column.
- **A part carries the customer's project** — their programme or contract, not the FlowMap project
  the study sits in. Shown beside the part number in both grids and read-only in the sequence,
  because a project belongs to the part and two rows of one part must not disagree about it. Part
  numbers stay unique per study; if the same number recurs across two customer projects that key
  has to change, and it is worth deciding deliberately rather than discovering.

  **v10 made that change, and v14 reversed both** (§9.3, §16.15): the project is a label on the
  *order* now, and a part number identifies one part. The closing sentence above turned out to be
  the right instinct pointed the wrong way — the recurrence it worried about is the normal case, and
  the answer was to stop keying on the project rather than to key harder.
- **MM3 shows the part's equivalence and the slot's load as two columns.** They were one, headed
  "Equivalent", carrying `eq(part) × batch` — so §6.2's quantity, which belongs to the part and does
  not move, appeared to drift between orders. Reported from the field as a calculation bug; it was a
  labelling one. MM3 still averages the slot load (§18.7), which is the figure levelling is about.
- **Arrows stop at a buffer's triangle, not at its slot.** An inventory node occupies a full node
  width so the spine stays evenly spaced, but draws a 56-pixel symbol, and the connectors were
  running to the empty slot edge — which left a gap either side and made the triangle look off
  centre. The triangle now also sits *on* the spine rather than above it, with its labels beneath.
- **A pool's process box is marked `#N`.** A reader comparing two boxes has to know which one is
  four machines; it was only in a tooltip.

### 16.6 M3 as built

Schema v6, the demand layer, the two data sources that read it, MM3, the Summary, the spreadsheet
import, and the two things §17.5 listed as built-but-unreachable. 350 tests.

The seam M3 adds is `DemandTable` — the study's parts, the flow's steps as columns, and the times
between them. Everything downstream reads it: the map's two demand data sources (§6.2), MM3 (§6.3),
the Summary (§8) and, in M4, the engine.

Decisions taken while building it, beyond §9.1, §9.2, §6.2 and §8.4:

- **Splitting `processTime` from `equivalentProcessTime` closed a provider cycle the long way
  round.** With the map reading demand to show a real part, `demandTableProvider` could no longer
  read `flowViewProvider` for its column headers. Both now derive a header from one
  `flowStepTitle`, so a step renamed on the map still renames its column, and the dependency runs
  one way: `mm3 → flowView → flowDemand → demandTable`.
- **`FlowStepView.openInPeriod` is computed where the calendars already are.** Occupation's
  denominator is a walk of real dates across the whole span, not a working-day count times a daily
  figure; computing it in `buildFlowView` means the Summary and the process box divide by the same
  hours by construction.
- **A pool-scoped calendar exception is expanded to its members on entry.** The schema's scopes are
  plant, line and workcenter, and a pool is a name for a set of workcenters rather than a fourth
  kind of place — so the picker offers pools and the repository stores one workcenter-scoped row
  per member. No migration, and every lookup downstream stays a map hit.
- **The mounting tests paid for themselves three times.** The Import button pushed the Demand
  header past the bottom of a short window; the import dialog read localizations in `initState`,
  which is an assertion failure and a blank grey panel in release; and a Drift stream inside
  `fakeAsync` leaves timers pending that the binding fails on after the tree comes down, which is
  why the tab tests override providers with plain values instead.

### 16.7 Schema v7, from field feedback

- **A workcenter is filed under a *set* of lines.** `workcenters.home_line_id` allowed exactly one,
  so "add existing" to a second line was a move, not an addition — and a workcenter shared by two
  lines, the case §7.7 exists for, could not be drawn. Replaced by `workcenter_lines`, a plain
  join table. The editor offers checkboxes rather than a dropdown, since a single-choice control is
  what made the removal silent.
- **The migration harvests `home_line_id` before any step runs, not in its own step.** The v3 step
  rebuilds `workcenters` from the *current* Dart definition, which no longer has the column — so on
  a v1 or v2 database it is already gone by the time the v7 step is reached. The rebuild that drops
  it is then guarded on `from >= 3`, the mirror image of the `from >= 2` guards in §16.4. Both
  directions of this trap have now been paid for once.
- **A v6 fixture was added to the migration tests.** v1 and v2 both reach v7 with the column already
  dropped, so neither of them exercised the branch a real user upgrades through. DATA.md asks for
  one fixture per version that has been on someone's machine, and v6 is the one that shipped.
- **A dialog's Save button must derive from its controller, not remember alongside it.** The name
  prompt cached its validation error and called `setState` only when that error *changed*, so
  typing a good name into an empty field rebuilt nothing and Save stayed disabled — every resource
  the prompt creates could only be saved with Enter. It is now built inside a
  `ValueListenableBuilder` on the controller, which leaves nothing to forget to refresh.

### 16.8 M4, first slice

The engine's inputs and the two walks it needs before it can start. No event loop yet, no storage,
no UI.

- **`SimStudy` and friends carry no Drift handle.** A run is assembled from the database once and
  then handed to a pure engine — which is what lets it be driven from a three-line test and, when
  the UI lands, from a background isolate (§7.1), because an isolate can only be passed things that
  hold no database connection.
- **The resource model is one workcenter per workcenter**, however many studies point at it (§7.7).
  That is the whole reason a run is a plant-level object rather than a study-level one.
- **A buffer's wait is resolved before the run.** A quantity buffer is `pieces ÷ batch × takt` (§5.5) and
  which takt depends on the period — a question the map already answers. The engine is handed a duration
  and does not ask where it came from.
- **`WorkingCalendar.retreat` is the mirror of `advance`.** A run began at the first order's need
  date minus its theoretical lead time (§7.8), and "minus" there is a walk, not a subtraction. The
  cold start has since moved to `stretchesBefore`, because what a step costs depends on where it
  begins (§7.9), and nothing in the app calls `retreat` now. The walk it does:
  taking fifteen open hours off a Monday morning lands on the previous Friday, not on the Saturday.
  Tested as a round trip — `retreat(advance(t, w), w) == t` — across the ABC pattern, whose
  overlapping night shift is exactly where a naive reversal would drift.
- **Availability and rework are read at the day the step starts**, not once for the run, because a
  walk may cross a schedule boundary. `effectiveProcessTime` has been waiting in the calendar
  feature since M1 for this one caller (§17.5).
- **The engine's occupancy and the Summary's occupation are the same arithmetic from two ends.**
  Inflating a step's time by `(1 + rework) ÷ availability` and spending open time gives exactly
  `required ÷ (open × availability)`, for a changeover too since #70 (§4.4). §7.6 reads as though rework
  should inflate changeover too; it does not, here or in §8.4, because rework is a loss on the work a
  *part* requires (§6.1).

### 16.9 The event loop, and what it cost to make it fast

The engine as built: a binary heap of timestamped events, one shared resource model, and a settle
pass that starts whatever can start.

- **All events at one instant, then one settle.** Dispatching after each event in turn let whichever
  arrival happened to be dequeued first take a free workcenter — so the queue's insertion order beat
  §7.4's rules, and two studies releasing on the same slot ignored their priorities. Caught by the
  test for exactly that. An event may schedule another at the same instant; that is picked up by the
  same pass, not left for the next.
- **The dispatch decision is made when a workcenter actually opens**, not when it goes idle. A server
  with work but closed schedules a wake at its next opening and chooses there, so an order arriving
  overnight is not beaten to the shift by one that merely queued first.
- **Free workcenters are tried least-busy first, then by name** — §3.1's pool tie-break, and the reason
  a run of the same inputs cannot reorder itself.
- **Every ordering falls through to keys that cannot tie**: arrival, then need date, then
  sequence number, then order id. The second key was the study's priority until v28 (§16.24).
  Determinism is not a nice-to-have here (§4.4) — the output is a headcount decision.
- **The first order of a run never pays a changeover** — _true when this was written, reversed in
  v17._ Cold start meant no previous order and §7.6 charged only for a *different* part number. It
  now charges unless the part **repeated**, so an empty workcenter pays in full: it is set up for
  nothing. Kept here rather than deleted because the reversal is the point — the old rule was a
  special case, and removing it is what let §7.6 become one sentence.
- **The engine's occupancy and the Summary's occupation are the same arithmetic.** Inflating a
  step's time by `(1 + rework) ÷ availability` and spending open time equals `required ÷ (open ×
  availability)`. _From v17 to #70 availability did not touch the setup, and this said that matched §8.4.
  It did not:_ §8.4 divided the changeovers by the derated hours all along. Now both charge it (§4.4).

**Performance.** The first working version took **6.2 s** for §14's target of 2000 orders through 10
steps — against a stated "well under a second". Measured rather than guessed at, and the cause was
not in the engine at all:

- **A local `DateTime(y, m, d)` costs ~13 µs on Windows; its UTC twin costs 0.03 µs**, because every
  local construction asks the OS for a zone offset. `dateOnly` is the hottest call in the app.
- Memoising it — verified against each day's real `[midnight, next midnight)` range, so a 23- or
  25-hour daylight-saving day is still exactly one day — and memoising a day's shift windows on the
  immutable calendar took the same run to **2.8 s**, with no behaviour change and all 91 calendar
  tests still passing. An instant given in UTC is on the **local** day that holds it: a first lookup
  used to read the UTC fields and a repeated one the cached local day, so the two could differ.
- Routing `_nextDay`/`_previousDay` through the same cache was tried and **made it worse** (4.4 s):
  the previous-day lookup lands in a different cache slot and thrashes it. Reverted.

2.8 s is measured under `dart run`'s JIT; the shipped build is AOT and the run happens on a
background isolate (§7.1), so nothing freezes. It was short of §14, and the remaining cost was
the same one: local `DateTime` arithmetic throughout the calendar. Closing it properly means working
in epoch integers inside `WorkingCalendar` and converting only at its edges — a real refactor of the
most heavily tested code in the app, worth doing deliberately rather than in the margins of building
the engine. Recorded here so the next person starts from the measurement rather than from the guess.
Those runs barely queue. One that does spent its time in dispatch instead, until #71.

**The capacity written at the end of a run was the same cost again**, once for every workcenter over
every year it is scheduled for (§14), and #72 took most of it out without that refactor:

- **A whole date is not walked.** What it offers follows from the crew on it and the crew on the date
  before, whose night shift reaches into it, so a calendar works each pair out once from the clock
  readings, for open time and for operator time. Only a date the span cuts, the date of a
  change of clocks and the one before it are still read off real instants.
- **Every workcenter shares its midnights.** Fifty calendars over twenty years ask about the same seven
  thousand dates, so the engine builds those once and hands them to each.
- **A period holds the instants it runs between**, so finding the one in force on a date compares
  numbers and builds no date.

_Rejected: one result shared by the workcenters whose calendars are the same._ It would do nothing for
the plant where each is different, which the three above serve as well.

**§14 has the later figure, and it meets the target**: 0.19 s for 2000 orders, compiled, on Linux with
`TZ=UTC`. The 2.8 s here is the JIT on Windows, where local dates are dear, and Windows has not been
measured since.

### 16.10 M4, as built: storage, assembly and the tab

The engine had nowhere to put a run and no button to press. Schema **v11** adds six tables, and the
Simulation tab (§12.1) is the first thing in the app that can start one.

- **Nothing a run stores points at a study, a part or a workcenter with a foreign key**, and the
  names are copied in rather than joined to. That is the whole point of §7.10: a run has to stay
  readable after the plant beneath it is edited, and a cascade from `studies` would destroy the
  evidence exactly when someone re-scoped a study to find out why last month's run said what it
  said. The one cascade that is right is from the project, which owns the run outright.
- **Each order's theoretical lead time is stored with it.** It is the one figure §8 asks for that
  needs the *plant* rather than the result — §7.9 walks it through calendars that may have been
  edited since — so it is frozen at the moment of the run like the names are.
- **A stored run and a fresh run report through the same function.** `theoreticalLeadTimes`, which
  needs the plant, is walked by the engine as a run ends, and `summariseRun` needs only what is
  in storage. What a run reports therefore cannot drift from what it reported when it was made,
  which is what M5's run comparison rests on.
- **Enums are stored as plain names, not `textEnum`.** Drift's typed version throws on a value it
  does not know, so a single run written by a later build would stop an older one from opening the
  list at all. The repository parses and falls back to the default.
- **The run is assembled twice.** §7.2 reads a study's first takt, and the working day behind it, at
  the study's own start, and §7.8 puts that start a theoretical lead time before its first need date —
  which cannot be walked until the study has been assembled. So the first pass uses the need date, the
  plan it produces gives each study's real start, and the second reads both there. There is no third:
  chasing a fixed point would be the mid-flight re-cadencing §18.3 rules out (§7.7).

  **What the second pass settles is smaller since §7.9**: the engine reads the takt at each slot from
  the schedule it was handed, so a run spanning a change no longer depends on this pass to notice
  one. What it still fixes is each workcenter's working day and the takt a study reports as its first
  release's, both at the study's own start (#84).
- **Readiness is carried per study, and `canRun` requires all of them.** "A step has no workcenter"
  is not actionable until you know whose step it is, and a run the user asked for over three studies
  that quietly ran two would report a plant that was never contended for (§7.7).
- **Simulate is disabled by the same pass that would have built the run.** There is no second
  opinion about whether it is ready: `SimRunInput.canRun` gates the button, and the notifier behind
  it checks the same value rather than trusting the caller.
- **The tab opens on the run that was last made.** Most of what storing a run buys is that closing
  the app is not the same as throwing the answer away.
- **Simulation sits in the same tab strip as the five study tabs**, but switching studies does not
  throw the reader out of it — the other five reset to Flow, as they always have, and Simulation is
  not about the study that was just switched away from.

### 16.11 The upgrade that could not be replayed

Running the built exe against the developer's own database — the first time any of M4 had been
driven by hand — found the app unable to open it at all. `user_version` said **6**; the tables said
otherwise. `workcenters` had already been rebuilt by the v7 step and lost `home_line_id`,
`workcenter_lines` existed, `workcenter_types.icon` existed — while `demand_parts` and
`demand_orders` were still in their v6 shape.

**A migration cannot run inside a transaction.** `alterTable` needs foreign keys off, and SQLite
refuses to change that mid-transaction. So a step that throws leaves the database *part* upgraded
with its counter unchanged, and every later open replays from a number that no longer describes the
tables. Here the very first thing `onUpgrade` did was read `workcenters.home_line_id` — a column the
interrupted run had already dropped — so the replay died before it could reach the steps that were
genuinely outstanding. One interrupted upgrade had locked the user out of their own data
permanently, and no amount of restarting would help.

**Every step now asks the database what it has rather than inferring it from `from`.** `hasTable`,
`hasColumn`, `ensureTable` and `ensureColumn` make a step that has already run a no-op instead of
an error. They are in `migrations/schema_questions.dart`, beside one file per step. That also retires
the `from >= 2` and `from >= 6` guards this replaces: those were the same lesson, learned one column
at a time and re-derived by hand each time a column was added, and they could only ever express what
a *complete* earlier upgrade would have left behind.

The fixture for this state is in the migration suite beside the version fixtures, because it is not
a version — it is the shape an interrupted upgrade leaves, and it is the one that was actually on a
machine. The real database went v6 → v11 with everything intact: 40 workcenters, their 59 line
memberships, the pool and its members, the study's 13 flow nodes, 5 parts, 35 process times and 33
orders.

### 16.12 Two things only running it could show

Driving the built exe through a real study found both of these in the space of a few clicks, and
neither was reachable from any test in the suite.

- **The process box was two pixels too short.** `FlowMetrics.nodeHeight` was a flat `186.0` under a
  comment claiming it fitted the eight data rows the box can carry. It fitted seven: Equivalent
  appears only under a demand data source (§6.2), so switching the map to one overflowed the box —
  yellow stripes in a debug build, silently clipped in a release one. It is now spelled as the sum
  of its parts (`nodeHeaderHeight + padding × 2 + rows × rowHeight`), so the next row added resizes
  the box with it instead of quietly running out of room.
- **`1 studies in this run`.** The count was interpolated into a string. It is an ICU plural now, in
  all three languages — and the `=0` arm says "No studies selected" rather than counting to zero.

### 16.13 Schema v12, from field feedback

Five nullable columns and two tables, all additive — no table is rebuilt, so this step cannot leave
one half-rebuilt on a machine that has already survived §16.11 once.

- **`demand_orders.batch_number`.** The planner's own identifier for a batch of a part number —
  `B-0012`, `LOT7`. Nullable and unkeyed, because it is a **label and not identity**: unlike
  `customer_project` (§9.3), which had to be identity because a part number alone is genuinely
  ambiguous, the order a batch number names already has an identity in its sequence position. Two
  orders may carry the same one, or none. It is the mirror of v9's removal of `order_number`,
  reaching the opposite answer for a different reason — nobody needed a works order number the
  simulation identified by row, but a planner reading a printed plan does need the number their
  paperwork is filed under.
- **`simulation_run_orders` gains `customer_project`, `batch_number`, `batch_size`,
  `material_date`.** What §8.5's production plan reads and the engine does not, copied in for §7.10's
  reason: the plan has to keep saying what it said after the demand beneath it is re-sequenced or
  deleted. **Never backfilled** — a run stored before v12 has no answer, and a blank saying so is
  true; filling them from today's demand would make one run a hybrid of two moments, which is the
  exact thing the copy-in rule exists to prevent.
- **`workcenter_dispatch`** — a workcenter's queue discipline where it differs from the run's (§7.4).
  Keyed by target, so a pool is a target for the reason `part_process_times` is keyed that way: the
  queue forms at the pool, not at whichever member stands for it on the map. Project-scoped, because
  a run builds one resource model and a workcenter exists in it once however many studies point at it
  (§7.7) — a study-scoped rule would let two studies demand different disciplines of one machine.
  A missing row means "use the run's rule", which keeps a workcenter never touched distinguishable from
  one deliberately set back to FIFO.
- **`simulation_run_dispatch`** — one row per override, so a stored run still explains its own
  numbers. `simulation_runs.dispatch` alone would report FIFO for a run in which three workcenters
  dispatched by due date, and M5's comparison could not say the dispatch is what differed.
- **`DispatchRule` moved to `data/database/enums.dart`.** A stored column has to name it, and the
  schema cannot import `sim_model`, which reaches the calendar. `sim_model` re-exports it, so every
  existing caller is untouched. The run tables still store it as plain text and parse on read, for
  the reason recorded on `simulation_runs.dispatch`; the live project table uses `textEnum`, as
  every other project table does.
- **A rebuild step is a hostage to every future column.** The v9 step that drops `order_number` is a
  `TableMigration`, and `TableMigration` copies column by column from the **current** Dart
  definition — so the moment `batch_number` was added, that step began reaching for a column no
  v6-shaped table has ever had, and the upgrade died three versions before the one that introduced
  it. It now names a constant `NULL` for it in its `columnTransformer`, and every future column on
  `demand_orders` needs the same line. Caught by the existing v6 and v8 fixtures, which is what they
  are for.

### 16.14 Schema v13, from field feedback

One nullable column: **`simulation_run_orders.part_description`**.

`demand_parts.description` has been stored since M3 and the Production Plan could not reach it,
because §7.10 forbids the join that would. So it is copied in at save time, the same shape v12 gave
`customer_project` — a passenger on `SimPart` the engine never reads, written by `saveRun` and read
straight back out with the plan. A part re-described or deleted since would otherwise rewrite what
a finished run says, which is the failure the copy-in rule exists to prevent; it had already been
rejected twice, in §16.13 and in §8.5, and rejecting it a third time is the rule working rather
than a decision being re-litigated.

- **It identifies nothing.** Two parts legitimately share one description — the field's own
  database has `PN2` and `PN4` both reading `Body B S 1.0` — so it is a label on the row, never a
  key, and it takes no part in any unique constraint. That is what separates it from
  `customer_project`, which had to be identity (§9.3) and is therefore blank-not-null.
  `part_description` is genuinely nullable: a part nobody described carries no description.
- **Never backfilled**, for §7.10's reason. A run stored before v13 shows a dash.
- **No rebuild, and no hostage.** `simulation_run_orders` is never touched by a `TableMigration`,
  so §16.13's closing warning — every future column on `demand_orders` needs a constant in the v9
  step's `columnTransformer` — does not reach this table. `addColumn` through the idempotent
  `ensureColumn` is the whole step, so an upgrade interrupted here replays cleanly (§16.11).
- **Two tests, one per link of the chain**, because §16.13's own experience was a column that
  existed and nothing wrote: the assembly test asserts a `DemandPart`'s description reaches
  `SimPart`, and the run-storage test asserts it survives `saveRun` → `loadRun` and comes back on
  the plan row. Removing either half fails exactly one of them.

### 16.15 Schema v14, from field feedback

The customer's project moves from the part to the order (§9.3), reversing v10. `demand_parts` loses
`customer_project` and keys on `(study, part_number)`; `demand_orders` gains it, nullable and
unkeyed like `batch_number`.

**Three steps, and their order is the migration.** The values have to be read off the parts before
the column carrying them is dropped, and the numbers have to be made unique before a key demanding
it is applied:

1. Copy each order's project down from the part it is for. Blank becomes **null** — on the part an
   empty string was forced by SQLite's UNIQUE treating NULLs as distinct (§16.2); on an order, in no
   key at all, null is what "none" honestly is.
2. Disambiguate twins. Two parts differing only by project are about to collide, and **both are
   kept**: each has its own `part_process_times`, so merging them would silently give every order of
   one the other's numbers, which is §11's one intolerable bug. The earliest keeps the number the
   planner typed and the rest gain ` (project)`, so the rename is legible on the Parts grid rather
   than mysterious. A part with no project falls back to a fragment of its id — ugly, unique, and
   only reachable for an unprojected part that is not the earliest of its twins.
3. Rebuild `demand_parts` from the current definition, which drops the column precisely by not
   naming it, and takes the new key.

**Two older steps had to change, and the second is the interesting one.**

- The v9 step adds `customer_project` to `demand_parts`, and Drift can no longer name a column the
  current definition does not have. It is raw SQL now, still guarded so it stays idempotent. The
  step cannot simply be deleted: a database arriving from v8 has to grow the column here so v14 can
  read it, and lose it there.
- **The v10 step had to go entirely.** It rebuilt `demand_parts` to make the project non-null and
  put it in the key — via `TableMigration`, which copies from the **current** Dart definition. That
  definition no longer has the column, so replaying v10 would have *destroyed the very values v14
  exists to move*. Nothing is lost by dropping it: every upgrade that would have run it now runs
  v14, which rebuilds the same table with the right shape and key.

That is the mirror image of §16.13's warning, and worth stating as its own rule: **a `TableMigration`
in an old step is a hostage to every future column — and to every column ever removed.** Adding one
needs a constant in its `columnTransformer`; removing one can invalidate the step altogether.
`demand_orders`' new `customer_project` needed the constant, and is the second column to.

_Rejected: merging twins onto one part._ Tidier, and the part numbers stay untouched — but the
second part's process times vanish without the user being told, and every order that took 3 h at
CLD-01 silently starts taking 4 h.

_Rejected: refusing to migrate and naming the collisions._ Safest of all, and §16.11 is the record
of what a database that cannot be opened costs.

### 16.16 Schema v15, from field feedback

The inventories take over the governance of the flow (§5.5, §7.4), a workcenter may run more than one
order at once (§3.1), and a study may add a margin ahead of its derived cold start (§7.8).

**Purely additive**: six columns and two tables, no rebuild anywhere. That is deliberate rather than
lucky — the database this runs against first is the one that already survived a half-finished
upgrade (§16.11), and a step that rebuilds nothing cannot leave anything half-rebuilt.

| Change | Why |
|---|---|
| `flow_nodes.lane_rule` — nullable `DispatchRule` | The queue discipline, moved off the workcenter. Null follows the run's rule. |
| `flow_nodes.lane_capacity` — nullable int, **in orders** | How many the lane holds; null is unlimited, which is what every lane was. **Its own column, not `inventory_quantity`** — that figure is an observation of today's WIP, and §5.5's correction is that an observation must not be read as a rule. |
| `workcenters.parallel_capacity` — int, default 1 | How many orders the workcenter runs at once (§3.1). |
| `studies.start_buffer_days` — int, default 0 | Calendar days of margin ahead of §7.8's cold start. |
| `studies.pace_setter_target_id` — nullable text | The chosen pacemaker; null derives it as before (§18.8). |
| `simulation_run_studies.start_buffer_days`, `simulation_run_steps.blocked_seconds`, `simulation_run_workcenters.blocked_seconds` + `units` | §7.10's copy-in rule: a run says what it was run with. |
| New `simulation_run_lanes`, `simulation_run_lane_visits` | Lanes leave a trace in the run, so §8.6 can place and populate a lane row without joining back to a flow that may have been edited. |

**The carry-over is the only interesting part.** Every stored `workcenter_dispatch` rule moves onto
the lane feeding its target — the inventory node at `position - 1` of the step pointing at that
workcenter or pool, which §5.1's dense ordered spine makes exact. A target with no lane in front of
it loses its rule, which is the honest outcome rather than a loss: it described a queue the model no
longer holds anywhere, and §7.4's fallback to the run's rule is what it becomes. `workcenter_dispatch`
is **not dropped by this step** — the code reading it goes first, because dropping a table ahead of
its readers is how an upgrade strands a build.

**Two older steps had to change, for the third time.** `workcenters` is rebuilt by both the v3 step
(dropping `code`) and the v7 step (dropping `home_line_id`), and `TableMigration` copies from the
*current* Dart definition — so both now need a constant for `parallel_capacity`, a column twelve
versions in their future. This is §16.13's rule and §16.15's restatement of it arriving a third
time, now on a second table: **every column added to `workcenters` or `demand_orders` needs a line
in the old steps that rebuild them.**

**`ensureColumn` now asks whether the table exists**, not only whether the column does. A step adds
columns to tables an earlier step creates, and `from` says only where the counter stopped — a
database whose upgrade died between the two has the version of the second and the tables of neither.
`ensureTable` had always asked; this is the same rule applied to the other half, and it is what the
note at the top of `onUpgrade` requires. Skipping is safe rather than quiet: whatever creates the
table later builds it from the current definition, which already carries the column.

---

### 16.17 Schema v16, the tail warning

One nullable column, `simulation_runs.schedule_horizon`: the last date every schedule a run used was
actually defined for (§11.1). Purely additive — `addColumn` on a live table, no `TableMigration`,
and nothing rebuilt — so it cannot leave a database half-copied, which matters on one that has
already survived a half-finished upgrade (§16.11).

**Why it needed storing at all.** §11.1's warning was specified in M2 and never built, because there
was nowhere to put the one fact it needs. The count of orders past the horizon is derivable from
`simulation_run_orders`; the horizon itself is not derivable from anything the run holds, and §7.10
forbids reading it back off the plant — the periods may have been extended since, which would make
an old run quietly stop warning.

Null on every run made before this version, which reads as *no warning* rather than as *everything
is past it*. The v14 → v15 fixture asserts exactly that, since it is the same shape of run.

### 16.18 Schema v17, a changeover in two halves

Nine nullable columns across three tables, and **nothing rebuilt** — the third migration running
where every step is an `addColumn` on a live table, which is the only shape that cannot leave a
database half-copied (§16.11).

| Table | Columns | For |
|---|---|---|
| `flow_nodes` | `setup_value` + `setup_unit`, `teardown_value` + `teardown_unit`, `same_part_percent` | §7.6's changeover, in two halves with a repeat percentage |
| `simulation_run_steps` | `changeover_seconds` | what the changeover actually cost (§7.10) |
| `simulation_run_studies` | `production_cell_id` + `_name`, `production_line_id` + `_name` | filtering a stored run by cell and line (§12.1) |

**Setup is a value plus a unit, not canonical seconds**, and that is the whole reason it could not
reuse the column it replaces. `flow_nodes.changeover_seconds` was seconds, which is exact and says
nothing; a setup of `1 day` cannot be reduced to a duration without saying whose working day is
meant, and the answer differs per workcenter — the same argument §6.1 makes for takt and §6.1.1 makes
for the Process Specific Takt sitting two fields above it in the same dialog. `days` means that
workcenter's **productive** day in all three, so the dialog has one kind of day (§17.4).

**The carry is selective, and the source column stays.** Every non-zero `changeover_seconds` was
copied to `setup_value` with unit `seconds` — literal, and identical at every workcenter, so the typed
figure survives exactly. A zero carries as **null**, because zero and nothing charged were always the
same thing and null is what an untouched node reads as. `changeover_seconds` itself is **kept and no
longer read**: dropping a column means a `TableMigration` rebuilding from the current Dart
definition, which is the trap this file has hit three times (§16.13, §16.15, §16.16), and it is also
the only place a pre-v17 setup can be recovered by hand.

**What the migration preserves is the figure, not the charge.** §7.6 stops derating setup by
availability in the same round, so a 90-minute setup at a 74 % workcenter occupies 90 minutes rather
than 121.6. That is the point of the change rather than a side effect of it, and it is why every
stored run is invalidated by v17 — the third time, after §5.5's buffers and §7.4's lanes. _#70 put the
121.6 back (§4.4); the typed figure is untouched by either._

**A null percentage is 0 %**, which is exactly the rule v16 followed: a repeat of the same part paid
nothing. So an upgraded database behaves identically until a number is typed into it.

`simulation_run_steps.changeover_incurred` survives beside its replacement rather than being derived
away, because a run made before v17 can still answer the bool and can never answer the seconds. Null
there means *made before this column existed* — deliberately not zero, which would claim a changeover
was free when the run simply was not asked.

The v16 → v17 fixture carries a **populated** changeover for §16.14's reason: a fixture full of
nulls passes whether or not the carry ran. Removing the `UPDATE` fails it on `5400` against `null`,
which is the check that the test is about the migration rather than about the schema.

### 16.19 Schema v18, the pool a workcenter ran in

Two nullable columns on `simulation_run_workcenters` — `pool_id` and `pool_name` — for §3.1's
complaint that a pool's members read as loose machines. The shape §16.18 used for the studies' cell
and line, and **no table is rebuilt for the fourth migration running**: every column is nullable and
lands on a table that already exists, so no step can leave one half-copied on a database that has
already survived an interrupted upgrade (§16.11).

**Nothing is backfilled, and that is the whole point of the step.** Membership lives in the plant and
`workcenter_pool_members` may say something different today from what the run dispatched through; a
backfill would make every stored run claim a grouping it never observed. So the 35 runs already on
the real database group nothing, which is §7.10's blank-is-not-a-wildcard rule rather than a gap.
The v17 → v18 fixture puts the workcenter **in** a pool in the plant and asserts the run's columns are
still null, which is what makes the test about the decision rather than about the DDL.

**No stored run is invalidated**, and after §16.18 that is worth stating. No figure moves, no charge
changes and the arithmetic is untouched — `HISTORY.md`'s numbers stay comparable across v18, which
was not true of v15, v17 or §5.5's buffers.

The v17 fixture is **built from the v16 one** rather than copied from it: eighty lines of DDL
duplicated to add five columns is how two fixtures come to disagree about the version they both claim
to be. The v16 → v17 test's version assertion now reads `db.schemaVersion` rather than a literal —
what it was ever asserting is that the upgrade ran to completion, and pinning the number made the
arrival of a later version read as that step failing.

### 16.20 Schema v19, a queue belongs to a workcenter

**The first migration in this repo that moves data between concepts**, and after four consecutive
migrations that only added nullable columns it is worth saying which parts of §16.11's rule still
apply and which do not.

| Table | What | For |
|---|---|---|
| `project_queues` | new, keyed `{project_id, target_id}` — name, rule, capacity, and the stock standing there as mode + quantity/seconds + unit | §7.3's queue, one per thing a step targets |
| `studies` | `inbound_stock`, `outbound_stock` | the flow's two ends (§7.3) — **added ahead of their surface; nothing reads or writes them yet** |
| `simulation_run_workcenters` | `queue_type`, `queue_capacity` | what each workcenter of a run dispatched by, copied in per §7.10 |

**The key is `{project, target}`, which is the seam the workcenter schedule already uses.** A target
is a workcenter or a pool as a whole, so `CLD Pool` has one queue and its three machines pull from
it. Project-scoped rather than study-scoped, so capping a lane stays the per-project experiment §0
actually ran on `FIFO HBM-06`.

**The two `studies` columns are the honest exception on this table.** They landed with the migration
because a schema step is cheaper taken once, and the surface that fills them was not built. A reader
finding them populated by nothing is reading the truth, not a bug.

#### The fold

Each `inventory` node becomes part of the queue in front of the step **after** it on its own spine —
that step's target is what the node was really describing. Several nodes therefore land on one row:
on the database this was written against, **15 nodes fold onto 10 targets**, because the two studies
share five workcenters and disagree about two of the names. That count *is* the field's complaint seen
as data — there is one floor space in front of DBR-02 and the map was carrying `FIFO DBR` and
`FIFO DBR-02` for it.

**First study wins, by study then position.** The first node to reach a target sets the name; a later
node's non-null rule, capacity or stock fills a **blank** rather than being lost, so nothing that was
actually configured is dropped in favour of something unset. `study_id` is a uuid, so the order is
arbitrary — but it is stable, which is all determinism needs.

**Every value not taken is named in the diagnostics log**, as `v19.discarded` against its target, and
`v19.fold` states the two counts. So `FIFO DBR-02` is recoverable by reading the log — and, better, by
reading the row it came from.

**An inventory node with no step after it is dropped and said out loud** (`v19.orphan`). It describes
a queue in front of nothing, and a queue belongs to a target. Guessing one is the rule §8.6 already
refuses for a lane no step ever named. This is the case to know about when a v19 database disagrees
with a v18 backup: a trailing buffer, or two buffers in a row, has silently lost its figure.

**The fold is guarded on `project_queues` being empty, not on `from`.** An upgrade interrupted after
the insert would otherwise fold a second time and overwrite a queue the user has since edited —
§16.11's half-upgraded database arriving where a data move, rather than a table rebuild, is what it
would corrupt.

#### What is kept rather than cleaned up

- **The `inventory` rows stay, and stop being read.** The same call §16.18 made for
  `changeover_seconds`, and stronger here: the row is a better recovery path for a discarded name
  than a log line is, and deleting it would make the upgrade irreversible against a v18 backup for no
  gain but tidiness. `FlowNodeKind.inventory` therefore stays in the enum so a stored value remains
  parseable; nothing constructs one.
- **`simulation_runs.dispatch` is written empty rather than made nullable.** The column is `NOT NULL`
  and widening it means a `TableMigration` rebuilding the largest header table in the app — the trap
  §16.11, §16.13, §16.15 and §16.16 are each a record of. Empty parses to no rule, so it contributes
  nothing and every workcenter of a v19 run speaks for itself; the 35 runs made before v19 keep the
  single rule they really were made with, and it fills in for them per workcenter.
- **`SimLane.study_id` and `SimLane.position` are kept and no longer read.** v19 made a queue belong
  to a target, so a lane's study is only one of those that share it: the first to name the target,
  and on a run stored before #66 the last — on one of those, eight of ten lanes carry one study's id
  and two carry the other's. Two surfaces went on asking it and
  both were wrong (§7.5). They are **recovery-only**: they say which node a lane was and where it sat
  on that study's spine at the time, which is the only way back to a pre-v19 run's shape. Nothing may
  read either for behaviour.

**Stored runs are invalidated where two studies shared a target, or a lane carried a capacity.** Two
floor spaces became one, so contention that the engine used to split is now shared — the fifth time
after §5.5's buffers, §7.4's lanes, v15 and v17. A run against a single-study flow with uncapped
queues is unaffected.

### 16.21 Schema v20, the pin and the takt a run ran at

**Four nullable columns and nothing rebuilt** — back to the shape §16.19 called safe, after v19's
fold was the one migration in this repo that moved data between concepts.

| Table | Columns | For |
|---|---|---|
| `flow_nodes` | `balance_disabled` | pinning a workcenter out of §6.2.1's rebalancing (§7.7.4) |
| `simulation_run_studies` | `takt_value`, `takt_unit`, `next_takt_change` | what a run ran at, and whether the takt changed inside its span (§7.7.2, §7.7.3) |

**Nothing is backfilled, and that is the whole of the step.** A null in a disable flag is *off*, so
every step keeps rebalancing and an upgraded database draws exactly the map it drew before — the call
§16.18 made for the same-part percentage. And no stored run is given a takt: the schedule lives in
the project and may say something different today, so reading it here would make every past run
assert a cadence it never ran at, which is the drift §7.10's copy-in rule exists to prevent.

**`release_seconds` was already there and is not duplicated.** It holds the takt *resolved* against
the pace setter's productive day, which is what spaced the slots; `takt_value` and `takt_unit` hold
the figure a human typed and reads. Neither can be recovered from the other once a schedule moves,
which is why both stay. The round that specified this asked for a column for the resolved interval —
the third entry in a week to over-specify its own cost.

**No stored run is invalidated.** No figure moves and no charge changes; v20 adds places to record
things, and one flag that is off everywhere until somebody sets it.

Met the real database on a copy: `user_version` 20, `integrity_check` ok, 39 flow nodes, 250 orders,
91 runs and 86,463 run steps intact, 0 of 39 nodes pinned and 0 of 156 run studies claiming a takt.

**And it met the live file the following evening** — `db.open schema 20 from 19` at 21:59:37 on
2026-08-18, under a `dev` build, with a run of three studies immediately after it. That is recorded
here late, from `log.txt`, because it was never written down at the time: this section said "on a
copy" and stopped, and the copy is the rehearsal rather than the event.

_And it found a stale assertion in `live_db_check_test.dart` rather than a defect in itself._ That
file asserted every zero-changeover node still had a null setup — a fact about **the moment v17
ran**, which stopped being a fact about the database the first time anybody used the feature v17
shipped. Two nodes now carry hand-typed setups. The file's own header records it being broken once by
a later *migration*; this is the same failure arriving through ordinary *use*, and the carry is now
asserted by the unit it writes rather than by the absence of anything else.

### 16.22 Schema v21, what the work at a step cost

**One nullable column on a table that predates it** — `simulation_run_steps.process_seconds`, the
work charged at that step in seconds of the workcenter's open clock, changeover excluded. Nothing is
rebuilt, which is the shape §16.19 called safe and the second migration since v19's fold to keep
it.

**It exists because a bar cannot be read backwards.** The step rows bracket the work on the
*calendar*, so the span between them carries whatever nights, weekends and shutdowns it crossed: 76
hours of work reads 148 hours wide across a normal week. §6.2.1 balances a group by moving work
between like machines — and a reader who opened a run to see what that did found two bars whose
widths said more about the calendar than about the split. **The map could show the balance and the
run could not**, which is a surface disagreeing with the model rather than with another surface.

**The engine had the figure and threw it away.** `_serve` computed the work and added the changeover
to it in one expression, keeping only the sum as occupancy. The two are held apart now and both are
recorded, which is §16.18's argument for `changeover_seconds` reaching its other half: a run is the
only place a rule can be checked against what it actually charged, and half a charge answers half the
question.

**Nothing is backfilled.** Deriving it for a stored run needs the batch, the availability and the
rework as they stood, and a run joins to nothing (§7.10) — so a pre-v21 run says nothing and the
hover card omits the line. **Null is not zero here, and the distinction is load-bearing**: a step
whose part does not route through its workcenter records zero work on purpose (§6.2.1), so a blank
standing in for one would assert a routing the part does not have.

**No stored run is invalidated.** No figure moves, no charge changes, and no metric is computed from
the new column. v21 records something a run was already doing and had never been able to say.

**It met the real database within the hour, and the record of that is late.** `db.open schema 21
from 20` at **22:33:56 on 2026-08-18** under a `dev` build, with a run of three studies, 250 orders
and 2000 steps completing 7 seconds later — so the column was written by the engine against real
demand the same evening it existed. What did *not* happen at the time is the rest of the ritual: **no
backup was taken**, and none had been taken since v18, so v19, v20 and v21 all met the live file with
the v18 copy as the only way back.

**Made good on 2026-08-27**, with the app closed: `flowmap.sqlite.backup-v21-20260827-202158`
(74.5 MB) beside the live file, and the live check run against a copy of it. `user_version` 21,
`integrity_check` ok, 39 flow nodes, 250 orders, **98 runs and 100,463 run steps**, 1 of 98 runs
carrying the work and 3 of 98 carrying v20's takt.

_The order is worth naming rather than smoothing over._ §0's rule is a copy, then a backup, then the
live file; what happened here was the live file first and the evidence gathered nine days later. It
came out clean, and it came out clean the way an unbelted drive does.

### 16.23 Schema v22, the takt an order opened under

**Three nullable columns on two tables that predate them** — `simulation_run_orders.takt_value` and
`takt_unit`, and `simulation_run_studies.cadence_ended_at`. Nothing is rebuilt, which is the shape
§16.19 called safe and the third migration since v19's fold to keep it.

**It is v21's other half.** That column recorded what the work at a step cost; this records *why* two
orders of one part cost different amounts, which is that they opened under different takts and the
balance split their group differently for each (§7.9). Recording an effect and leaving its cause to
be re-derived from a schedule the plant may have retuned is the drift §7.10 exists to prevent, one
level up — and the cause is what a planner asks for the moment two bars of one part are different
widths.

**The pair a human reads, not the resolved interval.** The seconds only ever mattered for reproducing
the cadence, and `simulation_run_studies.release_seconds` still carries those for the study's first
release. What the order needs to carry is the figure that names its regime.

**`cadence_ended_at` exists because §11.1's warning cannot reach this case.** A study whose takt table
stops before its sequence does simply leaves the rest unreleased (§7.9.2) — and that warning compares
the run's *end* against the schedule horizon, so a run that stops releasing early can end before the
horizon with nothing said, while orders that never opened look exactly like a jammed plant. The count
is not stored beside it: how many never opened is derivable from the orders, and keeping both would
let the two describe different sets, which is the call §11.1 made for its own date.

**Nothing is backfilled.** A run made before this used one takt for everything, resolved at a date it
no longer records, so writing today's schedule onto it would make it assert a cadence it never ran
at. A pre-v22 run's orders say nothing and its surfaces fall back to the study row, which is the
takt it did in fact hold throughout.

**No stored run is invalidated** by the migration itself. What *does* stop being comparable is any
future run of a line whose takt changes inside it — §7.9 moved those releases onto the new cadence,
and that is the round's own cost rather than this step's.

Met a copy of the real database on 2026-08-27: `user_version` 22, `integrity_check` ok, 39 flow
nodes, 250 orders, **100 runs and 104,463 run steps** intact, 0 of 100 runs answering the new column
— correct, since none has been made under it — and 0 studies recording a stopped cadence. Backed up
first as `flowmap.sqlite.backup-v21-20260827-215250`.

**And the live file itself the same evening**: `db.open schema 22 from 21` at **21:57:36 under
`0.1.0-2026-08-27a`**, the build label and the line both in `log.txt` — the pair §0 says a stale
link cannot produce.

### 16.24 Schema v28, the lever nobody pulled

**The first entry in this section since v22.** v23 to v27 landed without one, which is a gap in the
record and not a claim that they were unremarkable; v27's reasoning lives in
[#5](https://github.com/matheus-sancha/FlowMap/issues/5) and this one's in
[#6](https://github.com/matheus-sancha/FlowMap/issues/6).

**`studies.priority` and `simulation_run_studies.priority` are dropped.** Both by `DROP COLUMN`,
neither indexed nor part of a key — v27's argument, which is that a `TableMigration` rebuild reaches
for every column the *current* Dart definition names while dropping one by name cannot.

**It was a lever nobody had ever pulled, wired where pulling it would not have helped.** Priority sat
*below* arrival in the fall-through, so two orders reaching a workcenter at different times never got to
it — it could not expedite anything even for someone who set it. One read site, `engine.dart`. And
the live database proves it never fired: **all 3 studies and all 324 stored study rows across 147
runs sit at the default 100**, so the drop is a provable no-op on every run ever stored.

*Rejected: promoting it above arrival to make it real.* That is new simulation capability, which v2.0
rules out — and it would silently reorder every future run against a knob nobody knew was live.

**The run's copy goes too, and §7.10 does not object.** `simulation_run_studies.priority` was
**write-only**: written on every run since it existed, read back by nothing, displayed by no surface.
§7.10's rule is that what a *report* needs is copied in, and no report needed this. Keeping it frozen
at 100 would be a `NOT NULL` column describing a study field that no longer exists — a lie shaped
like a record.

**The vacated slot is refilled with the need date**, because what the slot actually decides is a tie
on arrival, and **27 of the 78 real cross-study ties in 189,623 step rows were settled by comparing
two UUIDs**. *"Why did this order go first?"* was unanswerable a third of the time. It is a no-op on
an EDD lane, where the need date is already the first key, and on every pair that does not tie on
arrival. The cost, stated plainly: a FIFO lane is no longer purely FIFO in its residue — accepted,
because that residue was a UUID, which is not FIFO either, and §4.4 wants a run's output explicable
rather than merely repeatable. *Rejected: the study name*, which is editable, so fixing a typo in
`Cell 2C` could silently reorder a run.

**How much of a run this actually moves was then measured, and it is very little.** Re-running the
real database's newest run under the new fall-through gives **1,871 steps, zero drift, zero moved**.
The two counts answer different questions: *27 of 78 ties settled by a UUID* is about how a run was
**explained**, and it is why the slot was refilled; *how many orders move* is smaller — across 148
stored runs there are 80 cross-study arrival ties, 61 still resolvable, and the need date reorders
**4** of them. So this is a legibility fix that is nearly invisible in output. Nothing is stamped on
the run to say which side it falls on: it already carries `created_at`, and `HISTORY.md` §6.2 carries
the date and the figures. *Rejected: an `engine_generation` column.*

**Two migrations, not one, deliberately.** v27 and v28 are both pure column drops and could have been
welded together. They were not, because the live database is opened daily: the moment v27 ships and
FlowMap is launched, v27 has already run and a priority drop can no longer ride in it. One migration
would have made *"do not open the app between the two phases"* an unwritten precondition of the
release.

**And one correction this migration carries that is not about priority.** `SimQueue.rule` becomes
nullable, with the FIFO default moved from where the project is *loaded* to where the engine *sorts*
(`SimQueue.effectiveRule`). §5.5 has always said an unset rule is not the statement that a lane is
FIFO, but the default was applied before a run copied the lane in, so a stored run could not tell the
two apart — run `e0d93a45` stored `fifo` on all 15 lanes while the project held 8 typed and 7
untyped. That was invisible while the column was write-only; v27 made it the Gantt's caption, so
seven lanes drew `FIFO · HBM-06` on a run whose map drew `Queue · HBM-06`. **Found by driving, not by
the suite**, on 2026-08-30 (`HISTORY.md` §6.1).

### 16.25 One edit, one box (#73)

**An edit to one step used to load the plant again.** The map was built by a provider that watched the
study and then, for each workcenter, read its calendar and its schedule from the database, six queries
or more a workcenter. So every edit read all of them, threw away every day the calendars had already
walked, and showed a spinner while it did, which took the canvas down and lost the zoom. The run was
assembled the same way beside it.

**The map now loads nothing.** `flowViewProvider` is computed, at once, from providers that are already
loaded. Two things follow. An input reaches the map because the map is drawn *from* it, so there is no
list of things to remember to watch, which is the list §6.2.1 records as having been short. And an
input that has not changed costs nothing.

| what the map is drawn from | what holds it |
|---|---|
| the study, its ends, its steps and their order | `studyProvider`, `flowNodesProvider` |
| hours: the pattern and its shifts, exceptions, lines, staffing, availability, rework | `projectCalendarsProvider` |
| machines, types, pools and who is in them | the plant's own providers |
| the takt | `taktPeriodsProvider` |
| queues: rule, capacity, stock | `projectQueuesProvider` |
| process times, orders, the part, the batch | `flowDemandProvider` |
| the period and what is being shown | held in memory, per study |

**A project's hours are two queries**, however many workcenters it has: one for the pattern, its shifts,
the exceptions and the lines those reach workcenters through, and one for the schedules. The first is a
single join so that the four change together: read apart, a new pattern would for a moment be drawn
with the old one's shifts. `ProjectCalendars` is kept until an hour changes, and the run is handed the
same one. It is keyed by the project **and** its pattern, so a project moved to another pattern waits
for it rather than showing the old hours. The run waits for the same hours when a project opens, keeping
what it last showed, so the whole workspace opens on those two queries.

**A map is never drawn from two documents.** Opening another version of a document fills every table and
announces them all at once, but each provider then reads its own and answers in its own time. While they
did, for some 50 ms on the example, the map was drawn with the new takt beside the old machines. So
everything the map and the run are assembled from is read through `documentDatabaseProvider`, which says
when it holds another document: each input is then loading until it has read it, and a map with an input
still loading is a map still loading. If one cannot be read the map shows that error, because what the
input still holds may be the previous document's. An edit goes nowhere near this. A load in one
transaction would not have been enough, because the reads come after it. Showing or hiding archived
resources reads the plant again in the same way, so the map loads again after it too.

What one edit does to two tables can still show for a moment, because each table's provider speaks for
itself: a workcenter deleted from a pool draws the pool once at no process time before it is right.

This closed a hole. Nothing watched which lines a workcenter is under, so moving one off a line that was
shut for a week left it shut on the map until something else was edited.

**Each part of the canvas watches what it draws.** The canvas watches `FlowShape`, which is where
everything goes and none of the figures; a box watches its step, a queue its queue, a rung its label. One
step's edit redraws its box, its rung and the figures over the map. Two rules keep that honest:

- **`FlowStepView` and `FlowQueueView` compare every field.** One left out is a figure that stays on
  screen after it stopped being true, so a test reads the constructor and fails for a field that the
  comparison is not tried on.
- **`FlowShape` does not carry the figures at all**, rather than carrying them and leaving them out of its
  comparison. A canvas that keeps an equal shape is keeping an old one.

**A stream speaks only for its own change.** Drift runs a query again when its *table* is written, and an
edit to a step also stamps its study's `updated_at`, which nothing shows. So one edit arrived twice, and
arrived at every other study in the run. The study, step and process-time streams now drop a result
equal to the last, the study's with the stamp ignored.

Measured on the shipped example and on a generated plant of 60 workcenters, 6 studies of 60 steps, 104
schedule periods each and 400 exceptions; the median of nine edits, in a debug build:

| time to the map being right again, and queries | before | after |
|---|---|---|
| example, a process time | 32 ms, 74 | 10 ms, 1 |
| example, a step's setup | 25 ms, 76 | 10 ms, 3 |
| example, an availability | 25 ms, 74 | 13 ms, 1 |
| example with the run assembled beside it, a process time | 124 ms, 652 | 9 ms, 27 |
| example with the run assembled beside it, a step's setup | 118 ms, 920 | 9 ms, 30 |
| generated plant, a process time | 772 ms, 426 | 77 ms, 1 |
| generated plant, a step's setup | 1,158 ms, 853 | 64 ms, 3 |
| generated plant, an availability | 765 ms, 426 | 202 ms, 1 |

No figure moved: every month, quarter and year of the example's three studies, under every part, the mix
and the flow equivalent, was drawn by the old build and this one and compared whole, 1,911 maps, with
the Summary, the assembled run and its result. So were 2,646 maps of three generated plants.

_Rejected: keeping the map's own reads and caching each workcenter's calendar._ It keeps the list of what
to forget, and that list being short is the failure this is about.
_Rejected: one provider a workcenter._ Fifty subscriptions to say what two say, and each would still wait
on the project's exceptions.

## 17. Done between M2 and M3

### 17.1 A buffer's time now agrees with itself

Reported against the built map, and it had two independent causes:

- **The ladder divided every rung by the productive day.** A fixed wait is
  calendar time unless its working-time flag is set, so 48 h of cooling read as
  2.9 d against a 16.77-hour day. A calendar wait is now measured in calendar
  days; only working-time waits and quantity buffers — whose wait is
  takt-derived — use the workcenter's productive day
  (`FlowInventoryView.isCalendarWait`).
- **The triangle and its own rung rendered differently.** The triangle showed
  the value as typed while the rung showed the ladder's units, putting two
  numbers for one wait on screen. The triangle now uses the ladder's rendering;
  the value as typed lives in the editor, where it is entered.

A one-piece quantity buffer and the step it feeds are asserted equal, since both
are one takt of the same workcenter.

### 17.2 Running days in the footer — a conversion, after all

The footer states the lead time twice: **`Lead time (working days)`**, which is
the ladder's own figure summed in each workcenter's productive day, and
**`Lead time (running days)`**, which is that **× 7 ÷ the days the project's shift pattern works in a
week**: 1.4 on Monday to Friday, and 1 on a pattern that runs every day.

**The 1.4 was a constant, and it is only right for a five-day week.** On a rotating 24/7 pattern a
working day already is a running day, so the map overstated the lead time by 40 % there. The ratio
now comes from the pattern's working weekdays (§4.1), and from nothing else: it does not read the
staffing, the exceptions or the period, so it is still the conversion argued for below and not the
walk that was rejected. Below, *1.4* is the five-day case. A pattern saved with no weekday ticked
gives no ratio and keeps 1.4.

**This reverses what this section used to say, and the reversal is the point.**
The original text read: *"It is a walk, not a conversion (`_walkCalendar`) … the
gap between the two figures is the closed time, which no ratio could produce."*
That argument is still correct and it lost anyway.

What happened is worth recording, because the reasoning was sound at every step
and still produced the wrong feature. The field reported both figures as wrong
and asked for `running = 1.4 × working`. An interview established that 1.4 is
7 ÷ 5, that the real defect was that `Lead time` summed *productive* days while
running days walked the calendar — two different questions under one label — and
that taking both figures from one walk would make the ratio **fall out** rather
than be imposed: 1.0 on a seven-day plant, wider across a shutdown. That was
built, driven, and rejected on sight, with the two walk figures called out by
name as making no sense on the bar.

**So the map states the convention and the run states the measurement**, and the
split is cleaner than the compromise was:

- **The map is a planning document.** A planner reading `12 working days` expects
  `17 running days` beside it, and expects that to be the same arithmetic on
  every map they have ever read. It is a restatement, the two cannot disagree,
  and that is what makes it legible.
- **The simulation is the measurement.** §7.2 walks each workcenter's real calendar
  and charges the weekends and shutdowns this plant actually has. When the two
  differ, the run is what happened.

**`_walkCalendar` is deleted, and the second time it took the footer is why.**
Kept-but-unreachable did not hold. §7.9 later ruled that the map and the plan
should report one walk, and the walk's end date was wired into the footer's
`Lead time (working days)` slot — where it stayed, mislabelled, because the label
was written for this section's figure and never revisited. What was on screen was
an **elapsed calendar span, weekends included, under a label reading "working
days"**, sitting next to `running days` holding `working × 1.4` — the two the
wrong way round, and near enough in value to be hard to catch.

Two further casualties of that arrangement, both of which had a comment in the
tree claiming otherwise: the ×1.4 stopped being checkable on screen, because the
figure it is 1.4 of was no longer displayed; and PCE's denominator left the footer
while PCE stayed on it.

So the split this section describes is restored and the walk goes with it,
`endDate`, `runningDays` and `workingDays` included — the last two computed on
every rebuild and displayed nowhere from the day they were written. §13's report
can walk the calendar itself if it ever wants a calendar-true span; keeping a
tested, unreachable function against that day is what put it back on screen in
the wrong slot.

_The lesson, and it is not about calendars:_ an interview can settle what a
figure *should* mean and still be answering a question the field was not asking.
Both figures were correct; neither was wanted. The cost of finding out was one
round trip to a running build, which is exactly what §2.0's rule buys and the
reason it is worth its context switches.

_The second lesson, and it cost more than the first:_ a decision recorded in one
section can be overturned by another that never names it. §7.9 did not argue
against this section — it did not know it was there. **A figure's label and its
contents were owned by two sections that never referenced each other**, which is
how a map ended up counting weekends under a heading that says working days. The
cross-references in both directions are the fix, and they are load-bearing.

### 17.3 A day is worth a day

The single-server rule (§6.1.1) was applied only within one calendar date. A
shift window is attributed to the day it starts on, so a night shift running to
07:00 and the next morning's shift starting at 06:00 were merged in separate
passes and never compared — the shared hour was counted twice. A pattern of
`06:00–18:00` and `18:00–07:00` reported **25 hours of open time in a 24-hour
day**, and `openTimeBetween` said the same across any window containing the
overlap.

It matters beyond the shift editor's own preview: that figure is the flow
equivalent's divisor (§6.1), the working day the lead-time ladder renders
against, and — from M3 — the denominator of Occupation (§8.1). An overstated
day understates occupation, which is the number the app exists to produce.

Two fixes, because the same rule has two forms:

- `openTimePerWorkingDay` is nominal minute arithmetic over a pattern that
  repeats daily, so its union is taken **on the 24-hour circle**: a window
  running past midnight wraps to the start of the cycle and merges with what
  is already there.
- `openTimeOnDate` and `openTimeBetween` answer for real dates, so each day
  contributes only what the day before did not already claim. The overrun is
  credited to the day whose shift reached it first, which is what makes
  `Σ openTimeOnDate` equal `openTimeBetween` over the same span. The second
  walks only some of its dates and works the rest out from their crews (§16.9);
  the rule is the same for both.

`advance` and `nextOpen` needed no change and deliberately got none: they walk a
cursor that never moves backwards, so an overlapping interval is already clipped
to it and the shared time is spent once. Trimming inside `intervalsStartingOn`
was rejected — it would make a method asked about one day answer about two.

The seeded ABC and ABCD patterns never tripped this (ABC's overlap is inside a
day; ABCD's windows touch without overlapping), which is why 76 calendar tests
did not catch it. The regression case is a pattern with an hour of real
overrun.

### 17.4 One kind of day per screen

§6.1 says the box, the ladder and the footer totals all read the one figure.
Three places did not.

- **The PDF's ladder and buffers were in 24-hour days** while the canvas drew
  the same rungs in each workcenter's productive day. A one-takt step read `3.0 d`
  on screen and `2.1 d` on the printed map. The renderer took a
  `String Function(Duration)`, which simply could not be handed a working day —
  the type made the bug unfixable at the call site. It now takes a
  `FlowDurationFormat` that carries one, so the omission would be a compile
  error rather than a quieter number.
- **The footer totals were in 24-hour days** while the rungs directly above
  them were in productive ones: three steps of one 3-day takt showed three
  rungs of `3.0 d` over a lead time of `6.3 d`. The totals are now summed as
  ladder days — each node against its own rung's working day — and rendered
  against the divisor that reproduces that sum. A derived divisor rather than a
  chosen one, because the steps of a flow legitimately differ in how long their
  day is, so there is no single workcenter's day to pick; only the one that makes
  a total agree with what it totals. A calendar wait keeps its plain 24 hours,
  which is what its own rung reads (§17.1).
- **The PDF named the data source and the override marker wrongly.** The header
  was hardcoded to "Flow equivalent" and the `*` on a step carrying its own
  Process Specific Takt (§6.1.1) was missing, so a printed map could not be read
  the way §6.1.1 requires. Both now come from the view, through an exhaustive
  switch that M3's two extra sources cannot be added without updating.

The PDF's numbers live in a compressed content stream and cannot be read back
out of the bytes, so the tests assert on what the renderer *asks* to be
formatted — a recording formatter, rather than a golden file that would have to
be regenerated on every layout tweak.

### 17.5 What is built but cannot be reached

An audit before M3 found two kinds of unused code, and they deserve opposite
treatment.

**Superseded, and deleted.** `formatLadderTime` (replaced by
`formatAdaptiveDuration`'s working day in §17.1), `durationUnitShort`,
`FlowStepView.isCostable`, `FlowView.flowEquivalentProcessTime` — a duplicate of
`processTime` that would have started lying the moment M3 gave the two different
meanings — `SchedulePeriodIssue.isBlocking` (a constant `true`),
`ViewedPeriodState.end`, `linesProvider`, `watchPlant`, `loadProject`,
`Diag.shortId`, `Diag.installForTest`, and two painter fields nothing painted.
None had a caller, in the app or in a test.

**Written ahead of its UI, and kept.** These are complete, tested through their
repositories, and reachable from nothing a user can click. Listed here so the
next milestone plans them rather than rediscovering them:

| What | State | Wanted by |
|---|---|---|
| ~~Calendar exceptions (§4.3)~~ | **reached in M3** — entered on the Workcenters tab, beside the schedules they override; a pool is expanded to its members on entry | — |
| ~~Supplier / Customer names (§16.2)~~ | **reached in M3** — the endpoints on the canvas are clickable, and an emptied name puts the default back | — |
| ~~`flow_nodes.notes`~~ | **reached 2026-08-05** — a field in both node editors, a marker on the box, the words in the tooltip and a findings list on the PDF (§5.4) | — |
| The decorative layer (§5.2) | table, enum, five repository methods, provider | M5 — nothing draws or creates an annotation; `duplicateStudy` deep-copies a table that is always empty. §5.4's node notes deliberately do **not** use it |
| `DiagnosticsLog.compose` / `addFeedback` | written, never called | M5 — there is no About screen (§12.1), so the log has no in-app way out |
| ~~`_walkCalendar` and `FlowView.endDate` / `runningDays` / `workingDays`~~ | **deleted** — this row's own reasoning is what went wrong. Kept as a tested answer to a question that would be asked again, it was reached again: §7.9 wired the end date into the footer's `working days` slot, where it sat mislabelled as an elapsed span counting weekends, and `runningDays` / `workingDays` were never displayed at all. §13's report can walk the calendar when it needs one. **The lesson for this table**: unreachable code with a plausible future consumer is not inert, it is a loaded slot | — |
| ~~`wipCap`, `priority`, `effectiveProcessTime`, `availabilityOn`, `reworkOn`~~ | **reached in M4** — the engine walks dates rather than periods, which is what the two `…On(date)` accessors were written for. **`priority` was then deleted in v28** (§16.24): reaching it is what showed it was a lever nobody wanted, wired where it could not expedite anything. This table's own lesson, run the other way — an unreachable field can turn out to be dead weight rather than a loaded slot, and only reaching it tells you which | — |

---

## 18. Open assumptions

Recorded here rather than silently coded. Each needs a yes/no before the milestone that depends on
it.

1. ~~Delivery definition~~ — **confirmed**: an order is delivered when it completes its last
   semantic step. No shipping lead time is charged before the need-date comparison. (§8)
2. **A workcenter may belong to several pools**, but a step targets exactly one workcenter or one
   pool. (§3.1, M1)
3. ~~**Takt changes mid-flight**~~ — **settled 2026-08-17 and restated 2026-08-27 (§7.7, §7.9): an
   order is never re-cadenced in flight; successive orders take the takt in force when they open.**
   Changing a takt for work already on the floor is impractical in reality — a line does not
   re-cadence halfway through a batch — and that is the whole of the constraint. **It was written up
   as "a run is a single-takt experiment", which is a different claim and was never the field's**:
   under it the takt was resolved once at the derived cold start and frozen, so a line with two takt
   periods ran entirely at the first and the second could not reach a run at all. An order now takes
   the takt in force at its release and carries it to the last step (§7.2, §7.9). The captions stand
   — the Overview says what it ran at and the map says which period it is showing (§7.7.2, §7.7.3)
   — and a takt change no longer has to be studied by running it twice, because one run crosses it.
   (§7.2, §7.7, §7.9, M4)
4. **One writer at a time.** No concurrent editing and no sync. *Amended by #37*: a project is
   a document that may live on a shared drive, so there **is** file locking — a `.lock` beside
   it, refreshed while open and stale after five minutes. Sharing is sequential, not
   simultaneous. (§2, M1)
5. **Empty slots are a reported metric**, not an error — count and dates listed in the simulation
   report. (§7.2, M4)
6. **Rework adds time only.** It does not create additional physical orders, scrap, or material
   consumption. (§4.4, M1)
7. ~~MM3 batch weighting~~ — **confirmed 2026-08-04**: an order of ten pieces reads as ten takts of
   load in the sequence, because one slot releases one order whatever its size. Lot sizing is
   therefore visible to the one tool that should see it, and M4 releases against the same reading.
   (§6.3, M3)
8. ~~Demand takt denominator~~ — **confirmed 2026-08-04**: measured at the bottleneck's available
   hours. A line has no single calendar of its own, and the constraint is what sets the pace. Where
   that is a pool, one machine's hours: **confirmed 2026-12-24**. (§8.2, M3)
9. **One plant per project**, per the spec; a project cannot span plants. (§3, M1)
