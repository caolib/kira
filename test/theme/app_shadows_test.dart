import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/app_shadows.dart';
import 'package:kira/theme/ink_theme.dart';

void main() {
  for (final brightness in Brightness.values) {
    test('$brightness 墨线三种阴影按阶梯硬偏移，标准保留双层软影', () {
      final theme = InkTheme.apply(ThemeData(brightness: brightness));
      final ink = theme.extension<InkTheme>()!;
      final cs = theme.colorScheme;
      for (final (shadows, offset) in [
        (AppShadows.sm, 2.0),
        (AppShadows.md, 3.0),
        (AppShadows.lg, 4.0),
      ]) {
        final shadow = shadows(cs, ink: ink).single;
        expect(shadow.offset, Offset(offset, offset));
        expect(shadow.color, ink.shadow);
        expect(shadow.blurRadius, 0);
        final standard = shadows(ink.original.colorScheme);
        expect(standard, hasLength(2));
        expect(standard.every((s) => s.blurRadius > 0), isTrue);
      }
    });
  }
}
