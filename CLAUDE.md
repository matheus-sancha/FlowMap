# FlowMap: rules for agents

Read these before any change:

- [README.md](README.md): commands, layout, where user data lives, how a drop ships.
- [docs/DESIGN.md](docs/DESIGN.md): the source of truth for intended behaviour. It is long: read
  §1–§3, then the sections your change touches. Code comments cite it by section (`DESIGN.md §7.6`).

- [design/tokens.json](design/tokens.json): the colours, type scale and radii of the MS Engineering
  Labs design system, which the theme is held to by `test/app/theme_test.dart`. Read DESIGN.md §12.11
  before changing how anything looks. The file is a copy: never edit it, replace it whole, in an issue
  of its own.

Planned work is in GitHub's open issues, not `docs/TODO.md`, and v3.0 is the map in issue #34.
Release 2.4.0 is the issues in milestones `2.3` and `2.4`: 2.3.0 was never released on its own.

## Real plant data never goes in

This repo, its issues and its releases are public. Workcenter, cell, line, buffer, part, product,
customer and document names, and times, from a real plant never go into code, comments, tests, docs,
issues, PRs or commit messages.

- Take names from the sample plant: `unzip -p tool/drop/example.flowmap plant.json` (and
  `project.json`). Make up a new one in the same style when it has none that fits.
- `test/common/plant_names_test.dart` fails on a name in the real plant's format. It knows the format,
  not the names, so it can't see one spelled as a plain word or in lower case: the rule above is still
  yours to keep. People in tests are `alice` and `bob`, and `carol` when a test needs a third.
  Commits and PRs from before #79 hold real names. Never copy or quote one, in a PR either.
- The `live_*` tests skip unless `FLOWMAP_LIVE_DB` points at a copy of a real database. Their output
  is real plant data too.

## A change lands whole

One commit carries all of these that apply:

- **Behaviour:** `docs/DESIGN.md` updated to match, with the reason.
- **Strings:** all three locales, `app_en.arb`, `app_es.arb` and `app_pt.arb`, in `lib/src/l10n/`,
  plus the output of `flutter gen-l10n`.
- **Drift tables or Riverpod providers:** the output of build_runner. Generated files are committed
  here, `*.g.dart` included; never edit one by hand.
- **The schema:** a new version, its step and its dump (README.md, *Changing the schema*).

Two conventions the tools don't check:

- The word is *workcenter*, never *station*, in code, UI and docs (DESIGN.md §3.0).
- About half the Dart files aren't `dart format` clean, so `dart format .` buries your change in
  unrelated diffs. Format only files you add; in an existing file, match the code around your lines.

## Checks

Commit your work, then run them all before the PR leaves draft. The first three must leave
`git status` clean:

```bash
flutter pub get
dart run build_runner build
flutter gen-l10n
flutter analyze
flutter test                    # about 6 minutes on 4 cores; run single files while you work
```

### In a Linux cloud session

Everything above works on Linux; `flutter run -d windows` and `flutter build windows` don't. Use the
Flutter version CI pins: another one rewrites `pubspec.lock`. From the repo root:

```bash
V=$(sed -n 's/^ *flutter-version: *//p' .github/workflows/windows-drop.yml)
mkdir -p ~/sdk && curl -fsSL "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_$V-stable.tar.xz" | tar -xJ --no-same-owner -C ~/sdk
export PATH="$HOME/sdk/flutter/bin:$PATH"
```

Some tests in `test/documents/` assert Windows paths, which can't pass on Linux. If one fails there,
confirm it fails on `main` too, say so in the PR, and leave the test as it is.

## Skills

`flutter-desktop-app` for a feature slice, a schema change or a drop; `flutter-ui-design` for a
screen. Where a skill and DESIGN.md disagree, DESIGN.md wins.
