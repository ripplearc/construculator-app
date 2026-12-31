import 'dart:async';
import 'dart:io';

import 'package:construculator/features/estimation/data/data_source/interfaces/cost_item_data_source.dart';
import 'package:construculator/features/estimation/data/data_source/interfaces/local_cost_item_data_source.dart';
import 'package:construculator/features/estimation/data/models/cost_item_dto.dart';
import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/cost_item_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:construculator/libraries/logging/app_logger.dart';

/// Reads and writes cost lines: the server through [dataSource], and this
/// phone's own database through [localDataSource].
class CostItemRepositoryImpl implements CostItemRepository {
  CostItemRepositoryImpl({
    required this.dataSource,
    required this.localDataSource,
  });

  /// The server's cost lines.
  final CostItemDataSource dataSource;

  /// The cost lines saved on this phone.
  final LocalCostItemDataSource localDataSource;
  static final _logger = AppLogger().tag('CostItemRepositoryImpl');

  static const _unexpectedFailure = EstimationFailure(
    errorType: EstimationErrorType.unexpectedError,
  );

  static const _phoneStorageFailure = EstimationFailure(
    errorType: EstimationErrorType.unexpectedDatabaseError,
  );

  /// The most rows the API returns for one request. A full page may have
  /// dropped rows, so a sum over it could be too small.
  static const _maxRowsPerRequest = 1000;

  @override
  Future<Either<Failure, CostItem>> createCostItem(CostItem item) async {
    try {
      final dto = CostItemDto.fromEntity(item);
      final created = await dataSource.createCostItem(dto);
      return Right(created.toEntity());
    } catch (e) {
      return _handleError(e, 'creating cost item');
    }
  }

  @override
  Future<Either<Failure, CostItem>> addCostItemOnPhone(CostItem item) async {
    if (item.id.isEmpty) {
      _logger.error('Refused to save a cost line with no id on the phone');
      return const Left(_unexpectedFailure);
    }
    final CostItemDto dto;
    try {
      dto = CostItemDto.fromEntity(item);
    } catch (e, stack) {
      _logger.error('Failed to convert a cost line for the phone', e, stack);
      return const Left(_unexpectedFailure);
    }
    try {
      await localDataSource.saveCostItemOnPhone(dto);
      return Right(item);
    } catch (_) {
      return const Left(_phoneStorageFailure);
    }
  }

  // TODO: [CA-1290] show the grey Not synced line and the sync summary from this set. https://ripplearc.youtrack.cloud/issue/CA-1290
  @override
  Stream<Either<Failure, Set<String>>> watchNotSyncedCostItemIds(
    String estimateId,
  ) {
    return localDataSource
        .watchCostItemIdsWithPendingUpload(estimateId)
        .transform(
          StreamTransformer<
            Set<String>,
            Either<Failure, Set<String>>
          >.fromHandlers(
            handleData: (notSynced, sink) => sink.add(Right(notSynced)),
            handleError: (error, stack, sink) {
              _logger.error(
                'Failed to watch cost lines not synced',
                error,
                stack,
              );
              sink.add(const Left(_phoneStorageFailure));
            },
          ),
        );
  }

  @override
  Future<Either<Failure, CostItem>> updateCostItem(CostItem item) async {
    try {
      final updated = await dataSource.updateCostItem(
        CostItemDto.fromEntity(item),
      );
      return Right(updated.toEntity());
    } catch (e) {
      return _handleError(e, 'updating cost item');
    }
  }

  @override
  Future<Either<Failure, void>> deleteCostItem(String itemId) async {
    try {
      await dataSource.deleteCostItemById(itemId);
      return const Right(null);
    } catch (e) {
      return _handleError(e, 'deleting cost item');
    }
  }

  @override
  Future<Either<Failure, double>> getEstimateItemsTotal(
    String estimateId,
  ) async {
    final Map<String, double> onThisPhone;
    try {
      final lines = await localDataSource.loadCostItemsByEstimateId(estimateId);
      final refused = await localDataSource.loadRefusedLineTotalsByEstimateId(
        estimateId,
      );
      onThisPhone = {
        ...refused,
        for (final line in lines) line.id: line.itemTotalCost,
      };
    } catch (_) {
      return const Left(_phoneStorageFailure);
    }
    try {
      final onServer = await dataSource.fetchItemTotalCostsByEstimateId(
        estimateId,
      );
      if (onServer.length >= _maxRowsPerRequest) {
        return _rowLimitFailure(estimateId);
      }
      return Right(_sumToCent({...onServer, ...onThisPhone}));
    } catch (e) {
      return _handleError(e, 'summing cost items');
    }
  }

