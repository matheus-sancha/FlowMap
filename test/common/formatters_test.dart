import 'package:flowmap/src/common/formatters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a short duration is the start of the long one', () {
    for (final (duration, long, short) in const [
      (Duration(hours: 173, minutes: 24, seconds: 12), '173:24:12', '173:24'),
      (Duration(hours: 35, minutes: 21, seconds: 36), '35:21:36', '35:21'),
      (Duration(minutes: 1), '00:01:00', '0:01'),
      (Duration.zero, '00:00:00', '0:00'),
    ]) {
      expect(formatDurationHms(duration), long);
      expect(formatDurationHm(duration), short);
    }
    expect(formatDurationHm(-const Duration(minutes: 75)), '-1:15');
  });

  test('a short duration under a minute does not read as nothing', () {
    expect(formatDurationHm(const Duration(seconds: 59)), '<0:01');
  });
}
