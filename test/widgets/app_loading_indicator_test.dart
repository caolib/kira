import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/app_loading_indicator.dart';
import 'package:kira/widgets/app_loading_indicator/ink_loading_painter.dart';
import 'package:kira/widgets/load_more_footer.dart';

import '../test_helpers.dart';

Finder get _painting => find.byWidgetPredicate(
  (widget) => widget is CustomPaint && widget.painter is InkLoadingPainter,
);

InkLoadingPainter _painter(WidgetTester tester, [int index = 0]) =>
    tester.widget<CustomPaint>(_painting.at(index)).painter
        as InkLoadingPainter;

Future<Uint8List> _render(
  InkLoadingScene scene,
  ThemeData theme,
  int side,
  double progress,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(2);
  InkLoadingPainter(
    scene,
    AlwaysStoppedAnimation(progress),
    ink: theme.colorScheme.onSurface,
    paper: theme.colorScheme.surface,
  ).paint(canvas, Size.square(side.toDouble()));
  final picture = recorder.endRecording();
  final image = await picture.toImage(side * 2, side * 2);
  try {
    return (await image.toByteData())!.buffer.asUint8List();
  } finally {
    image.dispose();
    picture.dispose();
  }
}

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  final light = InkTheme.apply(ThemeData.light());
  final dark = InkTheme.apply(ThemeData.dark());

  testWidgets('所有主题及正文均使用漫画加载动画，切换风格不重抽', (tester) async {
    InkLoadingScene? initial;
    for (final theme in [ThemeData.light(), light, dark, ThemeData.dark()]) {
      await tester.pumpWidget(
        wrapWithApp(
          Theme(
            data: theme,
            child: const Column(
              children: [
                AppLoadingIndicator(),
                ReaderTheme(child: AppLoadingIndicator()),
              ],
            ),
          ),
        ),
      );
      expect(_painting, findsNWidgets(2));
      expect(tester.getSize(_painting.first), const Size.square(64));
      final current = _painter(tester);
      initial ??= current.scene;
      expect(current.scene, initial);
      expect(current.ink, theme.colorScheme.onSurface);
      expect(current.paper, theme.colorScheme.surface);
      expect(_painter(tester, 1).scene, isNot(initial));
    }
  });

  testWidgets('按可用短边缩放，横竖屏一致，紧凑区域不溢出，宽屏有上限', (tester) async {
    InkLoadingPainter? initial;
    for (final (area, page, image) in const [
      (Size(375, 560), 93.75, 112.5),
      (Size(560, 375), 93.75, 112.5),
      (Size(800, 600), 112.0, 128.0),
      (Size(400, 120), 48.0, 64.0),
      (Size(160, 32), 32.0, 32.0),
    ]) {
      await tester.pumpWidget(
        wrapWithApp(
          Center(
            child: SizedBox.fromSize(
              size: area,
              child: const Stack(
                children: [
                  Center(child: AppLoadingIndicator()),
                  Center(child: AppLoadingIndicator.image()),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.getSize(_painting.first), Size.square(page));
      expect(tester.getSize(_painting.last), Size.square(image));
      initial ??= _painter(tester);
      expect(_painter(tester).scene, initial.scene);
      expect(_painter(tester).progress, same(initial.progress));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('保留主题与外部尺寸约束，读屏标签不增加可见文字', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        Column(
          children: [
            const ProgressIndicatorTheme(
              data: ProgressIndicatorThemeData(
                constraints: BoxConstraints.tightFor(width: 36, height: 36),
              ),
              child: AppLoadingIndicator(),
            ),
            LoadMoreFooter(loading: true, onPressed: () {}, label: '更多'),
            const SizedBox.square(dimension: 22, child: AppLoadingIndicator()),
          ],
        ),
        theme: dark,
        locale: const Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hant',
        ),
      ),
    );
    expect(_painting, findsNWidgets(3));
    expect(tester.getSize(_painting.at(0)), const Size.square(36));
    expect(tester.getSize(_painting.at(1)), const Size.square(48));
    expect(tester.getSize(_painting.at(2)), const Size.square(22));
    expect(find.bySemanticsLabel('載入中'), findsNWidgets(3));
    expect(find.text('載入中'), findsNothing);
  });

  testWidgets('多个位置和销毁重挂共用随机池，相邻两次不同款', (tester) async {
    InkLoadingScene? previous;
    for (var batch = 0; batch < 4; batch++) {
      await tester.pumpWidget(
        wrapWithApp(
          Wrap(
            key: ValueKey(batch),
            children: List.filled(8, const AppLoadingIndicator()),
          ),
          theme: light,
        ),
      );
      expect(_painting, findsNWidgets(8));
      for (var i = 0; i < 8; i++) {
        final scene = _painter(tester, i).scene;
        expect(scene, isNot(previous));
        previous = scene;
      }
    }
  });

  testWidgets('只重绘不逐帧重建，换色、减少动画和恢复都保留同款', (tester) async {
    Future<void> show(ThemeData theme, {bool reduced = false}) {
      return tester.pumpWidget(
        wrapWithApp(
          MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: Theme(
              data: theme,
              child: const Center(child: AppLoadingIndicator()),
            ),
          ),
        ),
      );
    }

    await show(light);
    expect(find.bySemanticsLabel('加载中'), findsOneWidget);
    final original = _painter(tester);
    final progress = original.progress;
    final start = progress.value;
    expect(start * original.scene.duration.inMilliseconds, closeTo(370, .001));
    await tester.pump(const Duration(milliseconds: 120));
    expect(progress.value, greaterThan(start));
    expect(_painter(tester), same(original));

    final before = progress.value;
    await show(dark);
    expect(_painter(tester).ink, dark.colorScheme.onSurface);
    expect(_painter(tester).paper, dark.colorScheme.surface);
    expect(_painter(tester).scene, original.scene);
    expect(_painter(tester).progress, same(progress));
    expect(progress.value, before);

    await show(dark, reduced: true);
    await tester.pumpAndSettle();
    expect(progress.value, original.scene.stillFrame);
    await tester.pump(const Duration(seconds: 3));
    expect(progress.value, original.scene.stillFrame);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await show(light);
    await tester.pump(const Duration(milliseconds: 130));
    expect(_painter(tester).scene, original.scene);
    expect(_painter(tester).progress, same(progress));
    expect(progress.value, greaterThan(original.scene.stillFrame));
    await tester.pumpWidget(wrapWithApp(const SizedBox.shrink()));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('以减少动画启动时直接显示静止帧，不安排循环', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Center(child: AppLoadingIndicator()),
        ),
        theme: light,
      ),
    );
    final painter = _painter(tester);
    expect(painter.progress.value, painter.scene.stillFrame);
    await tester.pump(const Duration(seconds: 1));
    expect(painter.progress.value, painter.scene.stillFrame);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  for (final scene in InkLoadingScene.values) {
    test('$scene 的静止帧在各尺寸明暗可辨，播放时画面变化', () async {
      for (final side in [22, 38, 48, 64, 112, 128]) {
        final day = await _render(scene, light, side, scene.stillFrame);
        final night = await _render(scene, dark, side, scene.stillFrame);
        final moving = await _render(scene, light, side, .08);
        expect(day, isNot(equals(moving)));
        var lines = 0;
        for (var i = 0; i < day.length; i += 4) {
          if (day[i + 3] > 192 && day[i] < 96 && night[i] > 128) lines++;
        }
        expect(lines, greaterThan(side * side * .15), reason: '$side dp');
      }
    });
  }

  test('小墨向右跑，支撑脚着地期间从右向左蹬', () async {
    Future<int> toeAt(int ms) async {
      const scene = InkLoadingScene.dash;
      final frame = await _render(
        scene,
        light,
        120,
        ms / scene.duration.inMilliseconds,
      );
      // 取地面阴影上方、鞋底高光下方的最右墨点，避开后方烟尘。
      for (var x = 210; x >= 86; x--) {
        final i = (188 * 240 + x) * 4;
        if (frame[i + 3] > 192 && frame[i] < 96) return x;
      }
      fail('未找到着地脚');
    }

    final early = await toeAt(40);
    final late = await toeAt(200);
    expect(early - late, greaterThan(40));
  });
}
