import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// [File], counting the bytes read from it, and handing over at most [atMost]
/// at a time.
class CountedFile implements File {
  CountedFile(this._file, {this.atMost = 1 << 30, this.beforeOpen});

  final File _file;
  final int atMost;
  final void Function()? beforeOpen;
  int read = 0;

  @override
  String get path => _file.path;

  @override
  Directory get parent => _file.parent;

  @override
  Future<FileStat> stat() => _file.stat();

  @override
  Future<Uint8List> readAsBytes() => _file.readAsBytes();

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async {
    beforeOpen?.call();
    return _CountedHandle(await _file.open(mode: mode), this);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountedHandle implements RandomAccessFile {
  _CountedHandle(this._handle, this._file);

  final RandomAccessFile _handle;
  final CountedFile _file;

  @override
  Future<RandomAccessFile> setPosition(int position) =>
      _handle.setPosition(position);

  @override
  Future<Uint8List> read(int count) async {
    final bytes = await _handle.read(min(count, _file.atMost));
    _file.read += bytes.length;
    return bytes;
  }

  @override
  Future<void> close() => _handle.close();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
