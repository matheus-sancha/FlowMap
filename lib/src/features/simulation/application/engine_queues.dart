import '../../calendar/application/working_calendar.dart';
import 'sim_model.dart';

/// What can happen in a run, in the order it is handled at a shared instant.
enum RunEventKind {
  /// A workcenter finished an order. First at a shared instant, so the freed
  /// server is visible to everything else happening then.
  finish,

  /// An order reached a node.
  arrive,

  /// A release slot came round.
  slot,

  /// A workcenter's shift opened and it may pick up work.
  wake,
}

/// Something due at an instant, on the engine's queue.
class RunEvent implements Comparable<RunEvent> {
  RunEvent(
    this.at,
    this.kind,
    this.seq, {
    this.study,
    this.order,
    this.index,
    this.server,
  });

  final DateTime at;
  final RunEventKind kind;

  /// Insertion order, so two events that tie on everything else still order.
  final int seq;

  /// Whose slot came round, or whose [order] arrived.
  final SimStudy? study;

  final SimOrder? order;

  /// Where on the flow [order] looks for its next step from.
  final int? index;

  /// The server that finished, or whose shift opened.
  final RunServer? server;

  @override
  int compareTo(RunEvent other) {
    final time = at.compareTo(other.at);
    if (time != 0) return time;
    final rank = kind.index.compareTo(other.kind.index);
    if (rank != 0) return rank;
    return seq.compareTo(other.seq);
  }
}

/// A binary heap, written rather than imported.
///
/// Forty lines against a dependency to keep current, and it puts the ordering
/// rules that make the run deterministic in this file, beside it. Two
/// things use it: the events, and the orders standing in each lane.
class RunHeap<T> {
  RunHeap(this._compare);

  /// Must never tie, or what comes out first depends on what went in first.
  final int Function(T a, T b) _compare;

  final List<T> _heap = [];

  bool get isEmpty => _heap.isEmpty;

  int get length => _heap.length;

  T get first => _heap.first;

  /// Everything in it, in no order a reader may rely on.
  Iterable<T> get items => _heap;

  void add(T item) {
    _heap.add(item);
    var child = _heap.length - 1;
    while (child > 0) {
      final parent = (child - 1) ~/ 2;
      if (_compare(_heap[child], _heap[parent]) >= 0) break;
      _swap(child, parent);
      child = parent;
    }
  }

  T removeFirst() {
    final first = _heap.first;
    final last = _heap.removeLast();
    if (_heap.isNotEmpty) {
      _heap[0] = last;
      var parent = 0;
      while (true) {
        final left = parent * 2 + 1;
        final right = left + 1;
        var smallest = parent;
        if (left < _heap.length && _compare(_heap[left], _heap[smallest]) < 0) {
          smallest = left;
        }
        if (right < _heap.length &&
            _compare(_heap[right], _heap[smallest]) < 0) {
          smallest = right;
        }
        if (smallest == parent) break;
        _swap(parent, smallest);
        parent = smallest;
      }
    }
    return first;
  }

  void _swap(int a, int b) {
    final tmp = _heap[a];
    _heap[a] = _heap[b];
    _heap[b] = tmp;
  }
}

/// One unit of a workcenter, during a run.
///
/// A workcenter with `units > 1` has several of these, and they are independent in
/// every way that matters: each has its own clock, its own busy total and its
/// own [lastPartId], so two units of one machine pay changeovers separately —
/// which is what running two orders at once means (§3.1).
class RunServer {
  RunServer(this.id, this.workcenter);

  /// `wc-1#0`. Distinct from the workcenter id, which several servers share.
  final String id;

  final SimWorkcenter workcenter;

  /// The lanes it may pull from: its own workcenter's, and one for each pool it
  /// is a member of. In the order the studies' flows reach them.
  final List<RunLane> lanes = [];

  /// What chooses between the heads of [lanes] (§7.4): the rule they are all on,
  /// or [_byArrival] when they are not all on one.
  ///
  /// **Every lane counts, whether or not anyone is standing in it**, so this is
  /// settled once, when the first choice comes up, and holds for the run.
  late final int Function(WaitingOrder a, WaitingOrder b) betweenHeads = _between({
    for (final lane in lanes) lane.queue.effectiveRule,
  });

  /// Null when idle.
  DateTime? busyUntil;

  /// The part it last ran, for the changeover rule (§7.6).
  ///
  /// Null at cold start, and since v17 that is **not** a free pass: an empty
  /// workcenter is set up for nothing, so no previous order counts as not the same
  /// part and the first order pays in full. That removes the one special case
  /// the rule used to carry.
  String? lastPartId;

  /// The teardown this server still owes for the order it last ran (§7.6).
  ///
  /// **Teardown is charged with the next setup rather than at the end of the
  /// order that incurred it.** Setup looks backwards and `lastPartId` already
  /// answers it; teardown looks forwards — a workcenter is only stripped because
  /// something different is coming — and at the moment an order finishes the
  /// engine has not picked the next one. So the debt is remembered and settled
  /// when the answer exists, which is what a changeover physically is.
  ///
  /// The last order at a workcenter never pays it, and that is correct rather than
  /// an omission: nothing waits on it, so it moves no figure anyone reads.
  SimStep? teardownOwed;

  Duration busy = Duration.zero;

  /// The last wake scheduled, so a settle pass does not queue it twice.
  DateTime? wakeAt;

  /// The open window this server is in, or the next one ahead of it.
  ///
  /// Cached because the dispatcher asks after every event, and walking the
  /// calendar each time was the whole cost of a run: one question per shift
  /// instead of one per event (§14).
  OpenInterval? window;

  /// Its calendar can never open. Recorded once rather than rediscovered on
  /// every pass.
  bool dead = false;

