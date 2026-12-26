# FlowMap

FlowMap shows how work moves through a factory, and whether it gets out on time. You draw the steps
an order goes through, say what has to be made and how many hours each workcenter has for it, and
FlowMap works out what happens: which orders are on time, which are late, and which workcenter holds
them up.

It is for manufacturing engineers and planners who need to know if a line can take the load it is
given, and what to change if it can't. It is a desktop app for Windows, and it comes with a sample
plant to try it on. [How to download it](#download).

![The flow map of one line in FlowMap: seven workcenters between a supplier and a customer, each with its times and how full it is, and a line under them that adds up waiting and working days](docs/images/flow-map.png)

*A value stream map: every step an order goes through, with the waiting in between. HBM-04 is asked
for 123 % of the hours it has.*

## What you can do with it

- **Draw a value stream map.** Put the steps in order and choose how orders queue at each one: by
  arrival, last in first out, earliest due date, or shortest work first.
- **Say what has to be made.** Enter the parts, how long each step takes, and the orders with their
  need dates. You can type them, paste them from Excel, or import a spreadsheet.
- **Say what the plant can do.** Set the shifts, the operators, and how much of the time a machine is
  really available. The *takt* is the pace of a line: how often it starts a new order.
- **See what is too full** before you simulate anything, as hours needed against hours available.
- **Simulate.** All lines run together in one plant, so an order of one line can delay an order of
  another.
- **Read the result.** See how much was on time, where the bottleneck is, what each workcenter was
  doing and when, and the start and end of every order.
- **Compare two versions of a line.** Copy it, change something, simulate the copy in its place, and
  see what got better and what got worse.
- **Export.** The map and the results go to PDF, and the production plan to Excel.

## What it looks like

![A step open in the panel under the flow map, with its workcenter, its changeover, the queue in front of it, and the figures calculated from them](docs/images/step-panel.png)

*Click a step to change it in the panel under the map. The column on the right is what FlowMap works
out from it.*

![The results page: 62 % of 250 orders delivered on time, a square for each order, and a sentence that names the bottleneck](docs/images/results.png)

*The results open on how much was on time. The bottleneck is the workcenter where the waiting of all
orders adds up to the most.*

![The occupation page: a bar for each month against the hours available, and under it a grid of workcenters by month, green, amber or red by how full they are](docs/images/occupation.png)

*Load against capacity, month by month. Red is a workcenter that was asked for more hours than it
had.*

![The Gantt of one line in dark: a row for each workcenter, with a bar for each order in the colour of its part, and the orders that wait for it above](docs/images/gantt-dark.png)

*The Gantt, in dark: what each workcenter was doing and when. Bars are coloured by part, and the
outlined ones are orders waiting.*

## Good to know

- **Windows only.** There is no installer and no account.
- **A project is a file of your own.** Keep it on your PC, on a shared drive or in OneDrive, and share
  it like any other file. It saves by itself. One person can work in it at a time.
- **Three languages**, English, Spanish and Portuguese, in light or dark.

## Download

1. Open the **[latest release](https://github.com/matheus-sancha/FlowMap/releases/latest)** and
   download the `FlowMap-<version>.zip`.
2. **Unblock the zip before you unzip it** — right-click it, Properties, tick *Unblock*.
3. Unzip it anywhere (or over the previous version).
4. Run `flowmap.exe`. No installer and no admin rights.
5. The first time you open it, click *Open the example*, then *Simulate*. It is the plant in the
   pictures above, and it opens as your own copy.

`READ ME FIRST.txt` and `manual.html`, the user guide, are inside the zip.

Unzipping a new version over the old one is safe: projects, templates and settings never live in the
program folder.

**Why unblock it:** Windows marks everything it downloads and Explorer copies that mark onto every
extracted file, and that mark is what raises *"Windows protected your PC"*. The drop carries no
publisher signature yet, so if the prompt does appear, *More info → Run anyway* is the way past it.
**[docs/SIGNING.md](docs/SIGNING.md) is why, what it costs to stop it for good, and how the packaging
script signs a drop once there is a certificate.**

## For people working on the code

FlowMap is a Value Stream Mapping builder and simulator used by manufacturing engineers and
planners during load vs. capacity studies. Local-first Flutter desktop app for Windows, shipped as
a zip a user unpacks anywhere and runs.

**[docs/DESIGN.md](docs/DESIGN.md) is the source of truth for intended behaviour.** Read it before
changing anything, and update it in the same commit that changes behaviour. Code cites it by
section (`DESIGN.md §7.6`). What is next lives in
[GitHub's open issues](https://github.com/matheus-sancha/FlowMap/issues), what happened in
[docs/HISTORY.md](docs/HISTORY.md). [docs/TODO.md](docs/TODO.md) keeps the plans of 2.0 and 2.1.

### Status

| Milestone | Contents | |
|---|---|---|
| M1 | Resources, shift patterns, calendar engine | ✅ |
| M2 | Projects, studies, VSM flow canvas, takt & workcenter schedules, PDF map | ✅ |
| M3 | Demand grids, Excel import, flow equivalent, MM3, Summary | ✅ |
| M4 | Simulation engine, run storage, metrics, bottlenecks | ✅ |
| M5 | Reports, run comparison, templates, project documents, drop | ✅ v2.1 |

| Drop | Date | |
|---|---|---|
| **2.4.0** | 2026-12-26 | A new look in light and dark, with one sidebar; results open on how much was on time; a flow map you can read, with a step edited in a panel under it; fixes to what a run counts and to how a project is saved and shared |
| 2.3.0 | 2026-12-24 | Not released; its fixes ship in 2.4.0 |
| 2.2.0 | 2026-09-27 | Zoom: a % control under the rail scales the whole app, and a 14" laptop opens at 80 %; stored runs and settings left behind by 2.1.3 are brought back |
| 2.1.4 | 2026-09-14 | Not released; the sample-plant example ships in 2.2.0 |
| 2.1.3 | 2026-09-14 | The window opens where its title bar can be reached; unblock the zip before unzipping and Windows stops asking about the publisher |
| 2.1.2 | 2026-09-13 | Saved templates appear on the shelf; simpler Projects page |
| 2.1.1 | 2026-09-13 | Fixes two ways a project file could be emptied; plant name on New project; move a project to another plant; opening screen |
| ~~2.1.0~~ | 2026-09-13 | **Withdrawn** — switching or creating projects could empty the file being left |

### Working on it

```bash
flutter pub get
dart run build_runner build     # Drift + Riverpod codegen; output is committed
flutter gen-l10n                # ARB -> AppLocalizations; output is committed
flutter analyze --fatal-infos
flutter test
flutter run -d windows
```

`.github/workflows/ci.yml` runs those same steps, all but the last, on Linux for every pull request
and every push to `main`. It fails if a test fails, if `analyze` reports anything at all, or if
regenerating the codegen or the localizations changes a committed file — so commit generated output
with the change that caused it.

**Five tests in `test/documents/` are skipped off Windows**, because they assert Windows path rules:
`\` as a separator, and paths that ignore case. They run on a Windows machine and in the Windows
workflow below, so a change to how a path is read is not proved by a green pull request alone.

Every user-facing string lands in all three locales (`app_en.arb`, `app_es.arb`, `app_pt.arb`) in
the same commit; `l10n_test.dart` fails the build if `lib/src/l10n/untranslated.json` is not empty.

#### Changing the schema

A change to a Drift table is a new schema version:

1. Raise `_schemaVersion` in `lib/src/data/database/database.dart`.
2. Add the step as `migrations/stepNN.dart` beside it, and its `if (from < NN)` line at the end of the
   list in `onUpgrade`. Ask the database what it has (`ensureColumn`, `hasColumn`, …) rather than
   trusting `from`; the note at the top of `onUpgrade` says why. A new column on a table that an
   older step rebuilds needs a line in that step too (DESIGN.md §16.13).
3. Run build_runner, then write down the new shape:

   ```bash
   dart run drift_dev schema dump lib/src/data/database/database.dart drift_schemas/
   ```

`drift_schemas/` keeps one file per version, from v32 on. Never regenerate an old one: it is the
record of what that version was. `schema_dump_test.dart` fails if the tables changed and the dump for
the current version did not.

#### The pictures in this file

They are the app itself on `tool/drop/example.flowmap`, drawn by a test. When a screen in them
changes, write them again into `docs/images/`, look at each one, and commit them:

```bash
TZ=UTC FLOWMAP_README_PICTURES=1 flutter test test/app/readme_pictures_test.dart
```

In PowerShell, put `$env:FLOWMAP_README_PICTURES = 1` on a line of its own before
`flutter test test/app/readme_pictures_test.dart`; it holds until that window is closed. Without it
the test is skipped, so a plain `flutter test` writes none of them.

Two things change a file when no screen has changed. `results.png`, `occupation.png` and
`gantt-dark.png` show the date they were made. `occupation.png` and `gantt-dark.png` can also change a
little with the computer's time zone: the committed ones are in UTC, which is what `TZ=UTC` is for on
Linux. On Windows, small differences in those two are the time zone.

### Shipping a drop

From a clean tree, after `flutter analyze` and `flutter test`:

```powershell
powershell -ExecutionPolicy Bypass -File tool\package_windows.ps1 -Label 2.4.0-2026-12-26 -Tag v2.4.0
```

It refuses a dirty tree, an existing tag, or a `version:` in `pubspec.yaml` that disagrees with the
label — that version is what Windows reads off `flowmap.exe`. Then it builds release with the label,
adds the Visual C++ runtime and `tool/drop/` (readme, manual, example), **signs the staged folder if
a certificate was given**, zips to `dist/`, and prints the SHA-256 and the `git tag` command. It does
not tag or publish.

Add one of these to sign the drop, which is what stops Windows calling the publisher unknown
([docs/SIGNING.md](docs/SIGNING.md)); without one it still packages, and says what that costs:

```powershell
  -AzureSignDlib C:\ats\bin\x64\Azure.CodeSigning.Dlib.dll -AzureSignMetadata C:\ats\metadata.json
  -CertificateThumbprint A1B2C3D4E5F6...        # a token, or the current user's store
  -CertificatePath C:\certs\flowmap.pfx         # password from $env:FLOWMAP_CERT_PASSWORD
```

Then:

```bash
git tag -a v2.4.0 -m "FlowMap 2.4.0-2026-12-26" <commit>
git push origin v2.4.0
gh release create v2.4.0 dist/FlowMap-2.4.0-2026-12-26.zip --title "FlowMap 2.4.0" --notes-file notes.md --verify-tag
```

The link users get is
`https://github.com/matheus-sancha/FlowMap/releases/download/<tag>/FlowMap-<label>.zip`.
**The repository and its releases are public.**

#### Building it without a Windows machine

`flutter build windows` is CMake and MSVC, so a zip can only be produced on Windows.
`.github/workflows/windows-drop.yml` is that machine for anyone who has not got one: it builds on
`windows-latest` and attaches `FlowMap-<label>.zip` as a workflow artifact.

- **A push to `main` or a pushed tag** produces a throwaway build labelled
  `<version>-<date>-<sha>`. `analyze` and `test` run and are reported, but do not gate the zip — the
  point of that run is to put a build in your hands. What gates a change is `ci.yml`, on its pull
  request ([Working on it](#working-on-it)). Download the zip from the run's **Artifacts**, and note
  that GitHub wraps an artifact in a zip of its own, so unblock the **inner** zip.
- **A feature branch builds nothing on its own.** For a zip of one, or to run the Windows-only tests
  on it, use **Run workflow**, pick the branch and leave the label empty.
- **Run workflow → type a label** produces a real drop, and then every refusal in the packaging
  script applies and a red `analyze` or `test` stops it.
- **It does not tag and does not publish a release**, for the same reason the packaging script does
  not: a build machine should not create refs or put a zip in front of users.
- **The runner bills Windows minutes at a multiple of Linux ones**, which is why pull requests are
  checked on Linux.
- **Signing in CI** is two commented lines in the Package step, and Azure Trusted Signing is the
  route that works there because there is no token to plug in ([docs/SIGNING.md](docs/SIGNING.md)).

The build label is what the diagnostics log and the About screen report; it is supplied at compile
time rather than read from `pubspec.yaml`, so a field report can be placed against a specific zip.
`tool/drop/example.flowmap` is **frozen and anonymised**: a sample plant, with no tool that rebuilds
it. To change it, open it in FlowMap and Save As over it; `shipped_example_test.dart` fails the build
if it stops opening or running. Nothing real goes into it — the repository and its releases are
public.

### Layout

```
lib/src/
  app/         router, shell, theme, window geometry, build label
  common/      widgets and formatters more than one feature uses
  data/        the database, the schema, one file per migration step, the one app directory
  features/<feature>/
    data/          repositories — the only code that touches Drift
    application/   providers and every calculation
    presentation/  screens and widgets
  l10n/        one .arb per language (en, es, pt) + generated output
```

Imports point `data → application → presentation`, and nothing below a screen imports one. Reads are
streams off the database, so a write anywhere refreshes every screen showing that data.

`test/common/layers_test.dart` reads the imports and fails a change that breaks these:

- **A screen gets its data from an application provider**, never from a file in `data/`. The
  exceptions are two files: the row classes, and the enums they hold. They are listed in the test with
  the reason, and that list only gets shorter. The application layer can pass on another plain type or
  function by name, with `export … show`.
- **Drift and SQL stay in `data/`.** An application file may name the database, to build a repository
  with it, and asks it nothing itself. Nothing else names it.

It goes by paths and names, so none of these fails it, and each is a reviewer's to catch:

- a query on a database held in a variable that isn't called `db`, or on a `ref.read(…)` of the
  database written with a comma after the provider's name;
- an `export … show` of a class that writes, when its name doesn't end in `Repository`;
- a screen or widget kept in a feature but outside its `presentation/` folder, which may then import
  `data/`.

It also leaves alone what is true today: screens draw the row classes as they are, `data/` uses the
application layer's types and calculations, and `app/` and `common/` may import a file from `data/`.

The calendar engine (`features/calendar/application/`) is pure — no Drift, no widgets — because
every number in the app is computed by walking it.

### Where the data lives

**A project is a `.flowmap` file** (#37): a zip carrying one project and the plant it runs on, kept
wherever the user puts it — by default `Documents\FlowMap\`, often a OneDrive or network folder, and
handed to a colleague like any other file. There is no Save button for the project: it is written
through to its file a couple of seconds after each change. What is typed in a step of the map is no
change until *Save step* is pressed.

- **One writer at a time.** An open project holds `<name>.flowmap.lock` beside its file, refreshed
  every minute and stale after five, so a crash frees it on its own.
- **A file is only saved over while it is still the file FlowMap opened.** If it is renamed over,
  restored or synced in while open, FlowMap stops saving and, when the project is left, keeps the
  work beside it as `<name> (conflict <date> <time>).flowmap`.
- **`<name> (original <date> <time>).flowmap`** is a file that something was missing from, kept as it
  was before FlowMap first saved over it. To see what is in it, open a copy: opened itself, it is
  saved over like any project, and what it held is kept once more under a longer name.
- **`<name>.flowmap.<8 hex digits>.saving`** is a save being written. One left by a crash goes the
  next time the project of that exact name is opened, once it is a day old; one left while an
  `(original …)` or `(conflict …)` copy was being written stays, and can be deleted.
- **Templates** are `.flowtemplate` files in `Documents\FlowMap\Templates\` — one study's flow, applied
  to any project by matching workcenters by name.

`%APPDATA%\Matheus Sancha\FlowMap\` holds `flowmap.sqlite` (the working copy of whichever project
is open, plus stored simulation runs, which stay on the machine that made them), `log.txt` and
`window.json`. Deliberately not Documents: OneDrive's Known Folder Move syncs that, and a sync client
uploading a live SQLite file mid-write can corrupt it — which is why a project on OneDrive is a file
written whole and renamed into place, never the database itself.

**That folder is named from `Runner.rc`'s CompanyName and ProductName**, so editing either moves every
user's data. 2.1.3 did, unnoticed: up to 2.1.2 it was `%APPDATA%\com.sancha\flowmap`. From 2.2.0 a
machine whose new folder has no database copies the old one's across once, at startup, and leaves
the original where it was (`lib/src/data/app_directory.dart`).
