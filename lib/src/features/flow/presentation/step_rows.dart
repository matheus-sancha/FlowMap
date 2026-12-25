import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../common/formatters.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../demand/application/demand_table.dart' show demandTargetOf;
import '../../schedules/application/schedules_providers.dart'
    show formatOperatorsPerShift;
import '../../summary/application/summary_providers.dart';
import '../application/flow_step_view.dart';

/// One figure of a step, as its box and the panel under the map both write it
/// (DESIGN.md §5.4).
///
/// `warning` is for the one that can be a hard constraint: occupation above 100 %
/// (§8.1). `help` is said on hover where the figure is not simply what somebody
/// typed.
typedef StepRow = ({String label, String value, String? help, bool warning});

/// Required hours over available productive hours for the period at what [step]
/// targets (§8.1), or null where nobody has given it demand.
///
/// From the Summary, because that is the only thing that knows what demand asks
/// of a workcenter. One that two steps both visit reports the load of both,
/// because it is one machine.
double? watchOccupation(WidgetRef ref, String studyId, FlowStepView step) {
  final targetId = demandTargetOf(step.node);
  if (targetId == null) return null;
  return ref.watch(
    summaryViewProvider(
      studyId,
    ).select((summary) => summary?.occupationByTarget[targetId]),
  );
}

/// Every figure there is of [step]: seven, and *Equivalent* under a demand
/// source.
List<StepRow> stepRows(
  AppLocalizations l10n,
  FlowStepView step, {
  required double? occupation,
}) => [
  (
    label: _marked(l10n, step, l10n.stepProcessTime),
    value: step.processTime == null
        ? '—'
        : formatDurationHms(step.processTime!),
    help: _processTimeHelp(l10n, step),
    warning: false,
  ),
  // One takt of this workcenter's own capacity (§6.1) — the yardstick the row
  // above is measured against. Shown whatever the data source, so a part's
  // process time can be read against the takt without changing anything; under
  // the flow equivalent the two are the same number by construction, which is
  // itself worth seeing.
  _plain(
    l10n.stepCycleTime,
    step.equivalentProcessTime == null
        ? '—'
        : formatDurationHms(step.equivalentProcessTime!),
  ),
  // How many takts of this workcenter's capacity the part actually consumes
  // (DESIGN.md §6.2). Only under a demand source: the equivalent's own
  // equivalence is 1.00 by construction, and a row of ones says nothing.
  if (step.dataSource.isDemandPart)
    _plain(
      l10n.stepEquivalence,
      step.equivalence == null ? '—' : step.equivalence!.toStringAsFixed(2),
    ),
  _plain(l10n.stepChangeover, formatDurationHms(step.changeover)),
  _plain(l10n.availability, _availability(step)),
  _plain(
    l10n.stepOperators,
    step.operatorsPerShift.isEmpty
        ? '—'
        : formatOperatorsPerShift(step.operatorsPerShift),
  ),
  _plain(
    l10n.scheduleShifts,
    step.operatorsPerShift.isEmpty ? '—' : '${step.staffedShiftCount}',
  ),
  _occupation(l10n.occupation, occupation),
];

/// What a reader compares the boxes by, where there is no room for the rest.
///
/// Each is one of [stepRows] with its label and its seconds cut.
List<StepRow> stepRowsInBrief(
  AppLocalizations l10n,
  FlowStepView step, {
  required double? occupation,
}) => [
  (
    label: _marked(l10n, step, l10n.stepProcessTimeShort),
    value: step.processTime == null ? '—' : formatDurationHm(step.processTime!),
    help: _processTimeHelp(l10n, step),
    warning: false,
  ),
  _plain(l10n.stepChangeoverShort, formatDurationHm(step.changeover)),
  _plain(l10n.availabilityShort, _availability(step)),
  _occupation(l10n.occupationShort, occupation),
];

StepRow _plain(String label, String value) =>
    (label: label, value: value, help: null, warning: false);

/// The process time's [label], with a mark on a step whose figure is not
/// simply one takt.
///
/// A step whose equivalent is its own is marked — a reader comparing two boxes
/// has to know one of them is not measured in takts.
///
/// **And a rebalanced step is marked too** (§7.4). What is shown there is the
/// group's work split against the takt, not what was measured at this
/// workcenter, so a reader comparing the box with the demand grid would
/// otherwise find two numbers and no explanation — which is exactly how §7.6's
/// inverted metric survived.
String _marked(AppLocalizations l10n, FlowStepView step, String label) =>
    switch (step) {
      _ when step.isBalanced => '$label ${l10n.stepBalancedMark}',
      _ when step.usesLocalEquivalent => '$label *',
      _ => label,
    };

String? _processTimeHelp(AppLocalizations l10n, FlowStepView step) =>
    step.isBalanced
    ? l10n.stepBalancedHelp(
        step.typeName ?? '',
        formatDurationHms(step.measuredProcessTime ?? Duration.zero),
      )
    : null;

String _availability(FlowStepView step) =>
    step.availability == null ? '—' : '${(step.availability! * 100).round()}%';

StepRow _occupation(String label, double? value) => (
  label: label,
  // A dash, never a zero: a workcenter nobody has given demand to is not idle,
  // it is unmeasured, and the two must not look alike.
  value: value == null ? '—' : '${(value * 100).round()}%',
  help: null,
  warning: (value ?? 0) > 1,
);

/// What [step] stands on: its workcenter's type, or how many workcenters its pool
/// holds. Null where the workcenter has no type.
String? stepKind(AppLocalizations l10n, FlowStepView step) =>
    step.poolMemberCount != null
    ? l10n.stepPoolMembers('${step.poolMemberCount}')
    : step.typeName;
