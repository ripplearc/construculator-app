// coverage:ignore-file
/// The three cost categories a markup is applied to.
///
/// Matches `CostItemType` from the estimation feature. Preview keeps its own
/// copy because one feature must not import another.
///
/// The declaration order is the order categories are listed in a charge, and
/// the order that wins a tie when a flat amount is split between them.
enum MarkupCategory {
  /// Materials such as flooring, paint and drywall.
  material,

  /// Labor lines.
  labor,

  /// Equipment lines, including their delivery fee.
  equipment,
}
