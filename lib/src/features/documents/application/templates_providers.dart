import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../data/database/database_providers.dart';
import '../data/documents_directory.dart';
import '../data/templates_repository.dart';

export '../data/templates_repository.dart' show TemplateOnDisk;

part 'templates_providers.g.dart';

/// Saving a template and applying one are **calls on this, not providers**
/// (field report, 2026-09-13). Saving was an auto-disposing `FutureProvider`
/// read once for its side effect, so by the time the file was written nothing
/// was listening and the provider had been disposed: refreshing the shelf
/// through its `ref` threw, the Templates screen kept the list it already had,
/// and the saved template never appeared. The caller refreshes the shelf
/// instead — see [refreshTemplateShelf].
///
/// Applying has one more reason: a provider keyed by the file hands back its
/// cached result, so applying the same template twice could quietly apply it
/// once.
@riverpod
TemplatesRepository templatesRepository(Ref ref) =>
    TemplatesRepository(ref.watch(appDatabaseProvider), templatesDirectory);

/// The templates on the shelf.
@riverpod
Future<List<TemplateOnDisk>> templates(Ref ref) =>
    ref.watch(templatesRepositoryProvider).shelf();

/// Tells the Templates screen to read its folder again.
///
/// Through the container rather than a widget's `ref`, which is gone if the
/// widget that started a save has left the screen by the time it finishes.
void refreshTemplateShelf(ProviderContainer container) =>
    container.invalidate(templatesProvider);
