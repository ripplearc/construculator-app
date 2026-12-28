import 'package:construculator/features/preview/domain/entities/company_name_change_entity.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_message_bloc/company_name_message_bloc.dart';
import 'package:construculator/features/preview/presentation/formatters/company_name_message_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final l10n = AppLocalizationsEn();

  String words({
    String? previousName,
    int count = 0,
    bool sent = false,
    bool undone = false,
    bool failed = false,
  }) {
    final change = CompanyNameChange(
      estimateId: 'e1',
      name: 'Rivera',
      previousAccountName: previousName,
      previousName: previousName,
      otherPreviousNames: const {},
    );
    return CompanyNameMessageFormatter.text(
      l10n,
      CompanyNameMessageState(
        change: change,
        otherCount: count,
        estimateWasSent: sent,
        isUndone: undone,
        hasFailed: failed,
      ),
      change,
    );
  }

  test('counts the other drafts', () {
    expect(words(), 'Name added to this estimate.');
    expect(words(count: 1), 'Name added here and on 1 other draft estimate.');
    expect(words(count: 3), 'Name added here and on 3 other draft estimates.');
  });

  test('leaves out other on an estimate that was sent', () {
    expect(
      words(count: 3, sent: true),
      'Name added here and on 3 draft estimates.',
    );
  });

  test('says what Undo did', () {
    expect(words(undone: true), 'Name removed from this estimate.');
    expect(
      words(previousName: 'Old', undone: true, count: 2),
      'Old name back here and on 2 other draft estimates.',
    );
  });

  test('says which step failed', () {
    expect(
      words(failed: true),
      'Unable to remove the name. Tap Undo to try again.',
    );
    expect(
      words(failed: true, previousName: 'Old'),
      'Unable to put the old name back. Tap Undo to try again.',
    );
    expect(
      words(failed: true, undone: true),
      'Unable to save the name again. Tap Redo to try again.',
    );
  });
}
