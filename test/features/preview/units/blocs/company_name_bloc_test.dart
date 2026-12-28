import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_bloc/company_name_bloc.dart';
import 'package:construculator/features/preview/testing/fake_markup_lines_repository.dart';
import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:construculator/libraries/company/testing/fake_company_letterhead_repository.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../preview_test_module.dart';

void main() {
  late FakeCompanyLetterheadRepository fakeCompany;

  setUp(() {
    Modular.init(
      PreviewTestModule(
        FakeAppBootstrapFactory.create(),
        FakeMarkupLinesRepository(),
      ),
    );
    fakeCompany = FakeCompanyLetterheadRepository();
    Modular.replaceInstance<CompanyLetterheadRepository>(fakeCompany);
  });

  tearDown(() {
    fakeCompany.dispose();
    Modular.destroy();
  });

  blocTest<CompanyNameBloc, CompanyNameState>(
    'does not save an unchanged name',
    build: () => Modular.get<CompanyNameBloc>(),
    act: (bloc) => bloc
      ..add(const CompanyNameStarted('Rivera Drywall'))
      ..add(const CompanyNameSaveRequested()),
    verify: (_) => expect(fakeCompany.savedNames, isEmpty),
  );

  blocTest<CompanyNameBloc, CompanyNameState>(
    'saves once when Save is asked for twice',
    build: () => Modular.get<CompanyNameBloc>(),
    act: (bloc) => bloc
      ..add(const CompanyNameChanged('Rivera Drywall'))
      ..add(const CompanyNameSaveRequested())
      ..add(const CompanyNameSaveRequested()),
    verify: (_) => expect(fakeCompany.savedNames, ['Rivera Drywall']),
  );

  blocTest<CompanyNameBloc, CompanyNameState>(
    'does not report as saved text typed while the save was running',
    build: () => Modular.get<CompanyNameBloc>(),
    act: (bloc) async {
      final hold = Completer<void>();
      fakeCompany.saveHold = hold;
      bloc
        ..add(const CompanyNameChanged('Rivera'))
        ..add(const CompanyNameSaveRequested());
      await bloc.stream.firstWhere(
        (state) => state.status == CompanyNameStatus.saving,
      );
      bloc.add(const CompanyNameChanged('Rivera Drywall'));
      await bloc.stream.firstWhere((state) => state.text == 'Rivera Drywall');
      hold.complete();
    },
    expect: () => const [
      CompanyNameState(text: 'Rivera'),
      CompanyNameState(text: 'Rivera', status: CompanyNameStatus.saving),
      CompanyNameState(
        text: 'Rivera Drywall',
        status: CompanyNameStatus.saving,
      ),
      CompanyNameState(savedName: 'Rivera', text: 'Rivera Drywall'),
    ],
  );
}