  /// When it finished an order it could not put down, or null when it is not
  /// blocked (§5.5).
  ///
  /// A blocked server is **not idle**: it is holding a finished order and
  /// cannot start another. That is what makes blocking propagate backwards up
  /// the line, which is the whole behaviour a lane's capacity buys.
  DateTime? blockedSince;

  /// Total time spent holding finished orders with nowhere to put them.
  ///
  /// Kept apart from [busy] rather than added to it, so utilization keeps
  /// meaning "working" and a jam cannot be reported as output (§8.3).
  Duration blocked = Duration.zero;

  bool get isIdle => busyUntil == null;
}

/// An order standing in the queue in front of a step.
class WaitingOrder {
  WaitingOrder({
    required this.study,
    required this.order,
    required this.nodeIndex,
    required this.step,
    required this.since,
    required this.work,
    required this.lane,
  });

  final SimStudy study;
  final SimOrder order;
  final int nodeIndex;
  final SimStep step;
  final DateTime since;

  /// The queue it is standing in — the one belonging to the step's target, and
  /// shared with every other step that names it (§5.5).
  final RunLane lane;

  /// What the whole batch costs at this step, before any rework.
  final Duration work;

  /// When it entered its lane, counted over every lane in the run, so whatever
  /// is still standing at the end is reported in the order it queued.
  late int entered;
}

/// The queue in front of one dispatch target, while the run fills and empties it
/// (§5.5, §7.4).
///
/// **One per target, across every study.** Two lines feeding one workcenter had a
/// floor space each while this was counted by `(study, step)`. One lane is what
/// makes a shared queue actually shared: an order from line B fills a slot line A
/// can then not have, which is the contention §7.7 exists to model.
class RunLane {
  RunLane(this.queue) : orders = RunHeap(_inOrderOf(queue.effectiveRule));

  final SimQueue queue;

  /// Who is standing in it, the next to be served first.
  ///
  /// **Kept in the lane's own order**, by [SimQueue.effectiveRule], which is
  /// where the FIFO default lives (v28). A server used to look for its next
  /// order through everyone waiting anywhere, for every free server, after every
  /// event: nine tenths of a run with queues in it (§14).
  final RunHeap<WaitingOrder> orders;

  /// Every server that may pull from it, one per unit of each candidate.
  final List<RunServer> servers = [];

  /// Whether it can take one more. An order is in the lane from the moment it
  /// enters until a server pulls it out.
  bool get hasRoom {
    final capacity = queue.capacity;
    return capacity == null || orders.length < capacity;
  }
}

/// How a lane under [rule] orders what stands in it (§7.4).
///
/// Each rule adds its own first key; all of them fall through to [_byArrival].
int Function(WaitingOrder a, WaitingOrder b) _inOrderOf(DispatchRule rule) =>
    switch (rule) {
      DispatchRule.fifo => _byArrival,
      DispatchRule.earliestDueDate => (a, b) {
        final due = a.order.needDate.compareTo(b.order.needDate);
        return due != 0 ? due : _byArrival(a, b);
      },
      DispatchRule.shortestProcessing => (a, b) {
        final work = a.work.compareTo(b.work);
        return work != 0 ? work : _byArrival(a, b);
      },
      // **The one rule that inverts the fall-through rather than adding a
      // key.** Every other rule breaks ties by arrival ascending; a stack is
      // arrival descending, so the last order to reach the queue is the one
      // on top of it.
      DispatchRule.lifo => (a, b) {
        final last = b.since.compareTo(a.since);
        return last != 0 ? last : _byArrival(a, b);
      },
    };

/// How a server whose lanes are on [rules] orders their heads (§7.4).
int Function(WaitingOrder a, WaitingOrder b) _between(Set<DispatchRule> rules) =>
    rules.length == 1 ? _inOrderOf(rules.single) : _byArrival;

/// Arrival, then **need date**, then sequence number, then order id — so
/// contention between two studies over a shared workcenter is reproducible.
///
/// What every rule falls through to, and what chooses between the heads of two
/// lanes on different rules (§7.4).
///
/// **The need date refills the slot study priority held** (#6, v28). Priority
/// sat here, below arrival, which is why it could never expedite anything:
/// two orders reaching a workcenter at different times never get this far. What
/// the slot actually decides is a *tie* on arrival — 78 of them in the live
/// database's 189,623 step rows, and **27 were settled by comparing two
/// UUIDs**, so *"why did this order go first?"* was unanswerable a third of
/// the time.
///
/// It is a **no-op on an EDD lane**, where the need date is already the first
/// key, and on every pair that does not tie on arrival. So it fires exactly
/// where FIFO, LIFO and SPT have nothing left to say, and makes the answer a
/// planner's sentence: *"both arrived at 09:00; that one was due first."*
///
/// The cost, stated plainly: a FIFO lane is no longer purely FIFO in its
/// residue. Accepted, because that residue is a UUID today, which is not FIFO
/// either — and §4.4 wants a run's output explicable, not merely repeatable.
/// *Rejected: the study name*, which is editable, so fixing a typo in one could
/// silently reorder a run.
int _byArrival(WaitingOrder a, WaitingOrder b) {
  final arrival = a.since.compareTo(b.since);
  if (arrival != 0) return arrival;

  final due = a.order.needDate.compareTo(b.order.needDate);
  if (due != 0) return due;

  final sequence = a.order.sequence.compareTo(b.order.sequence);
  if (sequence != 0) return sequence;

  // Two orders of one study cannot share a sequence number, so this only
  // separates orders of two studies that tied on arrival and are due the
  // same day.
  return a.order.id.compareTo(b.order.id);
}
