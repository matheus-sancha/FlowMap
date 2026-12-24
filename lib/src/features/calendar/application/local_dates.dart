import 'shift_pattern_spec.dart' show dateOnly;

/// The midnights of local dates, each built once however many calendars are
/// walked over them.
///
/// Building a local `DateTime` is most of what walking a calendar costs, and the
/// answer is the same for every workcenter in the plant (DESIGN.md §16.9). So a
/// caller with fifty calendars to walk over twenty years hands them all one of
/// these.
///
/// Dates are counted, not stepped: [numberOf] a date is how many days it is past
/// 1970, so the date after is one more whatever its length.
class LocalDates {
  final Map<int, LocalDate> _dates = {};

  /// The number of the local date holding [t].
  int numberOf(DateTime t) {
    final day = dateOnly(t);
    return _number(day.year, day.month, day.day);
  }

  LocalDate operator [](int number) => _dates[number] ??= LocalDate._(
    midnight: _midnight(number),
    next: _midnight(number + 1),
    isOrdinary: _isWholeDay(number) && _isWholeDay(number + 1),
  );

  /// The first instant of a month. [month] may run past December, as it may in a
  /// `DateTime`.
  DateTime monthStart(int year, int month) =>
      this[_number(year, month, 1)].midnight;

  /// Only ever counted in UTC, where every day is as long as the next.
  static int _number(int year, int month, int day) =>
      DateTime.utc(year, month, day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;

  final Map<int, DateTime> _midnights = {};

  DateTime _midnight(int number) => _midnights[number] ??= () {
    final utc = DateTime.fromMillisecondsSinceEpoch(
      number * Duration.millisecondsPerDay,
      isUtc: true,
    );
    return DateTime(utc.year, utc.month, utc.day);
  }();

  bool _isWholeDay(int number) =>
      _midnight(number + 1).millisecondsSinceEpoch -
          _midnight(number).millisecondsSinceEpoch ==
      Duration.millisecondsPerDay;
}

/// One local date.
class LocalDate {
  const LocalDate._({
    required this.midnight,
    required this.next,
    required this.isOrdinary,
  });

  final DateTime midnight;

  /// The midnight that closes it.
  final DateTime next;

  /// Whether this date and the one after are both 24 hours long, so a clock
  /// reading on either is that many hours after [midnight].
  ///
  /// The date after counts because a night shift ends on it, and a break longer
  /// than that shift's morning pulls the end back into this one. The date before
  /// does not: its night shift ends on a reading of this date.
  final bool isOrdinary;
}
