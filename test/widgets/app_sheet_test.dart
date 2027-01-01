import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/app_sheet.dart';
import 'package:kira/widgets/ink_heading.dart';
import 'package:kira/widgets/ink_illustration.dart';

import '../test_helpers.dart';

Future<void> _openSheet(
  WidgetTester tester, {
  required Widget child,
  String? title,
  bool showCloseButton = true,
  double? heightFactor,
  double? maxHeightFactor,
  bool avoidKeyboard = false,
  EdgeInsets padding = EdgeInsets.zero,
  bool reducedMotion = false,
  ThemeData? theme,
  double textScale = 1,
  String? illustrationSlot,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(400, 800);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    wrapWithApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showAppSheet<void>(
            context,
            title: title,
            illustrationSlot: illustrationSlot,
            showCloseButton: showCloseButton,
            heightFactor: heightFactor,
            maxHeightFactor: maxHeightFactor,
            avoidKeyboard: avoidKeyboard,
            child: child,
          ),
          child: const Text('打开'),
        ),
      ),
      theme: theme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          padding: padding,
          disableAnimations: reducedMotion,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
    ),
  );
  await tester.tap(find.text('打开'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('漫绘弹层仅在把手和标题框之间加 8dp，正文紧随标题栏', (tester) async {
    const body = ValueKey('sheet-body');
    final theme = InkTheme.apply(ThemeData.light());
    for (final showHandle in [false, true]) {
      await tester.pumpWidget(
        wrapWithApp(
          SizedBox(
            width: 375,
            child: AppSheet(
              title: '阅读设置',
              showHandle: showHandle,
              heightFactor: 0.7,
              child: const SizedBox.expand(key: body),
            ),
          ),
          theme: theme,
        ),
      );
      final header = tester.getRect(find.byType(AppSheetHeader));
      final stamp = tester.getRect(find.byType(InkStamp));
      expect(header.height, showHandle ? 60 : 52);
      expect(tester.getTopLeft(find.byKey(body)).dy, header.bottom);
      if (showHandle) {
        final handle = tester.getRect(find.byType(AppSheetHandle));
        expect(stamp.top - handle.bottom, greaterThanOrEqualTo(8));
      } else {
        expect(find.byType(AppSheetHandle), findsNothing);
        expect(stamp.center.dy, header.center.dy);
      }
    }
  });

  testWidgets('墨线排序章标随拖拽保持固定，窄屏大字不遮正文及关闭按钮', (tester) async {
    await _openSheet(
      tester,
      theme: InkTheme.apply(ThemeData.dark()),
      title: '排序方式',
      illustrationSlot: 'bookshelf.comic.sort',
      textScale: 2,
      child: const SingleChildScrollView(
        child: SizedBox(
          height: 1800,
          width: double.infinity,
          child: Text('正文'),
        ),
      ),
    );
    final heading = find.byType(InkHeading);
    final handle = find.byType(AppSheetHandle);
    final sheet = find.byType(AppSheet);
    final close = find.byKey(const ValueKey('app-sheet-close'));
    expect(
      tester.widget<InkIllustration>(find.byType(InkIllustration)).slot,
      'bookshelf.comic.sort',
    );
    tester.view.physicalSize = const Size(300, 800);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.text('排序方式')).right,
      lessThanOrEqualTo(tester.getRect(close).left),
    );
    expect(
      tester.getRect(heading).bottom,
      lessThanOrEqualTo(tester.getRect(find.text('正文')).top),
    );
    expect(tester.getSize(sheet).height, closeTo(560, 0.01));
    await tester.dragFrom(tester.getCenter(handle), const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(720, 0.01));
    final titleTop = tester.getTopLeft(heading);
    await tester.dragFrom(tester.getCenter(sheet), const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(heading), titleTop);
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('墨线通用弹层保留头部前后操作区，未指定点位时不插图', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        const SizedBox(
          width: 300,
          child: AppSheetHeader(
            title: '长标题长标题长标题',
            leading: Icon(AppGlyph.back),
            trailingActions: [Icon(AppGlyph.gear), Icon(Icons.share)],
          ),
        ),
        theme: InkTheme.apply(ThemeData.light()),
      ),
    );
    expect(find.byType(InkIllustration), findsNothing);
    final title = tester.getRect(find.text('长标题长标题长标题'));
    expect(
      title.left,
      greaterThanOrEqualTo(tester.getRect(find.byIcon(AppGlyph.back)).right),
    );
    expect(
      title.right,
      lessThanOrEqualTo(tester.getRect(find.byIcon(AppGlyph.gear)).left),
    );
    expect(find.byIcon(AppGlyph.close), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('弹层打开后随窗口调整宽度，宽屏限宽并居中', (tester) async {
    await _openSheet(
      tester,
      child: const SizedBox(width: double.infinity, height: 80),
    );
    final sheet = find.byType(AppSheet);
    expect(tester.getRect(sheet).width, closeTo(400, 0.01));

    tester.view.physicalSize = const Size(1000, 800);
    await tester.pumpAndSettle();
    final wideRect = tester.getRect(sheet);
    expect(wideRect.width, closeTo(640, 0.01));
    expect(wideRect.center.dx, closeTo(500, 0.01));
    expect(wideRect.bottom, closeTo(800, 0.01));

    tester.view.physicalSize = const Size(375, 800);
    await tester.pumpAndSettle();
    expect(tester.getRect(sheet).width, closeTo(375, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('最大高度包含把手和底部安全区，长内容可以滚动', (tester) async {
    await _openSheet(
      tester,
      maxHeightFactor: 0.7,
      padding: const EdgeInsets.only(top: 24, bottom: 32),
      child: SingleChildScrollView(
        child: Column(
          children: [
            for (var index = 0; index < 30; index++)
              SizedBox(height: 64, child: Text('设置 $index')),
          ],
        ),
      ),
    );
    final rect = tester.getRect(find.byType(AppSheet));
    expect(rect.height, closeTo(560, 0.01));
    expect(rect.bottom, closeTo(800, 0.01));
    await tester.ensureVisible(find.text('设置 29'));
    await tester.pumpAndSettle();
    expect(find.text('设置 29').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('最大高度不是固定高度，短内容依然按内容收缩', (tester) async {
    await _openSheet(
      tester,
      maxHeightFactor: 0.7,
      padding: const EdgeInsets.only(bottom: 32),
      child: const SizedBox(height: 80, width: 400),
    );
    final rect = tester.getRect(find.byType(AppSheet));
    // 把手 16 + 顶栏 44 + 内容 80 + 安全区 32
    expect(rect.height, closeTo(80 + 16 + 44 + 32, 0.01));
    expect(rect.bottom, closeTo(800, 0.01));
  });

  testWidgets('顶栏居中展示标题与右上角关闭按钮，滚动内容时保持固定可见', (tester) async {
    await _openSheet(
      tester,
      title: '面板标题',
      child: SingleChildScrollView(
        child: Column(
          children: [
            for (var index = 0; index < 30; index++)
              SizedBox(height: 64, child: Text('项 $index')),
          ],
        ),
      ),
    );
    final sheetRect = tester.getRect(find.byType(AppSheet));
    final titleFinder = find.text('面板标题');
    final closeFinder = find.byKey(const ValueKey('app-sheet-close'));
    expect(titleFinder, findsOneWidget);
    expect(closeFinder, findsOneWidget);
    expect(tester.getSize(find.byType(AppSheetHeader)).height, 44);
    final titleBefore = tester.getRect(titleFinder);
    final closeBefore = tester.getRect(closeFinder);
    expect(titleBefore.center.dx, closeTo(sheetRect.center.dx, 1));
    expect(closeBefore.right, greaterThan(sheetRect.right - 60));

    // 展开并向下滚动内容后，标题与关闭按钮仍在面板顶部固定可见
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    final sheetAfter = tester.getRect(find.byType(AppSheet));
    final titleAfter = tester.getRect(titleFinder);
    expect(titleFinder.hitTestable(), findsOneWidget);
    expect(closeFinder.hitTestable(), findsOneWidget);
    expect(
      titleAfter.top - sheetAfter.top,
      closeTo(titleBefore.top - sheetRect.top, 0.5),
    );

    // 点击右上角关闭按钮关闭面板
    await tester.tap(closeFinder);
    await tester.pumpAndSettle();
    expect(find.byType(AppSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('默认动态高度：不拦截内部滚动，过阈值平滑展开到 90%，内部下拉不会使面板变低', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    await _openSheet(
      tester,
      child: SingleChildScrollView(
        controller: scrollController,
        child: Column(
          children: [
            for (var index = 0; index < 30; index++)
              SizedBox(height: 64, child: Text('项 $index')),
          ],
        ),
      ),
    );
    final sheet = find.byType(AppSheet);
    // 800 * 0.7 = 560
    expect(tester.getSize(sheet).height, closeTo(560, 0.01));
    expect(scrollController.offset, closeTo(0, 0.01));

    // 未滚满 70%→90% 差值（160px）前：列表自由滚动，面板保持 70%
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    expect(scrollController.offset, greaterThan(80));
    expect(scrollController.offset, lessThan(159));
    expect(tester.getSize(sheet).height, closeTo(560, 0.01));

    // 继续上滑使累计滚动达到 160px（20% 屏高）：面板以揭幕式平滑展开到 90%（720），
    // 并补偿 scrollOffset 使屏幕内正在看的内容保持原位不跳动
    final item5Before = tester.getTopLeft(find.text('项 5')).dy;
    final offsetBefore = scrollController.offset;
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(720, 0.01));
    // 面板长高 160px 且列表补偿 -160px，项 5 最终位置 = 拖拽位移（约 100px），不会被额外顶高 160px
    final item5After = tester.getTopLeft(find.text('项 5')).dy;
    final actualDragDelta = (scrollController.offset + 160) - offsetBefore;
    expect(item5Before - item5After, closeTo(actualDragDelta, 1.5));

    // 滚回顶部并继续在内容区下拉：面板只变高不变低，保持 90%
    scrollController.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(find.byType(AppSheet), findsOneWidget);
    expect(tester.getSize(sheet).height, closeTo(720, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('默认动态高度：内容 80% 时滚轮过阈值贴合到 80%，内部滚轮与下拉不会变低', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    // 把手 16px + 顶栏 44px + 内容 580px = 640px（正好 80% 屏高）
    await _openSheet(
      tester,
      child: SingleChildScrollView(
        controller: scrollController,
        child: const SizedBox(width: 400, height: 580),
      ),
    );
    final sheet = find.byType(AppSheet);
    expect(tester.getSize(sheet).height, closeTo(560, 0.01));

    // 滚轮向下 40px（未滚满 80px）：面板保持 70%
    final center = tester.getCenter(sheet);
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    tester.binding.handlePointerEvent(pointer.hover(center));
    tester.binding.handlePointerEvent(pointer.scroll(const Offset(0, 40)));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(560, 0.01));

    // 再向下滚轮 50px（滚满 80px）：平滑展开并贴合内容 80%（640px），无多余空白
    tester.binding.handlePointerEvent(pointer.scroll(const Offset(0, 50)));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(640, 0.01));

    // 滚轮向上或在内容区下拉：面板保持 80% 不变低
    tester.binding.handlePointerEvent(pointer.scroll(const Offset(0, -60)));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(640, 0.01));

    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 80));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(640, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('快速上滑保持内部列表完整原生惯性，同时面板平滑展开到 90%', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    await _openSheet(
      tester,
      child: SingleChildScrollView(
        controller: scrollController,
        child: Column(
          children: [
            for (var index = 0; index < 30; index++)
              SizedBox(height: 64, child: Text('项 $index')),
          ],
        ),
      ),
    );
    final sheet = find.byType(AppSheet);
    expect(tester.getSize(sheet).height, closeTo(560, 0.01));

    await tester.fling(
      find.byType(SingleChildScrollView),
      const Offset(0, -80),
      1500,
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(720, 0.01));
    // 展开时补偿了 160px，剩余惯性仍完整接续滚动
    expect(scrollController.offset, greaterThan(50));
    expect(tester.takeException(), isNull);
  });

  testWidgets('揭幕展开动画全程不带动屏幕内正在看的内容移动', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    await _openSheet(
      tester,
      child: SingleChildScrollView(
        controller: scrollController,
        child: Column(
          children: [
            for (var index = 0; index < 30; index++)
              SizedBox(height: 64, child: Text('项 $index')),
          ],
        ),
      ),
    );
    final sheet = find.byType(AppSheet);
    final center = tester.getCenter(sheet);
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    tester.binding.handlePointerEvent(pointer.hover(center));

    // 先滚轮向下 150px（刚好未触发 160px 阈值）
    tester.binding.handlePointerEvent(pointer.scroll(const Offset(0, 150)));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(560, 0.01));
    final item5Before = tester.getTopLeft(find.text('项 5')).dy;

    // 再滚 10px 刚好越过 160px 阈值触发揭幕展开
    tester.binding.handlePointerEvent(pointer.scroll(const Offset(0, 10)));
    await tester.pump();
    final item5Mid1 = tester.getTopLeft(find.text('项 5')).dy;
    await tester.pump(const Duration(milliseconds: 100));
    final item5Mid2 = tester.getTopLeft(find.text('项 5')).dy;
    await tester.pumpAndSettle();
    final item5After = tester.getTopLeft(find.text('项 5')).dy;

    // 项 5 只移动了用户滚轮滚动的那 10px，面板展开动画全程 0px 额外位移
    expect(item5Before - item5Mid1, closeTo(10, 1.0));
    expect(item5Mid2, closeTo(item5Mid1, 0.5));
    expect(item5After, closeTo(item5Mid1, 0.5));
    expect(tester.getSize(sheet).height, closeTo(720, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('拖拽顶部把手在 70% 与 90% 之间切换，回到 70% 后继续下拉关闭', (tester) async {
    await _openSheet(
      tester,
      child: SingleChildScrollView(
        child: Column(
          children: [
            for (var index = 0; index < 30; index++)
              SizedBox(height: 64, child: Text('项 $index')),
          ],
        ),
      ),
    );
    final sheet = find.byType(AppSheet);
    final handle = find.byType(AppSheetHandle);
    expect(tester.getSize(sheet).height, closeTo(560, 0.01));

    await tester.dragFrom(tester.getCenter(handle), const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(720, 0.01));

    await tester.dragFrom(tester.getCenter(handle), const Offset(0, 80));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(560, 0.01));

    await tester.flingFrom(
      tester.getCenter(handle),
      const Offset(0, 320),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('标题栏拒绝横向起手的拖动，下一次纵拖仍可展开并点击关闭', (tester) async {
    await _openSheet(
      tester,
      title: '面板标题',
      child: const SingleChildScrollView(
        child: SizedBox(width: double.infinity, height: 1800),
      ),
    );
    final sheet = find.byType(AppSheet);
    final title = find.text('面板标题');
    final gesture = await tester.startGesture(tester.getCenter(title));
    await gesture.moveBy(const Offset(60, -30));
    await gesture.moveBy(const Offset(0, -80));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(560, 0.01));

    await tester.drag(title, const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(720, 0.01));
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
  });

  testWidgets('避让键盘时标题栏不偏移，减少动画下拖动标题栏立即展开和收起', (tester) async {
    await _openSheet(
      tester,
      title: '面板标题',
      avoidKeyboard: true,
      reducedMotion: true,
      child: const SingleChildScrollView(
        child: SizedBox(width: double.infinity, height: 1800),
      ),
    );
    final header = find.byType(AppSheetHeader);
    final body = find.byType(SingleChildScrollView);
    final initial = tester.getRect(header);
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    await tester.pumpAndSettle();
    expect(tester.getRect(header), initial);
    expect(tester.getRect(body).bottom, closeTo(560, 0.01));

    await tester.drag(header, const Offset(0, -80));
    await tester.pump();
    expect(tester.getRect(header).top, closeTo(initial.top - 160, 0.01));
    expect(tester.getRect(body).bottom, closeTo(560, 0.01));

    await tester.drag(header, const Offset(0, 80));
    await tester.pump();
    expect(tester.getRect(header), initial);
    expect(tester.getRect(body).bottom, closeTo(560, 0.01));
  });

  testWidgets('既有固定高度参数仍然扩展到指定比例', (tester) async {
    await _openSheet(
      tester,
      heightFactor: 0.85,
      child: const SizedBox(height: 80, width: 400),
    );
    final sheet = find.descendant(
      of: find.byType(AppSheet),
      matching: find.byWidgetPredicate(
        (widget) => widget is Material && widget.clipBehavior == Clip.antiAlias,
      ),
    );
    expect(tester.getSize(sheet).height, closeTo(680, 0.01));
  });

  testWidgets('reduced motion opens and closes a sheet without a transition', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrapWithApp(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: Builder(
              builder: (context) => TextButton(
                onPressed: () => showAppSheet<void>(
                  context,
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('关闭'),
                  ),
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pump();
    await tester.pump();
    final route = ModalRoute.of(tester.element(find.text('关闭')))!;
    expect(route.animation!.value, 1);
    expect(route.animation!.isAnimating, isFalse);
    await tester.tap(find.text('关闭'));
    await tester.pump();
    await tester.pump();
    expect(find.text('关闭'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
