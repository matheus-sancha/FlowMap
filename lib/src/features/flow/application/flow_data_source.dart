import 'takt_balance.dart';

/// Which numbers the process boxes show (DESIGN.md §5.4).
enum FlowDataSource {
  /// The dummy part whose process time at each step is one takt of that step's
  /// own capacity (§6.1). Available as soon as takt and schedules exist, and
  /// the yardstick every other source is measured against.
  flowEquivalent,

  /// One demand part's own process times, rework included (§6.2).
  singlePart,

  /// Every part that visits the step, weighted by the pieces due in the period.
  weightedVariants;

  /// Whether this source reads real process times out of the demand table, and
  /// therefore has an equivalence to report against the yardstick.
  bool get isDemandPart => this != FlowDataSource.flowEquivalent;
}

/// What the map needs from the demand table when the boxes are showing a real
/// part (DESIGN.md §5.4, §6.2).
///
/// A plain value type owned by the flow rather than the demand feature: the
/// demand grid's columns are these process boxes, so demand already depends on
/// the flow, and this keeps that one-way.
class FlowDemandInput {
  const FlowDemandInput({
    this.processTimes = const {},
    this.piecesDueInPeriod = const {},
    this.selectedPartId,
    this.selectedPartNumber,
    this.batchSize = 1,
    this.stockBatchSize = 1,
  });

  /// How many pieces the boxes are costing at once (§7.6).
  ///
  /// **The map used to have no notion of a batch**, so a box showed one piece
  /// while the engine charged `pt × batch ÷ availability` — an order of ten read
  /// a tenth of what the run did, and the two screens could not be reconciled.
  /// It defaults to the batch the selected part's orders actually use and is
  /// overridable, which is what makes lot sizing something the map can be asked
  /// about (§7.6's "Batch Size is a real lever").
  ///
  /// One under [FlowDataSource.flowEquivalent]: the dummy part is one piece by
  /// definition (§6.1).
  final int batchSize;

  /// How many pieces make an order, for saying how long a pile of them lasts
  /// (§5.5): the average over the **study's** orders ([averageBatchSize]).
  ///
  /// **Not [batchSize]**, which is the selected part's or a figure somebody is
  /// trying out on the toolbar. The pile holds whatever parts the line makes and
  /// was counted before anyone asked what a lot of five would do, so its days do
  /// not change with the part on screen, and the run reads the same figure.
  final double stockBatchSize;

  /// `partId → nodeId → stored per-piece time`, exactly as typed. Rework
  /// is applied here, not stored (§4.4).
  final Map<String, Map<String, Duration>> processTimes;

  /// Pieces of each part with a need date inside the viewed span — the mix that
  /// weights [FlowDataSource.weightedVariants].
  final Map<String, int> piecesDueInPeriod;

  final String? selectedPartId;
  final String? selectedPartNumber;
}