  static double _sumToCent(Map<String, double> totalsById) =>
      totalsById.values.fold<int>(0, (sum, t) => sum + (t * 100).round()) / 100;

  @override
  Future<Either<Failure, List<CostItem>>> getCostItemsForEstimate(
    String estimateId,
  ) => _mergeWithServerLines(
    estimateId,
    () => localDataSource.loadCostItemsByEstimateId(estimateId),
  );

  @override
  Future<Either<Failure, List<CostItem>>> getCountedCostItemsForEstimate(
    String estimateId,
  ) => _mergeWithServerLines(estimateId, () async {
    final lines = await localDataSource.loadCostItemsByEstimateId(estimateId);
    final refused = await localDataSource.loadRefusedCostItemsByEstimateId(
      estimateId,
    );
    return [...refused, ...lines];
  });

  Future<Either<Failure, List<CostItem>>> _mergeWithServerLines(
    String estimateId,
    Future<List<CostItemDto>> Function() loadFromPhone,
  ) async {
    final List<CostItemDto> onThisPhone;
    try {
      onThisPhone = await loadFromPhone();
    } catch (_) {
      return const Left(_phoneStorageFailure);
    }
    // TODO: [CA-648] list the lines with no signal once a sync stream keeps cost_items on the phone.
    // https://ripplearc.youtrack.cloud/issue/CA-648
    try {
      final onServer = await dataSource.fetchCostItemsByEstimateId(
        estimateId: estimateId,
      );
      if (onServer.length >= _maxRowsPerRequest) {
        return _rowLimitFailure(estimateId);
      }
      // A map keeps the order ids were first added, so the server's lines stay
      // in its order and a line only on this phone comes after them.
      final linesById = {
        for (final dto in onServer) dto.id: dto,
        for (final dto in onThisPhone) dto.id: dto,
      };
      return Right(linesById.values.map((dto) => dto.toEntity()).toList());
    } catch (e) {
      return _handleError(e, 'fetching cost items');
    }
  }

  Left<Failure, T> _rowLimitFailure<T>(String estimateId) {
    _logger.error(
      'Cost items for $estimateId fill the $_maxRowsPerRequest row limit, so rows may be missing',
    );
    return const Left(
      EstimationFailure(errorType: EstimationErrorType.unexpectedDatabaseError),
    );
  }

  @override
  Future<Either<Failure, String?>> getEstimateNameKeepingEquipmentRate({
    required String companyId,
    required String itemName,
    required EquipmentPricingMethod pricingMethod,
    required double rateAmount,
  }) async {
    try {
      return Right(
        await dataSource.fetchNewestEstimateNameByEquipmentRate(
          companyId: companyId,
          itemName: itemName,
          pricingMethod: pricingMethod.toJson(),
          rateAmount: rateAmount,
        ),
      );
    } catch (e) {
      return _handleError(e, 'looking up the estimate keeping a rate');
    }
  }

  Left<Failure, T> _handleError<T>(Object error, String operation) {
    if (error is TimeoutException) {
      _logger.error('Timeout error $operation: duration=${error.duration}');
      return const Left(
        EstimationFailure(errorType: EstimationErrorType.timeoutError),
      );
    } else if (error is SocketException) {
      _logger.warning('Connection error $operation: ${error.runtimeType}');
      return const Left(
        EstimationFailure(errorType: EstimationErrorType.connectionError),
      );
    } else if (error is FormatException) {
      _logger.error('Parsing error $operation: ${error.runtimeType}', error);
      return const Left(
        EstimationFailure(errorType: EstimationErrorType.parsingError),
      );
    } else if (error is TypeError) {
      _logger.error('Parsing error $operation: ${error.runtimeType}', error);
      return const Left(
        EstimationFailure(errorType: EstimationErrorType.parsingError),
      );
    } else {
      _logger.error('Unexpected error $operation: ${error.runtimeType}', error);
      return const Left(
        EstimationFailure(errorType: EstimationErrorType.unexpectedError),
      );
    }
  }
}
