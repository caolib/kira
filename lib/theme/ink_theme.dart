import 'package:flutter/material.dart';

import 'app_glyph.dart';
import 'app_typography.dart';

/// 正文和图片沿用原主题，工具栏和阅读面板从边界外获取应用主题。
class ReaderTheme extends StatelessWidget {
  const ReaderTheme({super.key, required this.child});

  final Widget child;

  /// 从当前阅读路由内打开设置、目录和菜单，避免捕获正文的配色和选区样式。
  static BuildContext panelContextOf(BuildContext context) =>
      context.getElementForInheritedWidgetOfExactType<_ReaderBoundary>() ??
      context;

  /// 仅漫绘工具栏订阅外层界面主题，默认风格继续使用各阅读组件原有的局部主题。
  static ThemeData toolbarThemeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ReaderBoundary>()?.inkTheme ??
      Theme.of(context);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = theme.extension<InkTheme>();
    final base = ink?.original ?? theme;
    final selection = base.textSelectionTheme;
    // MaterialApp 将文本选择样式放在 Navigator 上方，单独覆盖 Theme 不会恢复它。
    return _ReaderBoundary(
      inkTheme: ink == null ? null : theme,
      child: Theme(
        data: base,
        child: DefaultSelectionStyle(
          cursorColor: selection.cursorColor ?? base.colorScheme.primary,
          selectionColor:
              selection.selectionColor ??
              base.colorScheme.primary.withValues(alpha: 0.4),
          child: child,
        ),
      ),
    );
  }
}

class _ReaderBoundary extends InheritedWidget {
  const _ReaderBoundary({required this.inkTheme, required super.child});

  final ThemeData? inkTheme;

  @override
  bool updateShouldNotify(_ReaderBoundary oldWidget) =>
      inkTheme != oldWidget.inkTheme;
}

// iOS 和 macOS 上的自适应开关默认会清空 Material 配色。保留平台外形和墨线颜色。
class _InkSwitchAdaptation extends Adaptation<SwitchThemeData> {
  const _InkSwitchAdaptation();

  @override
  SwitchThemeData adapt(ThemeData theme, SwitchThemeData defaultValue) =>
      defaultValue;
}

/// 浏览界面和阅读面板使用墨线。正文通过 [originalOf] 取回同一明暗模式下的应用主题。
@immutable
class InkTheme extends ThemeExtension<InkTheme> {
  const InkTheme._({
    required this.original,
    required this.paper,
    required this.ink,
    required this.secondary,
    required this.solid,
    required this.onSolid,
    required this.border,
    required this.shadow,
    required this.danger,
    required this.warning,
    required this.success,
    required this.info,
  });

  final ThemeData original;
  final Color paper;
  final Color ink;
  final Color secondary;
  final Color solid;
  final Color onSolid;
  final Color border;
  final Color shadow;

  // 仅用于状态标记和危险操作，控件选中态、面板和线稿仍用灰阶。
  final Color danger;
  final Color warning;
  final Color success;
  final Color info;

  ButtonStyle get dangerButtonStyle =>
      FilledButton.styleFrom(backgroundColor: danger, foregroundColor: paper);

  RoundedRectangleBorder get fabShape =>
      RoundedRectangleBorder(side: BorderSide(color: border, width: 2));

  static InkTheme? maybeOf(BuildContext context) =>
      Theme.of(context).extension<InkTheme>();

  static ThemeData originalOf(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<InkTheme>()?.original ?? theme;
  }

  static ThemeData apply(ThemeData base) {
    if (base.extension<InkTheme>() != null) return base;
    final dark = base.brightness == Brightness.dark;
    final paper = dark ? const Color(0xFF171717) : Colors.white;
    const blackInk = Color(0xFF090909);
    return InkTheme._(
      original: base,
      paper: paper,
      ink: dark ? const Color(0xFFD2D2D2) : blackInk,
      secondary: dark ? const Color(0xFFABABAB) : const Color(0xFF464646),
      solid: dark ? const Color(0xFFB5B5B5) : blackInk,
      onSolid: paper,
      border: dark ? const Color(0xFF898989) : blackInk,
      shadow: dark ? const Color(0xFF525252) : blackInk,
      danger: dark ? const Color(0xFFFF9482) : const Color(0xFFA52D20),
      warning: dark ? const Color(0xFFF2BA60) : const Color(0xFF855000),
      success: dark ? const Color(0xFF83D1A5) : const Color(0xFF20613F),
      info: dark ? const Color(0xFF8ABFE8) : const Color(0xFF215886),
    )._build();
  }

