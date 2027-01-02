import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/ai_api.dart';
import 'package:kira/l10n/app_localizations.dart';
import 'package:kira/models/chapter_comment.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/chapter_comments/comment_toolbar.dart';
import 'package:kira/pages/chapter_comments_sheet.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/chapter_summary_cache.dart';
import 'package:kira/widgets/app_sheet.dart';
import 'package:kira/widgets/ink_focus_lines.dart';
import 'package:kira/widgets/load_more_footer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  ChapterComment comment({
    required int id,
    required String userId,
    required String userName,
    required String content,
    String createAt = '2026-05-03 12:00:00',
  }) {
    return ChapterComment(
      id: id,
      createAt: createAt,
      userId: userId,
      userName: userName,
      userAvatar: '',
      comment: content,
    );
  }

  List<ChapterComment> mergedComments(String content, int count, int startId) {
    return List.generate(
      count,
      (index) => comment(
        id: startId + index,
        userId: '$content-$index',
        userName: '用户$index',
        content: content,
      ),
      growable: false,
    );
  }

  Future<void> pumpCommentsSheet(
    WidgetTester tester, {
    List<ChapterComment>? comments,
    int? initialTotal,
    int initialPages = 2,
    Size viewSize = const Size(593, 279),
    bool compact = true,
    bool reducedMotion = false,
    ThemeData? theme,
    double textScale = 1,
    bool hasNextChapter = false,
  }) async {
    SharedPreferences.setMockInitialValues({
      'comment_compact_layout': compact,
      'comment_show_avatar': false,
      'comment_show_user_name': false,
      'comment_show_time': false,
      'comment_initial_pages': initialPages,
    });
    await UserManager().init();

    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = viewSize;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final resolvedComments =
        comments ??
        <ChapterComment>[
          ...mergedComments('会赢的', 101, 1000),
          ...mergedComments('圣地巡礼', 5, 2000),
          ...mergedComments('想你了，牢师', 3, 3000),
          ...mergedComments('惠赢的', 3, 4000),
          ...mergedComments('会赢是你的谎言', 2, 5000),
          ...mergedComments('赢会的', 2, 6000),
          ...mergedComments('周年纪念', 2, 7000),
          ...mergedComments('會贏的', 2, 8000),
        ];

    await tester.pumpWidget(
      wrapWithApp(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: reducedMotion,
              textScaler: TextScaler.linear(textScale),
            ),
            child: ChapterCommentsSheet(
              chapterUuid: 'chapter-1',
              chapterName: '第 1 话',
              initialComments: resolvedComments,
              initialTotal: initialTotal ?? resolvedComments.length,
              hasNextChapter: hasNextChapter,
              onNextChapter: () {},
            ),
          ),
        ),
        theme: theme,
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final ink in [false, true]) {
    testWidgets('章节评论内层与弹层的顶角和底色一致（${ink ? '漫绘' : '默认'}）', (tester) async {
      final base = ThemeData.dark();
      final theme = ink ? InkTheme.apply(base) : base;
      await pumpCommentsSheet(
        tester,
        theme: theme,
        comments: [],
        viewSize: const Size(375, 800),
      );
      final surface = tester.widget<Material>(
        find
            .ancestor(
              of: find.byType(AppSheetHandle),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(
        surface.borderRadius,
        ink ? BorderRadius.zero : AppSheet.borderRadius,
      );
      expect(
        surface.color,
        ink
            ? theme.extension<InkTheme>()!.paper
            : AppSheet.backgroundColor(theme.colorScheme),
      );
    });
  }

  testWidgets('漫绘剧透模糊只裁剪到目标卡片，不覆盖同排评论，确认后可查看', (tester) async {
    await pumpCommentsSheet(
      tester,
      theme: InkTheme.apply(ThemeData.light()),
      viewSize: const Size(375, 800),
      comments: [
        ...mergedComments('普通评论', 1, 1000),
        ...mergedComments('剧透评论', 1, 2000),
      ],
    );
    final settings = AiSettings();
    final previous = settings.spoilerAnalysis;
    addTearDown(() async {
      ChapterSummaryCache.clearProgress('chapter-1');
      await settings.setSpoilerAnalysis(previous);
    });
    await settings.setSpoilerAnalysis(true);
    ChapterSummaryCache.updateProgress('chapter-1', '```json\n[2000]\n```');
    await tester.pumpAndSettle();

    final filter = find.byType(BackdropFilter);
    expect(filter, findsOneWidget);
    final clip = find.ancestor(
      of: filter,
      matching: find.byWidgetPredicate(
        (w) => w is ClipRect && w.clipBehavior != Clip.none,
      ),
    );
    expect(clip, findsWidgets);
    final bounds = tester.getRect(clip.first);
    expect(bounds, tester.getRect(filter));
    expect(bounds.contains(tester.getCenter(find.text('剧透评论'))), isTrue);
    expect(bounds.overlaps(tester.getRect(find.text('普通评论'))), isFalse);

    await tester.tap(filter);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(FilledButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(filter, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('合并成员命中仅遮一层，取消不记免提醒，确认只揭开当前卡片', (tester) async {
    await pumpCommentsSheet(
      tester,
      compact: false,
      viewSize: const Size(480, 800),
      comments: [
        ...mergedComments('合并剧情', 3, 1000),
        ...mergedComments('另一条剧情', 1, 2000),
      ],
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ChapterCommentsSheet)),
    )!;
    final settings = AiSettings();
    final analysis = settings.spoilerAnalysis;
    final warn = settings.spoilerWarn;
    addTearDown(() async {
      ChapterSummaryCache.clearProgress('chapter-1');
      await settings.setSpoilerAnalysis(analysis);
      await settings.setSpoilerWarn(warn);
    });
    await settings.setSpoilerAnalysis(true);
    await settings.setSpoilerWarn(true);
    ChapterSummaryCache.updateProgress('chapter-1', '[1001, 2000]');
    await tester.pumpAndSettle();

    final masks = find.byType(BackdropFilter);
    final merged = find.text('合并剧情');
    final prefs = await SharedPreferences.getInstance();
    expect(masks, findsNWidgets(2));
    expect(find.text(l10n.spoilerSuspectedComment), findsNWidgets(2));
    await tester.tapAt(tester.getCenter(merged));
    await tester.pumpAndSettle();
    expect(find.text(l10n.spoilerWarningTitle), findsOneWidget);
    expect(find.text('用户1'), findsNothing);
    await tester.tap(find.text(l10n.chapterCommentsNoRemindAgain));
    await tester.pump();
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    await tester.tap(find.text(l10n.cancelButton));
    await tester.pumpAndSettle();
    expect(masks, findsNWidgets(2));
    expect(prefs.getBool('zhipu_spoiler_warn'), isTrue);

    await tester.tapAt(tester.getCenter(merged));
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text(l10n.openButton));
    await tester.pumpAndSettle();
    expect(prefs.getBool('zhipu_spoiler_warn'), isFalse);
    expect(masks, findsOneWidget);
    expect(tester.getRect(masks).contains(tester.getCenter(merged)), isFalse);
    await tester.tap(masks);
    await tester.pumpAndSettle();
    expect(masks, findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(merged);
    await tester.pumpAndSettle();
    expect(find.text('用户1'), findsOneWidget);
  });

  testWidgets('墨线下热评卡片保留粗边、无模糊硬影与合并数', (tester) async {
    await pumpCommentsSheet(
      tester,
      reducedMotion: true,
      theme: InkTheme.apply(ThemeData.light()),
    );
    final body = find.text('会赢的', findRichText: true);
    expect(body, findsWidgets);
    final ink = InkTheme.maybeOf(tester.element(body.first))!;
    final decorations = tester
        .widgetList<Container>(
          find.ancestor(of: body.first, matching: find.byType(Container)),
        )
        .map((c) => c.decoration)
        .whereType<BoxDecoration>();
    final hot = decorations.firstWhere(
      (d) =>
          d.boxShadow?.length == 1 && d.boxShadow!.single.color == ink.shadow,
    );
    final focus = find.ancestor(
      of: body.first,
      matching: find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is InkFocusLines,
      ),
    );
    expect(focus, findsOneWidget);
    expect(focus, paints..path(color: ink.ink));
    expect(hot.border!.top.width, 2);
    expect(hot.boxShadow!.single.blurRadius, 0);
    expect(find.text('101'), findsOneWidget);
  });

  test('comment body style uses theme body size as base', () {
    const textTheme = TextTheme(
      bodyLarge: TextStyle(fontSize: 16),
      bodyMedium: TextStyle(fontSize: 14),
    );

    // 正文字号不再手动乘缩放，由 CommentFontScaler 统一套用。
    expect(buildCommentBodyStyle(textTheme, compact: false)?.fontSize, 16);
    expect(buildCommentBodyStyle(textTheme, compact: true)?.fontSize, 16);
  });

  testWidgets('CommentFontScaler scales every text in subtree', (tester) async {
    double? baseScaled;
    double? scaled;
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            Builder(
              builder: (context) {
                baseScaled = MediaQuery.textScalerOf(context).scale(16);
                return const SizedBox.shrink();
              },
            ),
            CommentFontScaler(
              scale: 1.5,
              child: Builder(
                builder: (context) {
                  scaled = MediaQuery.textScalerOf(context).scale(16);
                  return const SizedBox.shrink();
                },
              ),
            ),
          ],
        ),
      ),
    );

    expect(baseScaled, 16);
    expect(scaled, 24);
  });

  testWidgets('CommentFontScaler keeps ambient scaler at scale 1', (
    tester,
  ) async {
    double? scaled;
    await tester.pumpWidget(
      MaterialApp(
        home: CommentFontScaler(
          scale: 1,
          child: Builder(
            builder: (context) {
              scaled = MediaQuery.textScalerOf(context).scale(16);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    expect(scaled, 16);
  });

  testWidgets('merged compact comments keep one line when avatars are hidden', (
    tester,
  ) async {
    await pumpCommentsSheet(tester);

    expect(find.text('会赢的'), findsOneWidget);
    expect(find.text('圣地巡礼'), findsOneWidget);

    expect(tester.getSize(find.text('会赢的')).height, lessThan(30));
    expect(tester.getSize(find.text('圣地巡礼')).height, lessThan(30));
  });

  testWidgets('章节合并成员按时间倒序、无效时间排末；点按不回复，长按可屏蔽', (tester) async {
    ChapterComment member(int id, String name, String time) => comment(
      id: id,
      userId: '$id',
      userName: name,
      content: '同一段评论',
      createAt: time,
    );
    await pumpCommentsSheet(
      tester,
      viewSize: const Size(600, 800),
      theme: ThemeData(
        textTheme: const TextTheme(
          labelSmall: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      comments: [
        member(1, ' ', '未知时间'),
        member(2, '较早', '2001-01-01 00:00:00'),
        member(3, ' 最新 ', '2099-01-01 00:00:00'),
      ],
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ChapterCommentsSheet)),
    )!;
    await tester.tap(find.text('同一段评论'));
    await tester.pumpAndSettle();
    final range = find.text('未知时间 ~ ${l10n.relativeTimeJustNow}');
    expect(tester.widget<Text>(range).style?.fontWeight, FontWeight.w400);
    final latest = find.text('最新');
    final older = find.text('较早');
    final anonymous = find.text(l10n.commentSettingsAnonymousUser);
    expect(tester.getRect(latest).left, lessThan(tester.getRect(older).left));
    expect(
      tester.getRect(older).left,
      lessThan(tester.getRect(anonymous).left),
    );
    await tester.tap(latest);
    await tester.pumpAndSettle();
    expect(range, findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.longPress(latest);
    await tester.pumpAndSettle();
    expect(find.text(l10n.chapterCommentsBlockUser), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a load more footer for the remaining pages', (
    tester,
  ) async {
    await pumpCommentsSheet(
      tester,
      comments: mergedComments('会赢的', 10, 1000),
      initialTotal: 78,
      initialPages: 1,
      viewSize: const Size(593, 1200),
    );

    expect(find.byType(LoadMoreFooter), findsOneWidget);
    expect(find.text('加载更多（10/78）'), findsOneWidget);
  });

  testWidgets('hides the load more footer once everything is loaded', (
    tester,
  ) async {
    await pumpCommentsSheet(tester);

    expect(find.byType(LoadMoreFooter), findsNothing);
  });

  testWidgets('章节屏蔽勾选后取消不写入，再次确认只屏蔽该用户并重组同文评论', (tester) async {
    await pumpCommentsSheet(
      tester,
      viewSize: const Size(375, 800),
      comments: [
        comment(id: 1, userId: 'a', userName: ' 甲 ', content: '独立评论'),
        comment(id: 2, userId: 'a', userName: '甲', content: '同文！'),
        comment(id: 3, userId: 'b', userName: '乙', content: '同文'),
      ],
    );
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ChapterCommentsSheet)),
    )!;
    final prefs = await SharedPreferences.getInstance();
    Future<void> openDialog() async {
      await tester.longPress(find.text('独立评论'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.chapterCommentsBlockUser));
      await tester.pumpAndSettle();
      expect(
        find.text(l10n.chapterCommentsBlockNamedConfirm('甲')),
        findsOneWidget,
      );
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
    }

    expect(find.text('同文！'), findsOneWidget);
    expect(find.text('同文'), findsNothing);
    await openDialog();
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    await tester.tap(find.text(l10n.cancelButton));
    await tester.pumpAndSettle();
    expect(prefs.containsKey('comment_blocked_users'), isFalse);
    expect(prefs.containsKey('comment_block_no_remind'), isFalse);

    await openDialog();
    await tester.tap(find.text(l10n.chapterCommentsBlock));
    await tester.pumpAndSettle();
    expect(prefs.getStringList('comment_blocked_users'), ['a|甲']);
    expect(prefs.containsKey('comment_block_no_remind'), isFalse);
    expect(find.text('独立评论'), findsNothing);
    expect(find.text('同文！'), findsNothing);
    expect(find.text('同文'), findsOneWidget);
    expect(find.text('1/3|2'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets('评论计数显示在章节名之后', (tester) async {
    await pumpCommentsSheet(tester, viewSize: const Size(360, 800));

    final nameRect = tester.getRect(find.text('第 1 话'));
    final countRect = tester.getRect(
      find.byKey(const ValueKey('chapter-comments-count')),
    );
    expect(countRect.left, greaterThan(nameRect.right));
    expect(countRect.center.dy, closeTo(nameRect.center.dy, 1));
    final rowRect = tester.getRect(
      find.byKey(const ValueKey('chapter-comments-subtitle')),
    );
    expect(countRect.right, closeTo(rowRect.right, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('顶部不再提供布局切换，设置面板仍可切换并保存布局', (tester) async {
    await pumpCommentsSheet(tester, viewSize: const Size(360, 800));
    expect(find.byTooltip('切换为列表布局'), findsNothing);
    expect(find.byTooltip('切换为紧凑布局'), findsNothing);
    expect(find.byIcon(AppGlyph.dashboardOutlined), findsNothing);
    expect(find.byIcon(AppGlyph.viewAgendaOutlined), findsNothing);

    await tester.tap(find.byTooltip('评论区设置'));
    await tester.pumpAndSettle();
    expect(find.byType(CommentSettingsPanel), findsOneWidget);
    final layouts = find.byType(SegmentedButton<bool>);
    expect(tester.widget<SegmentedButton<bool>>(layouts).selected, {true});
    final listLayout = find.text('列表布局');
    await tester.ensureVisible(listLayout);
    await tester.tap(listLayout);
    await tester.pumpAndSettle();
    expect(tester.widget<SegmentedButton<bool>>(layouts).selected, {false});
    expect(UserManager().commentCompactLayout, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('comment_compact_layout'), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('宽屏评论设置限宽居中，键盘弹出时面板底边仍抬起', (tester) async {
    const size = Size(1000, 700);
    await pumpCommentsSheet(tester, viewSize: size);
    await tester.tap(find.byTooltip('评论区设置'));
    await tester.pumpAndSettle();

    final panel = find.byType(CommentSettingsPanel);
    final before = tester.getRect(panel);
    expect(before.width, closeTo(640, 0.01));
    expect(before.center.dx, closeTo(size.width / 2, 0.01));
    expect(before.bottom, closeTo(size.height, 0.01));

    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    final after = tester.getRect(panel);
    expect(after.width, closeTo(before.width, 0.01));
    expect(after.center.dx, closeTo(before.center.dx, 0.01));
    expect(after.top, closeTo(before.top, 0.01));
    expect(after.bottom, closeTo(size.height - 240, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('隐藏工具组不接收点击，减少动画时直接显隐', (tester) async {
    await pumpCommentsSheet(
      tester,
      viewSize: const Size(360, 800),
      reducedMotion: true,
      comments: List.generate(
        30,
        (i) => comment(
          id: i,
          userId: 'user-$i',
          userName: '读者$i',
          content: '不同评论$i',
        ),
      ),
    );
    final toolbar = find.byKey(const ValueKey('chapter_comment_action'));
    final opacity = find.ancestor(
      of: toolbar,
      matching: find.byType(AnimatedOpacity),
    );
    final pointer = find.ancestor(
      of: toolbar,
      matching: find.byType(IgnorePointer),
    );
    expect(tester.widget<AnimatedOpacity>(opacity).duration, Duration.zero);
    await tester.drag(find.byType(ListView).last, const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);
    expect(tester.widget<IgnorePointer>(pointer.first).ignoring, isTrue);
    final focus = find.ancestor(
      of: toolbar,
      matching: find.byType(ExcludeFocus),
    );
    expect(tester.widget<ExcludeFocus>(focus.first).excluding, isTrue);
    expect(toolbar.hitTestable(), findsNothing);
  });

  testWidgets('评论列表留白跟随恢复后的按钮组高度', (tester) async {
    await pumpCommentsSheet(
      tester,
      viewSize: const Size(320, 800),
      textScale: 2,
      hasNextChapter: true,
      comments: List.generate(
        20,
        (i) => comment(
          id: i,
          userId: 'reader-$i',
          userName: '读者$i',
          content: '内容$i',
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final toolbar = find.byType(ChapterCommentToolbar);
    final list = tester.widget<ListView>(find.byType(ListView).last);
    expect(
      list.padding!.resolve(TextDirection.ltr).bottom,
      greaterThan(tester.getSize(toolbar).height),
    );
  });

  testWidgets('floating buttons reappear at the bottom', (tester) async {
    await pumpCommentsSheet(
      tester,
      comments: List.generate(
        60,
        (i) => comment(
          id: i,
          userId: 'scroll-reader-$i',
          userName: '读者$i',
          content: '滚动内容$i',
        ),
      ),
    );

    final list = find.byType(ListView).last;
    final opacity = find.ancestor(
      of: find.byIcon(AppGlyph.commentOutlined),
      matching: find.byType(AnimatedOpacity),
    );

    final dragStart = tester.getTopLeft(list) + const Offset(24, 24);
    await tester.dragFrom(dragStart, const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);

    await tester.flingFrom(dragStart, const Offset(0, -10000), 10000);
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);
    expect(tester.takeException(), isNull);
  });
}
