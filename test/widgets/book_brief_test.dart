import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/widgets/book_brief.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  final text = '作品简介正文，点击切换三行折叠与完整内容。' * 8;

  testWidgets('受控简介只通知宿主，展开语义与三行省略同步', (tester) async {
    var taps = 0;
    Widget host(bool expanded) => wrapWithApp(
      Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 220,
          child: BookBrief(
            text: text,
            expanded: expanded,
            onToggle: () => taps++,
          ),
        ),
      ),
    );
    Semantics semantics() => tester.widget<Semantics>(
      find
          .descendant(
            of: find.byType(BookBrief),
            matching: find.byType(Semantics),
          )
          .first,
    );

    await tester.pumpWidget(host(false));
    expect(tester.widget<Text>(find.text(text)).maxLines, 3);
    expect(
      tester.widget<Text>(find.text(text)).overflow,
      TextOverflow.ellipsis,
    );
    expect(semantics().properties.expanded, isFalse);
    expect(find.text('展开全文'), findsNothing);
    expect(find.text('收起'), findsNothing);
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(tester.widget<Text>(find.text(text)).maxLines, 3);

    await tester.pumpWidget(host(true));
    expect(tester.widget<Text>(find.text(text)).maxLines, isNull);
    expect(tester.widget<Text>(find.text(text)).overflow, isNull);
    expect(semantics().properties.expanded, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('正文点按可展开收起，键盘可聚焦并切换', (tester) async {
    var expanded = false;
    await tester.pumpWidget(
      wrapWithApp(
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 220,
            child: StatefulBuilder(
              builder: (context, setState) => BookBrief(
                text: text,
                expanded: expanded,
                onToggle: () => setState(() => expanded = !expanded),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
    expect(expanded, isTrue);
    expect(tester.widget<Text>(find.text(text)).maxLines, isNull);
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
    expect(expanded, isFalse);
    expect(tester.widget<Text>(find.text(text)).maxLines, 3);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(expanded, isTrue);
    expect(tester.widget<Text>(find.text(text)).maxLines, isNull);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    testWidgets('$brightness 保留漫画文字样式，窄屏大字与减少动画无溢出', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 812);
      addTearDown(tester.view.reset);
      final theme = ThemeData(brightness: brightness);
      await tester.pumpWidget(
        wrapWithApp(
          Align(
            alignment: Alignment.topLeft,
            child: BookBrief(text: text, expanded: false, onToggle: () {}),
          ),
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: child!,
          ),
        ),
      );
      final body = tester.widget<Text>(find.text(text));
      expect(body.style?.fontSize, 13);
      expect(body.style?.color, theme.colorScheme.onSurfaceVariant);
      expect(body.maxLines, 3);
      expect(tester.takeException(), isNull);
    });
  }
}
