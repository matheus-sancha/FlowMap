import 'dart:ffi';
import 'dart:io';

import 'package:flowmap/src/features/calendar/application/shift_pattern_spec.dart';
import 'package:flutter_test/flutter_test.dart';

/// What only shows in a zone that is not UTC and changes its clocks twice a year.
///
/// **The zone is set here, not taken from the machine.** CI runs in UTC, where
/// every day is 24 hours and an instant's UTC day is its local one, so each test
/// below would pass there whatever the code did. `flutter test` gives every file
/// a process of its own, so changing this one's zone reaches no other test and
/// there is nothing to put back.
///
/// Skipped on Windows, where Dart asks the system for the zone and `TZ` does
/// nothing.
void main() {
  setUpAll(() {
    if (Platform.isWindows) return;
    _setZone(_centralEurope);
    expect(
      DateTime(2026, 10, 26).difference(DateTime(2026, 10, 25)),
      const Duration(hours: 25),
      reason: 'the zone did not take, so nothing below would test anything',
    );
  });

  test('a UTC instant is on one day, whether or not that day was asked for '
      'before', () {
    // 23:30 UTC on the 10th is 01:30 on the 11th here.
    final instant = DateTime.utc(2026, 6, 10, 23, 30);
    final eleventh = DateTime(2026, 6, 11);

    expect(dateOnly(instant), eleventh, reason: 'cold');
    dateOnly(DateTime(2026, 6, 11, 12));
    expect(dateOnly(instant), eleventh, reason: 'warm');
  }, skip: Platform.isWindows);
}

/// Berlin's rule, written out so that no zone database has to be installed: an
/// hour forward on the last Sunday of March, and back on the last of October.
const _centralEurope = 'CET-1CEST,M3.5.0,M10.5.0/3';

void _setZone(String zone) {
  final libc = DynamicLibrary.process();
  final malloc = libc
      .lookupFunction<
        Pointer<Uint8> Function(Size),
        Pointer<Uint8> Function(int)
      >('malloc');
  final setenv = libc
      .lookupFunction<
        Int Function(Pointer<Uint8>, Pointer<Uint8>, Int),
        int Function(Pointer<Uint8>, Pointer<Uint8>, int)
      >('setenv');
  final tzset = libc.lookupFunction<Void Function(), void Function()>('tzset');

  Pointer<Uint8> cString(String text) {
    final bytes = [...text.codeUnits, 0];
    return malloc(bytes.length)..asTypedList(bytes.length).setAll(0, bytes);
  }

  setenv(cString('TZ'), cString(zone), 1);
  tzset();
}
