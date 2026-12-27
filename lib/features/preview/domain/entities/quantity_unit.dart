/// The units a quantity line can be printed in.
///
/// Preview keeps its own copy of the estimation units, because one feature
/// must not import another. It also has weeks, which the estimation units do not
/// have, so no line prints them today.
// TODO: [CA-1726] Decide if equipment can be entered in weeks, then fill or remove [weeks]
// https://ripplearc.youtrack.cloud/issue/CA-1726
enum QuantityUnit {
  /// Individual countable items.
  pieces,

  /// Length in meters.
  meters,

  /// Area in square meters.
  squareMeters,

  /// Volume in cubic meters.
  cubicMeters,

  /// Mass in kilograms.
  kilograms,

  /// Mass in metric tons.
  tons,

  /// Volume in liters.
  liters,

  /// Time in hours.
  hours,

  /// Time in days.
  days,

  /// Time in weeks.
  weeks,

  /// Boxes.
  boxes,

  /// Bags.
  bags,

  /// Rolls.
  rolls,

  /// Sheets of panel goods.
  sheets,

  /// Length in feet.
  feet,

  /// Length in inches.
  inches,

  /// Length in yards.
  yards,

  /// Run of material in linear feet.
  linearFeet,

  /// Area in square feet.
  squareFeet,

  /// Area in square yards.
  squareYards,

  /// Roofing area in squares of 100 square feet.
  squares,

  /// Volume in cubic feet.
  cubicFeet,

  /// Volume in cubic yards.
  cubicYards,

  /// Liquid volume in US gallons.
  gallons,

  /// Mass in pounds.
  pounds,

  /// Mass in short tons of 2,000 pounds.
  shortTons,

  /// Pairs.
  pairs,

  /// Dozens.
  dozens,

  /// Bundles.
  bundles,

  /// Pallets.
  pallets,

  /// Tubes.
  tubes;

  /// Whether the unit is sold by count, so an order has to be a whole number.
  ///
  /// The team fixed this list: the count and packaging units, and gallons.
  bool get soldByCount => switch (this) {
    pieces ||
    pairs ||
    dozens ||
    bags ||
    boxes ||
    rolls ||
    sheets ||
    bundles ||
    pallets ||
    tubes ||
    gallons => true,
    _ => false,
  };
}
