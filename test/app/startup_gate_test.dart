import 'dart:io';

import 'package:drift/drift.dart' show LazyDatabase;
import 'package:drift/native.dart';
import 'package:flowmap/src/app/startup_gate.dart';
import 'package:flowmap/src/data/database/database.dart';
import 'package:flowmap/src/data/database/database_providers.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

/// The first data load, and what someone sees when it fails (#33).
void main() {
  Widget scope(List<Override> overrides) => ProviderScope(
    overrides: overrides,
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: StartupGate(child: Text('the app')),
    ),
  );

  Widget app(Future<void> Function() open) =>
      scope([databaseReadyProvider.overrideWith((ref) => open())]);

  testWidgets('an open that succeeds shows the app and nothing else', (
    tester,
  ) async {
    await tester.pumpWidget(app(() async {}));
    await tester.pumpAndSettle();
    expect(find.text('the app'), findsOneWidget);
  });

  testWidgets('a quick open shows no waiting sentence at all', (tester) async {
    // An ordinary launch must not flash a sentence nobody can read.
    await tester.pumpWidget(
      app(() => Future.delayed(const Duration(milliseconds: 200))),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Opening your data…'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('the app'), findsOneWidget);
  });

  testWidgets('a slow open says what is happening', (tester) async {
    await tester.pumpWidget(
      app(() => Future.delayed(const Duration(seconds: 5))),
    );
    await tester.pump(StartupGate.quietFor + const Duration(milliseconds: 50));
    expect(find.text('Opening your data…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('the app'), findsOneWidget);
  });

  testWidgets('a failed open says what to do, not what went wrong', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(() async => throw StateError('SqliteException(11): malformed')),
    );
    await tester.pumpAndSettle();

    expect(find.text('the app'), findsNothing);
    expect(find.text('FlowMap could not open its data'), findsOneWidget);
    expect(find.text('Copy details'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    // The exception is behind Copy details, never on the screen.
    expect(find.textContaining('SqliteException'), findsNothing);
  });

  group('trying again', () {
    // The real probe, on connections that fail to open. They throw an
    // `Exception` because the real ones do, and Riverpod asks again by itself
    // for one: ten times, over 38 seconds. It never does for an `Error`.
    late List<AppDatabase> connections;
    late int opens;

    /// The gate, on a database whose first [failing] connections do not open.
    Widget onConnections({required int failing}) {
      connections = [];
      opens = 0;
      return scope([
        appDatabaseProvider.overrideWith((ref) {
          final fails = connections.length < failing;
          final db = AppDatabase(
            LazyDatabase(() {
              opens++;
              if (fails) throw const FileSystemException('malformed');
              return NativeDatabase.memory();
            }),
          );
          connections.add(db);
          return db;
        }),
      ]);
    }

    /// Launches it, and waits until Riverpod has given up.
    Future<void> launch(WidgetTester tester, Widget gate) async {
      await tester.pumpWidget(gate);
      for (var second = 0; second < 60; second++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('FlowMap could not open its data'), findsOneWidget);
      expect(connections, hasLength(1));
    }

    testWidgets('and failing again says so at once', (tester) async {
      await launch(tester, onConnections(failing: 2));
      final opensBefore = opens;

      await tester.tap(find.text('Try again'));
      for (var frame = 0; frame < 10; frame++) {
        await tester.pump(const Duration(milliseconds: 10));
        expect(find.text('FlowMap could not open its data'), findsOneWidget);
      }

      // It did ask, and a new connection, and has stopped asking.
      expect(connections, hasLength(2));
      expect(opens, opensBefore + 1);
      await tester.pump(const Duration(minutes: 1));
      expect(opens, opensBefore + 1);
    });

    testWidgets('asks a new connection, and shows the app when it opens', (
      tester,
    ) async {
      await launch(tester, onConnections(failing: 1));

      await tester.runAsync(() async {
        await tester.tap(find.text('Try again'));
        await tester.pump();
        expect(connections, hasLength(2));
        await connections.last.customSelect('SELECT 1').get();
      });
      await tester.pumpAndSettle();

      expect(find.text('the app'), findsOneWidget);
      await tester.runAsync(connections.last.close);
    });
  });
}
