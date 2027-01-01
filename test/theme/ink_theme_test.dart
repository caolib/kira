import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/ink_theme.dart';

import '../test_helpers.dart';

ThemeData _base(Brightness brightness) => ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: Colors.purple,
    brightness: brightness,
  ),
  fontFamily: 'KiraTest',
  searchBarTheme: const SearchBarThemeData(
    constraints: BoxConstraints(minHeight: kMinInteractiveDimension),
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    constraints: BoxConstraints(maxWidth: 640),
  ),
  snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
);

double _contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  for (final brightness in Brightness.values) {
    final dark = brightness == Brightness.dark;

    test('$brightness 苹果平台自适应开关保留墨线选中与未选中配色', () {
      for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
        final base = _base(brightness).copyWith(platform: platform);
        final theme = InkTheme.apply(base);
        final ink = theme.extension<InkTheme>()!;
        final adaptation = theme.getAdaptation<SwitchThemeData>()!;
        final colors = adaptation.adapt(theme, theme.switchTheme);
        expect(colors.trackColor!.resolve({WidgetState.selected}), ink.solid);
        expect(colors.trackColor!.resolve({}), ink.paper);
        expect(ink.original.getAdaptation<SwitchThemeData>(), isNull);
      }
    });

    test('$brightness 墨线灰阶与预览一致，保留字体和原主题', () {
      final base = _base(brightness);
      final theme = InkTheme.apply(base);
      final ink = theme.extension<InkTheme>()!;
      expect(ink.original, same(base));
      expect(base.extension<InkTheme>(), isNull);
      expect(InkTheme.apply(theme), same(theme));
      expect(theme.brightness, brightness);
      expect(theme.textTheme.bodyMedium!.fontFamily, 'KiraTest');
      expect(theme.textTheme.bodyMedium!.color, ink.ink);
      expect(theme.scaffoldBackgroundColor, ink.paper);
      expect(theme.appBarTheme.backgroundColor, ink.paper);
      expect(ink.paper, dark ? const Color(0xFF171717) : Colors.white);
      expect(ink.ink, Color(dark ? 0xFFD2D2D2 : 0xFF090909));
      expect(ink.secondary, Color(dark ? 0xFFABABAB : 0xFF464646));
      expect(ink.solid, dark ? const Color(0xFFB5B5B5) : ink.ink);
      expect(ink.onSolid, ink.paper);
      expect(ink.border, dark ? const Color(0xFF898989) : ink.ink);
      expect(ink.shadow, dark ? const Color(0xFF525252) : ink.ink);
      expect(_contrast(ink.border, ink.paper), greaterThanOrEqualTo(3));

      final cs = theme.colorScheme;
      for (final (fg, bg) in [
        (cs.onSurface, cs.surface),
        (cs.onSurfaceVariant, cs.surfaceBright),
        (cs.onSurfaceVariant, cs.surfaceContainerHighest),
        (cs.onPrimary, cs.primary),
        (cs.onSecondary, cs.secondary),
        (cs.onTertiary, cs.tertiary),
        (cs.onPrimaryContainer, cs.primaryContainer),
        (cs.onSecondaryContainer, cs.secondaryContainer),
        (cs.onTertiaryContainer, cs.tertiaryContainer),
        (cs.onInverseSurface, cs.inverseSurface),
      ]) {
        for (final color in [fg, bg]) {
          expect(color.r, color.g);
          expect(color.g, color.b);
          if (dark) expect(color, isNot(Colors.white));
        }
        expect(_contrast(fg, bg), greaterThanOrEqualTo(4.5));
      }
    });

    test('$brightness 状态色在纸面和灰底上都有足够对比，错误不染容器', () {
      final theme = InkTheme.apply(_base(brightness));
      final ink = theme.extension<InkTheme>()!;
      final cs = theme.colorScheme;
      expect(cs.error, ink.danger);
      expect(cs.onError, ink.paper);
      expect(cs.errorContainer, cs.surfaceContainerHighest);
      expect(cs.onErrorContainer, ink.danger);
      final colors = {ink.danger, ink.warning, ink.success, ink.info};
      expect(colors, hasLength(4));
      for (final color in colors) {
        expect(color.r, isNot(color.b));
        for (final surface in [
          ink.paper,
          cs.surfaceContainerLow,
          cs.surfaceContainerHighest,
        ]) {
          expect(_contrast(color, surface), greaterThanOrEqualTo(4.5));
        }
      }
      expect(ink.danger.r, greaterThan(ink.danger.g));
      expect(ink.warning.g, greaterThan(ink.warning.b));
      expect(ink.success.g, greaterThan(ink.success.r));
      expect(ink.info.b, greaterThan(ink.info.r));
      final style = ink.dangerButtonStyle;
      expect(style.backgroundColor!.resolve({}), ink.danger);
      expect(style.foregroundColor!.resolve({}), ink.paper);
      expect(style.backgroundColor!.resolve({WidgetState.disabled}), isNull);
    });

    test('$brightness 控件用线框、实底和选中轮廓，保留弹层约束', () {
      final base = _base(brightness);
      final theme = InkTheme.apply(base);
      final ink = theme.extension<InkTheme>()!;
      const selected = {WidgetState.selected};
      final segmented = theme.segmentedButtonTheme.style!;
      expect(segmented.foregroundColor!.resolve(selected), ink.onSolid);
      expect(segmented.backgroundColor!.resolve(selected), ink.solid);
      expect(segmented.foregroundColor!.resolve({}), ink.ink);
      expect(segmented.backgroundColor!.resolve({}), ink.paper);
      expect(
        segmented.backgroundColor!.resolve({WidgetState.disabled}),
        isNull,
      );
      expect(theme.switchTheme.thumbColor!.resolve(selected), ink.onSolid);
      expect(theme.checkboxTheme.checkColor!.resolve(selected), ink.onSolid);
      expect(theme.radioTheme.fillColor!.resolve(selected), ink.solid);
      expect(theme.cardTheme.elevation, 0);
      expect(theme.dialogTheme.shape, theme.cardTheme.shape);
      expect(theme.menuTheme.style!.side!.resolve({})!.color, ink.border);
      expect(theme.popupMenuTheme.shape, theme.dialogTheme.shape);
      expect(
        theme.bottomSheetTheme.constraints,
        base.bottomSheetTheme.constraints,
      );
      expect(theme.snackBarTheme.behavior, SnackBarBehavior.floating);
      expect(theme.snackBarTheme.contentTextStyle!.color, ink.onSolid);
      expect(theme.snackBarTheme.backgroundColor, ink.solid);
    });

    testWidgets('$brightness 窄屏大字下搜索、筛选与按钮实际渲染', (tester) async {
      final theme = InkTheme.apply(_base(brightness));
      final ink = theme.extension<InkTheme>()!;
      await tester.pumpWidget(
        wrapWithApp(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: SizedBox(
              width: 320,
              child: Column(
                children: [
                  const SearchBar(hintText: '搜索'),
                  for (final selected in [false, true])
                    FilterChip(
                      label: Text(selected ? '已选' : '未选'),
                      showCheckmark: false,
                      selected: selected,
                      onSelected: (_) {},
                    ),
                  FilledButton(onPressed: () {}, child: const Text('确定')),
                ],
              ),
            ),
          ),
          theme: theme,
        ),
      );
      await tester.pumpAndSettle();
      Material surface(Finder parent) => tester.widget<Material>(
        find.descendant(of: parent, matching: find.byType(Material)).first,
      );
      final search = find.byType(SearchBar);
      expect(surface(search).color, ink.paper);
      expect(tester.getSize(search).width, 320);
      final field = tester.getRect(find.byType(EditableText));
      expect(tester.getRect(search).contains(field.center), isTrue);
      final idle =
          surface(find.byType(FilterChip).first).shape! as OutlinedBorder;
      final active =
          surface(find.byType(FilterChip).last).shape! as OutlinedBorder;
      expect(active.side.width, greaterThan(idle.side.width));
      expect(surface(find.byType(FilledButton)).color, ink.solid);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('普通黑白主题不误判，切换后恢复原主题', (tester) async {
    final plain = ThemeData(
      colorScheme: const ColorScheme.light(primary: Colors.black),
    );
    const probe = SizedBox(key: ValueKey('probe'));
    BuildContext context() => tester.element(find.byWidget(probe));
    for (final enabled in [false, true, false]) {
      await tester.pumpWidget(
        wrapWithApp(probe, theme: enabled ? InkTheme.apply(plain) : plain),
      );
      await tester.pumpAndSettle();
      expect(InkTheme.maybeOf(context()) != null, enabled);
      final original = InkTheme.originalOf(context());
      expect(original.extension<InkTheme>(), isNull);
      expect(original.colorScheme, plain.colorScheme);
    }
  });
}
