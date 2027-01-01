import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/comic.dart' hide Theme;
import 'package:kira/pages/copy_topic_detail_page.dart';
import 'package:kira/pages/copy_topic_list_page.dart';
import 'package:kira/providers/repository_providers.dart';
import 'package:kira/repositories/copy_topic_repository.dart';
import 'package:kira/widgets/back_to_top_button.dart';
import 'package:kira/widgets/load_more_footer.dart';

import '../test_helpers.dart';

const _topic = MangaTopic(
  title: '精选专题',
  cover: '',
  period: '',
  pathWord: 'selection',
  brief: '专题介绍',
  type: 1,
);

class _Repository extends Fake implements CopyTopicRepository {
  final calls = <String>[];
  final pages = <Completer<(int, int)>>[];

  Future<(int, int)> _request(String source, int offset, bool refresh) {
    calls.add('$source:$offset:$refresh');
    final page = Completer<(int, int)>();
    pages.add(page);
    return page.future;
  }

  @override
  Future<CopyTopicPageData> loadTopics({
    int limit = 18,
    int offset = 0,
    bool forceRefresh = false,
  }) async {
    final (count, total) = await _request('topics', offset, forceRefresh);
    return CopyTopicPageData(list: List.filled(count, _topic), total: total);
  }

  @override
  Future<MangaTopic> loadTopic(
    String pathWord, {
    bool forceRefresh = false,
  }) async {
    calls.add('info:$pathWord:$forceRefresh');
    return _topic;
  }

  @override
  Future<CopyTopicComicPageData> loadTopicComics(
    String pathWord, {
    int limit = 20,
    int offset = 0,
    bool forceRefresh = false,
  }) async {
    final (count, total) = await _request(pathWord, offset, forceRefresh);
    final comic = Comic(name: '专题作品', pathWord: 'comic', cover: '');
    return CopyTopicComicPageData(
      list: List.filled(count, comic),
      total: total,
    );
  }
}

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  for (final detail in [false, true]) {
    final source = detail ? 'selection' : 'topics';
    final title = detail ? '专题作品' : '精选专题';
    final page = detail
        ? const CopyTopicDetailPage(pathWord: 'selection')
        : const CopyTopicListPage();
    Future<_Repository> open(WidgetTester tester) async {
      final repo = _Repository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [copyTopicRepositoryProvider.overrideWithValue(repo)],
          child: wrapWithApp(page, wrapInScaffold: false),
        ),
      );
      await tester.pump();
      expect(repo.calls, [
        if (detail) 'info:selection:false',
        '$source:0:false',
      ]);
      return repo;
    }

    testWidgets('$source 专题骨架保留封面比例和各自的标题、期数尺寸', (tester) async {
      final repo = await open(tester);
      final card = find.byType(Card).first;
      final cover = tester.getRect(
        find.descendant(of: card, matching: find.byType(AspectRatio)),
      );
      final lines = find.descendant(
        of: card,
        matching: find.byType(FractionallySizedBox),
      );
      final heading = tester.getRect(lines.first);
      final period = tester.getRect(lines.last);
      final width = cover.width - 24;
      expect(cover.height, closeTo(cover.width / 3.72, 0.01));
      expect(heading.width, closeTo(width * 0.72, 0.01));
      expect(heading.height, detail ? 18 : 16);
      expect(period.top - heading.bottom, closeTo(detail ? 8 : 4, 0.01));
      expect(period.width, closeTo(width * (detail ? 0.32 : 0.28), 0.01));
      expect(period.height, detail ? 14 : 13);
      repo.pages.single.complete((1, 1));
      await tester.pumpAndSettle();
      expect(find.text('专题介绍'), detail ? findsOneWidget : findsNothing);
    });

    testWidgets('$source 首屏失败重试，刷新清空并强制重新请求', (tester) async {
      final repo = await open(tester);
      repo.pages.single.completeError(StateError('首屏出错'));
      await tester.pumpAndSettle();
      expect(find.textContaining('首屏出错'), findsOneWidget);
      // 详情首屏失败不展示介绍和页脚，列表失败仍有 16dp 底垫。
      final scroll = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      expect(scroll.controller!.position.maxScrollExtent, detail ? 0 : 16);
      expect(find.text('专题介绍'), findsNothing);
      await tester.tap(find.text('重试'));
      await tester.pump();
      expect(repo.calls.last, '$source:0:false');
      repo.pages.last.complete((1, 1));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expect(find.byType(LoadMoreFooter), findsNothing);

      final refresh = tester.widget<RefreshIndicator>(
        find.byType(RefreshIndicator),
      );
      final pending = refresh.onRefresh();
      await tester.pump();
      expect(find.text(title), findsNothing);
      expect(find.text('专题介绍'), findsNothing);
      expect(repo.calls, [
        for (final force in [false, false, true]) ...[
          if (detail) 'info:selection:$force',
          '$source:0:$force',
        ],
      ]);
      repo.pages.last.complete((0, 8));
      await pending;
      await tester.pumpAndSettle();
      expect(find.text('暂无内容'), findsOneWidget);
      expect(find.text('专题介绍'), detail ? findsOneWidget : findsNothing);
      expect(find.byType(LoadMoreFooter), findsNothing);
    });

    testWidgets('$source 追加防重入，失败保留原项，重试按记录数偏移，空页停止', (tester) async {
      // 保持页脚可见，单独验证手动追加，不触发近底滚动加载。
      await tester.binding.setSurfaceSize(const Size(800, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = await open(tester);
      repo.pages.single.complete((1, 5));
      await tester.pumpAndSettle();
      final more = tester.widget<LoadMoreFooter>(find.byType(LoadMoreFooter));
      expect(more.label, '加载更多（1/5）');
      more.onPressed();
      more.onPressed();
      await tester.pump();
      expect(repo.pages, hasLength(2));
      repo.pages.last.completeError(StateError('下一页出错'));
      await tester.pumpAndSettle();
      expect(find.textContaining('下一页出错'), findsOneWidget);
      expect(find.text(title), findsOneWidget);
      await tester.tap(find.text(more.label));
      repo.pages.last.complete((1, 4));
      await tester.pumpAndSettle();
      expect(find.textContaining('下一页出错'), findsNothing);
      expect(find.text(title), findsNWidgets(2));
      await tester.tap(find.text('加载更多（2/4）'));
      repo.pages.last.complete((0, 4));
      await tester.pumpAndSettle();
      expect(find.byType(LoadMoreFooter), findsNothing);
      expect(repo.calls, [
        if (detail) 'info:selection:false',
        for (final offset in [0, 1, 1, 2]) '$source:$offset:false',
      ]);
    });

    testWidgets('$source 滚动超过 400 才显示回顶，距底不足 300 时追加', (tester) async {
      final repo = await open(tester);
      repo.pages.single.complete((24, 25));
      await tester.pumpAndSettle();
      final scroll = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      scroll.jumpTo(400);
      await tester.pump();
      expect(find.byType(BackToTopButton), findsNothing);
      scroll.jumpTo(401);
      await tester.pumpAndSettle();
      expect(find.byType(BackToTopButton), findsOneWidget);
      expect(repo.pages, hasLength(1));
      scroll.jumpTo(scroll.position.maxScrollExtent - 299);
      await tester.pump();
      expect(repo.calls.last, '$source:24:false');
      repo.pages.last.complete((1, 25));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackToTopButton));
      await tester.pumpAndSettle();
      expect(scroll.offset, 0);
      expect(repo.pages, hasLength(2));
    });
  }
}
