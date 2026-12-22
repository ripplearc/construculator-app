// coverage:ignore-file
/// The cost category a [EstimateCostLine] belongs to.
///
/// Matches `CostItemType` of the estimation feature. The library keeps its own
/// copy because other features must not import the estimation feature.
enum CostLineCategory {
  /// Materials such as flooring, paint and drywall.
  material,

  /// Labor lines.
  labor,

  /// Equipment lines, including their delivery fee.
  equipment,
}
