import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/preview/data/data_source/interfaces/local_company_name_data_source.dart';
import 'package:construculator/features/preview/data/data_source/powersync_local_company_name_data_source.dart';
import 'package:construculator/features/preview/data/repositories/company_name_repository_impl.dart';
import 'package:construculator/features/preview/data/repositories/last_detail_level_repository_impl.dart';
import 'package:construculator/features/preview/data/repositories/sent_estimate_repository_impl.dart';
import 'package:construculator/features/preview/domain/calculators/markup_charge_calculator.dart';
import 'package:construculator/features/preview/domain/mappers/preview_document_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/preview_send_status_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/summary_price_list_mapper.dart';
import 'package:construculator/features/preview/domain/repositories/company_name_repository.dart';
import 'package:construculator/features/preview/domain/repositories/last_detail_level_repository.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/features/preview/domain/usecases/get_opening_detail_level_usecase.dart';
import 'package:construculator/features/preview/domain/usecases/get_other_draft_estimates_usecase.dart';
import 'package:construculator/features/preview/domain/usecases/save_company_name_usecase.dart';
import 'package:construculator/features/preview/domain/usecases/save_detail_level_usecase.dart';
import 'package:construculator/features/preview/domain/usecases/undo_company_name_usecase.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_bloc/company_name_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_message_bloc/company_name_message_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/prepared_for_bloc/prepared_for_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/preview_bloc/preview_bloc.dart';
import 'package:construculator/libraries/company/company_library_module.dart';
import 'package:construculator/libraries/estimation/estimation_library_module.dart';
import 'package:construculator/libraries/powersync/powersync_module.dart';
import 'package:construculator/libraries/project/project_library_module.dart';
import 'package:construculator/libraries/storage/storage_module.dart';
import 'package:construculator/libraries/supabase/supabase_module.dart';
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
    CompanyLibraryModule(appBootstrap),
    ProjectLibraryModule(appBootstrap),
    EstimationLibraryModule(appBootstrap),
    ClockModule(),
    SupabaseModule(appBootstrap),
    PowerSyncModule(appBootstrap),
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
    i.addLazySingleton<LocalCompanyNameDataSource>(
      () => PowerSyncLocalCompanyNameDataSource(database: i()),
    );
    i.addLazySingleton<CompanyNameRepository>(
      () => CompanyNameRepositoryImpl(dataSource: i(), supabaseWrapper: i()),
    );
    i.add<GetOtherDraftEstimatesUseCase>(
      () => GetOtherDraftEstimatesUseCase(names: i(), sentEstimates: i()),
    );
    i.add<SaveCompanyNameUseCase>(
      () => SaveCompanyNameUseCase(
        names: i(),
        companyLetterhead: i(),
        getOtherDrafts: i(),
      ),
    );
    i.add<UndoCompanyNameUseCase>(
      () => UndoCompanyNameUseCase(
        names: i(),
        companyLetterhead: i(),
        getOtherDrafts: i(),
      ),
    );
    i.addLazySingleton<MarkupChargeCalculator>(
      () => const MarkupChargeCalculator(),
    );
    i.addLazySingleton<SummaryPriceListMapper>(
      () => const SummaryPriceListMapper(),
    );
    i.addLazySingleton<PreviewDocumentMapper>(() => PreviewDocumentMapper(i()));
    i.addLazySingleton<PreviewSendStatusMapper>(
      () => const PreviewSendStatusMapper(),
    );
    // TODO: [CA-1611] Bind the real MarkupLinesRepository. https://ripplearc.youtrack.cloud/issue/CA-1611
    i.add<CompanyNameBloc>(
      () => CompanyNameBloc(saveName: i(), getOtherDrafts: i()),
    );
    i.add<CompanyNameMessageBloc>(
      () => CompanyNameMessageBloc(saveName: i(), undoName: i()),
    );
    i.add<PreparedForBloc>(
      () => PreparedForBloc(contacts: i(), estimates: i()),
    );
    i.add<PreviewBloc>(
      () => PreviewBloc(
        estimates: i(),
        markupLines: i(),
        sentEstimates: i(),
        getOpeningLevel: i(),
        saveLevel: i(),
        calculator: i(),
        documentMapper: i(),
        sendStatusMapper: i(),
        clock: i(),
      ),
    );
  }
}
