import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/reader/reader_image_viewer.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/app_sheet.dart';
import 'package:kira/widgets/settings_section.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test_helpers.dart';

Future<void> _openViewerSettings(
  WidgetTester tester,
  Size size, {
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    wrapWithApp(
      ReaderTheme(
        child: ReaderImageViewer(
          imageBytes: base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGNgAAIAAAUAAXpeqz8AAAAASUVORK5CYII=',
          ),
          pageNumber: 1,
          pageCount: 1,
        ),
      ),
      theme: theme,
    ),
  );
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('查看器设置'));
  await tester.pumpAndSettle();
  expect(find.byType(AppSheet), findsOneWidget);
  expect(
    MediaQuery.textScalerOf(tester.element(find.byType(AppSheet))).scale(14),
    28,
  );
}

void main() {
  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    final reader = UserManager().reader..resetPrefsCache();
    await reader.initFromPrefs(await SharedPreferences.getInstance());
  });
  tearDown(teardownSecureCredentialStoreForTest);

  for (final brightness in Brightness.values) {
    testWidgets('墨线看图设置沿用纸面卡片，开启自动旋转后可改方向 $brightness', (tester) async {
      final theme = InkTheme.apply(ThemeData(brightness: brightness));
      final ink = theme.extension<InkTheme>()!;
      await _openViewerSettings(tester, const Size(320, 850), theme: theme);

      final section = find.byKey(const ValueKey('reader-image-rotation-card'));
      final card = find.descendant(of: section, matching: find.byType(Card));
      expect(tester.widget<Card>(card).color, ink.paper);
      final line = find.descendant(of: section, matching: find.byType(Divider));
      expect(tester.widget<Divider>(line).color, theme.dividerColor);
      final left = find.text('向左');
      await tester.ensureVisible(left);
      await tester.pumpAndSettle();
      expect(left.hitTestable(), findsNothing);

      final toggle = find.widgetWithText(SwitchListTile, '横向图片自动旋转');
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(UserManager().imageViewerAutoRotateLandscape, isTrue);
      await tester.ensureVisible(left);
      await tester.pumpAndSettle();
      await tester.tap(left);
      await tester.pumpAndSettle();
      expect(UserManager().imageViewerLandscapeRotation, -1);
      expect(
        DefaultTextStyle.of(tester.element(left)).style.color,
        ink.onSolid,
      );
      expect(
        DefaultTextStyle.of(tester.element(find.text('向右'))).style.color,
        ink.ink,
      );
    });
  }

  for (final size in [
    const Size(375, 812),
    const Size(320, 850),
    const Size(812, 375),
  ]) {
    testWidgets(
      'image rotation settings share a card and remain usable at $size',
      (tester) async {
        await _openViewerSettings(tester, size);
        final card = find.byKey(const ValueKey('reader-image-rotation-card'));
        expect(find.byType(SettingsSection), findsOneWidget);
        expect(
          find.descendant(of: card, matching: find.byType(Divider)),
          findsNothing,
        );
        expect(
          find.descendant(of: card, matching: find.text('横向图片自动旋转')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: card, matching: find.text('旋转方向')),
          findsOneWidget,
        );
        final toggle = find.descendant(
          of: card,
          matching: find.byType(SwitchListTile),
        );
        await tester.ensureVisible(toggle);
        await tester.pumpAndSettle();
        final before = tester.widget<SwitchListTile>(toggle).value;
        await tester.tap(
          find.descendant(of: toggle, matching: find.byType(Switch)),
        );
        await tester.pumpAndSettle();
        expect(UserManager().imageViewerAutoRotateLandscape, !before);
        // 普通开关仍可点击标题启停。
        await tester.ensureVisible(toggle);
        await tester.pumpAndSettle();
        await tester.tap(find.text('横向图片自动旋转'));
        await tester.pumpAndSettle();
        expect(UserManager().imageViewerAutoRotateLandscape, before);
        final directions = find.descendant(
          of: card,
          matching: find.byType(SegmentedButton<int>),
        );
        await tester.ensureVisible(directions);
        await tester.pumpAndSettle();
        expect(
          directions.hitTestable(),
          before ? findsOneWidget : findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
