import 'dart:async';
import 'dart:io';

import 'package:flowmap/src/app/close_guard.dart';
import 'package:flowmap/src/app/window_geometry.dart';
import 'package:flowmap/src/app/window_geometry_observer.dart';
import 'package:flowmap/src/common/unsaved_edits.dart';
import 'package:flowmap/src/features/documents/application/document_session.dart';
import 'package:flowmap/src/features/documents/application/documents_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:window_manager/window_manager.dart';

/// The window waits for the document, and only for so long.
///
/// A close waits for a write already under way (#99), so a write that never
/// ends is held up by nothing but this guard.
void main() {
  const channel = MethodChannel('window_manager');

  /// The window's close button.
  Future<void> press(WidgetTester tester) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(
        const MethodCall('onEvent', {'eventName': 'close'}),
      ),
      (_) {},
    );
    await tester.pump();
  }

  /// Mounts the guard over [document], presses the window's close button, and
  /// returns what the window has been asked to do, as it goes on.
  Future<List<String>> pressClose(
    WidgetTester tester,
    _ClosingDocument document, {
    Object? Function(String method)? answer,
    Future<bool> Function()? typed,
  }) async {
    final asked = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      asked.add(call.method);
      return answer?.call(call.method);
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          openDocumentProvider.overrideWith(() => document),
          if (typed != null)
            unsavedEditsProvider.overrideWithValue(UnsavedEdits()..hold(typed)),
        ],
        child: const CloseGuard(child: SizedBox.shrink()),
      ),
    );
    await press(tester);
    return asked;
  }

  testWidgets('the window goes once the document has closed', (tester) async {
    final document = _ClosingDocument();
    final asked = await pressClose(tester, document);
    await tester.pump(const Duration(seconds: 5));
    expect(asked, isNot(contains('destroy')), reason: 'still writing');

    document.closed.complete();
    await tester.pump();

    expect(asked, contains('destroy'));
  });

  /// What the panel under the map answers with while it holds something typed
  /// (DESIGN.md §12.2).
  testWidgets('the window stays while what is typed is asked about', (
    tester,
  ) async {
    final document = _ClosingDocument()..closed.complete();
    final answers = <Completer<bool>>[];
    final asked = await pressClose(
      tester,
      document,
      typed: () {
        answers.add(Completer());
        return answers.last.future;
      },
    );
    // However long the answer takes, and however often it is pressed.
    await tester.pump(const Duration(minutes: 5));
    await press(tester);
    expect(answers, hasLength(1));
    expect(asked, isNot(contains('destroy')));

    // Kept, so the window is there to be closed again.
    answers.last.complete(false);
    await tester.pump();
    expect(asked, isNot(contains('destroy')));

    // Not saved after all, which keeps it too.
    await press(tester);
    expect(answers, hasLength(2));
    answers.last.completeError(StateError('no room on the disk'));
    await tester.pump();
    expect(asked, isNot(contains('destroy')));

    await press(tester);
    answers.last.complete(true);
    await tester.pump();
    expect(asked, contains('destroy'));
  });

  testWidgets('a document that never closes does not keep the window', (
    tester,
  ) async {
    final asked = await pressClose(tester, _ClosingDocument());

    await tester.pump(const Duration(seconds: 7));
    expect(asked, isNot(contains('destroy')));
    await tester.pump(const Duration(seconds: 1));

    expect(asked, contains('destroy'));
  });

  /// Closing right after moving the window, or picking a scale (#78): the write
  /// was started by a listener nobody waits for.
  testWidgets('the window goes once its own place is on disk', (tester) async {
    final temp = Directory.systemTemp.createTempSync('flowmap-close');
    addTearDown(() => temp.deleteSync(recursive: true));
    PathProviderPlatform.instance = _FakePathProvider(temp.path);
    final observer = WindowGeometryObserver();
    windowManager.addListener(observer);
    addTearDown(() => windowManager.removeListener(observer));

    String? onDiskWhenItWent;
    await tester.runAsync(() async {
      await pressClose(
        tester,
        _ClosingDocument()..closed.complete(),
        answer: (method) {
          switch (method) {
            case 'isMinimized' || 'isMaximized':
              return false;
            case 'getBounds':
              return {'x': 120.0, 'y': 80.0, 'width': 1300.0, 'height': 800.0};
            case 'destroy':
              final file = File(p.join(temp.path, WindowGeometry.fileName));
              onDiskWhenItWent = file.existsSync()
                  ? file.readAsStringSync()
                  : 'no file';
          }
          return null;
        },
      );
      while (onDiskWhenItWent == null) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    });

    expect(onDiskWhenItWent, contains('"width":1300.0'));
  });

  testWidgets('a write that never ends does not keep the window', (
    tester,
  ) async {
    final never = Completer<WindowGeometry?>();
    unawaited(WindowGeometry.saveMeasured(() => never.future));
    final asked = await pressClose(
      tester,
      _ClosingDocument()..closed.complete(),
    );

    await tester.pump(const Duration(seconds: 1));
    expect(asked, isNot(contains('destroy')));
    await tester.pump(const Duration(seconds: 1));
    expect(asked, contains('destroy'));

    never.complete(null);
    await tester.pump();
  });
}

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.path);

  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

/// An open document whose close ends when the test says so.
class _ClosingDocument extends OpenDocument {
  final closed = Completer<void>();

  @override
  DocumentSession? build() => null;

  @override
  Future<File?> close() async {
    await closed.future;
    return null;
  }
}
