import 'dart:io';

import '../../../data/database/database.dart';
import '../../projects/data/projects_repository.dart';
import 'document_store.dart';
import 'flow_template.dart';
import 'flowmap_document.dart';
import 'template_binding.dart';

/// One template on the shelf, and what its manifest says without opening it.
class TemplateOnDisk {
  const TemplateOnDisk({required this.file, required this.manifest});

  final File file;
  final TemplateManifest manifest;
}

/// The templates folder, read from disk rather than from a table.
///
/// **Nothing records what is on the shelf.** A template is a file; dropping one
/// into the folder installs it and deleting it removes it, with no list to keep
/// in step. That is the same reason the recent-documents list is a convenience
/// and never a record.
class TemplatesRepository {
  TemplatesRepository(this._db, this._directory);

  final AppDatabase _db;

  /// The templates folder. Asked for each time, so nothing here holds a path.
  final Future<Directory> Function() _directory;

  /// Every readable template in the folder, by study name.
  Future<List<TemplateOnDisk>> shelf() async {
    final dir = await _directory();
    if (!dir.existsSync()) return const [];

    final found = <TemplateOnDisk>[];
    for (final entry in dir.listSync().whereType<File>()) {
      if (!entry.path.toLowerCase().endsWith('.${FlowTemplate.extension}')) {
        continue;
      }
      try {
        // The manifest is its own entry, so the shelf is listed without parsing
        // a single study — and one unreadable file does not empty the screen.
        found.add(
          TemplateOnDisk(
            file: entry,
            manifest: FlowTemplate.read(entry.readAsBytesSync()).manifest,
          ),
        );
      } catch (_) {
        continue;
      }
    }
    found.sort(
      (a, b) => a.manifest.studyName.toLowerCase().compareTo(
        b.manifest.studyName.toLowerCase(),
      ),
    );
    return found;
  }

  /// Saves one study from the open document as a template.
  Future<File> saveStudy({
    required String studyId,
    required bool includeDemand,
  }) async {
    final dir = await _directory();
    final template = await FlowTemplate.fromDatabase(
      _db,
      studyId: studyId,
      includeDemand: includeDemand,
    );

    await dir.create(recursive: true);

    // Named for the study, and never over something already there — the same
    // rule the one-time conversion uses for documents.
    var stem = template.manifest.studyName
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '-')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (!RegExp(r'[a-zA-Z0-9]').hasMatch(stem)) stem = 'Template';
    var name = '$stem.${FlowTemplate.extension}';
    var n = 2;
    while (File('${dir.path}${Platform.pathSeparator}$name').existsSync()) {
      name = '$stem ($n).${FlowTemplate.extension}';
      n++;
    }

    final file = File('${dir.path}${Platform.pathSeparator}$name');
    await DocumentStore.writeAtomically(file, template.write());
    return file;
  }

  /// Applies the template in [file] to the project [projectId].
  Future<BindingResult> apply({
    required String projectId,
    required File file,
  }) async {
    // **The project's plant, not the document's first one.** A document may
    // hold several plants (phase 8), and a template lands on the one the
    // project simulates.
    final plantId = await ProjectsRepository(_db).plantIdOf(projectId);
    if (plantId == null) {
      throw StateError('the open document has no plant to bind against');
    }

    final template = FlowTemplate.read(file.readAsBytesSync());
    if (template.manifest.isFromNewerFormat) {
      throw const DocumentFormatException(
        'This template was written by a newer version of FlowMap. '
        'Update FlowMap to use it.',
      );
    }

    return TemplateBinding(_db).apply(
      template,
      projectId: projectId,
      plantId: plantId,
    );
  }
}
