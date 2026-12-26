import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/preview/data/repositories/last_detail_level_repository_impl.dart';
import 'package:construculator/features/preview/data/repositories/sent_estimate_repository_impl.dart';
import 'package:construculator/features/preview/domain/calculators/markup_charge_calculator.dart';
import 'package:construculator/features/preview/domain/mappers/preview_document_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/preview_send_status_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/quantities_note_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/quantity_list_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/summary_price_list_mapper.dart';
import 'package:construculator/features/preview/domain/repositories/last_detail_level_repository.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/domain/usecases/get_opening_detail_level_usecase.dart';
import 'package:construculator/features/preview/domain/usecases/save_detail_level_usecase.dart';
import 'package:construculator/features/preview/presentation/bloc/preview_bloc/preview_bloc.dart';
import 'package:construculator/libraries/estimation/estimation_library_module.dart';
import 'package:construculator/libraries/storage/storage_module.dart';
import 'package:construculator/libraries/time/clock_module.dart';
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
    // TODO: [CA-1611] Bind the real MarkupLinesRepository. https://ripplearc.youtrack.cloud/issue/CA-1611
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
}
