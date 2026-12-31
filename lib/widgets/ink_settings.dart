import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import 'app_back_button.dart';
import 'ink_illustration.dart';
import 'ink_panel_screen.dart';
import 'setting_tile_group.dart';

/// 由 AppBar 保留返回键、路由语义和系统安全区。
AppBar settingsAppBar(
  BuildContext context,
  String title, {
  required String slot,
}) {
  final ink = InkTheme.maybeOf(context);
  if (ink == null) {
    return AppBar(leading: AppBackButton.implied(context), title: Text(title));
  }
  return AppBar(
    leading: AppBackButton.implied(context),
    centerTitle: false,
    titleSpacing: AppSpacing.sm,
    shape: Border(bottom: BorderSide(color: ink.border, width: 2)),
    title: Row(
      children: [
        Flexible(
          flex: 0,
          child: Transform.rotate(
            angle: -.05,
            child: CustomPaint(
              painter: InkBrushStroke(ink.solid),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 5, 26, 8),
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: ink.onSolid,
                    height: 1.2,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                    letterSpacing: 3,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: LayoutBuilder(
            builder: (context, space) {
              if (space.maxWidth < 84) return const SizedBox.shrink();
              return Align(
                alignment: Alignment.centerLeft,
                child: CustomPaint(
                  painter: InkPanelScreen(ink.ink, corners: true),
                  child: SizedBox(
                    width: math.min(240, space.maxWidth),
                    height: 46,
                    child: InkIllustration(slot: slot, width: 64, height: 44),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

/// 编号和组名横跨框的上边，插画只取标题后剩下的空间。
class InkSettingsGroup extends StatelessWidget {
  const InkSettingsGroup({
    super.key,
    required this.number,
    required this.title,
    required this.children,
    this.illustration,
  });

  final int number;
  final String title;
  final List<Widget> children;
  final Widget? illustration;

  @override
  Widget build(BuildContext context) {
    final ink = InkTheme.maybeOf(context)!;
    final tt = Theme.of(context).textTheme;
    final height = math.max(
      34.0,
      MediaQuery.textScalerOf(context).scale(15) * 1.4,
    );
    return Stack(
      children: [
        Container(
          margin: EdgeInsets.only(top: height / 2 - 1),
          padding: EdgeInsets.only(top: height / 2 + 2, bottom: 2),
          decoration: BoxDecoration(
            color: ink.paper,
            border: Border.all(color: ink.border, width: 2),
            boxShadow: [
              BoxShadow(color: ink.shadow, offset: const Offset(3, 3)),
            ],
          ),
          child: ListTileTheme.merge(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
            ),
            horizontalTitleGap: 10,
            minLeadingWidth: AppIconSize.lg,
            minTileHeight: kMinInteractiveDimension,
            titleTextStyle: tt.titleMedium?.copyWith(
              color: ink.ink,
              fontWeight: FontWeight.w600,
            ),
            child: SettingTileGroup(showFrame: false, children: children),
          ),
        ),
        Positioned(
          top: 0,
          left: 10,
          right: 10,
          height: height,
          child: IgnorePointer(
            child: Row(
              children: [
                ColoredBox(
                  color: ink.paper,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: Transform(
                      transform: Matrix4.skewX(-.16),
                      alignment: Alignment.center,
                      child: Container(
                        width: 34,
                        height: 23,
                        alignment: Alignment.center,
                        color: ink.solid,
                        child: ExcludeSemantics(
                          child: Text(
                            number.toString().padLeft(2, '0'),
                            textScaler: TextScaler.noScaling,
                            style: tt.titleSmall?.copyWith(
                              color: ink.onSolid,
                              fontWeight: FontWeight.w900,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Flexible(
                  flex: 0,
                  child: ColoredBox(
                    color: ink.paper,
                    child: Padding(
                      padding: const EdgeInsets.only(
                        left: 3,
                        right: AppSpacing.sm,
                      ),
                      child: Semantics(
                        header: true,
                        child: Text(
                          title,
                          maxLines: 1,
                          style: tt.titleMedium?.copyWith(
                            color: ink.ink,
                            fontSize: 15,
                            height: 1.2,
                            letterSpacing: .6,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, space) {
                      if (space.maxWidth < 40) return const SizedBox.shrink();
                      return Align(
                        alignment: Alignment.centerRight,
                        child: ColoredBox(
                          color: ink.paper,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: illustration != null && space.maxWidth >= 60
                                ? illustration!
                                : CustomPaint(
                                    painter: _Hatching(ink.ink),
                                    size: const Size(22, 9),
                                  ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 和 SwitchListTile 一样让整行响应，开关自身仍可拖动，仅行获得键盘焦点。
class SettingsSwitchTile extends StatelessWidget {
  const SettingsSwitchTile({
    super.key,
    required this.secondary,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final Widget secondary;
  final Widget title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ink = InkTheme.maybeOf(context);
    if (ink == null) {
      return SwitchListTile(
        secondary: secondary,
        title: title,
        value: value,
        onChanged: onChanged,
      );
    }
    return MergeSemantics(
      child: ListTile(
        leading: secondary,
        title: title,
        onTap: () => onChanged(!value),
        trailing: ExcludeFocus(
          child: Transform(
            transform: Matrix4.skewX(-.14),
            alignment: Alignment.center,
            child: Switch(
              value: value,
              onChanged: onChanged,
              thumbIcon: WidgetStateProperty.fromMap({
                WidgetState.selected: Icon(AppGlyph.check, color: ink.ink),
                WidgetState.any: null,
              }),
            ),
          ),
        ),
      ),
    );
  }
}

/// 宽度不足时选择器另起一行，避免大字号把标题压成单字竖列。
class SettingsChoiceTile extends StatelessWidget {
  const SettingsChoiceTile({
    super.key,
    required this.leading,
    required this.title,
    required this.trailing,
  });

  final Widget leading;
  final Widget title;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    if (InkTheme.maybeOf(context) == null) {
      return ListTile(leading: leading, title: title, trailing: trailing);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 6,
      ),
      child: DefaultTextStyle.merge(
        style: ListTileTheme.of(context).titleTextStyle,
        child: OverflowBar(
          alignment: MainAxisAlignment.spaceBetween,
          overflowAlignment: OverflowBarAlignment.end,
          spacing: AppSpacing.sm,
          overflowSpacing: AppSpacing.xs,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                leading,
                const SizedBox(width: 10),
                Flexible(child: title),
              ],
            ),
            trailing,
          ],
        ),
      ),
    );
  }
}

class InkSettingsWarning extends StatelessWidget {
  const InkSettingsWarning({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ink = InkTheme.maybeOf(context)!;
    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.sm),
      decoration: BoxDecoration(
        border: Border.all(color: ink.border, width: 1.6),
      ),
      child: Stack(
        children: [
          child,
          Positioned(
            top: 0,
            bottom: 0,
            left: 0,
            width: 7,
            child: IgnorePointer(
              child: CustomPaint(painter: _Hatching(ink.ink)),
            ),
          ),
        ],
      ),
    );
  }
}

class _Hatching extends CustomPainter {
  const _Hatching(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..strokeWidth = 2;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var x = -size.height; x < size.width; x += 5) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), pen);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Hatching oldDelegate) => color != oldDelegate.color;
}
