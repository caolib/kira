import 'package:flutter/material.dart';
import 'package:material_color_utilities/hct/hct.dart';

class AppTypography {
  const AppTypography._();

  /// Material 3 深色默认把主文字设为 T90（~#E6E1E5）、次级文字设为 T80（~#CAC4D0），
  /// 叠加已压到 T17 的卡片与 T6/纯黑背景对比过强、暗光下偏刺眼。保留原色相与色度，
  /// 统一将深色前景色阶下调至柔和档位。
  static const double darkOnSurfaceTone = 82;
  static const double darkOnSurfaceVariantTone = 72;
  static const double darkOnContainerTone = 84;
  static const double _maxDarkContainerToneForCap = 35;

  static ColorScheme softenDarkColorScheme(ColorScheme scheme) {
    if (scheme.brightness != Brightness.dark) return scheme;
    return scheme.copyWith(
      onSurface: _capTone(scheme.onSurface, darkOnSurfaceTone),
      onSurfaceVariant: _capTone(
        scheme.onSurfaceVariant,
        darkOnSurfaceVariantTone,
      ),
      onPrimaryContainer: _capOnContainerTone(
        scheme.onPrimaryContainer,
        scheme.primaryContainer,
        darkOnContainerTone,
      ),
      onSecondaryContainer: _capOnContainerTone(
        scheme.onSecondaryContainer,
        scheme.secondaryContainer,
        darkOnContainerTone,
      ),
      onTertiaryContainer: _capOnContainerTone(
        scheme.onTertiaryContainer,
        scheme.tertiaryContainer,
        darkOnContainerTone,
      ),
      onErrorContainer: _capOnContainerTone(
        scheme.onErrorContainer,
        scheme.errorContainer,
        darkOnContainerTone,
      ),
    );
  }

  static Color _capTone(Color color, double maxTone) {
    final hct = Hct.fromInt(color.toARGB32());
    if (hct.tone <= maxTone) return color;
    return Color(Hct.from(hct.hue, hct.chroma, maxTone).toInt());
  }

  static Color _capOnContainerTone(
    Color foreground,
    Color container,
    double maxTone,
  ) {
    // 仅对常规深色容器（M3 默认 T30）收敛前景；单色等变体使用高明度容器配深色字，保持原样。
    if (Hct.fromInt(container.toARGB32()).tone > _maxDarkContainerToneForCap) {
      return foreground;
    }
    return _capTone(foreground, maxTone);
  }

  static TextScaler composeTextScaler(
    TextScaler platformTextScaler,
    double fontSizeFactor,
  ) {
    if (fontSizeFactor == 1) return platformTextScaler;
    return _AppTextScaler(platformTextScaler, fontSizeFactor);
  }

  /// Meta line under titles/inside cards: timestamps, counts, chapter names.
  ///
  /// Pages used to spell this as `labelSmall.copyWith(fontSize: 12)` in dozens
  /// of ad-hoc places; keep one source so the app's "small grey text" never
  /// drifts.
  static TextStyle? meta(TextTheme tt) => tt.labelSmall?.copyWith(fontSize: 12);

  /// Floating action button label — the two FAB sites used to disagree on
  /// weight and letter spacing.
  static TextStyle? fabLabel(TextTheme tt) =>
      tt.labelLarge?.copyWith(fontSize: 13, fontWeight: FontWeight.w600);

  /// 显式设置文字样式的 FAB 也沿用主题指定的字重和前景色。
  static TextStyle? themedFabLabel(ThemeData theme) =>
      theme.floatingActionButtonTheme.extendedTextStyle ??
      fabLabel(
        theme.textTheme,
      )?.copyWith(color: theme.floatingActionButtonTheme.foregroundColor);
}

@immutable
class _AppTextScaler extends TextScaler {
  final TextScaler platformTextScaler;
  final double fontSizeFactor;

  const _AppTextScaler(this.platformTextScaler, this.fontSizeFactor)
    : assert(fontSizeFactor >= 0);

  @override
  double scale(double fontSize) =>
      platformTextScaler.scale(fontSize) * fontSizeFactor;

  @override
  double get textScaleFactor => scale(1);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _AppTextScaler &&
          other.platformTextScaler == platformTextScaler &&
          other.fontSizeFactor == fontSizeFactor;

  @override
  int get hashCode => Object.hash(platformTextScaler, fontSizeFactor);
}
