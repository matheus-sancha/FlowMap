import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Fails when a file in `lib/` reaches a layer it may not (README.md, *Layout*,
/// which says what this can't see).
///
/// Imports are read out of the source, not resolved, so a file under a
/// `presentation/` or a `data/` folder is what its path says it is.
void main() {
  final tree = {
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>())
      if (file.path.endsWith('.dart') && !file.path.endsWith('.g.dart'))
        p.posix.joinAll(p.split(file.path)): file.readAsStringSync(),
  };

  test('every file keeps to its layer', () {
    expect(tree, isNotEmpty);
    expect(brokenRules(tree), isEmpty);
  });

  test('nothing on the allow-list is there for no reason', () {
    final reached = {
      for (final MapEntry(key: path, value: source) in tree.entries)
        if (path.contains('/presentation/'))
          for (final it in directivesIn(path, source)) ...it.targets,
    };
    expect(
      typesForScreens.difference(reached),
      isEmpty,
      reason: 'No screen imports it any more, so take it off the list.',
    );
  });

  group('a deliberate violation is caught', () {
    const screen = 'lib/src/features/flow/presentation/flow_tab.dart';
    const provider = 'lib/src/features/flow/application/flow_providers.dart';
    const repository = 'lib/src/features/flow/data/flow_repository.dart';

    List<String> breaks(String path, String source) =>
        brokenRules({path: source});

    test('a screen that imports data', () {
      for (final source in [
        "import '../data/flow_repository.dart';",
        "import 'package:flowmap/src/features/flow/data/flow_repository.dart';",
        "import '../../../data/database/database_providers.dart';",
        "export '../data/flow_repository.dart' show FlowRow;",
        "part '../data/flow_repository.dart';",
        "part of '../data/flow_repository.dart';",
        "import '../application/flow_providers.dart'\n"
            "    if (dart.library.io) '../data/flow_repository.dart';",
        "import 'dart:io';\n\nimport\n    '../data/flow_repository.dart'\n"
            '    as flow;',
      ]) {
        expect(breaks(screen, source), [
          startsWith('$screen reaches data/ with'),
        ], reason: source);
      }
    });

    test('Drift, or SQLite, outside data', () {
      for (final path in [
        screen,
        provider,
        'lib/src/app/startup_gate.dart',
        'lib/src/common/dialogs.dart',
      ]) {
        for (final source in [
          "import 'package:drift/drift.dart' show Value;",
          "export 'package:drift/native.dart';",
          "import 'package:sqlite3/sqlite3.dart';",
        ]) {
          expect(breaks(path, source), [
            startsWith('$path imports'),
          ], reason: '$path: $source');
        }
      }
    });

    test('a data file passed on whole, or with what writes in it', () {
      for (final source in [
        "export '../data/flow_repository.dart';",
        "export '../data/flow_repository.dart' hide FlowRow;",
        "export '../data/flow_repository.dart' show FlowRow, FlowRepository;",
        "export '../../../data/database/database.dart' show AppDatabase;",
        "export '../../../data/database/database_providers.dart'\n"
            '    show appDatabaseProvider;',
      ]) {
        expect(breaks(provider, source), [
          startsWith('$provider passes on'),
        ], reason: source);
      }
    });

    test('a layer below that imports a screen', () {
      const source = "import '../presentation/flow_tab.dart';";
      for (final path in [provider, repository]) {
        expect(breaks(path, source), [
          startsWith('$path imports presentation/'),
        ]);
      }
    });

    test('the database named by a screen, a widget or the app', () {
      for (final path in [
        screen,
        'lib/src/app/startup_gate.dart',
        'lib/src/common/dialogs.dart',
      ]) {
        for (final source in [
          'final db = ref.read(appDatabaseProvider);',
          'ref.watch(documentDatabaseProvider);',
          'void save(AppDatabase db) {}',
        ]) {
          expect(breaks(path, source), [
            startsWith('$path names the database'),
          ], reason: '$path: $source');
        }
      }
    });

    test('a query from an application file', () {
      for (final source in [
        "await db.customSelect('SELECT 1').get();",
        'await _db.select(_db.projects).get();',
        'await ref.read(appDatabaseProvider).delete(projects).go();',
        'await db\n    .into(db.projects);',
        "gate.customStatement('VACUUM');",
      ]) {
        expect(breaks(provider, source), [
          startsWith('$provider asks the database'),
        ], reason: source);
      }
    });
  });

  test('and what the rules allow is not', () {
    expect(
      brokenRules({
        // Row classes, and the door a screen goes through for the rest.
        'lib/src/features/flow/presentation/flow_tab.dart':
            "import '../../../data/database/database.dart';\n"
            "import '../application/flow_providers.dart';\n"
            "part 'flow_stock.dart';\n"
            '// Was ref.read(appDatabaseProvider), and is not any more.\n'
            '/// import \'../data/flow_repository.dart\';\n',
        'lib/src/features/flow/application/flow_providers.dart':
            "import '../data/flow_repository.dart';\n"
            "export '../data/flow_repository.dart' show FlowRow;\n"
            'final flow = FlowRepository(ref.watch(appDatabaseProvider));\n'
            'ref.read(documentDatabaseProvider.notifier).replaced();\n',
        'lib/src/features/flow/data/flow_repository.dart':
            "import 'package:drift/drift.dart';\n"
            "import '../application/flow_view.dart';\n"
            'final rows = _db.select(_db.flowNodes);\n',
        'lib/src/app/startup_gate.dart':
            "import '../data/database/database_providers.dart';\n",
      }),
      isEmpty,
    );
  });
}

