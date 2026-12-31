part of '../profile_page.dart';

enum _Panel {
  general('nib'),
  data('stack'),
  about('comet');

  const _Panel(this.art);
  final String art;
}

class _ProfileGroup extends StatelessWidget {
  const _ProfileGroup({required this.panel, required this.children});

  final _Panel panel;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ink = InkTheme.maybeOf(context);
    if (ink == null) return SettingTileGroup(children: children);
    final l10n = AppLocalizations.of(context)!;
    return InkSettingsGroup(
      number: panel.index + 1,
      title: switch (panel) {
        _Panel.general => l10n.profilePreferencesGroup,
        _Panel.data => l10n.profileReadingDataGroup,
        _Panel.about => l10n.profileMessagesAboutGroup,
      },
      illustration: _print(ink, panel.art, 42, 32),
      children: children,
    );
  }
}

class _AppearanceTitle extends StatelessWidget {
  const _AppearanceTitle(this.l10n);
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final title = Text(l10n.appearanceTitle);
      if (constraints.maxWidth < MediaQuery.textScalerOf(context).scale(108)) {
        return title;
      }
      final ink = InkTheme.maybeOf(context)!;
      return Row(
        children: [
          title,
          const Spacer(),
          Transform.rotate(
            angle: -.085,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: ink.paper,
                border: Border.all(color: ink.border, width: 1.5),
                boxShadow: [
                  BoxShadow(color: ink.shadow, offset: const Offset(1, 1)),
                ],
              ),
              child: Text(
                l10n.appearanceInterfaceStyleInk,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: ink.ink,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _AccountBalloon extends StatelessWidget {
  const _AccountBalloon({
    super.key,
    required this.name,
    required this.avatar,
    required this.onTap,
    required this.ink,
  });

  final String name;
  final String? avatar;
  final VoidCallback onTap;
  final InkTheme ink;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium;
    final em = MediaQuery.textScalerOf(context).scale(style?.fontSize ?? 16);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // 留出头像、箭头、气泡边距以及「未登录」三字的字距。
            final cat = (constraints.maxWidth - 116 - 3 * em).clamp(0.0, 150.0);
            return ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 80),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 8, 24, 8),
                      child: Transform.rotate(
                        angle: -.052,
                        child: CustomPaint(
                          painter: _BalloonOutline(ink),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                              vertical: AppSpacing.md,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AccountAvatar(avatar: avatar, radius: 12),
                                const SizedBox(width: AppSpacing.sm),
                                Flexible(
                                  child: Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: style?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right,
                                  size: AppIconSize.lg,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (cat >= 60)
                    CustomPaint(
                      painter: _PanelScreen(ink),
                      child: _print(ink, 'reader', cat, cat * 84 / 160),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 原稿中黑白分别表示墨和纸，两种颜色都要随夜间模式切换。
Widget _print(InkTheme ink, String art, double width, double height) =>
    SvgPicture.asset(
      'assets/ink/$art.svg',
      width: width,
      height: height,
      alignment: Alignment.bottomLeft,
      excludeFromSemantics: true,
      colorMapper: _PrintColors(ink.ink, ink.paper),
    );

class _PrintColors extends ColorMapper {
  const _PrintColors(this.ink, this.paper);
  final Color ink;
  final Color paper;

  @override
  Color substitute(
    String? id,
    String elementName,
    String attributeName,
    Color color,
  ) => color == Colors.white ? paper : ink;

  @override
  bool operator ==(Object other) =>
      other is _PrintColors && other.ink == ink && other.paper == paper;

  @override
  int get hashCode => Object.hash(ink, paper);
}

class _PanelScreen extends CustomPainter {
  const _PanelScreen(this.ink);
  final InkTheme ink;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint();
    final mask = Path()
      ..addPolygon([
        Offset(0, .6 * h),
        Offset(.26 * w, .18 * h),
        Offset(.84 * w, 0),
        Offset(w, .72 * h),
        Offset(.4 * w, h),
      ], true);
    canvas.save();
    canvas.clipPath(mask);
    canvas.drawPoints(
      PointMode.points,
      [
        for (double y = 2; y < h; y += 3.6)
          for (double x = 2; x < w; x += 3.6) Offset(x, y),
      ],
      paint
        ..color = ink.ink.withValues(alpha: .35)
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.25,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PanelScreen old) => old.ink != ink;
}

class _BalloonOutline extends CustomPainter {
  const _BalloonOutline(this.ink);
  final InkTheme ink;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final outline = Path()
      ..moveTo(w, h * .48)
      ..cubicTo(w, -h * .18, 0, -h * .13, 0, h * .52)
      ..cubicTo(0, 1.12 * h, .79 * w, 1.13 * h, w - 6, .73 * h)
      ..lineTo(w + 19, .8 * h)
      ..close();
    final paint = Paint()..color = ink.paper;
    canvas.drawPath(outline, paint);
    canvas.drawPath(
      outline,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round
        ..color = ink.ink,
    );
  }

  @override
  bool shouldRepaint(_BalloonOutline old) => old.ink != ink;
}
