import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/novel.dart';
import 'package:kira/models/novel_reader_settings.dart';
import 'package:kira/pages/novel_reader/novel_reader_document.dart';
import 'package:kira/pages/novel_reader/novel_reader_page_view.dart';
import 'package:kira/pages/novel_reader/novel_reader_viewport.dart';
import 'package:kira/theme/novel_reader_theme.dart';
import 'package:kira/utils/novel_tts/novel_tts_controller.dart';

import '../../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  for (final paged in [false, true]) {
    testWidgets('段首缓存标记随预取重绘且正文不移位（翻页模式 $paged）', (tester) async {
      final ready = ValueNotifier<Set<NovelTtsParagraphKey>>(const {});
      final loading = ValueNotifier<Set<NovelTtsParagraphKey>>(const {});
      final failed = ValueNotifier<Set<NovelTtsParagraphKey>>(const {});
      addTearDown(ready.dispose);
      addTearDown(loading.dispose);
      addTearDown(failed.dispose);
      final document = NovelReaderDocument([
        const NovelReaderEntry(
          entryIndex: 0,
          entry: NovelContentEntry(name: '', contentType: 1),
          paragraphs: ['current', 'next'],
        ),
      ]);
      const settings = NovelReaderSettings();
      const palette = NovelReaderPalette(Colors.white, Colors.black);
      const target = NovelReaderAnchor(entryIndex: 0);
      final boundaryKey = GlobalKey();
      final reader = paged
          ? NovelReaderPageView(
              document: document,
              settings: settings,
              palette: palette,
              target: target,
              jumpRevision: 0,
              emptyChapterText: '',
              contentPadding: EdgeInsets.zero,
              toolbarVisible: false,
              onPosition: (_) {},
              onTap: () {},
              ttsHighlight: target,
              ttsReady: ready,
              ttsLoading: loading,
              ttsFailed: failed,
            )
          : NovelReaderViewport(
              document: document,
              settings: settings,
              palette: palette,
              target: target,
              jumpRevision: 0,
              onPosition: (_) {},
              onTap: () {},
              ttsHighlight: target,
              ttsReady: ready,
              ttsLoading: loading,
              ttsFailed: failed,
            );
      await tester.pumpWidget(
        wrapWithApp(
          RepaintBoundary(
            key: boundaryKey,
            child: ColoredBox(color: palette.background, child: reader),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final text = find.text('next');
      final rect = tester.getRect(text);
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(boundaryKey),
      );
      final dot = boundary.globalToLocal(rect.centerLeft - const Offset(8, 0));
      // 读取实际合成的边距像素（R 通道），覆盖列表对子节点绘制范围的裁剪。
      Future<int?> readPixel() => tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData();
        final pixel = data!.getUint8(
          (dot.dy.floor() * image.width + dot.dx.floor()) * 4,
        );
        image.dispose();
        return pixel;
      });

      expect(await readPixel(), 255);
      ready.value = {('other-volume', 0, 1)};
      await tester.pump();
      expect(await readPixel(), 255);

      // 正在预加载时小点会随动画帧呼吸闪烁
      loading.value = {('', 0, 1)};
      await tester.pump();
      final loadingStart = await readPixel();
      await tester.pump(const Duration(milliseconds: 500));
      final loadingMid = await readPixel();
      expect(loadingStart, lessThan(255));
      expect(loadingMid, lessThan(loadingStart!));
      expect(tester.getRect(text), rect);

      // 预加载完成后停止闪烁，像素保持稳定
      loading.value = const {};
      ready.value = {('', 0, 1)};
      await tester.pump();
      final readyFirst = await readPixel();
      await tester.pump(const Duration(milliseconds: 500));
      final readyLater = await readPixel();
      expect(readyFirst, lessThan(255));
      expect(readyLater, equals(readyFirst));
      expect(tester.getRect(text), rect);

      // 失败警告状态
      ready.value = const {};
      failed.value = {('', 0, 1)};
      await tester.pump();
      expect(await readPixel(), lessThan(255));
      expect(tester.getRect(text), rect);
      failed.value = const {};
      await tester.pump();
      expect(await readPixel(), 255);
    });
  }

  testWidgets('滚动模式 scrollToAnchor 平滑滚动且不误触发 onScroll', (tester) async {
    final viewportKey = GlobalKey<NovelReaderViewportState>();
    var manualScrollCalls = 0;
    final document = NovelReaderDocument([
      NovelReaderEntry(
        entryIndex: 0,
        entry: const NovelContentEntry(name: '', contentType: 1),
        paragraphs: List.generate(40, (i) => '第$i段测试正文内容，用于验证平滑自动滚动。'),
      ),
    ]);
    await tester.pumpWidget(
      wrapWithApp(
        NovelReaderViewport(
          key: viewportKey,
          document: document,
          settings: const NovelReaderSettings(),
          palette: const NovelReaderPalette(Colors.white, Colors.black),
          target: const NovelReaderAnchor(entryIndex: 0),
          jumpRevision: 0,
          onPosition: (_) {},
          onTap: () {},
          onScroll: () => manualScrollCalls++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrolled = viewportKey.currentState!.scrollToAnchor(
      const NovelReaderAnchor(
        entryIndex: 0,
        paragraphIndex: 20,
        alignment: 0.35,
      ),
      duration: const Duration(milliseconds: 300),
    );
    expect(scrolled, isTrue);

    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(find.text('第20段测试正文内容，用于验证平滑自动滚动。'), findsOneWidget);
    expect(manualScrollCalls, 0);
  });
}
