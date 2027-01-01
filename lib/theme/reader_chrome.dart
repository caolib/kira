import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ink_theme.dart';

/// 只用于覆盖在阅读内容上的操作栏，画布与正文配色仍由各自的阅读主题控制。
@immutable
class ReaderToolbarStyle {
  ReaderToolbarStyle.of(BuildContext context)
    : theme = ReaderTheme.toolbarThemeOf(context);

  final ThemeData theme;
  InkTheme? get ink => theme.extension<InkTheme>();
  Color get surface => ink?.paper ?? ReaderChrome.surface;
  Color get foreground => ink?.ink ?? ReaderChrome.onSurface;
  Color get muted => ink?.secondary ?? ReaderChrome.onSurfaceMuted;
  Color get disabled =>
      ink?.ink.withValues(alpha: 0.38) ?? ReaderChrome.onSurfaceFaint;
  Color get bookmark => ink?.warning ?? Colors.amberAccent;
  Color get primary => theme.colorScheme.primary;
  Color get trackInactive => ink == null
      ? ReaderChrome.trackInactive
      : theme.colorScheme.outlineVariant;

  // 漫绘不能只靠颜色区别开关状态，激活时使用反白方印。
  ButtonStyle? get selectedButtonStyle {
    final colors = ink;
    if (colors == null) return null;
    return IconButton.styleFrom(
      backgroundColor: colors.solid,
      foregroundColor: colors.onSolid,
    );
  }

  SliderThemeData get slider => theme.sliderTheme.copyWith(
    trackHeight: 3,
    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
    activeTrackColor: primary,
    inactiveTrackColor: trackInactive,
    activeTickMarkColor: primary,
    inactiveTickMarkColor: trackInactive,
    thumbColor: primary,
    overlayColor: primary.withValues(alpha: 0.2),
  );

  /// 插图只有顶栏，下方仍是黑色图片画布。
  SystemUiOverlayStyle systemUi({bool hasBottomBar = true}) {
    if (ink == null) return ReaderChrome.systemUiToolbar;
    final icons = theme.brightness == Brightness.light
        ? Brightness.dark
        : Brightness.light;
    return ReaderChrome.systemUiToolbar.copyWith(
      statusBarBrightness: theme.brightness,
      statusBarIconBrightness: icons,
      systemNavigationBarColor: hasBottomBar ? surface : ReaderChrome.surface,
      systemNavigationBarIconBrightness: hasBottomBar
          ? icons
          : Brightness.light,
    );
  }
}

/// Immersive reader chrome tokens.
///
/// The reader intentionally stays on a near-black canvas so page art is the
/// only light source. These tokens keep chrome, icons, and loaders consistent
/// without scattering hard-coded [Colors.black]/[Colors.white].
@immutable
class ReaderChrome {
  const ReaderChrome._();

  /// Canvas / toolbar / chapter bridge background.
  static const Color surface = Color(0xFF000000);

  /// Primary text and icons on [surface].
  static const Color onSurface = Color(0xFFFFFFFF);

  /// 原版 EPUB 的 WebView 外围保持白纸黑墨，不受自定义阅读主题影响。
  static const Color epubPaper = Colors.white;
  static const Color epubInk = Colors.black;

  /// Secondary text (≈ white70).
  static const Color onSurfaceMuted = Color(0xB3FFFFFF);

  /// Hint / disabled text (≈ white54).
  static const Color onSurfaceSubtle = Color(0x8AFFFFFF);

  /// Disabled icons (≈ white38).
  static const Color onSurfaceFaint = Color(0x61FFFFFF);

  /// Inactive slider track / tick (≈ white24).
  static const Color trackInactive = Color(0x3DFFFFFF);

  /// Semi-transparent control chip over artwork.
  static const Color controlScrim = Color(0x6B000000);

  /// Pull-to-refresh indicator disc.
  static const Color indicatorScrim = Color(0xB8000000);

  /// Outlined chapter-action fill.
  static Color get actionFill => onSurface.withValues(alpha: 0.08);

  /// Outlined chapter-action border.
  static Color get actionBorder => onSurface.withValues(alpha: 0.28);

  /// Primary chapter-action fill.
  static Color get actionPrimaryFill => onSurface.withValues(alpha: 0.18);

  /// 适配纯黑工具栏背景的主题强调色：浅色主题下 primary 偏暗时自动提亮以保证对比度。
  static Color accentOnSurface(ColorScheme colorScheme) {
    final hsl = HSLColor.fromColor(colorScheme.primary);
    if (hsl.lightness >= 0.65) return colorScheme.primary;
    return hsl.withLightness(0.72).toColor();
  }

  /// Dim overlay for night-mode reading.
  static Color dimOverlay(double alpha) =>
      surface.withValues(alpha: alpha.clamp(0.0, 1.0));

  static const SystemUiOverlayStyle systemUiToolbar = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: surface,
    systemNavigationBarIconBrightness: Brightness.light,
  );

  static const SystemUiOverlayStyle systemUiImmersive = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
  );

  static ButtonStyle get outlinedActionStyle => OutlinedButton.styleFrom(
    foregroundColor: onSurface,
    side: BorderSide(color: actionBorder),
    backgroundColor: actionFill,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  );

  static ButtonStyle get filledActionStyle => FilledButton.styleFrom(
    foregroundColor: onSurface,
    backgroundColor: actionPrimaryFill,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  );
}
