part of '../update_timeline_sheet.dart';

/// 首日只是基准，不画 0 天柱。滚动原点在最右，时间仍从左到右。
class _IntervalChart extends StatefulWidget {
  const _IntervalChart({
    super.key,
    required this.days,
    required this.selected,
    required this.elapsedDays,
    required this.onSelected,
  });

  final List<UpdateDay> days;
  final UpdateDay selected;
  final int? elapsedDays;
  final ValueChanged<UpdateDay> onSelected;

  @override
  State<_IntervalChart> createState() => _IntervalChartState();
}

class _IntervalChartState extends State<_IntervalChart> {
  final _scroll = ScrollController();

  // 同一页共用线性比例，不随横滑缩放。超过中间值三倍的长间隔用断口表示，
  // 天数标签、读屏和平均值始终使用原始数据。
  int get _count =>
      widget.days.length - 1 + (widget.elapsedDays == null ? 0 : 1);
  late final int _ceiling = _scaleCeiling(widget.days);

  int _scaleCeiling(List<UpdateDay> days) {
    final values = days.skip(1).map((day) => day.intervalDays!).toList()
      ..sort();
    final tallest = math.max(values.last, widget.elapsedDays ?? 0);
    return math.min(tallest, 3 * values[(values.length - 1) ~/ 2]);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(KeyEvent event, double width) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final days = widget.days;
    final index = days.indexOf(widget.selected);
    final next = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => math.max(1, index - 1),
      LogicalKeyboardKey.arrowRight => math.min(days.length - 1, index + 1),
      LogicalKeyboardKey.home => 1,
      LogicalKeyboardKey.end => days.length - 1,
      _ => null,
    };
    if (next == null) return KeyEventResult.ignored;
    final offset = (_count - next) * width;
    final position = _scroll.position;
    final target =
        next == days.length - 1 && position.viewportDimension >= 2 * width
        ? 0.0
        : position.pixels.clamp(
            offset + width - position.viewportDimension,
            offset,
          );
    if (target != position.pixels) _scroll.jumpTo(target);
    widget.onSelected(days[next]);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textSize = MediaQuery.textScalerOf(
      context,
    ).scale(AppTypography.meta(theme.textTheme)!.fontSize!);
    final count = _count;
    final plotHeight = count == 1 ? 56.0 : 104.0;
    final labelHeight = textSize * 2 + AppSpacing.xs;
    // 基准日没有柱子；其余列共用话数行，横滑时日期和选中线不跳动。
    final chapterHeight =
        widget.days.skip(1).any((day) => day.chapters.length > 1)
        ? textSize * 1.5
        : 0.0;
    final chartHeight =
        plotHeight + labelHeight * 2 + chapterHeight + AppSpacing.sm;
    return LayoutBuilder(
      builder: (context, constraints) {
        final minWidth = math.max(kMinInteractiveDimension, textSize * 4);
        final visible = (constraints.maxWidth / minWidth).floor().clamp(
          1,
          count,
        );
        final width = constraints.maxWidth / visible;
        final gutter = visible < count ? AppSpacing.md : 0.0;
        final columns = ListView.builder(
          key: const ValueKey('timeline-chart'),
          controller: _scroll,
          reverse: true,
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.only(bottom: gutter),
          itemExtent: width,
          itemCount: count,
          itemBuilder: (context, index) => _column(
            context,
            index == 0 && widget.elapsedDays != null
                ? null
                : widget.days[count - index],
            plotHeight,
            labelHeight,
            chapterHeight,
          ),
        );
        return Focus(
          autofocus: true,
          onKeyEvent: (_, event) => _onKey(event, width),
          child: SizedBox(
            height: chartHeight + gutter,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(
                context,
              ).copyWith(scrollbars: false),
              child: columns,
            ),
          ),
        );
      },
    );
  }

  Widget _column(
    BuildContext context,
    UpdateDay? day,
    double plotHeight,
    double labelHeight,
    double chapterHeight,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final l10n = AppLocalizations.of(context)!;
    final selected = day == widget.selected;
    final interval = day?.intervalDays ?? widget.elapsedDays!;
    final chapterLabel = day != null && day.chapters.length > 1
        ? l10n.timelineChapters(day.chapters.length)
        : null;
    final label = day == null
        ? l10n.timelineSinceLatest(interval)
        : [
            _dateLabel(day),
            l10n.timelineInterval(interval),
            ?chapterLabel,
          ].join(' · ');
    final height = plotHeight * math.min(interval / _ceiling, 1.0);
    final fill = selected
        ? cs.primary
        : Color.lerp(cs.surfaceContainerLow, cs.primary, 0.68)!;
    final mark = SizedBox(
      key: ValueKey('timeline-mark-${day?.key ?? 'elapsed'}'),
      width: AppSpacing.lg,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: day == null ? null : fill,
          border: day == null ? Border.all(color: cs.primary, width: 2) : null,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.xs),
          ),
        ),
      ),
    );
    final select = day == null ? null : () => widget.onSelected(day);
    return Semantics(
      key: ValueKey('timeline-bar-${day?.key ?? 'elapsed'}'),
      label: label,
      button: day != null,
      selected: day == null ? null : selected,
      excludeSemantics: true,
      onTap: select,
      child: Tooltip(
        message: label,
        child: InkWell(
          // 整张图只占一个 Tab 停靠点，左右方向键逐柱选择。
          canRequestFocus: false,
          borderRadius: AppRadius.resolve(context, AppRadius.smR),
          onTap: select,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              SizedBox(
                height: labelHeight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$interval',
                    style: tt.labelLarge?.copyWith(
                      color: cs.onSurface,
                      fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                    ),
                  ),
                ),
              ),
              if (interval > _ceiling)
                ClipPath(clipper: const _BarBreak(), child: mark)
              else
                mark,
              const Divider(height: 1, thickness: 1),
              SizedBox(
                height: labelHeight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    day == null
                        ? l10n.timelineUntilNow
                        : '${day.date.month.toString().padLeft(2, '0')}-${day.date.day.toString().padLeft(2, '0')}',
                    style: AppTypography.meta(tt)?.copyWith(
                      fontSize: 11,
                      color: selected ? cs.onSurface : cs.onSurfaceVariant,
                      fontWeight: selected
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                ),
              ),
              if (chapterHeight > 0)
                SizedBox(
                  height: chapterHeight,
                  child: chapterLabel == null
                      ? null
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            chapterLabel.replaceFirst(' ', ''),
                            style: AppTypography.meta(tt)?.copyWith(
                              color: cs.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                ),
              SizedBox(
                height: AppSpacing.xs,
                width: AppSpacing.xl,
                child: selected
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          color: cs.primary,
                          borderRadius: AppRadius.fullR,
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 透明斜切口，悬停、深色和纯黑主题下都透出实际背景。
class _BarBreak extends CustomClipper<Path> {
  const _BarBreak();

  @override
  Path getClip(Size size) {
    final w = size.width;
    final y = size.height * 0.3;
    const gap = AppSpacing.xs;
    return Path()
      ..addRect(Offset.zero & size)
      ..fillType = PathFillType.evenOdd
      ..moveTo(0, y)
      ..lineTo(w, y - gap * 2)
      ..lineTo(w, y - gap)
      ..lineTo(0, y + gap)
      ..close();
  }

  @override
  bool shouldReclip(_BarBreak oldClipper) => false;
}
