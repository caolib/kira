import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/theme/reader_chrome.dart';
import 'package:kira/widgets/ink_heading.dart';
import 'package:kira/widgets/reader_toolbar.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('窄屏长标题切换漫绘明暗再恢复默认，正文主题和操作区位置不变', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final paper = ThemeData(
      colorScheme: const ColorScheme.light(surface: Color(0xffefffe0)),
    );
    const control = ValueKey('control');
    const title = '很长的书名与卷名很长的书名与卷名很长的书名与卷名';
    // 重用同一子树，确保应用风格变化通过阅读边界通知工具栏。
    final reader = ReaderTheme(
      child: Theme(
        data: paper,
        child: Builder(
          builder: (context) {
            final bar = ReaderToolbarStyle.of(context);
            return Column(
              children: [
                ReaderToolbar(
                  style: bar,
                  top: true,
                  child: SizedBox(
                    height: kToolbarHeight,
                    child: Row(
                      children: [
                        const SizedBox(width: 48),
                        Expanded(
                          child: ReaderToolbarTitle(
                            title,
                            style: bar.theme.textTheme.titleMedium,
                          ),
                        ),
                        const SizedBox(key: control, width: 144, height: 48),
                      ],
                    ),
                  ),
                ),
                const Expanded(child: Text('正文')),
              ],
            );
          },
        ),
      ),
    );
    final base = ThemeData.light();
    Rect? original;
    for (final theme in [
      base,
      InkTheme.apply(base),
      InkTheme.apply(ThemeData.dark()),
      base,
    ]) {
      await tester.pumpWidget(wrapWithApp(reader, theme: theme));
      await tester.pumpAndSettle();
      final ink = theme.extension<InkTheme>();
      final bar = tester.widget<ReaderToolbar>(find.byType(ReaderToolbar));
      expect(bar.style.surface, ink?.paper ?? ReaderChrome.surface);
      expect(
        bar.style.theme.colorScheme,
        ink == null ? paper.colorScheme : theme.colorScheme,
      );
      expect(
        find.byType(InkStamp),
        ink == null ? findsNothing : findsOneWidget,
      );
      expect(tester.widget<Text>(find.text(title)).maxLines, 1);
      expect(
        Theme.of(tester.element(find.text('正文'))).colorScheme,
        paper.colorScheme,
      );
      original ??= tester.getRect(find.byKey(control));
      expect(tester.getRect(find.byKey(control)), original);
    }
  });
}
