import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/ink_heading.dart';
import 'package:kira/widgets/settings_section.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('设置分组仅在墨线主题显示章标，保留描述和右侧按钮', (tester) async {
    var count = 0;
    final child = SettingsSection(
      title: '线路选择',
      icon: Icons.alt_route,
      description: '设置说明',
      trailing: IconButton(
        onPressed: () => count++,
        icon: const Icon(Icons.more_horiz),
      ),
      child: const Text('分组内容'),
    );
    await tester.pumpWidget(wrapWithApp(child));
    expect(find.byType(InkHeading), findsNothing);
    final dark = InkTheme.apply(ThemeData.dark());
    await tester.pumpWidget(wrapWithApp(child, theme: dark));
    await tester.pumpAndSettle();
    expect(tester.widget<InkHeading>(find.byType(InkHeading)).optional, isTrue);
    expect(
      tester.widget<Card>(find.byType(Card)).color,
      dark.extension<InkTheme>()!.paper,
    );
    expect(find.text('设置说明'), findsOneWidget);
    expect(find.text('分组内容'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.more_horiz));
    expect(count, 1);
    await tester.pumpWidget(wrapWithApp(child));
    await tester.pumpAndSettle();
    expect(find.byType(InkHeading), findsNothing);
  });

  testWidgets('无标题分组没有多余绘制，保留调用方的底色', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        const SettingsSection(
          color: Colors.transparent,
          description: '只有描述',
          child: Text('内容'),
        ),
        theme: InkTheme.apply(ThemeData.light()),
      ),
    );
    expect(find.byType(InkHeading), findsNothing);
    expect(tester.widget<Card>(find.byType(Card)).color, Colors.transparent);
    expect(find.text('只有描述'), findsOneWidget);
  });
}
