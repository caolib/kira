import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/widgets/heatmap_grid.dart';

import '../test_helpers.dart';

Finder _painterFinder() => find.byWidgetPredicate(
  (widget) => widget is CustomPaint && widget.painter is HeatmapGridPainter,
);

HeatmapGridPainter _painter(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(_painterFinder());
  return paint.painter! as HeatmapGridPainter;
}

HeatmapCellData _cell(WidgetTester tester, String dateKey) {
  final matches = _painter(
    tester,
  ).cells.where((cell) => cell.dateKey == dateKey).toList();
  expect(matches, hasLength(1));
  return matches.single;
}

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('uses fixed page-count thresholds for cell colors', (
    tester,
  ) async {
    const primary = Color(0xFF336699);
    const empty = Color(0xFFE0E0E0);
    final dailyCounts = <String, int>{
      '2020-01-06': 1,
      '2020-01-07': 50,
      '2020-01-08': 51,
      '2020-01-09': 150,
      '2020-01-10': 151,
      '2020-01-11': 300,
      '2020-01-12': 301,
    };

    await tester.pumpWidget(
      wrapWithApp(
        HeatmapGrid(
          dailyCounts: dailyCounts,
          weeks: 2,
          end: DateTime(2020, 1, 12),
          emptyColor: empty,
        ),
        theme: ThemeData(
          colorScheme: const ColorScheme.light(primary: primary),
        ),
      ),
    );

    expect(_cell(tester, '2020-01-05').color, empty);
    expect(_cell(tester, '2020-01-05').message, '2020-01-05 · 0 页');
    expect(_cell(tester, '2020-01-06').color, primary.withValues(alpha: 0.35));
    expect(_cell(tester, '2020-01-07').color, primary.withValues(alpha: 0.35));
    expect(_cell(tester, '2020-01-08').color, primary.withValues(alpha: 0.55));
    expect(_cell(tester, '2020-01-09').color, primary.withValues(alpha: 0.55));
    expect(_cell(tester, '2020-01-10').color, primary.withValues(alpha: 0.75));
    expect(_cell(tester, '2020-01-11').color, primary.withValues(alpha: 0.75));
    expect(_cell(tester, '2020-01-12').color, primary);
  });

  testWidgets('tap shows a single shared tooltip for the tapped cell', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrapWithApp(
        HeatmapGrid(
          dailyCounts: const {'2020-01-12': 5},
          weeks: 2,
          end: DateTime(2020, 1, 12),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final cell = _cell(tester, '2020-01-12');
    await tester.tapAt(tester.getTopLeft(_painterFinder()) + cell.rect.center);
    await tester.pump();
    expect(find.text('2020-01-12 · 5 页'), findsOneWidget);
  });
}
