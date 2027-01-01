import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/reader_tap_layout.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/reader_tap_region_canvas.dart';
import 'package:kira/widgets/reader_tap_region_editor.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

const _presetLabels = {
  ReaderTapPreset.verticalThirds: '竖切三等分',
  ReaderTapPreset.horizontalThirds: '横切三等分',
  ReaderTapPreset.grid: '九宫格',
};

ReaderTapRegionCanvas _canvas(WidgetTester tester) =>
    tester.widget(find.byType(ReaderTapRegionCanvas));

Future<void> _open(
  WidgetTester tester, {
  ReaderTapLayouts initial = const ReaderTapLayouts(),
  Future<void> Function(ReaderTapLayouts)? onSave,
  VoidCallback? onClose,
  Size size = const Size(800, 800),
  double textScale = 1,
  bool dark = false,
  bool isPageMode = false,
  int direction = 0,
}) async {
  tester.view.resetPhysicalSize();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    wrapWithApp(
      ReaderTapRegionEditor(
        initialLayouts: initial,
        isPageMode: isPageMode,
        direction: direction,
        onSave: onSave ?? (_) async {},
        onClose: onClose ?? () {},
      ),
      theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: child!,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _action(WidgetTester tester, String path, String label) async {
  _canvas(tester).onActionTap(path);
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(ListTile, label).last);
  await tester.pumpAndSettle();
}

Future<void> _historyShortcut(
  WidgetTester tester, {
  bool redo = false,
  bool useY = false,
}) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (redo && !useY) {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  }
  await tester.sendKeyEvent(
    redo && useY ? LogicalKeyboardKey.keyY : LogicalKeyboardKey.keyZ,
  );
  if (redo && !useY) {
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  }
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

void _expectCompactTools(WidgetTester tester) {
  expect(find.text('点击区域'), findsNothing);
  expect(find.text('选择区域'), findsNothing);
  expect(find.text('区域 1'), findsNothing);
  expect(find.text('点击区域选中，点击动作设置，拖动边界调整'), findsNothing);
  expect(find.byTooltip('区域动作'), findsNothing);
  expect(find.byTooltip('更多'), findsNothing);
  for (final glyph in [
    AppGlyph.maximize,
    AppGlyph.viewAgendaOutlined,
    AppGlyph.layoutColumns,
  ]) {
    expect(find.byIcon(glyph), findsOneWidget);
  }
  expect(find.byIcon(Icons.undo), findsNothing);
  expect(find.byIcon(Icons.redo), findsNothing);
  expect(find.byType(Slider), findsNothing);
  for (final label in _presetLabels.values) {
    expect(
      find.text(label),
      _canvas(tester).layout.isLeaf ? findsOneWidget : findsNothing,
    );
  }
  final modes = find.byType(SegmentedButton<bool>);
  expect(tester.widget<SegmentedButton<bool>>(modes).showSelectedIcon, isFalse);
  final controls = [
    find.byTooltip('取消'),
    modes,
    find.byTooltip('恢复默认'),
    find.byTooltip('全屏画布'),
    find.widgetWithText(TextButton, '保存'),
  ];
  final centerY = tester.getCenter(controls.first).dy;
  for (final control in controls) {
    expect(tester.getCenter(control).dy, closeTo(centerY, 1));
  }
  final buttons = find
      .ancestor(of: find.text('横切'), matching: find.byType(Wrap))
      .first;
  final background = find
      .ancestor(of: buttons, matching: find.byType(Material))
      .first;
  final viewport = tester.getRect(find.byType(ReaderTapRegionCanvas));
  final footer = tester.getRect(background);
  expect(footer.left, viewport.left);
  expect(footer.right, viewport.right);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    setupSecureCredentialStoreForTest();
  });
  tearDown(teardownSecureCredentialStoreForTest);

  for (final pageMode in [false, true]) {
    for (final entry in _presetLabels.entries) {
      testWidgets('模式 $pageMode 的 ${entry.value} 仅整块时可用，动作正确且可撤销保存', (
        tester,
      ) async {
        const original = ReaderTapNode.leaf(ReaderTapAction.forward);
        final other = const ReaderTapNode.leaf()
            .splitAt('', ReaderTapAxis.horizontal)
            .withAction('0', ReaderTapAction.previousChapter);
        ReaderTapLayouts? saved;
        await _open(
          tester,
          initial: pageMode
              ? ReaderTapLayouts(scroll: other, page: original)
              : ReaderTapLayouts(scroll: original, page: other),
          isPageMode: pageMode,
          direction: 1,
          onSave: (value) async => saved = value,
        );
        _expectCompactTools(tester);
        await tester.tap(find.text(entry.value));
        await tester.pumpAndSettle();
        final layout = _canvas(tester).layout;
        expect(
          layout.regions,
          hasLength(entry.key == ReaderTapPreset.grid ? 9 : 3),
        );
        final toolbar = layout.regions.singleWhere(
          (region) => region.action == ReaderTapAction.toggleToolbar,
        );
        expect(toolbar.bounds.center, const Offset(0.5, 0.5));
        expect(_canvas(tester).selectedPath, toolbar.path);
        expect(
          layout.regions
              .where((region) => region.path != toolbar.path)
              .every((region) => region.action == ReaderTapAction.none),
          isTrue,
        );
        expect(saved, isNull);
        expect(find.byType(ListTile), findsNothing);
        expect(find.byType(AlertDialog), findsNothing);
        _expectCompactTools(tester);
        await _historyShortcut(tester);
        expect(_canvas(tester).layout, same(original));
        _expectCompactTools(tester);
        await _historyShortcut(tester, redo: true);
        expect(_canvas(tester).layout, same(layout));
        await tester.tap(find.text(pageMode ? '滚动' : '翻页'));
        await tester.pumpAndSettle();
        expect(_canvas(tester).layout, same(other));
        _expectCompactTools(tester);
        await tester.tap(find.text(pageMode ? '翻页' : '滚动'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('保存'));
        await tester.pumpAndSettle();
        expect(saved!.customFor(pageMode), same(layout));
        expect(saved!.customFor(!pageMode), same(other));
        final restored = ReaderTapLayouts.fromJson(saved!.toJson());
        expect(restored.toJson(), saved!.toJson());
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final entry in _presetLabels.entries) {
    testWidgets('${entry.value} 两条边界独立拖动，不能越过相邻边界或最小尺寸', (tester) async {
      await _open(tester);
      await tester.tap(find.text(entry.value));
      await tester.pumpAndSettle();
      final vertical = entry.key != ReaderTapPreset.horizontalThirds;
      double firstPosition() {
        final divider = _canvas(
          tester,
        ).layout.dividers.singleWhere((divider) => divider.path == '0');
        return (vertical
                ? divider.bounds.left + divider.bounds.width * divider.ratio
                : divider.bounds.top + divider.bounds.height * divider.ratio) *
            800;
      }

      final first = firstPosition();
      await tester.dragFrom(
        vertical
            ? const Offset(800 * 2 / 3, 120)
            : const Offset(120, 800 * 2 / 3),
        vertical ? const Offset(40, 0) : const Offset(0, 40),
      );
      await tester.pumpAndSettle();
      expect(firstPosition(), closeTo(first, 0.001));
      expect(_canvas(tester).layout.ratio, closeTo(2 / 3 + 0.05, 0.001));
      final second = _canvas(tester).layout.ratio * 800;
      await tester.dragFrom(
        vertical ? Offset(second, 120) : Offset(120, second),
        vertical ? const Offset(-1000, 0) : const Offset(0, -1000),
      );
      await tester.pumpAndSettle();
      expect(firstPosition(), closeTo(first, 0.001));
      expect(_canvas(tester).layout.ratio * 800, closeTo(first + 48, 0.001));
      for (final region in _canvas(tester).layout.regions) {
        expect(region.bounds.width * 800, greaterThanOrEqualTo(48 - 0.001));
        expect(region.bounds.height * 800, greaterThanOrEqualTo(48 - 0.001));
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('九宫格预设仍可拖动边界和继续切割选中区域', (tester) async {
    await _open(tester);
    await tester.tap(find.text('九宫格'));
    await tester.pumpAndSettle();
    final selected = _canvas(tester).selectedPath;
    await tester.dragFrom(const Offset(800 * 2 / 3, 120), const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(_canvas(tester).layout.ratio, closeTo(2 / 3 + 0.05, 0.001));
    expect(_canvas(tester).selectedPath, selected);
    expect(_canvas(tester).layout.regions, hasLength(9));
    await tester.tap(find.text('横切'));
    await tester.pumpAndSettle();
    expect(_canvas(tester).layout.regions, hasLength(10));
    expect(_canvas(tester).selectedPath, '${selected}0');
    expect(
      _canvas(tester).layout.regions.where(
        (region) => region.action == ReaderTapAction.toggleToolbar,
      ),
      hasLength(2),
    );
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets('编辑遮罩仅压暗背景，覆盖全视口且全屏画布保留，深色模式 $dark', (tester) async {
      await _open(tester, dark: dark);
      final editor = find.byType(ReaderTapRegionEditor);
      final scrim = find
          .descendant(of: editor, matching: find.byType(ColoredBox))
          .first;
      final viewport = tester.getRect(find.byType(ReaderTapRegionCanvas));
      final cs = Theme.of(tester.element(editor)).colorScheme;
      expect(
        tester.widget<ColoredBox>(scrim).color,
        cs.shadow.withValues(alpha: 0.4),
      );
      expect(tester.getRect(scrim), viewport);
      final stack = tester.widget<Stack>(
        find.descendant(of: editor, matching: find.byType(Stack)).first,
      );
      expect(stack.children.first, isA<ColoredBox>());
      expect(stack.children[1], isA<ReaderTapRegionCanvas>());
      await tester.tap(find.byTooltip('全屏画布'));
      await tester.pumpAndSettle();
      expect(tester.getRect(scrim), viewport);
      expect(
        tester.widget<ColoredBox>(scrim).color,
        cs.shadow.withValues(alpha: 0.4),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('紧凑工具栏，切割继承动作，快捷键撤销重做恢复整个分区树', (tester) async {
    await _open(tester);
    _expectCompactTools(tester);
    expect(find.byTooltip('全屏画布'), findsOneWidget);
    expect(find.text('保存'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, '删除'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('横切'));
    await tester.pumpAndSettle();
    expect(_canvas(tester).layout.regions, hasLength(2));
    expect(
      _canvas(
        tester,
      ).layout.regions.every((r) => r.action == ReaderTapAction.toggleToolbar),
      isTrue,
    );
    await tester.tap(find.text('竖切'));
    await tester.pumpAndSettle();
    expect(_canvas(tester).layout.regions, hasLength(3));
    await _historyShortcut(tester);
    await tester.pumpAndSettle();
    expect(_canvas(tester).layout.regions, hasLength(2));
    await _historyShortcut(tester, redo: true);
    expect(_canvas(tester).layout.regions, hasLength(3));
    await _historyShortcut(tester);
    await _historyShortcut(tester, redo: true, useY: true);
    expect(_canvas(tester).layout.regions, hasLength(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('漫画画布点击可设无动作，无工具栏区域时不允许保存', (tester) async {
    ReaderTapLayouts? saved;
    await _open(tester, onSave: (value) async => saved = value);
    await tester.tapAt(const Offset(200, 300));
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNothing);
    expect(_canvas(tester).selectedPath, '');
    await tester.tapAt(const Offset(400, 400));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '无动作'));
    await tester.pumpAndSettle();
    expect(
      _canvas(tester).layout.actionAt(const Offset(0.5, 0.5)),
      ReaderTapAction.none,
    );
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(saved, isNull);
    expect(find.text('每种模式至少保留一个显示／隐藏工具栏的区域'), findsOneWidget);
    await _action(tester, '', '显示／隐藏工具栏');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(saved!.scroll!.hasToolbar, isTrue);
  });

  testWidgets('滚动和翻页草稿独立，保存同时保留两套配置', (tester) async {
    ReaderTapLayouts? saved;
    await _open(tester, onSave: (value) async => saved = value);
    await tester.tap(find.text('横切'));
    await tester.pumpAndSettle();
    await _action(tester, '0', '下一页');
    await tester.tap(find.text('翻页'));
    await tester.pumpAndSettle();
    expect(_canvas(tester).layout.regions, hasLength(3));
    final first = _canvas(tester).layout.regions.first.path;
    await _action(tester, first, '无动作');
    await tester.tap(find.text('滚动'));
    await tester.pumpAndSettle();
    expect(_canvas(tester).layout.regions, hasLength(2));
    expect(_canvas(tester).layout.first!.action, ReaderTapAction.forward);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(saved!.scroll!.first!.action, ReaderTapAction.forward);
    expect(saved!.page!.regions.first.action, ReaderTapAction.none);
  });

  testWidgets('拖动父分割线带动子区域，并且整次拖动只需一次撤销', (tester) async {
    final layout = const ReaderTapNode.leaf()
        .splitAt('', ReaderTapAxis.horizontal)
        .splitAt('0', ReaderTapAxis.vertical);
    await _open(tester, initial: ReaderTapLayouts(scroll: layout));
    await tester.dragFrom(const Offset(600, 400), const Offset(0, 80));
    await tester.pumpAndSettle();
    expect(_canvas(tester).layout.ratio, closeTo(0.6, 0.01));
    expect(
      _canvas(tester).layout.regions.first.bounds.bottom,
      closeTo(0.6, 0.01),
    );
    await _historyShortcut(tester);
    await tester.pumpAndSettle();
    expect(_canvas(tester).layout.ratio, 0.5);
  });

  testWidgets('分割线仅拖动，拖动全程保留区域选中与高亮，无滑块且限制最小尺寸', (tester) async {
    final layout = const ReaderTapNode.leaf().splitAt(
      '',
      ReaderTapAxis.vertical,
    );
    await _open(tester, initial: ReaderTapLayouts(scroll: layout));
    _expectCompactTools(tester);
    final selected = _canvas(tester).selectedPath;
    await tester.tapAt(const Offset(400, 250));
    await tester.pumpAndSettle();
    expect(_canvas(tester).selectedPath, selected);
    expect(find.byType(ListTile), findsNothing);
    final drag = await tester.startGesture(const Offset(400, 250));
    await drag.moveBy(const Offset(-100, 0));
    await tester.pump();
    expect(_canvas(tester).selectedPath, selected);
    expect(_canvas(tester).layout.nodeAt(selected!).isLeaf, isTrue);
    expect(_canvas(tester).layout.ratio, closeTo(0.375, 0.001));
    expect(find.byType(Slider), findsNothing);
    final painter = tester
        .widget<CustomPaint>(
          find
              .descendant(
                of: find.byType(ReaderTapRegionCanvas),
                matching: find.byType(CustomPaint),
              )
              .first,
        )
        .painter!;
    final recording = TestRecordingCanvas();
    painter.paint(recording, const Size(800, 800));
    final cs = Theme.of(
      tester.element(find.byType(ReaderTapRegionCanvas)),
    ).colorScheme;
    final fills = [
      for (final entry in recording.invocations)
        if (entry.invocation.memberName == #drawRect)
          ...entry.invocation.positionalArguments.whereType<Paint>().where(
            (paint) => paint.style == PaintingStyle.fill,
          ),
    ];
    expect(fills, hasLength(2));
    expect(
      fills.first.color.toARGB32(),
      cs.primaryContainer.withValues(alpha: 0.4).toARGB32(),
    );
    await drag.moveBy(const Offset(-500, 0));
    await drag.up();
    await tester.pumpAndSettle();
    expect(
      _canvas(tester).layout.regions.first.bounds.width * 800,
      closeTo(48, 0.001),
    );
    expect(_canvas(tester).selectedPath, selected);
    expect(find.byType(Slider), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets('边界和手柄使用深色主线与亮色描边，深色模式 $dark', (tester) async {
      final layout = const ReaderTapNode.leaf().splitAt(
        '',
        ReaderTapAxis.vertical,
      );
      await _open(
        tester,
        initial: ReaderTapLayouts(scroll: layout),
        dark: dark,
      );
      final canvasFinder = find.byType(ReaderTapRegionCanvas);
      final painter = tester
          .widget<CustomPaint>(
            find
                .descendant(
                  of: canvasFinder,
                  matching: find.byType(CustomPaint),
                )
                .first,
          )
          .painter!;
      final recording = TestRecordingCanvas();
      painter.paint(recording, const Size(800, 800));
      final cs = Theme.of(tester.element(canvasFinder)).colorScheme;
      final lines = [
        for (final entry in recording.invocations)
          if (entry.invocation.memberName == #drawLine)
            ...entry.invocation.positionalArguments.whereType<Paint>(),
      ];
      expect(lines, hasLength(3));
      final backdrop = dark ? cs.inverseSurface : cs.surface;
      expect(lines.first.color.toARGB32(), backdrop.toARGB32());
      expect(lines[1].color.toARGB32(), cs.shadow.toARGB32());
      expect(lines.last.color.toARGB32(), cs.shadow.toARGB32());
      expect(cs.shadow.computeLuminance(), lessThan(0.2));
      expect(backdrop.computeLuminance(), greaterThan(0.5));
      final borders = [
        for (final entry in recording.invocations)
          if (entry.invocation.memberName == #drawRect ||
              entry.invocation.memberName == #drawCircle)
            ...entry.invocation.positionalArguments.whereType<Paint>().where(
              (paint) =>
                  paint.style == PaintingStyle.stroke && paint.strokeWidth <= 3,
            ),
      ];
      expect(borders, hasLength(3));
      expect(
        borders.every(
          (paint) => paint.color.toARGB32() == cs.shadow.toARGB32(),
        ),
        isTrue,
      );
    });
  }

  testWidgets('漫绘仅为编辑器可用的删除和放弃确认着色，保留阅读主题', (tester) async {
    final theme = InkTheme.apply(ThemeData.dark());
    final ink = theme.extension<InkTheme>()!;
    final layout = const ReaderTapNode.leaf().splitAt(
      '',
      ReaderTapAxis.vertical,
    );
    await tester.pumpWidget(
      wrapWithApp(
        ReaderTheme(
          child: ReaderTapRegionEditor(
            initialLayouts: ReaderTapLayouts(scroll: layout),
            isPageMode: false,
            direction: 0,
            onSave: (_) async {},
            onClose: () {},
          ),
        ),
        theme: theme,
      ),
    );
    final delete = find.widgetWithText(OutlinedButton, '删除');
    expect(InkTheme.maybeOf(tester.element(delete)), isNull);
    expect(
      tester.widget<OutlinedButton>(delete).style?.foregroundColor?.resolve({}),
      ink.danger,
    );
    await tester.tap(delete);
    await tester.pumpAndSettle();
    final disabled = tester.widget<OutlinedButton>(delete);
    expect(disabled.onPressed, isNull);
    expect(
      disabled.style?.foregroundColor?.resolve({WidgetState.disabled}),
      isNull,
    );
    await tester.tap(find.byTooltip('取消'));
    await tester.pumpAndSettle();
    final confirm = tester.widget<TextButton>(
      find.widgetWithText(TextButton, '确认'),
    );
    expect(confirm.style?.foregroundColor?.resolve({}), ink.danger);
  });

  testWidgets('删除立即并入同级邻区并沿用邻区动作，可撤销且不影响另一套', (tester) async {
    final layout = const ReaderTapNode.leaf()
        .splitAt('', ReaderTapAxis.vertical)
        .withAction('0', ReaderTapAction.forward);
    final page = ReaderTapNode.defaults(isPageMode: true, direction: 0);
    ReaderTapLayouts? saved;
    await _open(
      tester,
      initial: ReaderTapLayouts(scroll: layout, page: page),
      onSave: (value) async => saved = value,
    );
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNothing);
    expect(_canvas(tester).layout.isLeaf, isTrue);
    expect(_canvas(tester).layout.action, ReaderTapAction.toggleToolbar);
    await _historyShortcut(tester);
    await tester.pumpAndSettle();
    expect(_canvas(tester).layout.regions, hasLength(2));
    expect(_canvas(tester).layout.first!.action, ReaderTapAction.forward);
    await _historyShortcut(tester, redo: true);
    await tester.pumpAndSettle();
    expect(_canvas(tester).layout.isLeaf, isTrue);
    await tester.tap(find.byTooltip('恢复默认'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(saved!.scroll, isNull);
    expect(saved!.page, same(page));
  });

  for (final ratio in [0.1, 0.9]) {
    testWidgets('收起工具栏后可拖动靠边分割线 $ratio，画布坐标不改变', (tester) async {
      final layout = const ReaderTapNode.leaf()
          .splitAt('', ReaderTapAxis.horizontal)
          .resizeAt('', ratio);
      await _open(tester, initial: ReaderTapLayouts(scroll: layout));
      final beforeRect = tester.getRect(find.byType(ReaderTapRegionCanvas));
      await tester.tap(find.byTooltip('全屏画布'));
      await tester.pumpAndSettle();
      expect(find.text('保存'), findsNothing);
      expect(find.text('横切'), findsNothing);
      expect(tester.getRect(find.byType(ReaderTapRegionCanvas)), beforeRect);
      expect(_canvas(tester).layout.ratio, ratio);
      final delta = ratio < 0.5 ? 32.0 : -32.0;
      await tester.dragFrom(Offset(600, ratio * 800), Offset(0, delta));
      await tester.pumpAndSettle();
      expect(_canvas(tester).layout.ratio, closeTo(ratio + delta / 800, 0.001));
      await tester.tap(find.byTooltip('显示工具栏（可拖动）'));
      await tester.pumpAndSettle();
      expect(find.text('保存'), findsOneWidget);
      await _historyShortcut(tester);
      await tester.pumpAndSettle();
      expect(_canvas(tester).layout.ratio, ratio);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('恢复按钮不显示文字，采用高对比主题色且可恢复工具栏', (tester) async {
    await _open(tester);
    await tester.tap(find.byTooltip('全屏画布'));
    await tester.pumpAndSettle();
    final finder = find.descendant(
      of: find.byTooltip('显示工具栏（可拖动）'),
      matching: find.byType(FilledButton),
    );
    expect(finder, findsOneWidget);
    expect(
      find.descendant(of: finder, matching: find.byType(Text)),
      findsNothing,
    );
    final button = tester.widget<FilledButton>(finder);
    final cs = Theme.of(tester.element(finder)).colorScheme;
    expect(button.style!.backgroundColor!.resolve({}), cs.primary);
    expect(button.style!.foregroundColor!.resolve({}), cs.onPrimary);
    expect(button.style!.side!.resolve({})!.width, 2);
    expect(tester.getSize(finder).height, greaterThanOrEqualTo(48));
    await tester.tap(finder);
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsOneWidget);
  });

  testWidgets('恢复按钮可拖动避让，移动与收起不会修改分区', (tester) async {
    var closed = false;
    await _open(tester, onClose: () => closed = true);
    final regions = _canvas(tester).layout.regions;
    await tester.tap(find.byTooltip('全屏画布'));
    await tester.pumpAndSettle();
    final toggle = find.byTooltip('显示工具栏（可拖动）');
    final before = tester.getCenter(toggle);
    await tester.drag(toggle, const Offset(-200, -160));
    await tester.pumpAndSettle();
    expect(tester.getCenter(toggle).dx, lessThan(before.dx - 100));
    expect(tester.getCenter(toggle).dy, lessThan(before.dy - 80));
    expect(find.text('保存'), findsNothing);
    expect(_canvas(tester).layout.regions.single.bounds, regions.single.bounds);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsOneWidget);
    await tester.tap(find.byTooltip('取消'));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('全屏画布仍可设置动作，返回先恢复工具栏再退出编辑', (tester) async {
    var closed = false;
    await _open(tester, onClose: () => closed = true);
    await tester.tap(find.byTooltip('全屏画布'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('显示／隐藏工具栏'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '无动作'));
    await tester.pumpAndSettle();
    expect(_canvas(tester).layout.action, ReaderTapAction.none);
    expect(find.text('保存'), findsNothing);
    final state = tester.state<ReaderTapRegionEditorState>(
      find.byType(ReaderTapRegionEditor),
    );
    await state.requestClose();
    await tester.pumpAndSettle();
    expect(closed, isFalse);
    expect(find.text('保存'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('每种模式至少保留一个显示／隐藏工具栏的区域'), findsOneWidget);
  });

  testWidgets('动作卡片不显示编号，视觉高度缩小但保留点击范围，文字垂直居中', (tester) async {
    await _open(tester);
    expect(find.textContaining(RegExp(r'^\d+ · ')), findsNothing);
    final label = find.text('显示／隐藏工具栏');
    final card = find.ancestor(of: label, matching: find.byType(InkWell)).first;
    final background = find
        .ancestor(of: label, matching: find.byType(Container))
        .first;
    expect(tester.getSize(card).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(background).height, lessThan(48));
    expect(tester.getCenter(background), tester.getCenter(card));
    final paragraph = tester.renderObject<RenderParagraph>(label);
    final box = paragraph
        .getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 1),
        )
        .single;
    final textCenter = paragraph
        .localToGlobal(Offset(0, (box.top + box.bottom) / 2))
        .dy;
    expect(textCenter, closeTo(tester.getCenter(card).dy, 1));
  });

  testWidgets('邻区已细分时不能删除，选中内层区域后可以删除', (tester) async {
    final layout = const ReaderTapNode.leaf()
        .splitAt('', ReaderTapAxis.vertical)
        .splitAt('1', ReaderTapAxis.horizontal);
    await _open(tester, initial: ReaderTapLayouts(scroll: layout));
    var button = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, '删除'),
    );
    expect(button.onPressed, isNull);
    _canvas(tester).onRegionTap('10');
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNothing);
    button = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, '删除'),
    );
    expect(button.onPressed, isNotNull);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(_canvas(tester).layout.regions, hasLength(2));
    expect(_canvas(tester).selectedPath, '1');
  });

  testWidgets('取消有修改的草稿时确认，取消确认不退出', (tester) async {
    var closed = false;
    await _open(tester, onClose: () => closed = true);
    await tester.tap(find.text('横切'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('取消'));
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的点击区域修改？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(closed, isFalse);
    await tester.tap(find.byTooltip('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
  });

  testWidgets('保存失败显示真实原因，保留草稿与重试按钮', (tester) async {
    await _open(tester, onSave: (_) async => throw StateError('disk full'));
    await tester.tap(find.text('横切'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('保存失败：Bad state: disk full'), findsOneWidget);
    expect(_canvas(tester).layout.regions, hasLength(2));
    final save = tester.widget<TextButton>(
      find.widgetWithText(TextButton, '保存'),
    );
    expect(save.onPressed, isNotNull);
  });

  for (final size in [const Size(375, 667), const Size(667, 375)]) {
    testWidgets('大字体、深色、减少动画且窗口 $size 不溢出', (tester) async {
      await _open(tester, size: size, textScale: 2, dark: true);
      _expectCompactTools(tester);
      expect(tester.takeException(), isNull);
      expect(_canvas(tester).enabled, isTrue);
      await tester.tap(find.byTooltip('全屏画布'));
      await tester.pumpAndSettle();
      final toggle = find.byTooltip('显示工具栏（可拖动）');
      await tester.drag(toggle, const Offset(-2000, -2000));
      await tester.pumpAndSettle();
      final rect = tester.getRect(toggle);
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(size.width));
      expect(rect.bottom, lessThanOrEqualTo(size.height));
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.byTooltip('全屏画布'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
