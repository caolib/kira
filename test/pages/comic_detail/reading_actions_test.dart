import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/pages/comic_detail/reading_actions.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';

import '../../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('墨线续读、下一话和回顶都沿用首页纸面、描边和硬影', (tester) async {
    for (final base in [ThemeData.light(), ThemeData.dark()]) {
      final theme = InkTheme.apply(base);
      final ink = theme.extension<InkTheme>()!;
      await tester.pumpWidget(
        wrapWithApp(
          ComicDetailReadingActions(
            continueLabel: '第12话',
            onContinue: () {},
            nextLabel: '第13话',
            onNext: () {},
            onBackToTop: () {},
          ),
          theme: theme,
        ),
      );
      await tester.pumpAndSettle();
      for (final name in ['continue', 'next', 'back_to_top']) {
        final button = find.byKey(ValueKey('comic_${name}_action'));
        final surface = tester.widget<Material>(
          find.descendant(of: button, matching: find.byType(Material)),
        );
        expect(surface.color, ink.paper);
        expect(
          surface.shape,
          RoundedRectangleBorder(side: BorderSide(color: ink.border, width: 2)),
        );
        final frame = tester.widget<DecoratedBox>(
          find.ancestor(of: button, matching: find.byType(DecoratedBox)).first,
        );
        expect((frame.decoration as BoxDecoration).boxShadow, [
          BoxShadow(color: ink.shadow, offset: const Offset(3, 3)),
        ]);
        final icon = find.descendant(of: button, matching: find.byType(Icon));
        expect(IconTheme.of(tester.element(icon)).color, ink.ink);
      }
      for (final label in ['第12话', '第13话']) {
        final style = tester
            .renderObject<RenderParagraph>(find.text(label))
            .text
            .style!;
        expect(style.color, ink.ink);
        expect(style.fontWeight, FontWeight.w900);
      }
    }
  });

  Future<void> pumpActions(
    WidgetTester tester, {
    double width = 288,
    double textScale = 1,
    VoidCallback? onContinue,
    VoidCallback? onNext,
    VoidCallback? onBackToTop,
    bool showBackToTop = true,
  }) => tester.pumpWidget(
    wrapWithApp(
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: Align(
            alignment: Alignment.bottomRight,
            child: SizedBox(
              width: width,
              child: ComicDetailReadingActions(
                continueLabel: '第123话 很长的章节名 · 20/30',
                onContinue: onContinue ?? () {},
                nextLabel: '第124话 下一章节名称',
                onNext: onNext ?? () {},
                onBackToTop: showBackToTop ? onBackToTop ?? () {} : null,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  for (final scale in [1.0, 1.35, 2.0, 3.0]) {
    testWidgets('详情 FAB 在 ${scale}x 字号下保留同行顺序且不溢出', (tester) async {
      await pumpActions(tester, textScale: scale);
      expect(tester.takeException(), isNull);
      final continuing = tester.getRect(
        find.byKey(const ValueKey('comic_continue_action')),
      );
      final next = tester.getRect(
        find.byKey(const ValueKey('comic_next_action')),
      );
      final backToTop = tester.getRect(
        find.byKey(const ValueKey('comic_back_to_top_action')),
      );
      final row = tester.getRect(find.byType(ComicDetailReadingActions));
      expect(backToTop.bottom, lessThanOrEqualTo(continuing.top));
      expect(backToTop.right, closeTo(continuing.right, 0.01));
      expect(next.center.dy, closeTo(continuing.center.dy, 0.01));
      expect(next.right, lessThan(continuing.left));
      expect(continuing.right, closeTo(row.right, 0.01));
      for (final (key, icon) in [
        (const ValueKey('comic_next_action'), AppGlyph.next),
        (const ValueKey('comic_continue_action'), AppGlyph.play),
      ]) {
        final actionFinder = find.byKey(key);
        final buttonRect = tester.getRect(actionFinder);
        final iconRect = tester.getRect(
          find.descendant(of: actionFinder, matching: find.byIcon(icon)),
        );
        final textRect = tester.getRect(
          find.descendant(of: actionFinder, matching: find.byType(Text)),
        );
        expect(iconRect.left, greaterThanOrEqualTo(buttonRect.left));
        expect(iconRect.right, lessThanOrEqualTo(buttonRect.right));
        expect(textRect.left, greaterThanOrEqualTo(buttonRect.left));
        expect(textRect.right, lessThanOrEqualTo(buttonRect.right));
      }
    });
  }

  testWidgets('悬浮 FAB 没有共用的不透明底板', (tester) async {
    await pumpActions(tester);
    final subject = find.byType(ComicDetailReadingActions);
    final materials = find.descendant(
      of: subject,
      matching: find.byType(Material),
    );
    for (final action in ['continue', 'next', 'back_to_top']) {
      expect(
        find.ancestor(
          of: find.byKey(ValueKey('comic_${action}_action')),
          matching: materials,
        ),
        findsNothing,
      );
    }
  });

  testWidgets('下一话使用主色，继续阅读和回顶使用次色', (tester) async {
    await pumpActions(tester);
    final cs = Theme.of(
      tester.element(find.byType(ComicDetailReadingActions)),
    ).colorScheme;
    final next = tester.widget<FloatingActionButton>(
      find.byKey(const ValueKey('comic_next_action')),
    );
    final continuing = tester.widget<FloatingActionButton>(
      find.byKey(const ValueKey('comic_continue_action')),
    );
    final backToTop = tester.widget<FilledButton>(
      find.byKey(const ValueKey('comic_back_to_top_action')),
    );
    expect(next.backgroundColor, cs.primaryContainer);
    expect(next.foregroundColor, cs.onPrimaryContainer);
    expect(continuing.backgroundColor, cs.secondaryContainer);
    expect(continuing.foregroundColor, cs.onSecondaryContainer);
    expect(
      backToTop.style?.backgroundColor?.resolve(const <WidgetState>{}),
      cs.secondaryContainer,
    );
    expect(
      backToTop.style?.foregroundColor?.resolve(const <WidgetState>{}),
      cs.onSecondaryContainer,
    );
  });

  testWidgets('没有下一话时继续阅读使用主色', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        ComicDetailReadingActions(continueLabel: '继续阅读', onContinue: () {}),
      ),
    );
    final cs = Theme.of(
      tester.element(find.byType(ComicDetailReadingActions)),
    ).colorScheme;
    final continuing = tester.widget<FloatingActionButton>(
      find.byKey(const ValueKey('comic_continue_action')),
    );
    expect(continuing.backgroundColor, cs.primaryContainer);
    expect(continuing.foregroundColor, cs.onPrimaryContainer);
  });

  testWidgets('继续阅读、下一话、回顶保留各自回调', (tester) async {
    final calls = <String>[];
    await pumpActions(
      tester,
      onContinue: () => calls.add('continue'),
      onNext: () => calls.add('next'),
      onBackToTop: () => calls.add('back_to_top'),
    );
    for (final action in ['continue', 'next', 'back_to_top']) {
      await tester.tap(find.byKey(ValueKey('comic_${action}_action')));
    }
    final backToTop = find.byTooltip('回到顶部');
    expect(calls, ['continue', 'next', 'back_to_top']);
    expect(tester.getSize(backToTop).shortestSide, greaterThanOrEqualTo(48));
    expect(find.byIcon(AppGlyph.ascending), findsOneWidget);
  });

  testWidgets('回顶的显隐不改变右侧阅读按钮的位置', (tester) async {
    final next = find.byKey(const ValueKey('comic_next_action'));
    final continuing = find.byKey(const ValueKey('comic_continue_action'));
    await pumpActions(tester, textScale: 2, showBackToTop: false);
    final nextRect = tester.getRect(next);
    final continueRect = tester.getRect(continuing);
    expect(find.byTooltip('回到顶部'), findsNothing);

    await pumpActions(tester, textScale: 2);
    expect(find.byTooltip('回到顶部'), findsOneWidget);
    expect(tester.getRect(next), nextRect);
    expect(tester.getRect(continuing), continueRect);
  });

  testWidgets('没有阅读历史时也能单独显示回顶按钮', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        ComicDetailReadingActions(
          continueLabel: '',
          onContinue: null,
          onBackToTop: () {},
        ),
      ),
    );
    expect(find.byKey(const ValueKey('comic_continue_action')), findsNothing);
    expect(find.byKey(const ValueKey('comic_next_action')), findsNothing);
    final backToTop = find.byKey(const ValueKey('comic_back_to_top_action'));
    expect(backToTop, findsOneWidget);
    expect(tester.widget<FilledButton>(backToTop), isNotNull);
    expect(tester.getSize(backToTop), const Size.square(52));
  });
}
