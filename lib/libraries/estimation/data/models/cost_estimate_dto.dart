import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/lock_status_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:equatable/equatable.dart';

// Markup literals used in serialization and mapping.
const String _kMarkupTypeOverall = 'overall';
const String _kMarkupTypeGranular = 'granular';
const String _kMarkupValuePercentage = 'percentage';
const String _kMarkupValueAmount = 'amount';
const String _kDetailLevelDetailed = 'detailed';
const String _kDetailLevelSummary = 'summary';
const String _kDetailLevelQuantities = 'quantities';

/// Data Transfer Object for CostEstimate entity.
///
/// This DTO represents the serialized form of a cost estimate as it appears
/// in the database or API responses. It handles the conversion between the
/// flat database structure and the domain entity's nested object structure.
///
/// The DTO separates markup configuration fields into individual properties
/// for database storage, while the domain entity groups them into a
/// MarkupConfiguration object for better encapsulation.
///
/// Details can be found in the detailed design document: https://docs.google.com/document/d/1MHn-LanxVJ96-HSe47C9Km0evtkPcyQDw9eDzFD60AA/edit?tab=t.m4ek8adycklb#heading=h.p7ml049jmefm
class CostEstimateDto extends Equatable {
  static final _logger = AppLogger().tag('CostEstimateDto');

  /// Unique identifier for the cost estimate.
  final String id;

  /// ID of the project this estimate belongs to.
  final String projectId;

  /// Human-readable name for the estimate.
  final String estimateName;

  /// Optional description providing additional context about the estimate.
  final String? estimateDescription;

  /// ID of the user who created this estimate.
  final String creatorUserId;

  /// Type of markup configuration: 'overall' or 'granular'.
  /// Maps to [MarkupType] enum in domain layer.
  final String? markupType;

  /// Type of overall markup value: 'percentage' or 'amount'.
  /// Maps to [MarkupValueType] enum in domain layer.
  final String? overallMarkupValueType;

  /// Overall markup value as a decimal number.
  final double? overallMarkupValue;

  /// Type of material markup value: 'percentage' or 'amount'.
  /// Maps to [MarkupValueType] enum in domain layer.
  final String? materialMarkupValueType;

  /// Material markup value as a decimal number.
  final double? materialMarkupValue;

  /// Type of labor markup value: 'percentage' or 'amount'.
  /// Maps to [MarkupValueType] enum in domain layer.
  final String? laborMarkupValueType;

  /// Labor markup value as a decimal number.
  final double? laborMarkupValue;

  /// Type of equipment markup value: 'percentage' or 'amount'.
  /// Maps to [MarkupValueType] enum in domain layer.
  final String? equipmentMarkupValueType;

  /// Equipment markup value as a decimal number.
  final double? equipmentMarkupValue;

  /// Total calculated cost of the estimate.
  final double? totalCost;

  /// Detail level the estimate's document reopens at: 'detailed', 'summary' or
  /// 'quantities'. Null when no level was saved.
  /// Maps to [EstimateDetailLevel] enum in domain layer.
  final String? detailLevel;

  /// Whether the markup shows as its own line.
  final bool showMarkup;

  /// The name under Prepared for, or null when none is chosen.
  final String? preparedForName;

  /// The estimate's own copy of the company name, or null when it has none.
  final String? companyName;

  /// Whether the estimate is currently locked for editing.
  final bool isLocked;

  /// ID of the user who locked the estimate (if locked).
  final String? lockedByUserID;

  /// ISO 8601 timestamp when the estimate was locked.
  final String? lockedAt;

  /// ISO 8601 timestamp when the estimate was created.
  final String createdAt;

  /// ISO 8601 timestamp when the estimate was last updated.
  final String updatedAt;