  ColorScheme _scheme() {
    final dark = original.brightness == Brightness.dark;
    final tint = dark ? const Color(0xFF232323) : const Color(0xFFF7F7F7);
    final wash = dark ? const Color(0xFF313131) : const Color(0xFFEEEEEE);
    return ColorScheme(
      brightness: original.brightness,
      primary: solid,
      onPrimary: onSolid,
      primaryContainer: wash,
      onPrimaryContainer: ink,
      secondary: secondary,
      onSecondary: paper,
      secondaryContainer: wash,
      onSecondaryContainer: ink,
      tertiary: solid,
      onTertiary: onSolid,
      tertiaryContainer: wash,
      onTertiaryContainer: ink,
      error: danger,
      onError: paper,
      errorContainer: wash,
      onErrorContainer: danger,
      surface: paper,
      onSurface: ink,
      onSurfaceVariant: secondary,
      surfaceDim: dark ? paper : wash,
      surfaceBright: dark ? tint : paper,
      surfaceContainerLowest: paper,
      surfaceContainerLow: tint,
      surfaceContainer: tint,
      surfaceContainerHigh: wash,
      surfaceContainerHighest: wash,
      outline: border,
      outlineVariant: dark ? const Color(0xFF535353) : const Color(0xFFB0B0B0),
      shadow: shadow,
      scrim: Colors.black,
      inverseSurface: solid,
      onInverseSurface: onSolid,
      inversePrimary: onSolid,
      surfaceTint: Colors.transparent,
    );
  }

