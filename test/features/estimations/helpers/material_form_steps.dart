import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The user's own price for Interior paint, as the phone's database keeps it.
const ownPaintRateRow = <String, Object?>{
  'id': 'own-paint',
  'company_id': 'company-1',
  'category': 'material',
  'item_name': 'Interior paint',
  'rate_amount': 40.0,
  'rate_currency': 'USD',
  'unit': 'liters',
  'saved_at': '2026-01-10T00:00:00.000Z',
};

/// Opens Look up a rate on the Material form and uses the sample rate [id].
Future<void> pickSample(WidgetTester tester, {String id = 'proclassic'}) async {
  await tester.tap(find.byKey(const Key('lookup_rate_button')));
  await tester.pumpAndSettle();
  final row = find.byKey(Key('sample_rate_row_$id'));
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('material_lookup_use_button')));
  await tester.pumpAndSettle();
}

/// Opens the unit sheet on the Material form and picks [unit].
Future<void> pickUnit(WidgetTester tester, Unit unit) async {
  await tester.tap(find.byKey(const Key('material_unit_pill')));
  await tester.pumpAndSettle();
  final option = find.byKey(Key('unit_option_${unit.name}'));
  await tester.ensureVisible(option);
  await tester.tap(option);
  await tester.pumpAndSettle();
}

/// Empties the rate on the Material form, then uses [ownPaintRateRow] from
/// Look up a rate.
Future<void> clearRateAndPickOwnPaintRate(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('material_rate_field')), '');
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('lookup_rate_button')));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const Key('your_rates_search_field')),
    'interior paint',
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('your_rate_row_own-paint')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('material_lookup_use_button')));
  await tester.pumpAndSettle();
}