  /// Creates a new [CostEstimateDto] instance.
  ///
  /// All parameters are required as they represent the complete state
  /// of a cost estimate as stored in the database.
  const CostEstimateDto({
    required this.id,
    required this.projectId,
    required this.estimateName,
    required this.estimateDescription,
    required this.creatorUserId,
    required this.markupType,
    required this.overallMarkupValueType,
    required this.overallMarkupValue,
    required this.materialMarkupValueType,
    required this.materialMarkupValue,
    required this.laborMarkupValueType,
    required this.laborMarkupValue,
    required this.equipmentMarkupValueType,
    required this.equipmentMarkupValue,
    required this.totalCost,
    this.detailLevel,
    this.showMarkup = false,
    this.preparedForName,
    this.companyName,
    required this.isLocked,
    required this.lockedByUserID,
    required this.lockedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Creates a [CostEstimateDto] from a JSON map.
  ///
  /// This factory method handles the conversion from the database/API JSON format
  /// to the DTO structure. It performs type conversion for numeric values and
  /// maps snake_case JSON keys to camelCase Dart properties.
  ///
  /// Throws [TypeError] if required fields are missing or have invalid types.
  factory CostEstimateDto.fromJson(Map<String, dynamic> json) {
    return CostEstimateDto(
      id: json['id'],
      projectId: json['project_id'],
      estimateName: json['estimate_name'],
      estimateDescription: json['estimate_description'],
      creatorUserId: json['creator_user_id'],
      markupType: json['markup_type'],
      overallMarkupValueType: json['overall_markup_value_type'],
      overallMarkupValue: json['overall_markup_value'] != null
          ? (json['overall_markup_value'] as num).toDouble()
          : null,
      materialMarkupValueType: json['material_markup_value_type'],
      materialMarkupValue: json['material_markup_value'] != null
          ? (json['material_markup_value'] as num).toDouble()
          : null,
      laborMarkupValueType: json['labor_markup_value_type'],
      laborMarkupValue: json['labor_markup_value'] != null
          ? (json['labor_markup_value'] as num).toDouble()
          : null,
      equipmentMarkupValueType: json['equipment_markup_value_type'],
      equipmentMarkupValue: json['equipment_markup_value'] != null
          ? (json['equipment_markup_value'] as num).toDouble()
          : null,
      totalCost: json['total_cost'] != null
          ? (json['total_cost'] as num).toDouble()
          : null,
      detailLevel: json['detail_level'],
      showMarkup: json['show_markup'] ?? false,
      preparedForName: json['prepared_for_name'],
      companyName: json['company_name'],
      isLocked: json['is_locked'],
      lockedByUserID: json['locked_by_user_id'],
      lockedAt: json['locked_at'],
      createdAt: json['created_at'],
      updatedAt: json['updated_at'],
    );
  }

  /// Creates a [CostEstimateDto] from a PowerSync/SQLite result row.
  ///
  /// SQLite has no boolean type, so the `is_locked` and `show_markup` columns
  /// are stored and returned as integers (`0` = false, `1` = true). This
  /// factory normalizes that encoding to a `bool` before delegating to
  /// [CostEstimateDto.fromJson], which otherwise expects the Supabase
  /// representation where both are already booleans. A row written before the
  /// `show_markup` column existed holds null there, which reads as false. All
  /// other columns share the same encoding as the Supabase rows (text
  /// ids/timestamps, `real`/`integer` numerics).
  ///
  /// Throws [TypeError] if required columns are missing or have invalid types.
  factory CostEstimateDto.fromRow(Map<String, dynamic> row) {
    return CostEstimateDto.fromJson({
      ...row,
      'is_locked': (row['is_locked'] as int) != 0,
      'show_markup': ((row['show_markup'] as int?) ?? 0) != 0,
    });
  }

  /// Converts this DTO to a JSON map.
  ///
  /// This method converts the DTO back to the database/API JSON format,
  /// mapping camelCase Dart properties to snake_case JSON keys.
  ///
  /// Returns a [Map<String, dynamic>] suitable for JSON serialization.
  Map<String, dynamic> toJson() => {
    'project_id': projectId,
    'estimate_name': estimateName,
    'estimate_description': estimateDescription,
    'creator_user_id': creatorUserId,
    'markup_type': markupType,
    'overall_markup_value_type': overallMarkupValueType,
    'overall_markup_value': overallMarkupValue,
    'material_markup_value_type': materialMarkupValueType,
    'material_markup_value': materialMarkupValue,
    'labor_markup_value_type': laborMarkupValueType,
    'labor_markup_value': laborMarkupValue,
    'equipment_markup_value_type': equipmentMarkupValueType,
    'equipment_markup_value': equipmentMarkupValue,
    'total_cost': totalCost,
    'detail_level': detailLevel,
    'show_markup': showMarkup,
    'prepared_for_name': preparedForName,
    'company_name': companyName,
    'is_locked': isLocked,
    'locked_by_user_id': lockedByUserID,
    'locked_at': lockedAt,
    'created_at': createdAt,
    'updated_at': updatedAt,
  };

  /// Converts this DTO to a domain [CostEstimate] entity.
  ///
  /// This method performs the transformation from the flat DTO structure
  /// to the domain entity's nested object structure. It:
  /// - Groups markup-related fields into a [MarkupConfiguration] object
  /// - Converts string enum values to proper enum types
  /// - Parses ISO 8601 timestamp strings to [DateTime] objects
  /// - Creates appropriate [LockStatus] based on the locked state
  ///
  /// Throws [FormatException] if timestamp strings are invalid.
  /// Throws [ArgumentError] if a markup enum string value is unrecognized. A
  /// detail level it does not know reads as no saved level, so a newer server
  /// value never stops an older app from reading the estimate.
  CostEstimate toDomain() {
    final savedLevel = detailLevel;
    return CostEstimate(
      id: id,
      projectId: projectId,
      estimateName: estimateName,
      estimateDescription: estimateDescription,
      creatorUserId: creatorUserId,
      markupConfiguration: MarkupConfiguration(
        overallType: _mapMarkupType(markupType ?? _kMarkupTypeOverall),
        overallValue: MarkupValue(
          type: _mapMarkupValueType(
            overallMarkupValueType ?? _kMarkupValuePercentage,
          ),
          value: overallMarkupValue ?? 0,
        ),
        materialValue:
            materialMarkupValueType != null && materialMarkupValue != null
            ? MarkupValue(
                type: _mapMarkupValueType(
                  materialMarkupValueType ?? _kMarkupValuePercentage,
                ),
                value: materialMarkupValue ?? 0,
              )
            : null,
        laborValue: laborMarkupValueType != null && laborMarkupValue != null
            ? MarkupValue(
                type: _mapMarkupValueType(
                  laborMarkupValueType ?? _kMarkupValuePercentage,
                ),
                value: laborMarkupValue ?? 0,
              )
            : null,
        equipmentValue:
            equipmentMarkupValueType != null && equipmentMarkupValue != null
            ? MarkupValue(
                type: _mapMarkupValueType(
                  equipmentMarkupValueType ?? _kMarkupValuePercentage,
                ),
                value: equipmentMarkupValue ?? 0,
              )
            : null,
      ),
      totalCost: totalCost ?? 0,
      detailLevel: savedLevel == null ? null : _mapDetailLevel(savedLevel),
      showMarkup: showMarkup,
      preparedForName: preparedForName,
      companyName: companyName,
      lockStatus: isLocked
          ? LockStatus.locked(
              lockedByUserID ?? '',
              DateTime.parse(lockedAt ?? updatedAt),
            )
          : const LockStatus.unlocked(),
      createdAt: DateTime.parse(createdAt),
      updatedAt: DateTime.parse(updatedAt),
    );
  }

  MarkupType _mapMarkupType(String raw) {
    if (raw.isEmpty) {
      return MarkupType.overall;
    }

    switch (raw.toLowerCase()) {
      case _kMarkupTypeOverall:
        return MarkupType.overall;
      case _kMarkupTypeGranular:
        return MarkupType.granular;
      default:
        throw ArgumentError('Unknown MarkupType: $raw');
    }
  }

  EstimateDetailLevel? _mapDetailLevel(String raw) {
    switch (raw) {
      case _kDetailLevelDetailed:
        return EstimateDetailLevel.detailed;
      case _kDetailLevelSummary:
        return EstimateDetailLevel.summary;
      case _kDetailLevelQuantities:
        return EstimateDetailLevel.quantities;
      default:
        _logger.warning('Unknown EstimateDetailLevel: $raw');
        return null;
    }
  }

  MarkupValueType _mapMarkupValueType(String raw) {
    if (raw.isEmpty) {
      return MarkupValueType.percentage;
    }

    switch (raw.toLowerCase()) {
      case _kMarkupValuePercentage:
        return MarkupValueType.percentage;
      case _kMarkupValueAmount:
        return MarkupValueType.amount;
      default:
        throw ArgumentError('Unknown MarkupValueType: $raw');
    }
  }

  /// Creates a [CostEstimateDto] from a domain [CostEstimate] entity.
  ///
  /// This factory method performs the transformation from the domain entity's
  /// nested object structure to the flat DTO structure. It:
  /// - Extracts markup configuration fields from the [MarkupConfiguration] object
  /// - Converts enum types to string values
  /// - Converts [DateTime] objects to ISO 8601 timestamp strings
  /// - Extracts lock status information
  factory CostEstimateDto.fromDomain(CostEstimate estimate) {
    final detailLevel = estimate.detailLevel;
    return CostEstimateDto(
      id: estimate.id,
      projectId: estimate.projectId,
      estimateName: estimate.estimateName,
      estimateDescription: estimate.estimateDescription,
      creatorUserId: estimate.creatorUserId,
      markupType: _mapMarkupTypeToString(
        estimate.markupConfiguration.overallType,
      ),
      overallMarkupValueType: _mapMarkupValueTypeToString(
        estimate.markupConfiguration.overallValue.type,
      ),
      overallMarkupValue: estimate.markupConfiguration.overallValue.value,
      materialMarkupValueType: _getMarkupTypeString(
        estimate.markupConfiguration.materialValue,
      ),
      materialMarkupValue: estimate.markupConfiguration.materialValue?.value,
      laborMarkupValueType: _getMarkupTypeString(
        estimate.markupConfiguration.laborValue,
      ),
      laborMarkupValue: estimate.markupConfiguration.laborValue?.value,
      equipmentMarkupValueType: _getMarkupTypeString(
        estimate.markupConfiguration.equipmentValue,
      ),
      equipmentMarkupValue: estimate.markupConfiguration.equipmentValue?.value,
      totalCost: estimate.totalCost,
      detailLevel: detailLevel == null ? null : detailLevelName(detailLevel),
      showMarkup: estimate.showMarkup,
      preparedForName: estimate.preparedForName,
      companyName: estimate.companyName,
      isLocked: estimate.lockStatus.isLocked,
      lockedByUserID: estimate.lockStatus.isLocked
          ? (estimate.lockStatus as LockedStatus).lockedByUserId
          : null,
      lockedAt: estimate.lockStatus.isLocked
          ? (estimate.lockStatus as LockedStatus).lockedAt?.toIso8601String()
          : null,
      createdAt: estimate.createdAt.toIso8601String(),
      updatedAt: estimate.updatedAt.toIso8601String(),
    );
  }

  /// The markup columns of a row, keyed by column name, as [markup] sets them.
  static Map<String, Object?> markupColumns(MarkupConfiguration markup) => {
    'markup_type': _mapMarkupTypeToString(markup.overallType),
    'overall_markup_value_type': _mapMarkupValueTypeToString(
      markup.overallValue.type,
    ),
    'overall_markup_value': markup.overallValue.value,
    'material_markup_value_type': _getMarkupTypeString(markup.materialValue),
    'material_markup_value': markup.materialValue?.value,
    'labor_markup_value_type': _getMarkupTypeString(markup.laborValue),
    'labor_markup_value': markup.laborValue?.value,
    'equipment_markup_value_type': _getMarkupTypeString(markup.equipmentValue),
    'equipment_markup_value': markup.equipmentValue?.value,
  };

  static String _mapMarkupTypeToString(MarkupType type) {
    switch (type) {
      case MarkupType.overall:
        return _kMarkupTypeOverall;
      case MarkupType.granular:
        return _kMarkupTypeGranular;
    }
  }

  /// The server's spelling of [level].
  static String detailLevelName(EstimateDetailLevel level) {
    switch (level) {
      case EstimateDetailLevel.detailed:
        return _kDetailLevelDetailed;
      case EstimateDetailLevel.summary:
        return _kDetailLevelSummary;
      case EstimateDetailLevel.quantities:
        return _kDetailLevelQuantities;
    }
  }

  static String _mapMarkupValueTypeToString(MarkupValueType type) {
    switch (type) {
      case MarkupValueType.percentage:
        return _kMarkupValuePercentage;
      case MarkupValueType.amount:
        return _kMarkupValueAmount;
    }
  }

  static String? _getMarkupTypeString(MarkupValue? markupValue) {
    if (markupValue == null) return null;
    return _mapMarkupValueTypeToString(markupValue.type);
  }

  @override
  List<Object?> get props => [
    id,
    projectId,
    estimateName,
    estimateDescription,
    creatorUserId,
    markupType,
    overallMarkupValueType,
    overallMarkupValue,
    materialMarkupValueType,
    materialMarkupValue,
    laborMarkupValueType,
    laborMarkupValue,
    equipmentMarkupValueType,
    equipmentMarkupValue,
    totalCost,
    detailLevel,
    showMarkup,
    preparedForName,
    companyName,
    isLocked,
    lockedByUserID,
    lockedAt,
    createdAt,
    updatedAt,
  ];
}
