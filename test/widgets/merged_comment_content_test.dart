import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/app_radius.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/ink_focus_lines.dart';
import 'package:kira/widgets/merged_comment_content.dart';
import 'package:kira/widgets/update_badge.dart';

import '../test_helpers.dart';

class _RayCanvas extends Fake implements Canvas {
  late Path rays;

  @override
  void drawPath(Path path, Paint paint) => rays = path;
}

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  Widget content({bool reduced = false, bool dark = false, double scale = 1}) =>
      wrapWithApp(
        Theme(
          data: ThemeData(
            brightness: dark ? Brightness.dark : Brightness.light,
          ),
          child: MediaQuery(
            data: MediaQueryData(
              disableAnimations: reduced,
              textScaler: TextScaler.linear(scale),
            ),
            child: const Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 280,
                child: MergedCommentContent(
                  count: 10,
                  names: ['甲读者', '乙读者'],
                  avatars: [
                    CircleAvatar(),
                    CircleAvatar(),
                    CircleAvatar(),
                    CircleAvatar(),
                    CircleAvatar(),
                  ],
                  body: Text('合并评论正文'),
                ),
              ),
            ),
          ),
        ),
      );

  testWidgets('定时轮播并在销毁时清理计时器', (tester) async {
    await tester.pumpWidget(content());
    expect(find.text('甲读者'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('乙读者'), findsOneWidget);
    await tester.pumpWidget(wrapWithApp(const SizedBox()));
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('减少动画停止轮播，切换偏好和成员数量不会越界', (tester) async {
    await tester.pumpWidget(content());
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(content(reduced: true));
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('甲读者'), findsOneWidget);
    expect(find.text('乙读者'), findsNothing);
    await tester.pumpWidget(
      wrapWithApp(
        const MergedCommentContent(
          count: 2,
          names: ['唯一用户'],
          avatars: [],
          body: Text('正文'),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets('${dark ? '深色' : '浅色'}窄屏大字叠放头像与热度人数不溢出', (tester) async {
      await tester.pumpWidget(content(reduced: true, dark: dark, scale: 2));
      await tester.pumpAndSettle();
      expect(find.byType(CircleAvatar), findsNWidgets(5));
      expect(find.text('10'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final compact in [false, true]) {
    testWidgets('热评集中线只占四边留白，不改布局，紧凑=$compact', (tester) async {
      final focus = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is InkFocusLines,
      );
      Future<Rect> pump(ThemeData theme, bool hot) async {
        await tester.pumpWidget(
          wrapWithApp(
            MediaQuery(
              data: const MediaQueryData(
                textScaler: TextScaler.linear(2.5),
                disableAnimations: true,
              ),
              child: SizedBox(
                width: 224,
                child: CommentCardPadding(
                  hot: hot,
                  compact: compact,
                  child: const Text('热评正文较长时也要保持四周留白'),
                ),
              ),
            ),
            theme: theme,
          ),
        );
        await tester.pumpAndSettle();
        return tester.getRect(find.byType(CommentCardPadding));
      }

      final base = ThemeData.dark();
      final theme = InkTheme.apply(base);
      final normal = await pump(base, true);
      expect(focus, findsNothing);
      expect(await pump(theme, false), normal);
      expect(focus, findsNothing);
      expect(await pump(theme, true), normal);
      final painter = tester.widget<CustomPaint>(focus).painter!;
      final canvas = _RayCanvas();
      painter.paint(canvas, normal.size);
      final body = tester
          .getRect(find.text('热评正文较长时也要保持四周留白'))
          .shift(-normal.topLeft);
      final overlap = Path.combine(
        PathOperation.intersect,
        canvas.rays,
        Path()..addRect(body),
      );
      expect(overlap.computeMetrics(), isEmpty);
      expect(canvas.rays.getBounds(), Offset.zero & normal.size);
    });
  }

  testWidgets('墨线下合并人数角标复用更新角标的爆炸形', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        Theme(
          data: InkTheme.apply(ThemeData.light()),
          child: const SizedBox(
            width: 280,
            child: MergedCommentContent(
              count: 10,
              names: ['读者'],
              avatars: [],
              body: Text('正文'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tag = find.byType(MergedCommentCountTag);
    final burst = tester.widget<InkBurstBadge>(
      find.byKey(const ValueKey('merged-comment-count-tag-surface')),
    );
    final ink = InkTheme.maybeOf(tester.element(tag))!;
    expect(burst.outline, ink.paper);
    expect(burst.fill, ink.solid);
    expect(burst.width, 64);
    expect(tester.getSize(tag).height, 28);
    expect(
      find.descendant(of: tag, matching: find.byType(CustomPaint)),
      findsOneWidget,
    );
    expect(tester.widget<Text>(find.text('10')).style!.color, ink.paper);
    expect(find.byIcon(Icons.local_fire_department_rounded), findsNothing);
  });

  testWidgets('墨线下普通合并人数角标保留圆形标识', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        Theme(
          data: InkTheme.apply(ThemeData.light()),
          child: const MergedCommentContent(
            count: 2,
            names: ['读者'],
            avatars: [],
            body: Text('正文'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tag = find.byType(MergedCommentCountTag);
    expect(find.byType(InkBurstBadge), findsNothing);
    final decoration =
        tester
                .widget<Container>(
                  find.byKey(
                    const ValueKey('merged-comment-count-tag-surface'),
                  ),
                )
                .decoration!
            as BoxDecoration;
    expect(decoration.borderRadius, AppRadius.fullR);
    expect(decoration.color, InkTheme.maybeOf(tester.element(tag))!.solid);
    expect(find.byIcon(Icons.local_fire_department_rounded), findsNothing);
  });
}