  ThemeData _build() {
    final scheme = _scheme();
    final text = original.textTheme.apply(bodyColor: ink, displayColor: ink);
    final line = BorderSide(color: border, width: 1.5);
    final frame = RoundedRectangleBorder(side: line);
    const square = RoundedRectangleBorder();
    const flat = WidgetStatePropertyAll(0.0);
    const button = ButtonStyle(
      shape: WidgetStatePropertyAll(square),
      elevation: flat,
    );
    final outline = button.copyWith(
      side: WidgetStateProperty.fromMap({
        WidgetState.disabled: BorderSide(color: ink.withValues(alpha: 0.25)),
        WidgetState.any: line,
      }),
    );
    // 禁用状态交回 Material 按灰阶色板处理，保留控件自身的反馈。
    WidgetStateProperty<Color?> toggle(Color active, Color idle) =>
        WidgetStateProperty.fromMap({
          WidgetState.disabled: null,
          WidgetState.selected: active,
          WidgetState.any: idle,
        });

    return original.copyWith(
      adaptations: [
        ...original.adaptationMap.values,
        const _InkSwitchAdaptation(),
      ],
      extensions: [...original.extensions.values, this],
      colorScheme: scheme,
      primaryColor: solid,
      primaryColorDark: scheme.brightness == Brightness.dark ? paper : solid,
      primaryColorLight: scheme.brightness == Brightness.light ? paper : solid,
      secondaryHeaderColor: scheme.secondaryContainer,
      canvasColor: paper,
      scaffoldBackgroundColor: paper,
      cardColor: paper,
      shadowColor: Colors.transparent,
      applyElevationOverlayColor: false,
      dividerColor: scheme.outlineVariant,
      hintColor: secondary,
      unselectedWidgetColor: secondary,
      iconTheme: original.iconTheme.copyWith(color: ink),
      primaryIconTheme: original.primaryIconTheme.copyWith(color: onSolid),
      textTheme: text,
      primaryTextTheme: original.primaryTextTheme.apply(
        bodyColor: onSolid,
        displayColor: onSolid,
      ),
      appBarTheme: original.appBarTheme.copyWith(
        backgroundColor: paper,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: original.cardTheme.copyWith(
        color: paper,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: frame,
      ),
      searchBarTheme: original.searchBarTheme.copyWith(
        elevation: flat,
        backgroundColor: WidgetStatePropertyAll(paper),
        shape: const WidgetStatePropertyAll(square),
        side: WidgetStateProperty.fromMap({
          WidgetState.focused: line.copyWith(width: 2.5),
          WidgetState.any: line,
        }),
      ),
      searchViewTheme: SearchViewThemeData(
        backgroundColor: paper,
        elevation: 0,
        shape: square,
        side: line,
      ),
      inputDecorationTheme: const InputDecorationThemeData(
        border: OutlineInputBorder(borderRadius: BorderRadius.zero),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: ink,
        selectionHandleColor: solid,
        selectionColor: solid.withValues(alpha: 0.24),
      ),
      chipTheme: ChipThemeData(
        elevation: 0,
        pressElevation: 0,
        shape: square,
        backgroundColor: paper,
        selectedColor: scheme.secondaryContainer,
        secondarySelectedColor: scheme.secondaryContainer,
        checkmarkColor: ink,
        side: WidgetStateBorderSide.fromMap({
          WidgetState.disabled: BorderSide(color: scheme.outlineVariant),
          WidgetState.selected: line.copyWith(width: 2.5),
          WidgetState.any: line.copyWith(width: 1),
        }),
      ),
      filledButtonTheme: const FilledButtonThemeData(style: button),
      textButtonTheme: const TextButtonThemeData(style: button),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: button.copyWith(side: outline.side),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(style: outline),
      iconButtonTheme: const IconButtonThemeData(style: button),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        shape: fabShape,
        backgroundColor: paper,
        foregroundColor: ink,
        extendedTextStyle: AppTypography.fabLabel(
          text,
        )?.copyWith(color: ink, fontWeight: FontWeight.w900),
        elevation: 0,
        disabledElevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        selectedIcon: const Icon(AppGlyph.check),
        style: outline.copyWith(
          foregroundColor: toggle(onSolid, ink),
          backgroundColor: toggle(solid, paper),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: square,
        fillColor: toggle(solid, paper),
        checkColor: WidgetStatePropertyAll(onSolid),
      ),
      radioTheme: RadioThemeData(fillColor: toggle(solid, border)),
      switchTheme: SwitchThemeData(
        thumbColor: toggle(onSolid, border),
        trackColor: toggle(solid, paper),
        trackOutlineColor: toggle(solid, border),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          elevation: flat,
          shape: const WidgetStatePropertyAll(square),
          side: WidgetStatePropertyAll(line),
          backgroundColor: WidgetStatePropertyAll(paper),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: paper,
        elevation: 0,
        shape: frame,
      ),
      dialogTheme: original.dialogTheme.copyWith(
        backgroundColor: paper,
        elevation: 0,
        shape: frame,
      ),
      bottomSheetTheme: original.bottomSheetTheme.copyWith(
        backgroundColor: paper,
        modalBackgroundColor: paper,
        elevation: 0,
        modalElevation: 0,
        dragHandleColor: border,
        shape: Border(top: line),
      ),
      snackBarTheme: original.snackBarTheme.copyWith(
        backgroundColor: solid,
        contentTextStyle: text.bodyMedium?.copyWith(color: onSolid),
        actionTextColor: onSolid,
        closeIconColor: onSolid,
        elevation: 0,
        shape: square,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: solid),
        textStyle: text.bodySmall?.copyWith(color: onSolid),
      ),
    );
  }

  @override
  InkTheme copyWith({
    ThemeData? original,
    Color? paper,
    Color? ink,
    Color? secondary,
    Color? solid,
    Color? onSolid,
    Color? border,
    Color? shadow,
    Color? danger,
    Color? warning,
    Color? success,
    Color? info,
  }) => InkTheme._(
    original: original ?? this.original,
    paper: paper ?? this.paper,
    ink: ink ?? this.ink,
    secondary: secondary ?? this.secondary,
    solid: solid ?? this.solid,
    onSolid: onSolid ?? this.onSolid,
    border: border ?? this.border,
    shadow: shadow ?? this.shadow,
    danger: danger ?? this.danger,
    warning: warning ?? this.warning,
    success: success ?? this.success,
    info: info ?? this.info,
  );

  @override
  InkTheme lerp(InkTheme? other, double t) {
    if (other == null || identical(this, other)) return this;
    return InkTheme._(
      original: ThemeData.lerp(original, other.original, t),
      paper: Color.lerp(paper, other.paper, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      solid: Color.lerp(solid, other.solid, t)!,
      onSolid: Color.lerp(onSolid, other.onSolid, t)!,
      border: Color.lerp(border, other.border, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      success: Color.lerp(success, other.success, t)!,
      info: Color.lerp(info, other.info, t)!,
    );
  }
}
