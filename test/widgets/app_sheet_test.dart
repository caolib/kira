import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/widgets/app_sheet.dart';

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
            showCloseButton: showCloseButton,
            heightFactor: heightFactor,
            maxHeightFactor: maxHeightFactor,
            avoidKeyboard: avoidKeyboard,
            child: child,
          ),
          child: const Text('打开'),
        ),
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(padding: padding, disableAnimations: reducedMotion),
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

  testWidgets('默认动态高度：70%–90% 之间连续停留不跳动，拉高期不带动列表，到顶下拉可停在中间', (tester) async {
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

    // 上滑 80px（含 touch slop）：面板停在中间高度，不吸附到 90% 也不回弹，列表不动
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -80));
    await tester.pumpAndSettle();
    final midHeight = tester.getSize(sheet).height;
    expect(midHeight, greaterThan(590));
    expect(midHeight, lessThan(700));
    expect(scrollController.offset, closeTo(0, 0.5));

    // 继续上滑 240px：先到达 90%（720），剩余距离滚动内部列表
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -240),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(720, 0.01));
    expect(scrollController.offset, greaterThan(60));

    // 向下滑一点但未到顶：只回滚列表，面板高度不动
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 40));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(720, 0.01));

    // 回到顶部后，在顶部下拉 70px：停在 70%–90% 中间位置，不跳回 70% 或 90%
    scrollController.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 70));
    await tester.pumpAndSettle();
    final midCollapse = tester.getSize(sheet).height;
    expect(midCollapse, greaterThan(570));
    expect(midCollapse, lessThan(700));

    // 继续下拉到底：停在 70%（560）
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 180));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(560, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('默认动态高度：内容 80% 时滚轮与拖拽均在 70%–80% 连续停留，不超内容高度', (tester) async {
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

    // 滚轮向下 40px：停在 600px（75%），内部列表不滚
    final center = tester.getCenter(sheet);
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    tester.binding.handlePointerEvent(pointer.hover(center));
    tester.binding.handlePointerEvent(pointer.scroll(const Offset(0, 40)));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(600, 0.01));
    expect(scrollController.offset, closeTo(0, 0.5));

    // 再向下滚轮 100px：最多贴合到 80%（640px），不会继续增高
    tester.binding.handlePointerEvent(pointer.scroll(const Offset(0, 100)));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(640, 0.01));
    expect(scrollController.offset, closeTo(0, 0.5));

    // 滚轮向上 30px：直接从 640 降到 610（无死区）并停留
    tester.binding.handlePointerEvent(pointer.scroll(const Offset(0, -30)));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(610, 0.01));

    // 再向下滚回到 640，再用手指下拉无溢出内容也能停在中间
    tester.binding.handlePointerEvent(pointer.scroll(const Offset(0, 40)));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(640, 0.01));

    await tester.drag(sheet, const Offset(0, 50));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, greaterThan(570));
    expect(tester.getSize(sheet).height, lessThan(635));

    // 滚轮继续向上收回到 70%（560）
    tester.binding.handlePointerEvent(pointer.scroll(const Offset(0, -100)));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(560, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('70%–90% 区间快速上滑松手后停在当前高度，不跳到 90% 也不带动列表滚冲', (tester) async {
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
      const Offset(0, -60),
      1200,
    );
    await tester.pumpAndSettle();
    final settledHeight = tester.getSize(sheet).height;
    expect(settledHeight, greaterThan(580));
    expect(settledHeight, lessThan(700));
    expect(scrollController.offset, closeTo(0, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('拖拽顶部把手可在 70%–90% 任意停留，回到 70% 后继续下拉关闭', (tester) async {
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
    final midUp = tester.getSize(sheet).height;
    expect(midUp, greaterThan(590));
    expect(midUp, lessThan(700));

    await tester.dragFrom(tester.getCenter(handle), const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(tester.getSize(sheet).height, closeTo(720, 0.01));

    await tester.dragFrom(tester.getCenter(handle), const Offset(0, 80));
    await tester.pumpAndSettle();
    final midDown = tester.getSize(sheet).height;
    expect(midDown, greaterThan(590));
    expect(midDown, lessThan(700));

    await tester.dragFrom(tester.getCenter(handle), const Offset(0, 160));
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
