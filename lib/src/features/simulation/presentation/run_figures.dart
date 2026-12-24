import '../../../common/unit_labels.dart';
import '../../../l10n/generated/app_localizations.dart';

/// A dash rather than a zero where there is no figure: a zero is a number
/// someone will add up (§11).
String runDuration(AppLocalizations l10n, Duration? value) =>
    value == null ? '—' : formatAdaptiveDuration(l10n, value);

/// A whole percentage, and a dash where there is no figure.
String runPercent(double? value) =>
    value == null ? '—' : '${(value * 100).toStringAsFixed(0)}%';
