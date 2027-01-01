import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/remote_notice.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/notice_card.dart';

import '../test_helpers.dart';

TextSpan _bodySpan(WidgetTester tester) {
  final text = tester.widget<Text>(
    find.descendant(of: find.byType(NoticeBody), matching: find.byType(Text)),
  );
  final span = text.textSpan;
  if (span is! TextSpan) fail('公告正文应使用 TextSpan');
  return span;
}

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('漫绘通知的图标和重点随类型着色，背景、边框和标题保持灰阶', (tester) async {
    final theme = InkTheme.apply(ThemeData.dark());
    await tester.pumpWidget(
      wrapWithApp(
        const NoticeCard(
          type: RemoteNoticeType.warning,
          child: SizedBox.shrink(),
        ),
        theme: theme,
      ),
    );
    final context = tester.element(find.byType(NoticeCard));
    final ink = InkTheme.maybeOf(context)!;
    final styles = RemoteNoticeType.values.map(
      (type) => NoticeVisualStyle.of(context, type),
    );
    expect(
      styles.map((s) => s.icon).toSet(),
      hasLength(RemoteNoticeType.values.length),
    );
    for (final (type, color) in [
      (RemoteNoticeType.note, ink.info),
      (RemoteNoticeType.tip, ink.success),
      (RemoteNoticeType.important, ink.info),
      (RemoteNoticeType.warning, ink.warning),
      (RemoteNoticeType.caution, ink.danger),
    ]) {
      final style = NoticeVisualStyle.of(context, type);
      expect(style.accent, color);
      expect(style.titleColor, ink.ink);
      expect(style.surface.r, style.surface.g);
      expect(style.surface.g, style.surface.b);
    }
    final shape =
        tester.widget<Card>(find.byType(Card)).shape! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.zero);
    expect(shape.side.color, ink.border);
  });

  for (final brightness in Brightness.values) {
    testWidgets('$brightness：重点加粗并跟随警告框前景色，隐藏标记保留换行', (tester) async {
      final theme = ThemeData(brightness: brightness);
      await tester.pumpWidget(
        wrapWithApp(
          const NoticeBody(
            type: RemoteNoticeType.warning,
            data: '正文 **重点一**。\n\n第二段 **重点二**，结束。',
          ),
          theme: theme,
        ),
      );
      final span = _bodySpan(tester);
      expect(span.toPlainText(), '正文 重点一。\n\n第二段 重点二，结束。');
      expect(span.style?.color, theme.colorScheme.onSurface);
      final bold = span.children!
          .whereType<TextSpan>()
          .where((part) => part.style?.fontWeight == FontWeight.w700)
          .toList();
      expect(bold.map((part) => part.text), ['重点一', '重点二']);
      final warningStyle = NoticeVisualStyle.forType(
        theme.colorScheme,
        RemoteNoticeType.warning,
      );
      expect(bold.map((part) => part.style?.color).toSet(), {
        warningStyle.accent,
      });
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('$brightness：红色警告框的粗体正文跟随 error 前景色', (tester) async {
      final theme = ThemeData(brightness: brightness);
      await tester.pumpWidget(
        wrapWithApp(
          const NoticeBody(type: RemoteNoticeType.caution, data: '正文 **重点**'),
          theme: theme,
        ),
      );
      final bold = _bodySpan(tester).children!
          .whereType<TextSpan>()
          .singleWhere((part) => part.style?.fontWeight == FontWeight.w700);
      expect(bold.text, '重点');
      expect(bold.style?.color, theme.colorScheme.error);
    });
  }

  testWidgets('同时支持双星号和四星号包围的重点', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        const NoticeBody(
          type: RemoteNoticeType.warning,
          data: '前文 ****重点**** 以及 **另一处**。',
        ),
      ),
    );
    final span = _bodySpan(tester);
    expect(span.toPlainText(), '前文 重点 以及 另一处。');
    final bold = span.children!.whereType<TextSpan>().where(
      (part) => part.style?.fontWeight == FontWeight.w700,
    );
    expect(bold.map((part) => part.text), ['重点', '另一处']);
  });

  testWidgets('没有闭合的标记按纯文本显示，不吞掉正文', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        const NoticeBody(type: RemoteNoticeType.warning, data: '正文 **未闭合'),
      ),
    );
    expect(_bodySpan(tester).toPlainText(), '正文 **未闭合');
  });
}
