/// How long work actually holds a workcenter (DESIGN.md §4.4, §7.6).
///
/// The other half of the calendar: the calendar says *when* a workcenter is
/// open, this says *how much* of that open time a piece of work consumes.
library;

/// Occupancy of one order at one step, before any queueing.
///
/// ```
/// effective = work × (1 + rework) ÷ availability ÷ operators
/// ```
///
/// Ten hours of work on a 74 % available workcenter with 3.7 % rework hold it for
/// 14.0 h of open working time.
///
/// **[work] is the whole order's**, its pieces already multiplied in (§7.6). An
/// order's share of a balance is worked out for the order (§6.2.1) and is no
/// longer any number of pieces, so there is no batch left to ask for here.
///
/// **[operators] is 1 everywhere but a labour-paced workcenter** (§7.5, v30). A
/// process time is *one operator's labour content*, so a crew of three does it
/// in a third of the time — three people on one part is not three parts at
/// once, it is the same part sooner. At a machine-paced workcenter the crew only
/// opens the shift and this stays 1, which is what every workcenter did before the
/// distinction existed.
///
/// **This is the only place availability turns into time on the clock**, for the
/// work and for the changeover before it ([effectiveChangeover]). The calendar
/// deliberately does not derate its open time (see
/// [WorkingCalendar.openTimePerWorkingDay]); doing both would count the loss
/// twice.
///
/// _Rejected: sampling breakdowns against availability._ Realistic queue
/// behaviour, but it needs replication counts, seeds and confidence intervals
/// on every metric, and makes two runs of the same study disagree — which is
/// unacceptable when the output is a headcount decision.
Duration effectiveProcessTime({
  required Duration work,
  required double availability,
  double rework = 0,
  int operators = 1,
}) {
  if (availability <= 0 || availability > 1) {
    throw ArgumentError.value(
      availability,
      'availability',
      'must be greater than 0 and at most 1',
    );
  }
  if (rework < 0) {
    throw ArgumentError.value(rework, 'rework', 'must not be negative');
  }
  if (operators < 1) {
    throw ArgumentError.value(operators, 'operators', 'must be at least 1');
  }
  return work * ((1 + rework) / availability / operators);
}

/// How long [changeover] holds a workcenter, before the work it is for.
///
/// **A setup spends the same usable hours the work does** (§4.4): ten hours a day
/// at 80 % is eight that can be used, whatever they are used on. So an hour of
/// setup there takes an hour and a quarter of the clock, and a setup of one
/// productive day takes one whole day.
///
/// The loss is all it shares with the work. Nothing about a setup is done again,
/// and a crew does not get through it sooner (§7.5).
Duration effectiveChangeover({
  required Duration changeover,
  required double availability,
}) => effectiveProcessTime(work: changeover, availability: availability);
