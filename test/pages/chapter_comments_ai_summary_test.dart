import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/ai_api.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/manga/manga_api.dart';
import 'package:kira/models/chapter_comment.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/chapter_comments/comment_scroll_behavior.dart';
import 'package:kira/pages/chapter_comments_sheet.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/app_radius.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/chapter_summary_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

ChapterComment _comment(int id) => ChapterComment(
  id: id,
  createAt: '2026-05-03 12:00:00',
  userId: 'user-$id',
  userName: '用户$id',
  userAvatar: '',
  comment: '评论$id：这一话的剧情很有意思，人物之间的互动也很自然，期待接下来的发展。',
);

class _CommentsApi extends Fake implements MangaApi {
  final comments = List.generate(60, (index) => _comment(index + 1));
  final offsets = <int>[];
  bool repeatFirstPage = false;
  int? failureOffset;

  @override
  Future<({List<ChapterComment> list, int total})> getChapterComments(
    String chapterUuid, {
    int limit = 10,
    int offset = 0,
  }) async {
    offsets.add(offset);
    if (offset == failureOffset) throw StateError('test comment unavailable');
    return (
      list: comments.skip(repeatFirstPage ? 0 : offset).take(limit).toList(),
      total: comments.length,
    );
  }
}

class _Client extends Fake implements ApiClient {
  _Client(this.manga);

  @override
  final MangaApi manga;
}

// Count AI attempts without opening sockets or sending comments to a provider.
class _AiNetwork extends HttpOverrides {
  final requests = <Uri>[];

  @override
  HttpClient createHttpClient(SecurityContext? context) => _AiClient(requests);
}

class _AiClient extends Fake implements HttpClient {
  _AiClient(this.requests);

  final List<Uri> requests;

  @override
  Duration idleTimeout = Duration.zero;

