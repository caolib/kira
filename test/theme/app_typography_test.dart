import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/main.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/theme/app_typography.dart';
import 'package:kira/utils/app_storage.dart';
import 'package:material_color_utilities/hct/hct.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

double _tone(Color color) => Hct.fromInt(color.toARGB32()).tone;

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    await (await AppStorage.sharedPreferences()).clear();
  });

  tearDown(() {
    teardownSecureCredentialStoreForTest();
  });

  test('softenDarkColorScheme 不改变浅色 ColorScheme', () {
    final light = ColorScheme.fromSeed(seedColor: const Color(0xFF6750A4));
    expect(
      identical(AppTypography.softenDarkColorScheme(light), light),
      isTrue,
    );
  });

  for (final variant in DynamicSchemeVariant.values) {
    test('softenDarkColorScheme 收敛 $variant 深色前景并保持可读对比度', () {
      final raw = ColorScheme.fromSeed(
        seedColor: const Color(0xFF6750A4),
        brightness: Brightness.dark,
        dynamicSchemeVariant: variant,
      );
      final softened = AppTypography.softenDarkColorScheme(raw);

      expect(_tone(softened.onSurface), closeTo(82, 1.2));
      expect(_tone(softened.onSurfaceVariant), closeTo(72, 1.2));
      expect(_tone(softened.onSurface), lessThan(_tone(raw.onSurface)));
      expect(
        _tone(softened.onSurfaceVariant),
        lessThan(_tone(raw.onSurfaceVariant)),
      );

      // 页面背景与压到 T17 的卡片背景上均保持清晰对比度。
      expect(
        _contrastRatio(softened.onSurface, softened.surface),
        greaterThan(7),
      );
      expect(
        _contrastRatio(softened.onSurface, softened.surfaceContainerHigh),
        greaterThan(7),
      );
      expect(
        _contrastRatio(
          softened.onSurfaceVariant,
          softened.surfaceContainerHigh,
        ),
        greaterThan(4.5),
      );
      expect(
        _contrastRatio(softened.onPrimaryContainer, softened.primaryContainer),
        greaterThan(4.5),
      );
      expect(
        _contrastRatio(
          softened.onSecondaryContainer,
          softened.secondaryContainer,
        ),
        greaterThan(4.5),
      );
    });
  }

  testWidgets('KiraApp 深色与纯黑模式同步收敛全局文字与默认图标亮度', (tester) async {
    tester.binding.platformDispatcher.defaultRouteNameTestValue = '/general';
    addTearDown(
      tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
    );
    await UserManager().init();

    await tester.pumpWidget(const ProviderScope(child: KiraApp()));
    await tester.pumpAndSettle();

    var app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    final dark = app.darkTheme!;
    final light = app.theme!;

    expect(_tone(dark.colorScheme.onSurface), closeTo(82, 1.2));
    expect(_tone(dark.colorScheme.onSurfaceVariant), closeTo(72, 1.2));
    expect(dark.textTheme.bodyMedium?.color, dark.colorScheme.onSurface);
    expect(dark.textTheme.titleLarge?.color, dark.colorScheme.onSurface);
    expect(dark.iconTheme.color, dark.colorScheme.onSurface);
    expect(_tone(light.colorScheme.onSurface), lessThan(20));

    await UserManager().theme.setAmoledDark(true);
    await tester.pumpAndSettle();

    app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    final amoled = app.darkTheme!;
    expect(amoled.colorScheme.surface, const Color(0xFF000000));
    expect(_tone(amoled.colorScheme.onSurface), closeTo(82, 1.2));
    expect(_tone(amoled.colorScheme.onSurfaceVariant), closeTo(72, 1.2));

    await tester.pumpWidget(const SizedBox.shrink());
    tester.binding.platformDispatcher.clearDefaultRouteNameTestValue();
  });
}
