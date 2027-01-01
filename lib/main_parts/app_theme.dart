part of '../main.dart';

/// 由系统 [CorePalettes] 构建 Flutter 的 [ColorScheme]。
///
/// 色调映射遵循 Material 3 的 `Scheme.lightFromCorePalette` /
/// `Scheme.darkFromCorePalette`；`surfaceContainer*` 档位由中性色调
/// 推导，与 fromSeed 的梯度保持一致的明暗关系。
ColorScheme _dynamicColorScheme(CorePalettes palette, Brightness brightness) {
  final light = brightness == Brightness.light;
  final p = palette.primary;
  final s = palette.secondary;
  final t = palette.tertiary;
  final n = palette.neutral;
  final nv = palette.neutralVariant;

  // 标准错误色（与 CorePalette 的固定 error 色调一致：hue 25, chroma 84）。
  final e = TonalPalette.of(25, 84);
  int tone(TonalPalette palette, int lightTone, int darkTone) =>
      palette.get(light ? lightTone : darkTone);
  final surfaceTone = tone(n, 98, 6);
  Color container(int neutralToneLight, int neutralToneDark) =>
      Color(tone(n, neutralToneLight, neutralToneDark));

  return ColorScheme(
    brightness: brightness,
    primary: Color(tone(p, 40, 80)),
    onPrimary: Color(tone(p, 100, 20)),
    primaryContainer: Color(tone(p, 90, 30)),
    onPrimaryContainer: Color(tone(p, 10, 90)),
    secondary: Color(tone(s, 40, 80)),
    onSecondary: Color(tone(s, 100, 20)),
    secondaryContainer: Color(tone(s, 90, 30)),
    onSecondaryContainer: Color(tone(s, 10, 90)),
    tertiary: Color(tone(t, 40, 80)),
    onTertiary: Color(tone(t, 100, 20)),
    tertiaryContainer: Color(tone(t, 90, 30)),
    onTertiaryContainer: Color(tone(t, 10, 90)),
    error: Color(tone(e, 40, 80)),
    onError: Color(tone(e, 100, 20)),
    errorContainer: Color(tone(e, 90, 30)),
    onErrorContainer: Color(tone(e, 10, 90)),
    surface: Color(surfaceTone),
    onSurface: Color(tone(n, 10, 90)),
    surfaceDim: container(87, 11),
    surfaceBright: container(98, 24),
    surfaceContainerLowest: container(100, 4),
    surfaceContainerLow: container(96, 10),
    surfaceContainer: container(94, 12),
    surfaceContainerHigh: container(92, 17),
    surfaceContainerHighest: container(90, 22),
    onSurfaceVariant: Color(tone(nv, 30, 80)),
    outline: Color(tone(nv, 50, 60)),
    outlineVariant: Color(tone(nv, 80, 30)),
    shadow: Color(tone(n, 0, 0)),
    scrim: Color(tone(n, 0, 0)),
    inverseSurface: Color(tone(n, 20, 90)),
    onInverseSurface: Color(tone(n, 95, 20)),
    inversePrimary: Color(tone(p, 80, 40)),
    surfaceTint: Color(tone(p, 40, 80)),
  );
}

ColorScheme _buildColorScheme(
  ThemeSettings settings,
  Brightness brightness,
  CorePalettes? dynamicPalette,
) {
  final seedColor = settings.themeOption.seedColor;
  var colorScheme = ColorScheme.fromSeed(
    seedColor: seedColor,
    brightness: brightness,
    dynamicSchemeVariant: settings.themeVariant,
  );

  final useDynamicColor =
      AppPlatform.supportsDynamicColor && settings.useDynamicColor;
  if (useDynamicColor && dynamicPalette != null) {
    colorScheme = _dynamicColorScheme(dynamicPalette, brightness);
  }

  // 修复“彩虹”等变体会固定生成独立色相（例如粉色）且不随主题色变化的背景问题
  if (settings.themeVariant == DynamicSchemeVariant.rainbow &&
      !useDynamicColor) {
    final standardScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
    );
    colorScheme = colorScheme.copyWith(
      surface: standardScheme.surface,
      surfaceDim: standardScheme.surfaceDim,
      surfaceBright: standardScheme.surfaceBright,
      surfaceContainerLowest: standardScheme.surfaceContainerLowest,
      surfaceContainerLow: standardScheme.surfaceContainerLow,
      surfaceContainer: standardScheme.surfaceContainer,
      surfaceContainerHigh: standardScheme.surfaceContainerHigh,
      surfaceContainerHighest: standardScheme.surfaceContainerHighest,
      onSurface: standardScheme.onSurface,
      onSurfaceVariant: standardScheme.onSurfaceVariant,
    );
  }

  // AMOLED 纯黑模式：暗色下把背景/表面压到纯黑，省电且无拖影。
  if (brightness == Brightness.dark && settings.amoledDark) {
    const black = Color(0xFF000000);
    colorScheme = colorScheme.copyWith(
      surface: black,
      surfaceDim: black,
      surfaceContainerLowest: black,
      surfaceContainerLow: black,
      surfaceContainer: black,
    );
  }

  // 暗色分层与前景收敛：M3 的 surfaceBright 是 T24（最高浮层色阶），铺在 T6 的
  // 页面背景上比底部导航栏（surfaceContainer T12）还亮 12 档，降到 T17 让卡片
  // 不泛白；同时把 T90/T80 的全局文字色阶同步收敛到柔和档，褪去暗光下的刺眼感。
  if (brightness == Brightness.dark) {
    colorScheme = AppTypography.softenDarkColorScheme(
      colorScheme.copyWith(surfaceBright: colorScheme.surfaceContainerHigh),
    );
  }
  return colorScheme;
}

