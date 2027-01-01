import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/pages/novel_reader/novel_tts_bar.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/theme/reader_chrome.dart';
import 'package:kira/utils/novel_tts/novel_tts_controller.dart';
import 'package:kira/utils/novel_tts/novel_tts_settings.dart';

import '../../test_helpers.dart';

class _Controller extends Fake implements NovelTtsController {
  @override
  final settings = const NovelTtsSettings();
  @override
  final status = NovelTtsStatus.playing;
  @override
  bool get isPlaying => true;
  @override
  bool get isPaused => false;
  @override
  bool get isLoading => false;
  @override
  NovelTtsSleepTimerMode sleepMode = NovelTtsSleepTimerMode.off;
  @override
  void setSleepTimer(NovelTtsSleepTimerMode mode) => sleepMode = mode;
}

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  for (final brightness in Brightness.values) {
    testWidgets('听书条和定时菜单跟随漫绘明暗，窄屏放大文字不改变预留高度 $brightness', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final theme = InkTheme.apply(ThemeData(brightness: brightness));
      final ink = theme.extension<InkTheme>()!;
      final controller = _Controller();
      var returned = false;
      Future<void> mount({required bool standalone}) async {
        await tester.pumpWidget(
          wrapWithApp(
            ReaderTheme(
              child: Theme(
                data: brightness == Brightness.light
                    ? ThemeData.dark()
                    : ThemeData.light(),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: NovelTtsBar(
                    controller: controller,
                    following: standalone,
                    hidden: false,
                    useBottomSafeArea: standalone,
                    onReturnToReading: () => returned = true,
                    onToggleHidden: () {},
                    onOpenSettings: () {},
                    onClose: () {},
                  ),
                ),
              ),
            ),
            theme: theme,
          ),
        );
        await tester.pumpAndSettle();
      }

      await mount(standalone: true);
      final bar = find.byType(NovelTtsBar);
      expect(
        tester.getSize(bar).height,
        NovelTtsBar.reservedHeightFor(tester.element(bar)),
      );
      final surface = tester.widget<Material>(
        find.descendant(
          of: bar,
          matching: find.byWidgetPredicate(
            (w) => w is Material && w.shape is Border,
          ),
        ),
      );
      expect(surface.color, ink.paper);
      expect((surface.shape! as Border).top.color, ink.border);
      expect(
        tester.widget<Icon>(find.byIcon(AppGlyph.pauseCircleFilled)).color,
        ink.solid,
      );
      await tester.tap(find.byKey(const ValueKey('novel-tts-sleep-menu')));
      await tester.pumpAndSettle();
      final end = find.text('播完本章');
      expect(InkTheme.maybeOf(tester.element(end))?.paper, ink.paper);
      await tester.tap(end);
      await tester.pumpAndSettle();
      expect(controller.sleepMode, NovelTtsSleepTimerMode.endOfChapter);

      await mount(standalone: false);
      expect(find.byIcon(AppGlyph.alarmFilled), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('novel-tts-return-to-reading')),
      );
      await tester.pumpAndSettle();
      expect(returned, isTrue);
    });
  }

  testWidgets('默认听书条保留黑底和原有强调色', (tester) async {
    final theme = ThemeData.light();
    await tester.pumpWidget(
      wrapWithApp(
        ReaderTheme(
          child: NovelTtsBar(
            controller: _Controller(),
            following: true,
            hidden: false,
            onReturnToReading: () {},
            onToggleHidden: () {},
            onOpenSettings: () {},
            onClose: () {},
          ),
        ),
        theme: theme,
      ),
    );
    expect(
      find.descendant(
        of: find.byType(NovelTtsBar),
        matching: find.byWidgetPredicate(
          (w) => w is Material && w.color == ReaderChrome.surface,
        ),
      ),
      findsOneWidget,
    );
    expect(
      tester.widget<Icon>(find.byIcon(AppGlyph.pauseCircleFilled)).color,
      ReaderChrome.accentOnSurface(theme.colorScheme),
    );
  });
}
