import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/cover_brightness_filter.dart';
import 'package:kira/widgets/comic_card_surface.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('comic cover card inherits the global CardTheme shadow', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrapWithApp(
        const SizedBox(
          width: 100,
          height: 150,
          child: ComicCardSurface(child: ColoredBox(color: Colors.white)),
        ),
        theme: ThemeData(
          cardTheme: const CardThemeData(
            elevation: 3.5,
            shadowColor: Colors.black,
          ),
        ),
      ),
    );

    final card = tester.widget<Card>(find.byType(Card));
    expect(card.elevation, isNull);
    expect(card.shadowColor, isNull);
    expect(card.shape, isNull);
    expect(card.surfaceTintColor, isNull);
  });

  testWidgets('三列封面的分数尺寸不在描边与硬影之间透出纸色', (tester) async {
    final theme = InkTheme.apply(ThemeData.light());
    final ink = theme.extension<InkTheme>()!;
    const boundary = ValueKey('fractional-cover');
    await tester.pumpWidget(
      wrapWithApp(
        const RepaintBoundary(
          key: boundary,
          child: SizedBox(
            width: 98 + 1 / 3,
            height: 143.25,
            child: ComicCardSurface(child: ColoredBox(color: Colors.white)),
          ),
        ),
        theme: theme,
      ),
    );
    final surface = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(boundary),
    );
    await tester.runAsync(() async {
      final image = await surface.toImage();
      final bytes = await image.toByteData();
      final width = image.width;
      image.dispose();
      void check(int x, int y) {
        final rgba = bytes!.getUint32((y * width + x) * 4);
        expect(
          rgba,
          (ink.border.toARGB32() & 0xffffff) << 8 | 255,
          reason: '($x, $y)',
        );
      }

      for (var x = 94; x <= 97; x++) {
        check(x, 50);
      }
      for (var y = 139; y <= 142; y++) {
        check(50, y);
      }
    });
  });

  for (final brightness in Brightness.values) {
    testWidgets('墨线 $brightness 直角框与 3dp 硬影留在槽内，亮度只作用于原图', (tester) async {
      final theme = InkTheme.apply(ThemeData(brightness: brightness));
      final ink = theme.extension<InkTheme>()!;
      const boundary = ValueKey('cover');
      const red = Color(0xFFFF0000);
      await tester.pumpWidget(
        wrapWithApp(
          const RepaintBoundary(
            key: boundary,
            child: SizedBox(
              width: 100,
              height: 150,
              child: ComicCardSurface(
                child: CoverBrightnessFilter(
                  brightness: 0.5,
                  child: ColoredBox(color: red),
                ),
              ),
            ),
          ),
          theme: theme,
        ),
      );
      expect(find.byType(Card), findsNothing);
      expect(
        tester.getSize(find.byType(ComicCardSurface)),
        const Size(100, 150),
      );
      final surface = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(boundary),
      );
      await tester.runAsync(() async {
        final image = await surface.toImage();
        final data = await image.toByteData();
        image.dispose();
        int pixel(int x, int y) => data!.getUint32((y * 100 + x) * 4);
        int rgba(Color c) => (c.toARGB32() & 0xffffff) << 8 | 255;
        expect(pixel(0, 0), rgba(ink.border));
        expect(pixel(96, 146), rgba(ink.border));
        expect(pixel(97, 50), rgba(ink.shadow));
        expect(pixel(99, 149), rgba(ink.shadow));
        expect(pixel(20, 147), rgba(ink.shadow));
        expect(pixel(99, 0), 0);
        expect(pixel(0, 149), 0);
        final center = pixel(50, 75);
        expect(center & 0xffffff, 255);
        expect(
          center >> 24,
          closeTo(brightness == Brightness.dark ? 128 : 255, 1),
        );
      });
    });
  }
}
