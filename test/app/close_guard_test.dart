import 'dart:async';
import 'dart:io';

import 'package:flowmap/src/app/close_guard.dart';
import 'package:flowmap/src/features/documents/application/document_session.dart';
import 'package:flowmap/src/features/documents/application/documents_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The window waits for the document, and only for so long.
///
/// A close waits for a write already under way (#99), so a write that never
/// ends is held up by nothing but this guard.
void main() {
  /// Mounts the guard over [document], presses the window's close button, and
  /// returns what the window has been asked to do, as it goes on.
  Future<List<String>> pressClose(
    WidgetTester tester,
    _ClosingDocument document,
  ) async {
    const channel = MethodChannel('window_manager');
    final asked = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      asked.add(call.method);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [openDocumentProvider.overrideWith(() => document)],
        child: const CloseGuard(child: SizedBox.shrink()),
      ),
    );
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(
        const MethodCall('onEvent', {'eventName': 'close'}),
      ),
      (_) {},
    );
    await tester.pump();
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

  testWidgets('a document that never closes does not keep the window', (
    tester,
  ) async {
    final asked = await pressClose(tester, _ClosingDocument());

    await tester.pump(const Duration(seconds: 7));
    expect(asked, isNot(contains('destroy')));
    await tester.pump(const Duration(seconds: 1));

    expect(asked, contains('destroy'));
  });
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
