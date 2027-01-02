import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:equatable/equatable.dart';

/// The fields of a cost form that was left open when the phone closed the app,
/// kept so the line can be finished later.
///
/// It serves the Material and Equipment forms. An Equipment line keeps its
/// name in [itemName], its days in [quantity], its day rate in [rate] and its
/// note in [note]. Labor's crew size and burden are not kept yet (CA-1558).
/// A field the line has no value for stays null, and [isFromSampleFile]
/// stays false.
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
    this.isFromSampleFile = false,
    this.typedSearchName,
    this.savedDefaultRate,
    this.equipmentMethod,
    this.jobAmount,
    this.deliveryFee,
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

  /// The unit the rate is the price of, or null when the rate fits any unit.
  final Unit? attachedBuyUnit;

  /// The second unit the rate can be counted in, such as square feet for a
  /// panel bought by the sheet, or null when it has none.
  final Unit? attachedMeasureUnit;

  /// The waste typed so far, in percent, or null when none is typed.
  final double? wastePercent;

  /// The note typed so far, or null when none is typed.
  final String? note;

  /// Whether the rate came from the sample cost file, picked as it is or
  /// typed over afterwards. A record without it reads as false.
  final bool isFromSampleFile;

  /// The name typed before a sample product was appended to the item name,
  /// which a later search finds the saved rate by, or null when none was
  /// typed.
  final String? typedSearchName;

  /// The rate last saved as the user's default from the form, which the
  /// Discard dialog names, or null when none was saved for this material.
  final double? savedDefaultRate;

  /// How an Equipment line is priced, by the day or by the job, or null on
  /// any other line.
  final EquipmentPricingMethod? equipmentMethod;

  /// The job amount typed so far on an Equipment line, or null when none is
  /// readable.
  final double? jobAmount;

  /// The delivery fee typed so far on an Equipment line, or null when none is
  /// readable.
  final double? deliveryFee;

  /// When the line was last changed, in local time once read back.
  final DateTime updatedAt;

  /// Whether this is a change to a line already in the estimate, rather than
  /// a line not added yet.
  bool get isChangeToSavedLine => costItemId != null;

  /// The record read back from [json], or null when [json] is not one.
  static UnfinishedCostLine? fromJson(Map<String, dynamic> json) {
    final category = CostItemType.values
        .where((type) => type.name == json['category'])
        .firstOrNull;
    final estimateId = json['estimateId'];
    final time = json['updatedAt'];
    final updatedAt = time is String ? DateTime.tryParse(time) : null;
    if (category == null || estimateId is! String || updatedAt == null) {
      return null;
    }
    return UnfinishedCostLine(
      category: category,
      estimateId: estimateId,
      costItemId: _stringOrNull(json['costItemId']),
      itemName: _stringOrNull(json['itemName']) ?? '',
      quantity: _doubleOrNull(json['quantity']),
      unit: _unitOrNull(json['unit']),
      rate: _doubleOrNull(json['rate']),
      rateStatus: _rateStatusOrNull(json['rateStatus']),
      attachedBuyUnit: _unitOrNull(json['attachedBuyUnit']),
      attachedMeasureUnit: _unitOrNull(json['attachedMeasureUnit']),
      wastePercent: _doubleOrNull(json['wastePercent']),
      note: _stringOrNull(json['note']),
      isFromSampleFile: json['isFromSampleFile'] == true,
      typedSearchName: _nonBlankOrNull(json['typedSearchName']),
      savedDefaultRate: _doubleOrNull(json['savedDefaultRate']),
      equipmentMethod: _equipmentMethodOrNull(json['equipmentMethod']),
      jobAmount: _doubleOrNull(json['jobAmount']),
      deliveryFee: _doubleOrNull(json['deliveryFee']),
      updatedAt: updatedAt.toLocal(),
    );
  }

  /// This record as JSON, read back by [fromJson].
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
    'isFromSampleFile': isFromSampleFile,
    'typedSearchName': typedSearchName,
    'savedDefaultRate': savedDefaultRate,
    'equipmentMethod': equipmentMethod?.toJson(),
    'jobAmount': jobAmount,
    'deliveryFee': deliveryFee,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  static String? _stringOrNull(Object? value) => value is String ? value : null;

  static String? _nonBlankOrNull(Object? value) =>
      value is String && value.trim().isNotEmpty ? value : null;

  static double? _doubleOrNull(Object? value) =>
      value is num ? value.toDouble() : null;

  static Unit? _unitOrNull(Object? value) =>
      Unit.values.where((unit) => unit.name == value).firstOrNull;

  static RateStatus? _rateStatusOrNull(Object? value) =>
      value is String ? RateStatus.fromJson(value) : null;

  static EquipmentPricingMethod? _equipmentMethodOrNull(Object? value) =>
      EquipmentPricingMethod.values
          .where((method) => method.name == value)
          .firstOrNull;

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
    isFromSampleFile,
    typedSearchName,
    savedDefaultRate,
    equipmentMethod,
    jobAmount,
    deliveryFee,
    updatedAt,
  ];
}
