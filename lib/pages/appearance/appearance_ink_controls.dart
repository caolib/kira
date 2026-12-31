part of '../appearance_page.dart';

class _InkStyleSamples extends StatelessWidget {
  const _InkStyleSamples({required this.onChanged});

  final ValueChanged<InterfaceStyle> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ink = InkTheme.maybeOf(context)!;
    final theme = Theme.of(context);
    Widget sample(InterfaceStyle style, String label) {
      final selected = style == InterfaceStyle.ink;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: Material(
            color: ink.paper,
            shape: RoundedRectangleBorder(
              side: BorderSide(
                color: selected ? ink.solid : theme.dividerColor,
                width: selected ? 2.5 : 1,
              ),
            ),
            child: InkWell(
              onTap: () => onChanged(style),
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: CustomPaint(
                              painter: _SamplePage(ink, style),
                              child: SizedBox(
                                width: 168,
                                height: 74,
                                child: selected
                                    ? const Align(
                                        alignment: Alignment(-.63, -.1),
                                        child: InkIllustration(
                                          slot: 'appearance/1',
                                          width: 81,
                                          height: 47,
                                        ),
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          label,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: selected
                                ? FontWeight.w900
                                : FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: ColoredBox(
                        color: ink.solid,
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: ink.onSolid,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
      child: Row(
        children: [
          sample(InterfaceStyle.standard, l10n.appearanceInterfaceStyleDefault),
          const SizedBox(width: AppSpacing.md),
          sample(InterfaceStyle.ink, l10n.appearanceInterfaceStyleInk),
        ],
      ),
    );
  }
}

/// 两张小样用相同的画布，分别示意圆角图文卡与黑白分镜。
class _SamplePage extends CustomPainter {
  const _SamplePage(this.ink, this.style);
  final InkTheme ink;
  final InterfaceStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint();
    if (style == InterfaceStyle.standard) {
      void block(
        double x,
        double y,
        double w,
        double h,
        Color color,
        double radius,
      ) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(radius),
          ),
          pen..color = color,
        );
      }

      block(0, 0, 168, 74, ink.ink.withValues(alpha: .1), 8);
      block(8, 6, 152, 62, ink.paper, 12);
      final tint = ink.ink.withValues(alpha: .24);
      block(15, 14, 52, 46, tint, 7);
      canvas.drawCircle(const Offset(52, 26), 5, pen..color = ink.paper);
      canvas.drawPath(
        Path()..addPolygon(const [
          Offset(15, 51),
          Offset(30, 32),
          Offset(43, 45),
          Offset(51, 38),
          Offset(67, 51),
          Offset(64, 57),
          Offset(18, 57),
        ], true),
        pen..color = tint,
      );
      block(78, 18, 57, 7, ink.secondary, 4);
      block(78, 31, 68, 4, tint, 2);
      block(78, 39, 49, 4, tint, 2);
      block(78, 50, 31, 7, ink.ink.withValues(alpha: .5), 4);
      return;
    }
    InkPanelScreen(ink.ink).paint(canvas, size);
    final frames = Path()
      ..addPolygon(const [
        Offset(6, 7),
        Offset(116, 3),
        Offset(105, 68),
        Offset(5, 70),
      ], true)
      ..addPolygon(const [
        Offset(122, 3),
        Offset(162, 3),
        Offset(162, 68),
        Offset(111, 68),
      ], true);
    canvas.drawPath(frames, pen..color = ink.paper);
    canvas.drawPath(
      frames,
      pen
        ..color = ink.ink
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke,
    );
    canvas.save();
    canvas.translate(9, 10);
    InkPanelScreen(ink.ink, corners: true).paint(canvas, const Size(94, 50));
    canvas.restore();
    canvas.save();
    canvas.translate(120, 26);
    InkPanelScreen(ink.ink, corners: true).paint(canvas, const Size(39, 39));
    canvas.restore();
    canvas.drawPath(
      Path()
        ..addPolygon(const [
          Offset(0, 59),
          Offset(89, 53),
          Offset(78, 58),
          Offset(98, 56),
          Offset(71, 65),
          Offset(2, 74),
        ], true)
        ..addPolygon(const [
          Offset(127, 13),
          Offset(155, 11),
          Offset(151, 16),
          Offset(125, 18),
        ], true),
      pen..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_SamplePage oldDelegate) =>
      oldDelegate.ink != ink || oldDelegate.style != style;
}

class _InkModeSelector extends StatelessWidget {
  const _InkModeSelector({
    required this.modes,
    required this.value,
    required this.onChanged,
  });
  final List<SelectItem<ThemeMode>> modes;
  final ThemeMode value;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final ink = InkTheme.maybeOf(context)!;
    return SegmentedButton<ThemeMode>(
      showSelectedIcon: false,
      segments: [
        for (final mode in modes)
          ButtonSegment(
            value: mode.value,
            label: Text(
              mode.label,
              style: TextStyle(
                fontWeight: mode.value == value
                    ? FontWeight.w900
                    : FontWeight.w500,
              ),
            ),
          ),
      ],
      selected: {value},
      onSelectionChanged: (values) => onChanged(values.single),
      style: SegmentedButton.styleFrom(
        side: BorderSide(color: ink.border, width: 1.5),
        shape: const RoundedRectangleBorder(),
        selectedBackgroundColor: ink.solid,
        selectedForegroundColor: ink.onSolid,
        foregroundColor: ink.ink,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        minimumSize: const Size(48, 34),
      ),
    );
  }
}

class _InkSlider extends StatelessWidget {
  const _InkSlider({
    required this.icon,
    required this.title,
    required this.valueText,
    required this.slider,
  });

  final IconData icon;
  final String title;
  final String valueText;
  final Slider slider;

  @override
  Widget build(BuildContext context) {
    final ink = InkTheme.maybeOf(context)!;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: tt.titleSmall)),
              const SizedBox(width: AppSpacing.sm),
              Transform.rotate(
                angle: -.05,
                child: Text(
                  valueText,
                  style: tt.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: ink.ink,
                    fontStyle: FontStyle.italic,
                    decoration: TextDecoration.underline,
                    decorationColor: ink.ink,
                    decorationThickness: 2,
                  ),
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: ink.solid,
              inactiveTrackColor: Theme.of(context).dividerColor,
              trackHeight: 5,
              tickMarkShape: SliderTickMarkShape.noTickMark,
            ),
            child: slider,
          ),
        ],
      ),
    );
  }
}
