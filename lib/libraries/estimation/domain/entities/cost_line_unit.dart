// coverage:ignore-file
/// The units a [EstimateCostLine] quantity is counted in.
///
/// Matches the `Unit` enum of the estimation feature name for name. The library
/// keeps its own copy because other features must not import the estimation
/// feature.
enum CostLineUnit {
  /// Individual countable items.
  pieces,

  /// Linear length measured in meters.
  meters,

  /// Area measured in square meters.
  squareMeters,

  /// Volume measured in cubic meters.
  cubicMeters,

  /// Mass measured in kilograms.
  kilograms,

  /// Heavy mass measured in metric tons.
  tons,

  /// Volume measured in liters.
  liters,

  /// Time measured in hours.
  hours,

  /// Time measured in days.
  days,

  /// Bundled items counted as boxes.
  boxes,

  /// Bundled items counted as bags.
  bags,

  /// Rolled material counted as rolls.
  rolls,

  /// Sheet-based material counted as sheets.
  sheets,

  /// Length measured in feet.
  feet,

  /// Length measured in inches.
  inches,

  /// Length measured in yards.
  yards,

  /// Run of material measured in linear feet.
  linearFeet,

  /// Area measured in square feet.
  squareFeet,

  /// Area measured in square yards.
  squareYards,

  /// Roofing area counted in squares of 100 square feet.
  squares,

  /// Volume measured in cubic feet.
  cubicFeet,

  /// Volume measured in cubic yards.
  cubicYards,

  /// Liquid volume measured in US gallons.
  gallons,

  /// Mass measured in pounds.
  pounds,

  /// Heavy mass measured in short tons of 2,000 pounds.
  shortTons,

  /// Items counted in pairs.
  pairs,

  /// Items counted in dozens.
  dozens,

  /// Bundled items counted as bundles.
  bundles,

  /// Stacked goods counted as pallets.
  pallets,

  /// Sealants and adhesives counted as tubes.
  tubes,
}
