import 'engine_queues.dart';
import 'sim_model.dart';
import 'sim_result.dart';

/// What a run writes down as it goes: every step it started, every slot that
/// went out empty, and what became of each order.
class RunRecord {
  final List<SimOrderStep> rows = [];
  final List<SimEmptySlot> empties = [];
  final Map<String, DateTime?> released = {};
  final Map<String, DateTime?> delivered = {};

  /// The takt each order opened under (§7.9), kept from its release until its
  /// last step is costed.
  ///
  /// **On the order, because that is what it is a property of.** An order takes
  /// the takt in force when it opens and keeps it the whole way down the plant,
  /// so a step reached in June is still worth what it was worth in March —
  /// re-reading the schedule at the moment of service is the mid-flight
  /// re-cadencing §18.3 rules out.
  final Map<String, SimTakt?> takt = {};

  /// Why a study stopped opening orders before its sequence ran out, or absent
  /// where it did not (§7.9.2).
  ///
  /// Only ever *"the line has no takt from here"*: every other reason a slot
  /// goes unused spends the slot and comes round again, which is an empty slot
  /// (§18.5). This one ends the cadence, so there is no next slot to record.
  final Map<String, DateTime> cadenceEnded = {};

  /// Which `rows` entry belongs to the order a server is holding, so the block
  /// it is serving can be written onto that row when it ends.
  final Map<String, int> rowOfServer = {};

  /// Writes how long [server] held its order onto that order's step row.
  void recordHeld(RunServer server, Duration held) {
    // Written onto the step that was blocked, not onto the one about to
    // start: the jam belongs to the order the workcenter could not put down.
    if (rowOfServer[server.id] case final index?) {
      final row = rows[index];
      // **Every field, because this rebuilds the row rather than amending
      // it.** Three were missing — `processSeconds`,
      // `processSecondsBeforeRework` and `changeoverSeconds` — so a step
      // whose workcenter was ever blocked threw away work the engine had
      // already measured, and threw it away *after* measuring it, which is
      // why nothing upstream could notice.
      //
      // It is not a reporting gap: `occupation_graph.dart` reads demand out
      // of exactly these columns, so a blocked step contributed **nothing**
      // to the Occupation view. The live database had 201 such steps in one
      // run of 1,871 — about a ninth of the work absent from a figure people
      // are asked to act on, with null and "was blocked" correlating
      // perfectly and no exceptions either way.
      //
      // A rebuild that copies *most* fields is the shape of the fault, so the
      // guard is a test that a blocked step keeps its work, not vigilance
      // here.
      rows[index] = SimOrderStep(
        studyId: row.studyId,
        orderId: row.orderId,
        nodeId: row.nodeId,
        workcenterId: row.workcenterId,
        queueStart: row.queueStart,
        processStart: row.processStart,
        processEnd: row.processEnd,
        changeoverIncurred: row.changeoverIncurred,
        changeoverSeconds: row.changeoverSeconds,
        processSecondsBeforeRework: row.processSecondsBeforeRework,
        processSeconds: row.processSeconds,
        laneNodeId: row.laneNodeId,
        blocked: held,
      );
    }
  }
}
