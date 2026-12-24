import '../../calendar/application/effective_time.dart';
import 'engine_queues.dart';

/// What it costs [server] to take [waiting] at [now]: the changeover and the
/// work, and the occupancy the two of them hold it for.
({
  int operators,
  Duration changeover,
  Duration labour,
  Duration labourBeforeRework,
  Duration occupancy,
})
stepCost(RunServer server, WaitingOrder waiting, {required DateTime now}) {
  final schedule = server.workcenter.schedule;
  final availability = schedule.availabilityOn(now);

  // **The crew on the shift this work starts in** (§7.5, v30), and only where
  // the workcenter's type says the crew *is* its throughput. Read at `now` and
  // held for the whole job, exactly as availability above is — a job
  // beginning at 22:00 under a two-operator night shift is costed at two even
  // if it runs into a three-operator morning. Letting the rate change
  // mid-process is a different engine, and one §4.4 already declines.
  final operators = server.workcenter.labourPaced
      ? server.workcenter.calendar.operatorsAt(now)
      : 1;

  // A changeover is the teardown this server still owes plus the setup the
  // arriving order needs, charged together and discounted together when the
  // part has not changed (§7.6).
  //
  // **`days` resolves against this server's productive day**, which is why the
  // step carries a value and a unit rather than a duration: a pool's three
  // machines do not share a working day, and there is no representative one to
  // pick. Same day as the Process Specific Takt sitting beside it in the
  // editor, so the dialog has one kind of day (§17.4).
  final productiveDay =
      server.workcenter.calendar.openTimePerWorkingDay(now) * availability;

  // No previous order counts as *not the same part*: an empty workcenter at cold
  // start is set up for nothing.
  final repeated = server.lastPartId == waiting.order.partId;

  // **Availability is charged on it as it is on the work** (§4.4): both spend
  // the hours this server can be used. That is once in every unit, because
  // `days` above only says how many usable hours were typed. Rework attaches to
  // the part's work only.
  final changeover = effectiveChangeover(
    changeover:
        (server.teardownOwed?.teardownAt(productiveDay, repeated: repeated) ??
            Duration.zero) +
        waiting.step.setupAt(productiveDay, repeated: repeated),
    availability: availability,
  );

  // Kept apart from the changeover rather than only summed, because the work
  // is what §7.4's balance moves between workcenters and a run had no way to
  // state it: the step rows bracket the work on the calendar, so a bigger
  // share and a longer weekend look identical (§7.10, v21).
  final work = effectiveProcessTime(
    work: waiting.work,
    availability: availability,
    rework: schedule.reworkOn(now),
    operators: operators,
  );
  // **The same work in labour hours** — what the crew between them spent,
  // rather than how long the workcenter was held (§7.5, v30). The two are the
  // same number everywhere but an operator-paced workcenter, and there they
  // differ by the crew: three people hold a bench for four hours and spend
  // twelve.
  //
  // This is what a step *stores*, because it is the half §10.3 draws against
  // an operator-paced capacity — counting a crewed workcenter's demand in
  // workcenter-hours against a denominator in operator-hours would divide the
  // crew out twice. The span the workcenter was actually held for is
  // `processStart → processEnd`, which is what the Gantt draws and what
  // `busyByWorkcenter` sums, so nothing that measures occupancy reads this.
  final labour = effectiveProcessTime(
    work: waiting.work,
    availability: availability,
    rework: schedule.reworkOn(now),
  );
  // The same work with rework left off (§10.2). Computed rather than divided
  // back out of `work`: the two differ by a rounding otherwise, and a stacked
  // bar whose segments do not sum to the whole is the §7.6 failure again.
  final labourBeforeRework = effectiveProcessTime(
    work: waiting.work,
    availability: availability,
  );
  final occupancy = work + changeover;

  return (
    operators: operators,
    changeover: changeover,
    labour: labour,
    labourBeforeRework: labourBeforeRework,
    occupancy: occupancy,
  );
}
