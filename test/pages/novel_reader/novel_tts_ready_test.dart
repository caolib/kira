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
      addTearDown(ready.dispose);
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
      // 读取实际合成的边距像素，覆盖列表对子节点绘制范围的裁剪。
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
      ready.value = {('', 0, 1)};
      await tester.pump();
      expect(await readPixel(), lessThan(255));
      expect(tester.getRect(text), rect);
      ready.value = const {};
      await tester.pump();
      expect(await readPixel(), 255);
    });
  }
}
