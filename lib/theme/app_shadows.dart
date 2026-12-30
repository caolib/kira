import 'package:flutter/material.dart';

import 'ink_theme.dart';

/// Elevation shadows used across cards and floating chrome.
///
/// Prefer these over hard-coded [Colors.black] opacities so light/dark weight
/// stays consistent.
@immutable
class AppShadows {
  const AppShadows._();

  static List<BoxShadow> hard(InkTheme ink, {double offset = 3}) => [
    BoxShadow(color: ink.shadow, offset: Offset(offset, offset)),
  ];

  static List<BoxShadow> sm(ColorScheme cs, {InkTheme? ink}) => ink != null
      ? hard(ink, offset: 2)
      : [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
          BoxShadow(
            color: cs.shadow.withValues(alpha: 0.03),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ];

  static List<BoxShadow> md(ColorScheme cs, {InkTheme? ink}) => ink != null
      ? hard(ink)
      : [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: cs.shadow.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ];

  static List<BoxShadow> lg(ColorScheme cs, {InkTheme? ink}) => ink != null
      ? hard(ink, offset: 4)
      : [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: cs.shadow.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ];

  /// 在线、本地章节网格共用紧凑的阴影，避免侵占相邻章节的间距。
  static List<BoxShadow> chapter(BuildContext context) {
    final ink = InkTheme.maybeOf(context);
    if (ink != null) return hard(ink, offset: 2);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: dark ? 0.30 : 0.14),
        blurRadius: dark ? 12 : 14,
        spreadRadius: dark ? 0 : -1,
        offset: const Offset(0, 4),
      ),
    ];
  }

  /// Navigation bar / toast floating elevation tint.
  static Color floatingTint([double alpha = 0.15]) =>
      Colors.black.withValues(alpha: alpha);
}
