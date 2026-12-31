part of 'calculator_bloc.dart';

/// The sheet table of the detail panel (UX Design Doc Section 1.4, "Sheet
/// quantities"; term 2.17): the area the counts cover and one row per
/// stored size, in the order of the chips on the strip.
class CalculatorSizeTable extends Equatable {
  /// The area every row counts, as the display writes it (180ft²).
  final String areaText;

  /// One row per stored size, in the store's order.
  final List<CalculatorSizeRow> rows;

  /// Creates a table over [rows] for [areaText].
  const CalculatorSizeTable({required this.areaText, required this.rows});

  /// The row called [id], or `null` once it has left the table.
  CalculatorSizeRow? rowById(String id) =>
      rows.where((row) => row.id == id).firstOrNull;

  @override
  List<Object?> get props => [areaText, rows];
}

/// A size typed in the size editor that its list already holds, which Add
/// and Update refuse (decision tree rows 496, 526 and 780).
class CalculatorListedSize extends Equatable {
  /// The size as typed (4ft x 8ft).
  final String typed;

  /// The same size as the list writes it (48in x 96in).
  final String listedAs;

  /// Creates the pair.
  const CalculatorListedSize({required this.typed, required this.listedAs});

  @override
  List<Object?> get props => [typed, listedAs];
}

/// The stored size that Add or Update last changed, whose row the page
/// brings into view and flashes (decision tree row 230).
class CalculatorSizeRowChange extends Equatable {
  /// The [CalculatorSizeRow.id] of the row, which a new row has once the
  /// table lists it.
  final String rowId;

  /// How many sizes Add and Update have stored since the screen opened, so
  /// that a second change of one row is told apart from the first.
  final int changeNumber;

  /// Creates the change numbered [changeNumber], made to the row [rowId].
  const CalculatorSizeRowChange({
    required this.rowId,
    required this.changeNumber,
  });

  @override
  List<Object?> get props => [rowId, changeNumber];
}

/// One row of the sheet table: a stored size and how many of it cover the
/// area.
class CalculatorSizeRow extends Equatable {
  /// Names the row while the table is on screen: what the store calls the
  /// stored size ([PieceSize.id]), which no other row shares and which
  /// stays the row's own when another row is deleted, a row of the same
  /// size included. A count with no stored size behind it is named by the
  /// size as written and how many rows before it show the same size.
  final String id;

  /// The size, width first (48in x 96in).
  final String sizeText;

  /// The count as the strip's chip writes it (5.63).
  final String countText;

  /// The count the row shows, which a delete removes the size of.
  final TradeCount count;

  /// What the size editor's Length and Width fields hold when the row's
  /// pencil opens it: the width, then the height, spelled in key faces
  /// ("48 Inch"; term 2.16, decision tree row 633).
  final List<String> editorFields;

  /// The width as a number of [sideUnit], as the table writes it (48), for
  /// a screen reader, which reads "48in x 96in" aloud badly and is given
  /// "48 inches by 96 inches" instead (decision tree row 633).
  final String widthNumber;

  /// The height as a number of [sideUnit] (96), as [widthNumber].
  final String heightNumber;

  /// The unit both sides are written in: inches under Imperial,
  /// millimetres under Metric.
  final Unit sideUnit;

  /// Creates a row.
  const CalculatorSizeRow({
    required this.id,
    required this.sizeText,
    required this.countText,
    required this.count,
    required this.editorFields,
    required this.widthNumber,
    required this.heightNumber,
    required this.sideUnit,
  });

  /// Whether [fields] still hold what the size editor started on, field
  /// for field, so an Update of them has nothing to change.
  bool isStartedBy(List<String> fields) =>
      fields.length == editorFields.length &&
      fields.indexed.every((field) => field.$2 == editorFields[field.$1]);

  @override
  List<Object?> get props => [
    id,
    sizeText,
    countText,
    count,
    editorFields,
    widthNumber,
    heightNumber,
    sideUnit,
  ];
}
