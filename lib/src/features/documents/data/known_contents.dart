import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// What a session last read from its document's file or wrote to it, and
/// whether that is still what is there (DESIGN.md §2).
///
/// **Asked before every save, so it must be cheap; and never wrongly yes, so
/// the time is not believed on its own.** A folder can keep times to two
/// seconds, a sync client can carry over the time a file had elsewhere, and
/// two documents that differ by a digit are often equally long. So a file whose
/// length and time are the ones known still has its end compared, which is
/// where a zip lists the checksum of everything in it: another document has
/// others. Any other time, earlier or later, and the whole file is
/// compared — a second look that only costs reading it.
class KnownContents {
  KnownContents(this.bytes);

  final Uint8List bytes;

  /// The file's modified time when it is known to have held [bytes].
  DateTime? _modified;

  /// How much of the end is compared when nothing else looks different.
  ///
  /// The list of checksums is a few hundred bytes. This is more because it
  /// costs a share no more trips, and a document this short is compared whole.
  static const tailLength = 64 * 1024;

  /// Reads [file]. The time is looked at first, so that a file replaced in
  /// between has a time of its own and is compared whole.
  static Future<KnownContents> read(File file) async {
    final modified = (await file.stat()).modified;
    return KnownContents(await file.readAsBytes()).._modified = modified;
  }

  /// Notes the time of [file], which has just been written with [bytes].
  Future<void> noteTime(File file) async =>
      _modified = (await file.stat()).modified;

  /// Whether [file] still holds [bytes].
  ///
  /// A file that is simply gone does: writing it again replaces nothing.
  Future<bool> isStillIn(File file) async {
    final found = await file.stat();
    if (found.type == FileSystemEntityType.notFound) return true;
    if (found.size != bytes.length) return false;
    if (found.modified == _modified) {
      return _matchesFrom(max(0, bytes.length - tailLength), file);
    }
    if (!await _matchesFrom(0, file)) return false;
    _modified = found.modified;
    return true;
  }

  Future<bool> _matchesFrom(int start, File file) async {
    final handle = await file.open();
    try {
      await handle.setPosition(start);
      // A read may give less than it was asked for, and nothing only at the end.
      for (var at = start; at < bytes.length;) {
        final found = await handle.read(bytes.length - at);
        if (found.isEmpty) return false;
        for (final byte in found) {
          if (byte != bytes[at++]) return false;
        }
      }
      return true;
    } finally {
      await handle.close();
    }
  }
}
