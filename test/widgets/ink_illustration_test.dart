import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/ink_illustration.dart';

import '../test_helpers.dart';

const _boundary = ValueKey('drawing');
const _drawingCount = 32;

Future<Uint8List> _pixels(WidgetTester tester, {double pixelRatio = 2}) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_boundary),
  );
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    try {
      return (await image.toByteData())!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  });
  return bytes!;
}

List<int> _alpha(Uint8List pixels) => [
  for (var i = 3; i < pixels.length; i += 4) pixels[i],
];

Finder get _paint => find.descendant(
  of: find.byType(InkIllustration),
  matching: find.byType(CustomPaint),
);

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  final light = InkTheme.apply(ThemeData.light());
  final dark = InkTheme.apply(ThemeData.dark());

  Future<void> draw(
    WidgetTester tester, {
    int? seed,
    String slot = 'home/0',
    ThemeData? theme,
  }) async {
    await tester.pumpWidget(
      wrapWithApp(
        Center(
          child: RepaintBoundary(
            key: _boundary,
            child: InkIllustration(slot: slot, seed: seed),
          ),
        ),
        theme: theme ?? light,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('固定种子生成 32 种不重复的线稿，重建和明暗切换不改变轮廓', (tester) async {
    final masks = <List<int>>[];
    for (var seed = 0; seed < _drawingCount; seed++) {
      await draw(tester, seed: seed);
      expect(tester.getSize(_paint), const Size(56, 32));
      final day = await _pixels(tester);
      final mask = _alpha(day);
      expect(mask.where((a) => a > 0).length, greaterThan(180));
      expect(mask.where((a) => a == 0).length, greaterThan(mask.length ~/ 3));
      for (final previous in masks) {
        expect(mask, isNot(equals(previous)));
      }
      masks.add(mask);
      await draw(tester, seed: seed, theme: dark);
      final night = await _pixels(tester);
      expect(night, isNot(equals(day)), reason: 'seed=$seed');
      expect(_alpha(night), mask, reason: 'seed=$seed');
    }
    await draw(tester, seed: 0);
    expect(_alpha(await _pixels(tester)), masks.first);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  for (final (width, height) in [(28, 18), (40, 20)]) {
    testWidgets('32 款手绘在 $width×$height 下均有墨线且不越界', (tester) async {
      const columns = 8;
      const gap = 2;
      final cellWidth = width + gap * 2;
      final cellHeight = height + gap * 2;
      final gridWidth = cellWidth * columns;
      await tester.pumpWidget(
        wrapWithApp(
          Center(
            child: RepaintBoundary(
              key: _boundary,
              child: SizedBox(
                width: gridWidth.toDouble(),
                child: Wrap(
                  children: [
                    for (var seed = 0; seed < _drawingCount; seed++)
                      Padding(
                        padding: EdgeInsets.all(gap.toDouble()),
                        child: InkIllustration(
                          slot: '',
                          seed: seed,
                          width: width.toDouble(),
                          height: height.toDouble(),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          theme: light,
        ),
      );
      await tester.pumpAndSettle();

      final pixels = await _pixels(tester, pixelRatio: 1);
      final ink = List.filled(_drawingCount, 0);
      for (var i = 0; i < pixels.length; i += 4) {
        final alpha = pixels[i + 3];
        if (alpha == 0) continue;
        final x = i ~/ 4 % gridWidth;
        final y = i ~/ 4 ~/ gridWidth;
        final seed = y ~/ cellHeight * columns + x ~/ cellWidth;
        final dx = x % cellWidth - gap;
        final dy = y % cellHeight - gap;
        if (dx < 0 || dx >= width || dy < 0 || dy >= height) {
          fail('seed=$seed 在 ($x, $y) 绘出边界');
        }
        // 浅色主题的白色纸底也不透明，只统计深色墨线。
        if (alpha >= 128 && pixels[i] < 128) ink[seed]++;
      }
      for (var seed = 0; seed < ink.length; seed++) {
        expect(ink[seed], isPositive, reason: 'seed=$seed');
      }
    });
  }

  testWidgets('缺省种子在移出树后仍稳定，相邻编号不重复', (tester) async {
    await draw(tester);
    final first = await _pixels(tester);
    await draw(tester, slot: 'home/1');
    expect(await _pixels(tester), isNot(equals(first)));
    await tester.pumpWidget(wrapWithApp(const SizedBox.shrink()));
    await draw(tester);
    expect(await _pixels(tester), first);
  });

  testWidgets('可选点位有留白，倒序挂载时选择一致', (tester) async {
    Future<Set<String>> shown(Iterable<int> order) async {
      await tester.pumpWidget(
        wrapWithApp(
          Wrap(
            children: [
              for (final i in order)
                InkIllustration(slot: 'settings/$i', seed: 318, optional: true),
            ],
          ),
          theme: light,
        ),
      );
      return tester
          .widgetList<InkIllustration>(
            find.ancestor(of: _paint, matching: find.byType(InkIllustration)),
          )
          .map((widget) => widget.slot)
          .toSet();
    }

    final indices = List.generate(16, (i) => i);
    final visible = await shown(indices);
    expect(visible.length, inInclusiveRange(1, 15));
    expect(await shown(indices.reversed), visible);
  });

  testWidgets('普通主题、宽高不足和过小的请求均不绘制', (tester) async {
    await tester.pumpWidget(wrapWithApp(const InkIllustration(slot: 'plain')));
    expect(_paint, findsNothing);
    await tester.pumpWidget(
      wrapWithApp(
        const Column(
          children: [
            SizedBox(width: 55, child: InkIllustration(slot: 'narrow')),
            SizedBox(height: 31, child: InkIllustration(slot: 'short')),
            InkIllustration(slot: 'tiny', width: 10, height: 6),
          ],
        ),
        theme: light,
      ),
    );
    expect(_paint, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('手绘使用请求尺寸，不拦截下方点击，也不占读屏焦点', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      wrapWithApp(
        Stack(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: const SizedBox(width: 72, height: 40),
            ),
            const InkIllustration(slot: 'shelf', width: 72, height: 40),
          ],
        ),
        theme: light,
      ),
    );
    expect(tester.getSize(_paint), const Size(72, 40));
    expect(
      find.descendant(
        of: find.byType(InkIllustration),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );
    await tester.tapAt(tester.getCenter(_paint));
    expect(taps, 1);
  });
}
