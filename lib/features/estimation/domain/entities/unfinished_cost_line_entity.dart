import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:equatable/equatable.dart';

/// The fields of a cost form that was left open when the phone closed the app,
/// kept so the line can be finished later.
///
/// It holds the Material form's fields. Labor and Equipment fields are not
/// kept yet (CA-1558). A field the line has no value for stays null.
class UnfinishedCostLine extends Equatable {
  const UnfinishedCostLine({
    required this.category,
    required this.estimateId,
    this.costItemId,
    this.itemName = '',
    this.quantity,
    this.unit,
    this.rate,
    this.rateStatus,
    this.attachedBuyUnit,
    this.attachedMeasureUnit,
    this.wastePercent,
    this.note,
    required this.updatedAt,
  });

  /// The cost form the line was typed in.
  final CostItemType category;

  /// The estimate the line was going to be added to.
  final String estimateId;

  /// The saved line being changed, or null for a new line.
  final String? costItemId;

  /// The item name typed so far.
  final String itemName;

  /// The quantity typed so far, or null when none is readable.
  final double? quantity;

  /// The unit picked so far, or null when none is picked.
  final Unit? unit;

  /// The rate typed so far, or null when none is readable.
  final double? rate;

  /// Where the rate came from, such as a sample rate the user has not
  /// checked, or null when no rate status is set.
  final RateStatus? rateStatus;

  /// The unit a saved price picked for the line is per, or null when no
  /// saved price is attached.
  final Unit? attachedBuyUnit;

  /// The second unit the attached saved price can be counted in, such as
  /// square feet for a panel bought by the sheet, or null when it has none.
  final Unit? attachedMeasureUnit;

  /// The waste typed so far, in percent, or null when none is typed.
  final double? wastePercent;

  /// The note typed so far, or null when none is typed.
  final String? note;

  /// When the line was last changed.
  final DateTime updatedAt;

  /// Whether this is a change to a line already in the estimate, rather than
  /// a line not added yet.
  bool get isChangeToSavedLine => costItemId != null;

  /// This record as JSON, with the change time in UTC.
  Map<String, dynamic> toJson() => {
    'category': category.name,
    'estimateId': estimateId,
    'costItemId': costItemId,
    'itemName': itemName,
    'quantity': quantity,
    'unit': unit?.name,
    'rate': rate,
    'rateStatus': rateStatus?.toJson(),
    'attachedBuyUnit': attachedBuyUnit?.name,
    'attachedMeasureUnit': attachedMeasureUnit?.name,
    'wastePercent': wastePercent,
    'note': note,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  @override
  List<Object?> get props => [
    category,
    estimateId,
    costItemId,
    itemName,
    quantity,
    unit,
    rate,
    rateStatus,
    attachedBuyUnit,
    attachedMeasureUnit,
    wastePercent,
    note,
    updatedAt,
  ];
}
