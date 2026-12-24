import 'dart:async';
import 'dart:io';

/// Runs [body] with every document's rename into place going through
/// [onRename], which throws what the disk would answer, or lets it happen.
///
/// `true` runs the rename; `false` answers as Windows does when somebody else
/// has the file open, with the error [code].
Future<T> renaming<T>(
  Future<T> Function() body, {
  required FutureOr<bool> Function(String temp) onRename,
  int code = 32,
}) => IOOverrides.runZoned(
  body,
  createFile: (path) {
    final file = Zone.root.run(() => File(path));
    return path.endsWith('.saving') ? _Temporary(file, onRename, code) : file;
  },
);

/// Runs [body] with its waits recorded in the returned list and skipped.
Future<List<Duration>> waitsOf(Future<void> Function() body) async {
  final waits = <Duration>[];
  await runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      createTimer: (self, parent, zone, duration, callback) {
        if (duration > Duration.zero) waits.add(duration);
        return parent.createTimer(zone, Duration.zero, callback);
      },
    ),
  );
  return waits;
}

class _Temporary implements File {
  _Temporary(this._file, this._onRename, this._code);

  final File _file;
  final FutureOr<bool> Function(String temp) _onRename;
  final int _code;

  @override
  String get path => _file.path;

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) =>
      _file.open(mode: mode);

  @override
  Future<File> rename(String newPath) async {
    if (await _onRename(path)) return _file.rename(newPath);
    throw FileSystemException(
      'Cannot rename file',
      path,
      OSError('The process cannot access the file', _code),
    );
  }

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) =>
      _file.delete(recursive: recursive);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
