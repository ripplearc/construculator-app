import 'package:construculator/features/preview/domain/entities/company_name_change_entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('counts the drafts and how many had another name', () {
    const change = CompanyNameChange(
      estimateId: 'e1',
      name: 'Rivera',
      previousAccountName: null,
      previousName: null,
      otherPreviousNames: {'e2': 'Rivera', 'e3': 'Old', 'e4': null},
    );

    expect(change.otherCount, 3);
    expect(change.changedOtherCount, 2);
  });
}