ThemeData _buildTheme(
  UserManager user,
  Brightness brightness,
  CorePalettes? dynamicPalette,
) {
  final settings = user.theme;
  final colorScheme = _buildColorScheme(settings, brightness, dynamicPalette);
  final appFont = settings.appFontFamily;
  final desktopFont = user.desktopFontFamily;

  String? resolvedFont;
  if (appFont.isNotEmpty) {
    resolvedFont = appFont;
  } else if (isDesktop && desktopFont.isNotEmpty) {
    resolvedFont = desktopFont;
  }

  // RikkaHub 式背景分层：亮色下页面背景用 surfaceContainer（比卡片的
  // surfaceBright 深 4 档色调），阴影关掉也靠纯色对比区分层级；暗色下
  // surface(T6) 与 surfaceBright(T24) 本就差 18 档，保持默认。
  final pageColor = brightness == Brightness.light
      ? colorScheme.surfaceContainer
      : colorScheme.surface;

  final controlSide = WidgetStateProperty.resolveWith<BorderSide>(
    (states) => BorderSide(
      color: states.contains(WidgetState.disabled)
          ? colorScheme.onSurface.withValues(alpha: 0.12)
          : controlOutlineColor(colorScheme),
    ),
  );
  final base = ThemeData(
    colorScheme: colorScheme,
    useMaterial3: true,
    scaffoldBackgroundColor: pageColor,
    iconTheme: brightness == Brightness.dark
        ? IconThemeData(color: colorScheme.onSurface)
        : null,
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(AppGlyph.back),
      closeButtonIconBuilder: (_) => const Icon(AppGlyph.close),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: pageColor,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      clipBehavior: Clip.hardEdge,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.lgR),
      elevation: settings.cardShadowElevation,
      surfaceTintColor: Colors.transparent,
      // 与全应用卡片色统一（SettingTileGroup 等同款）；显式指定颜色的卡片不受影响。
      color: colorScheme.surfaceBright,
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(side: controlSide),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      selectedIcon: const Icon(AppGlyph.check),
      style: ButtonStyle(side: controlSide),
    ),
    searchBarTheme: SearchBarThemeData(
      constraints: const BoxConstraints(
        minWidth: 360,
        maxWidth: 800,
        minHeight: kMinInteractiveDimension,
      ),
      elevation: const WidgetStatePropertyAll(0),
      side: WidgetStatePropertyAll(
        BorderSide(color: colorScheme.outline.withValues(alpha: 0.5)),
      ),
    ),
    // 组件级圆角阶梯：卡片 lg(16) / 对话框与弹层 xl(20)。弹层外观统一由
    // AppSheet / showAppSheet 承载，这里兜底所有直接用系统组件的调用点。
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: AppRadius.xlR),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      constraints: BoxConstraints(maxWidth: AppSheet.maxWidth),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      clipBehavior: Clip.antiAlias,
    ),
    // SnackBar 与自定义 Toast 同为“悬浮圆角条”观感，避免两套通知皮。
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: AppRadius.mdR),
    ),
    fontFamily: resolvedFont,
  );
  // 两种风格共用同一份原主题，阅读路由可取回当前明暗模式下的完整设置。
  return settings.interfaceStyle == InterfaceStyle.ink
      ? InkTheme.apply(base)
      : base;
}