  @override
  Duration? connectionTimeout;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    requests.add(url);
    throw const SocketException('test AI unavailable');
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const autoChapterUuid = 'chapter-auto-summary';
  late ApiClient originalApi;
  late HttpOverrides? originalHttpOverrides;
  late _CommentsApi commentsApi;
  late _AiNetwork aiNetwork;

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({
      'comment_compact_layout': false,
      'comment_show_avatar': false,
      'comment_show_user_name': false,
      'comment_show_time': false,
      'zhipu_api_key': '10194',
      'zhipu_base_url': 'https://summary.invalid/v1',
      'zhipu_summary_enabled': true,
      'zhipu_summary_collapsed': true,
      'zhipu_auto_summary': true,
      'zhipu_auto_summary_min': 25,
    });
    originalApi = ApiClient();
    commentsApi = _CommentsApi();
    ApiClient.setTestInstance(_Client(commentsApi));
    originalHttpOverrides = HttpOverrides.current;
    aiNetwork = _AiNetwork();
    HttpOverrides.global = aiNetwork;
    await UserManager().init();
    await AiSettings().reloadFromPrefs();
  });

  tearDown(() {
    ChapterSummaryCache.clearProgress(autoChapterUuid);
    ApiClient.setTestInstance(originalApi);
    HttpOverrides.global = originalHttpOverrides;
    teardownSecureCredentialStoreForTest();
  });

  Future<void> pumpAutoSummarySheet(
    WidgetTester tester, {
    int initialCount = 20,
    bool useCache = true,
    ThemeData? theme,
  }) async {
    await tester.pumpWidget(
      wrapWithApp(
        ChapterCommentsSheet(
          chapterUuid: autoChapterUuid,
          chapterName: '第 1 话',
          initialComments: useCache
              ? commentsApi.comments.take(initialCount).toList()
              : null,
          initialTotal: commentsApi.comments.length,
        ),
        theme: theme,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> loadNextPage(WidgetTester tester) async {
    final state = tester.state(find.byType(ChapterCommentsSheet));
    if (state is! CommentScrollBehavior<ChapterCommentsSheet>) {
      fail('ChapterCommentsSheet must expose its comment scroll behavior');
    }
    state.loadMoreComments();
    await tester.pumpAndSettle();
  }

  for (final timing in AiAutoSummaryTiming.values) {
    testWidgets('$timing: 翻页从20条达到30条时自动总结，失败后继续翻页不重复请求', (tester) async {
      await AiSettings().setAutoSummaryTiming(timing);
      await pumpAutoSummarySheet(tester);
      expect(find.text('20/60'), findsOneWidget);
      expect(aiNetwork.requests, isEmpty);

      await loadNextPage(tester);
      expect(find.text('30/60'), findsOneWidget);
      expect(commentsApi.offsets, [20]);
      expect(aiNetwork.requests, hasLength(1));
      expect(aiNetwork.requests.single.host, 'summary.invalid');
      expect(
        ChapterSummaryCache.progressOf(autoChapterUuid).error,
        contains('test AI unavailable'),
      );

      await loadNextPage(tester);
      expect(find.text('40/60'), findsOneWidget);
      expect(commentsApi.offsets, [20, 30]);
      expect(aiNetwork.requests, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }

  for (final pages in [1, 2, 3, 4, 5]) {
    testWidgets('首屏加载设定的$pages页后停止，滚动仍可继续翻页', (tester) async {
      await AiSettings().setAutoSummary(false);
      await UserManager().setCommentInitialPages(pages);
      await pumpAutoSummarySheet(tester, useCache: false);
      expect(commentsApi.offsets, [0]);
      for (var page = 1; page < pages; page++) {
        await tester.pump(const Duration(milliseconds: 1500));
        await tester.pumpAndSettle();
      }
      expect(commentsApi.offsets, List.generate(pages, (i) => i * 10));
      expect(find.text('${pages * 10}/60'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(commentsApi.offsets, hasLength(pages));

      final state = tester.state(find.byType(ChapterCommentsSheet));
      if (state is! CommentScrollBehavior<ChapterCommentsSheet>) {
        fail('ChapterCommentsSheet must expose its scroll behavior');
      }
      state.scrollController.jumpTo(
        state.scrollController.position.maxScrollExtent,
      );
      await tester.pumpAndSettle();
      // 即使列表不足一屏，拖拽也应触发继续加载。
      await tester.drag(find.byType(ListView).last, const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(commentsApi.offsets.length, greaterThan(pages));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('连续补页至少等待1秒，且最迟1.5秒发起下一页', (tester) async {
    await AiSettings().setAutoSummary(false);
    await UserManager().setCommentInitialPages(2);
    await pumpAutoSummarySheet(tester, initialCount: 10);
    await tester.pump(const Duration(milliseconds: 500));
    expect(commentsApi.offsets, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(commentsApi.offsets, [10]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('已有缓存超过设定页数时保留全部缓存，不主动重新加载', (tester) async {
    await AiSettings().setAutoSummary(false);
    await UserManager().setCommentInitialPages(1);
    await pumpAutoSummarySheet(tester, initialCount: 40);
    await tester.pump(const Duration(seconds: 5));
    expect(commentsApi.offsets, isEmpty);
    expect(find.text('40/60'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('当前评论区不受加载页数设置变化影响', (tester) async {
    await AiSettings().setAutoSummary(false);
    await UserManager().setCommentInitialPages(2);
    await pumpAutoSummarySheet(tester, initialCount: 10);
    await UserManager().setCommentInitialPages(5);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    expect(commentsApi.offsets, [10]);
    expect(find.text('20/60'), findsOneWidget);
  });

  testWidgets('补页返回重复数据时停止，不继续请求剩余页数', (tester) async {
    await AiSettings().setAutoSummary(false);
    await UserManager().setCommentInitialPages(5);
    commentsApi.repeatFirstPage = true;
    await pumpAutoSummarySheet(tester, initialCount: 10);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    expect(commentsApi.offsets, [10]);
    expect(find.text('10/60'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('补页失败显示真实原因，停止自动请求并允许手动重试', (tester) async {
    await AiSettings().setAutoSummary(false);
    await UserManager().setCommentInitialPages(5);
    commentsApi.failureOffset = 10;
    await pumpAutoSummarySheet(tester, initialCount: 10);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(ChapterCommentsSheet));
    if (state is! CommentScrollBehavior<ChapterCommentsSheet>) {
      fail('ChapterCommentsSheet must expose its scroll behavior');
    }
    state.scrollController.jumpTo(
      state.scrollController.position.maxScrollExtent,
    );
    await tester.pumpAndSettle();
    final detail = find.textContaining('test comment unavailable');
    await tester.ensureVisible(detail);
    expect(detail, findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(commentsApi.offsets, [10]);
    commentsApi.failureOffset = null;
    await loadNextPage(tester);
    expect(commentsApi.offsets, [10, 10]);
    expect(find.text('20/60'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('关闭评论区后不再发送下一页请求', (tester) async {
    await UserManager().setCommentInitialPages(5);
    await pumpAutoSummarySheet(tester, initialCount: 10);
    await tester.pumpWidget(wrapWithApp(const SizedBox.shrink()));
    await tester.pump(const Duration(seconds: 5));
    expect(commentsApi.offsets, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('首屏补页达到阈值时自动总结', (tester) async {
    await AiSettings().setAutoSummaryMin(15);
    await pumpAutoSummarySheet(tester, initialCount: 10);
    expect(aiNetwork.requests, isEmpty);

    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    expect(find.text('20/60'), findsOneWidget);
    expect(commentsApi.offsets, [10]);
    expect(aiNetwork.requests, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('设为5页时补页达标只总结一次，并保留手动翻页', (tester) async {
    await UserManager().setCommentInitialPages(5);
    await pumpAutoSummarySheet(tester);
    expect(find.text('20/60'), findsOneWidget);
    expect(aiNetwork.requests, isEmpty);

    for (var page = 0; page < 3; page++) {
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
    }
    expect(find.text('50/60'), findsOneWidget);
    expect(commentsApi.offsets, [20, 30, 40]);
    expect(aiNetwork.requests, hasLength(1));

    await tester.pump(const Duration(seconds: 5));
    expect(commentsApi.offsets, [20, 30, 40]);
    await loadNextPage(tester);
    expect(find.text('60 条'), findsOneWidget);
    expect(commentsApi.offsets, [20, 30, 40, 50]);
    expect(aiNetwork.requests, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('已有持久化总结时，打开和翻页均不重复请求', (tester) async {
    await AiSettings().setAutoSummaryMin(20);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('zhipu_chapter_summary_$autoChapterUuid', '已缓存的总结');
    await pumpAutoSummarySheet(tester);
    await loadNextPage(tester);

    expect(find.text('30/60'), findsOneWidget);
    expect(aiNetwork.requests, isEmpty);
    expect(await ChapterSummaryCache.get(autoChapterUuid), '已缓存的总结');
    expect(tester.takeException(), isNull);
  });

  testWidgets('共享总结正在生成或已停止时，翻页不重复请求', (tester) async {
    await AiSettings().setAutoSummaryMin(20);
    ChapterSummaryCache.startProgress(autoChapterUuid);
    await pumpAutoSummarySheet(tester);
    await loadNextPage(tester);
    expect(aiNetwork.requests, isEmpty);

    ChapterSummaryCache.clearProgress(autoChapterUuid);
    await tester.pumpAndSettle();
    await loadNextPage(tester);
    expect(find.text('40/60'), findsOneWidget);
    expect(aiNetwork.requests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('已有总结被清空后不随翻页重试，仍允许手动总结', (tester) async {
    await AiSettings().setAutoSummaryMin(20);
    await ChapterSummaryCache.set(autoChapterUuid, '已有总结');
    await pumpAutoSummarySheet(tester);

    await ChapterSummaryCache.remove(autoChapterUuid);
    await tester.pumpAndSettle();
    await loadNextPage(tester);
    expect(aiNetwork.requests, isEmpty);

    await tester.tap(find.byIcon(AppGlyph.smartToyOutlined));
    await tester.pumpAndSettle();
    expect(aiNetwork.requests, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('上次打开总结失败后，重新打开允许再次自动尝试', (tester) async {
    await AiSettings().setAutoSummaryMin(20);
    await pumpAutoSummarySheet(tester);
    expect(aiNetwork.requests, hasLength(1));
    expect(ChapterSummaryCache.progressOf(autoChapterUuid).error, isNotNull);

    await tester.pumpWidget(wrapWithApp(const SizedBox.shrink()));
    await tester.pumpAndSettle();
    await pumpAutoSummarySheet(tester);
    expect(aiNetwork.requests, hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('未开启自动总结时，翻页达标不发起请求', (tester) async {
    await AiSettings().setAutoSummary(false);
    await pumpAutoSummarySheet(tester);
    await loadNextPage(tester);

    expect(find.text('30/60'), findsOneWidget);
    expect(aiNetwork.requests, isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final ink in [false, true]) {
    testWidgets('总结外框、思考框和生成占位的圆角跟随界面风格（${ink ? '漫绘' : '默认'}）', (tester) async {
      ChapterSummaryCache.startProgress(autoChapterUuid);
      final base = ThemeData.light();
      await pumpAutoSummarySheet(
        tester,
        theme: ink ? InkTheme.apply(base) : base,
      );
      await tester.tap(find.byTooltip('展开'));
      await tester.pumpAndSettle();
      final radius = ink ? BorderRadius.zero : AppRadius.mdR;
      for (final text in ['思考过程', '正在生成中…']) {
        final frames = tester
            .widgetList<Container>(
              find.ancestor(
                of: find.text(text),
                matching: find.byType(Container),
              ),
            )
            .map((c) => c.decoration)
            .whereType<BoxDecoration>()
            .where((d) => d.border != null);
        expect(frames.map((d) => d.borderRadius), [radius, radius]);
      }
      expect(aiNetwork.requests, isEmpty);
    });
  }

  testWidgets('总结思考占位不可点，展开后跟随流式滚动，完成前后沿用相同 Markdown 样式', (tester) async {
    ChapterSummaryCache.startProgress(autoChapterUuid);
    await pumpAutoSummarySheet(tester);
    await tester.tap(find.byTooltip('展开'));
    await tester.pumpAndSettle();
    final title = find.text('思考过程');
    expect(title, findsOneWidget);
    expect(
      find.ancestor(of: title, matching: find.byType(InkWell)),
      findsNothing,
    );

    final reasoning = List.filled(24, '逐条整理评论').join('\n');
    ChapterSummaryCache.updateProgress(
      autoChapterUuid,
      '',
      reasoningContent: ' $reasoning ',
    );
    await tester.pumpAndSettle();
    expect(find.text(reasoning), findsNothing);
    await tester.tap(title);
    await tester.pumpAndSettle();
    final scroll = find.ancestor(
      of: find.text(reasoning),
      matching: find.byType(SingleChildScrollView),
    );
    expect(tester.getSize(scroll).height, 200);
    final controller = tester.widget<SingleChildScrollView>(scroll).controller!;

    const summary = '# 观点\n\n**一致好评**';
    const raw = '$summary\n```json\n[42]\n```';
    ChapterSummaryCache.updateProgress(autoChapterUuid, raw);
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));
    expect(controller.offset, controller.position.maxScrollExtent);
    final markdown = find.byType(MarkdownBody);
    final streaming = tester.widget<MarkdownBody>(markdown);
    expect(streaming.data, summary);
    expect(streaming.styleSheet?.p?.height, 1.5);
    expect(find.byTooltip('停止'), findsOneWidget);

    await ChapterSummaryCache.set(autoChapterUuid, raw);
    await tester.pumpAndSettle();
    final complete = tester.widget<MarkdownBody>(markdown);
    expect(complete.data, summary);
    expect(complete.styleSheet?.p, streaming.styleSheet?.p);
    expect(complete.styleSheet?.h1, streaming.styleSheet?.h1);
    expect(complete.styleSheet?.strong, streaming.styleSheet?.strong);
    expect(find.byTooltip('清除总结'), findsOneWidget);
    expect(find.text(reasoning), findsOneWidget);
    await tester.tap(title);
    await tester.pumpAndSettle();
    expect(find.text(reasoning), findsNothing);
    expect(aiNetwork.requests, isEmpty);
  });

  testWidgets(
    'AI summary stays collapsed while generating until user expands',
    (tester) async {
      const chapterUuid = 'chapter-ai-generating';
      SharedPreferences.setMockInitialValues({
        'zhipu_api_key': '10194',
        'zhipu_summary_enabled': true,
        'zhipu_summary_collapsed': true,
      });
      addTearDown(() => ChapterSummaryCache.clearProgress(chapterUuid));
      ChapterSummaryCache.startProgress(chapterUuid);
      await UserManager().init();
      await AiSettings().reloadFromPrefs();

      await tester.pumpWidget(
        wrapWithApp(
          ChapterCommentsSheet(
            chapterUuid: chapterUuid,
            chapterName: '第 1 话',
            initialComments: [_comment(1)],
            initialTotal: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byWidgetPredicate(
          (w) => w is Text && w.data?.contains('总结') == true,
        ),
        findsOneWidget,
      );
      expect(find.text('正在生成中…'), findsNothing);

      await tester.tap(find.byTooltip('展开'));
      await tester.pumpAndSettle();

      expect(find.text('正在生成中…'), findsOneWidget);
    },
  );
}