/// The files under a `data/` folder that a screen may import, because all a
/// screen takes from them is what a repository hands back.
///
/// **It only gets shorter.** Anything else a screen needs is a provider, or a
/// name its application layer passes on with `export … show`.
const typesForScreens = {
  // Drift's row classes. Screens draw them as they are, and replacing them with
  // view models was left out of #78. What else is in the file is caught by name.
  'lib/src/data/database/database.dart',
  // The enums those rows hold.
  'lib/src/data/database/enums.dart',
  // The `1/1/0` notation one of their columns is written in.
  'lib/src/data/database/staffing_codec.dart',
  // A run as it comes back out of storage, which is made of those rows.
  'lib/src/features/simulation/data/stored_run.dart',
};

/// What each of [files], by path, does that its layer may not.
List<String> brokenRules(Map<String, String> files) => [
  for (final MapEntry(key: path, value: source) in files.entries)
    if (!_isData(path)) ...[
      for (final it in directivesIn(path, source))
        for (final target in it.targets) ...[
          if (target.startsWith('package:drift/') ||
              target.startsWith('package:sqlite3/'))
            '$path imports $target, which only data/ may',
          if (_isData(target))
            if (_isPresentation(path)) ...[
              if (!typesForScreens.contains(target))
                '$path reaches data/ with $target; '
                    'ask an application provider for it',
            ] else if (it.isExport && !it.showsNoDatabase)
              '$path passes on $target; '
                  'name what a screen may have with `show`, never what holds the '
                  'database',
        ],
      ..._databaseUse(path, _withoutComments(source)),
    ],
  for (final MapEntry(key: path, value: source) in files.entries)
    if (_isData(path) || path.contains('/application/'))
      for (final it in directivesIn(path, source))
        for (final target in it.targets)
          if (_isPresentation(target))
            '$path imports presentation/, which is above it: $target',
];

/// An application file may name the database, to build a repository with it.
/// Nothing outside `data/` may ask it anything, and nothing else may name it.
Iterable<String> _databaseUse(String path, String code) sync* {
  if (!path.contains('/application/') && _databaseName.hasMatch(code)) {
    yield '$path names the database; ask an application provider instead';
  } else if (_query.hasMatch(code)) {
    yield '$path asks the database something; that is a repository\'s';
  }
}

final _databaseName = RegExp(
  r'\b(AppDatabase|(app|document)DatabaseProvider)\b',
);

/// A call on a database, by the names this code gives one, or one of Drift's
/// raw SQL methods on anything.
final _query = RegExp(
  r'(\b_?db|DatabaseProvider\))\s*\.|\.custom(Select|Statement|Insert|Update)\b',
);

typedef Directive = ({
  bool isExport,

  /// Every file it can mean: the one it names, and any an `if` puts instead.
  List<String> targets,

  /// Whether it has a `show`, and nothing in it holds the database.
  bool showsNoDatabase,
});

/// The imports, exports and parts of the file at [path], with a relative or a
/// `package:flowmap/` target as a path from the repository's root.
List<Directive> directivesIn(String path, String source) => [
  for (final found in _directive.allMatches(_withoutComments(source)))
    (
      isExport: found[1] == 'export',
      targets: [
        for (final uri in RegExp('[\'"]([^\'"]+)[\'"]').allMatches(found[0]!))
          _resolve(path, uri[1]!),
      ],
      showsNoDatabase: switch (RegExp(
        r'\bshow\b([^;]*)',
      ).firstMatch(found[0]!)?[1]) {
        null => false,
        final names => !RegExp(
          r'\b(\w*Repository|AppDatabase|\w*DatabaseProvider)\b',
        ).hasMatch(names),
      },
    ),
];

final _directive = RegExp(r'^(import|export|part)\b[^;]*;', multiLine: true);

String _resolve(String from, String uri) {
  const own = 'package:flowmap/';
  if (uri.startsWith(own)) return 'lib/${uri.substring(own.length)}';
  if (uri.contains(':')) return uri;
  return p.posix.normalize(p.posix.join(p.posix.dirname(from), uri));
}

String _withoutComments(String source) =>
    source.replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');

bool _isData(String path) => path.startsWith('lib/') && path.contains('/data/');

bool _isPresentation(String path) => path.contains('/presentation/');
