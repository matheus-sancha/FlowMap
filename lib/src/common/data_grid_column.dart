/// One column of a `DataGrid`.
class DataGridColumn {
  const DataGridColumn({
    required this.title,
    this.width = 128,
    this.numeric = false,
    this.readOnly = false,
    this.helper,
    this.help,
  });

  final String title;
  final double width;

  /// Marks the column as holding a number.
  ///
  /// **Nothing reads it as of 2026-08-29.** It right-aligned the cell, and the
  /// heading above it, until §8.3's drive centred both — so this is now set at
  /// twelve call sites and consulted at none. Kept rather than deleted because
  /// what each caller meant by it is real information about the column, and a
  /// paste that wanted to know whether a cell should parse as a number would
  /// ask exactly this. **Listed in §10 so it is removed or used rather than
  /// quietly inherited.**
  final bool numeric;

  /// A column that can be read but not typed into: a derived total, or a step
  /// with no workcenter bound to key its values by.
  final bool readOnly;

  /// Shown under the header, for a unit or a format hint.
  final String? helper;

  /// What the column *means*, behind an `ⓘ` on its title (§12.7b).
  ///
  /// Distinct from [helper], which is a format hint printed under the name and
  /// read every time. This is a definition a wrong conclusion depends on, and
  /// it hides until asked for.
  final String? help;
}
