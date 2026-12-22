import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/preview/data/repositories/last_detail_level_repository_impl.dart';
import 'package:construculator/features/preview/data/repositories/markup_lines_repository_impl.dart';
import 'package:construculator/features/preview/data/repositories/quantity_lines_repository_impl.dart';
import 'package:construculator/features/preview/data/repositories/sent_estimate_repository_impl.dart';
import 'package:construculator/features/preview/domain/calculators/markup_charge_calculator.dart';
import 'package:construculator/features/preview/domain/mappers/markup_line_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/preview_document_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/preview_send_status_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/quantities_note_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/quantity_line_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/quantity_list_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/summary_price_list_mapper.dart';
import 'package:construculator/features/preview/domain/repositories/last_detail_level_repository.dart';
import 'package:construculator/features/preview/domain/repositories/markup_lines_repository.dart';
import 'package:construculator/features/preview/domain/repositories/quantity_lines_repository.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/domain/usecases/get_opening_detail_level_usecase.dart';
import 'package:construculator/features/preview/domain/usecases/save_detail_level_usecase.dart';
import 'package:construculator/features/preview/domain/validators/estimate_cost_line_validator.dart';
import 'package:construculator/features/preview/presentation/bloc/preview_bloc/preview_bloc.dart';
import 'package:construculator/libraries/estimation/domain/repositories/estimate_cost_lines_repository.dart';
import 'package:construculator/libraries/estimation/estimation_library_module.dart';
import 'package:construculator/libraries/storage/storage_module.dart';
import 'package:construculator/libraries/time/clock_module.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_modular/flutter_modular.dart';

/// The CUJ 7 Preview feature: what it keeps on the phone for itself.
class PreviewModule extends Module {
  /// The bootstrap that the estimation library needs.
  final AppBootstrap appBootstrap;

  /// Creates the module with the bootstrap the estimation library needs.
  PreviewModule(this.appBootstrap);

  @override
  List<Module> get imports => [
    StorageModule(),
    EstimationLibraryModule(appBootstrap),
    ClockModule(),
  ];

  @override
  void binds(Injector i) {
    i.addLazySingleton<LastDetailLevelRepository>(
      () => LastDetailLevelRepositoryImpl(i()),
    );
    i.addLazySingleton<SentEstimateRepository>(
      () => const SentEstimateRepositoryImpl(),
    );
    i.add<GetOpeningDetailLevelUseCase>(
      () => GetOpeningDetailLevelUseCase(i()),
    );
    i.add<SaveDetailLevelUseCase>(() => SaveDetailLevelUseCase(i(), i()));
    i.addLazySingleton<MarkupChargeCalculator>(
      () => const MarkupChargeCalculator(),
    );
    i.addLazySingleton<SummaryPriceListMapper>(
      () => const SummaryPriceListMapper(),
    );
    i.addLazySingleton<QuantityListMapper>(() => const QuantityListMapper());
    i.addLazySingleton<QuantitiesNoteMapper>(
      () => const QuantitiesNoteMapper(),
    );
    i.addLazySingleton<PreviewDocumentMapper>(
      () => PreviewDocumentMapper(i(), i()),
    );
    i.addLazySingleton<PreviewSendStatusMapper>(
      () => const PreviewSendStatusMapper(),
    );
    bindCostLines(i);
    i.add<PreviewBloc>(
      () => PreviewBloc(
        estimates: i(),
        markupLines: i(),
        quantityLines: i(),
        sentEstimates: i(),
        getOpeningLevel: i(),
        saveLevel: i(),
        calculator: i(),
        documentMapper: i(),
        quantitiesNoteMapper: i(),
        sendStatusMapper: i(),
        clock: i(),
      ),
    );
  }

  /// Binds how the cost lines of an estimate are read.
  ///
  /// The estimation feature binds [EstimateCostLinesRepository], so its module
  /// must be bound before a line is read.
  @protected
  void bindCostLines(Injector i) {
    i.addLazySingleton<EstimateCostLineValidator>(
      () => const EstimateCostLineValidator(),
    );
    i.addLazySingleton<MarkupLineMapper>(() => MarkupLineMapper(i()));
    i.addLazySingleton<QuantityLineMapper>(() => QuantityLineMapper(i()));
    i.addLazySingleton<MarkupLinesRepository>(
      () => MarkupLinesRepositoryImpl(
        Modular.get<EstimateCostLinesRepository>(),
        i(),
        i(),
      ),
    );
    i.addLazySingleton<QuantityLinesRepository>(
      () => QuantityLinesRepositoryImpl(
        Modular.get<EstimateCostLinesRepository>(),
        i(),
      ),
    );
  }
}
