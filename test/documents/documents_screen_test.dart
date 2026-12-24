import 'dart:io';

import 'package:flowmap/src/features/documents/application/document_session.dart';
import 'package:flowmap/src/features/documents/application/documents_providers.dart';
import 'package:flowmap/src/features/documents/data/document_lock.dart';
import 'package:flowmap/src/features/documents/data/recent_documents.dart';
import 'package:flowmap/src/features/documents/presentation/documents_screen.dart';
import 'package:flowmap/src/features/documents/presentation/save_indicator.dart';
import 'package:flowmap/src/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Nothing in this suite renders a pixel, which every phase of this map says of
/// itself — so none of this claims the screen *looks* right. What it holds down
/// is the part a drive sheet cannot check cheaply: that a document which is not
/// currently reachable still appears, still names its folder, and says so in
/// words rather than by vanishing.
void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('flowmap_screen'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<AppLocalizations> pump(
    WidgetTester tester, {
    required List<RecentDocument> recents,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          recentDocumentsProvider.overrideWith((ref) async => recents),
          // The conversion is a one-machine affair with its own tests; the
          // screen only has to not wait on it.
          convertedDocumentsProvider.overrideWith((ref) async => <File>[]),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DocumentsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return AppLocalizations.delegate.load(const Locale('en'));
  }

  testWidgets('with nothing open it offers a way in, not an empty list', (
    tester,
  ) async {
    final l10n = await pump(tester, recents: const []);

    expect(find.text(l10n.documentsNone), findsOneWidget);
    expect(find.text(l10n.documentsOpen), findsOneWidget);
    expect(find.text(l10n.documentsNew), findsOneWidget);
    // No recent heading when there is nothing recent: an empty heading is
    // furniture.
    expect(find.text(l10n.documentsRecent), findsNothing);
  });

  testWidgets('a recent document shows its project name, not its file name', (
    tester,
  ) async {
    final file = File(p.join(dir.path, 'Celula-11.flowmap'))
      ..writeAsBytesSync([1]);
    final l10n = await pump(
      tester,
      recents: [
        RecentDocument(
          path: file.path,
          name: 'Plan Q1',
          openedAt: DateTime(2026, 9, 12),
        ),
      ],
    );

    // The list reads in the user's words; the file name is a detail of where it
    // happens to live.
    expect(find.text(l10n.documentsRecent), findsOneWidget);
    expect(find.text('Plan Q1'), findsOneWidget);
    expect(find.textContaining(dir.path), findsOneWidget);
    expect(find.byIcon(Icons.description_outlined), findsOneWidget);
  });

  testWidgets('a document on a drive that is not connected still appears', (
    tester,
  ) async {
    // The claim that matters. These files live on shares and in synced folders,
    // so "not there" is usually a fact about this minute — it must not read as
    // "gone", and the entry must not quietly disappear.
    final l10n = await pump(
      tester,
      recents: [
        RecentDocument(
          path: r'\\fileserver\flowmap\Celula-11.flowmap',
          name: 'On the share',
          openedAt: DateTime(2026, 9, 12),
        ),
      ],
    );

    expect(find.text('On the share'), findsOneWidget);
    expect(find.textContaining(l10n.documentsMissing), findsOneWidget);
    expect(find.textContaining(r'\\fileserver\flowmap'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
    // Windows only: the folder is read off a UNC path, and `\` is a separator
    // only under Windows path rules.
  }, skip: !Platform.isWindows);

  for (final named in [true, false]) {
    testWidgets(
        named
            ? 'a project taken while it was being opened names who took it'
            : 'a project taken by somebody not yet named says so without a gap',
        (tester) async {
      final path = p.join(dir.path, 'Plan.flowmap');
      final lock = File(DocumentLock.lockPathFor(path));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            openDocumentProvider.overrideWith(
              // Nobody had it when it was asked for.
              () => _TakenMeanwhile(
                () => lock.writeAsStringSync(
                  named
                      ? '{"user":"bob","machine":"PC-2",'
                            '"touched":"${DateTime.now().toIso8601String()}"}'
                      : '',
                ),
              ),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => openDocumentAt(context, ref, path),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          named
              ? '${l10n.documentsTaken('bob (PC-2)')}\n'
                    '${l10n.documentsTakenHelp}'
              : l10n.documentsTakenHelp,
        ),
        findsOneWidget,
      );
    });
  }

  for (final (what, outcome, message) in [
    ('whole says nothing', const OpenOutcome.opened(), null),
    (
      'with something missing says where the file is kept as it was',
      OpenOutcome.opened(
        somethingMissing: true,
        originalCopy: File(p.join('shared', 'Plan (original).flowmap')),
      ),
      (AppLocalizations l10n) =>
          l10n.documentsOriginalKept('Plan (original).flowmap'),
    ),
    (
      'with something missing says when the file could not be kept',
      const OpenOutcome.opened(somethingMissing: true),
      (AppLocalizations l10n) => l10n.documentsOriginalNotKept,
    ),
  ]) {
    testWidgets('a project opened $what', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            openDocumentProvider.overrideWith(() => _Opened(outcome)),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => openDocumentAt(context, ref, 'Plan.flowmap'),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(
        [
          for (final bar in tester.widgetList<SnackBar>(find.byType(SnackBar)))
            (bar.content as Text).data,
        ],
        [if (message != null) message(l10n)],
      );
    });
  }

  // The words are the point: work that closing would lose is never called
  // safe, in any language.
  for (final (language, notSaving, notInTheFile) in [
    (
      'en',
      'Your changes are not being saved.',
      'Your latest changes are not in the file, and closing the project now '
          'could lose them.',
    ),
    (
      'es',
      'Tus cambios no se están guardando.',
      'Tus últimos cambios no están en el archivo, y podrías perderlos si '
          'cierras el proyecto ahora.',
    ),
    (
      'pt',
      'As suas alterações não estão a ser guardadas.',
      'As suas últimas alterações não estão no ficheiro e podem perder-se se '
          'fechar o projeto agora.',
    ),
  ]) {
    testWidgets('work that is in no file is not called safe ($language)', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [openDocumentProvider.overrideWithValue(_Unsaved())],
          child: MaterialApp(
            locale: Locale(language),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: SaveIndicator()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final l10n = await AppLocalizations.delegate.load(Locale(language));

      expect(l10n.documentsOriginalNotKept, startsWith(notSaving));
      expect(
        tester.widget<Tooltip>(find.byType(Tooltip)).message,
        startsWith(notInTheFile),
      );
    });
  }
}

/// A document whose last save failed.
class _Unsaved implements DocumentSession {
  @override
  SaveState get state => SaveState.failed;

  @override
  Stream<SaveState> get states => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Answers that the document is open.
class _Opened extends OpenDocument {
  _Opened(this._outcome);

  final OpenOutcome _outcome;

  @override
  Future<OpenOutcome> open(
    String path, {
    required String user,
    required String machine,
  }) async => _outcome;
}

/// Answers that somebody else has the document, who took it just now.
class _TakenMeanwhile extends OpenDocument {
  _TakenMeanwhile(this._take);

  final void Function() _take;

  @override
  Future<OpenOutcome> open(
    String path, {
    required String user,
    required String machine,
  }) async {
    _take();
    return const OpenOutcome.taken();
  }
}
