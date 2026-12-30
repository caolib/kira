import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/ink_heading.dart';
import 'package:kira/widgets/ink_illustration.dart';
import 'package:kira/widgets/section_header.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('a collapsible section responds across its minimum row height', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      wrapWithApp(
        Align(
          alignment: Alignment.topLeft,
          child: SectionHeader(
            title: '分区',
            icon: Icons.menu_book,
            onTap: () => taps++,
            trailing: const Icon(Icons.expand_more),
          ),
        ),
      ),
    );
    final rect = tester.getRect(find.byType(SectionHeader));
    expect(find.byType(InkHeading), findsNothing);
    expect(rect.height, greaterThanOrEqualTo(48));
    await tester.tapAt(Offset(rect.center.dx, rect.bottom - 1));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('more does not trigger the parent collapse action', (
    tester,
  ) async {
    var taps = 0;
    var more = 0;
    await tester.pumpWidget(
      wrapWithApp(
        SectionHeader(title: '分区', onTap: () => taps++, onMore: () => more++),
      ),
    );
    await tester.tap(find.text('更多'));
    expect(more, 1);
    expect(taps, 0);
  });

  testWidgets('墨线分区保留更多、整行折叠和禁用逻辑', (tester) async {
    var taps = 0;
    var more = 0;
    Future<void> draw(int count, {required bool enabled}) async {
      await tester.pumpWidget(
        wrapWithApp(
          SectionHeader(
            title: '推荐 ($count)',
            icon: Icons.auto_awesome,
            onMore: () => more++,
            onTap: () => taps++,
            tapEnabled: enabled,
            trailing: const Icon(Icons.clear),
          ),
          theme: InkTheme.apply(ThemeData.light()),
        ),
      );
    }

    await draw(3, enabled: true);
    final sketch = find.byType(InkIllustration);
    final slot = tester.widget<InkIllustration>(sketch).slot;
    expect(find.byIcon(Icons.clear), findsNothing);
    expect(
      tester.getSize(find.byType(SectionHeader)).height,
      greaterThanOrEqualTo(48),
    );
    await tester.tapAt(tester.getCenter(sketch));
    await tester.tap(find.text('更多'));
    expect(taps, 1);
    expect(more, 1);
    await draw(4, enabled: false);
    expect(tester.widget<InkIllustration>(sketch).slot, slot);
    await tester.tapAt(tester.getCenter(sketch));
    expect(taps, 1);
  });
}
