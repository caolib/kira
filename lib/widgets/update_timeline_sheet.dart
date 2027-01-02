import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../l10n/app_localizations.dart';
import '../models/reader_settings.dart';
import '../models/update_timeline.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/app_logger.dart';
import 'app_sheet.dart';
import 'timeline_item.dart';

part 'update_timeline_sheet_parts/interval_chart.dart';
part 'update_timeline_sheet_parts/min_pages_dialog.dart';

/// 只读当前分组、当前页的原始目录快照。
Future<void> showUpdateTimelineSheet(
  BuildContext context, {
  required UpdateTimeline timeline,
}) {
  final l10n = AppLocalizations.of(context)!;
  final settings = ReaderSettings();
  return showAppSheet<void>(
    context,
    title: timeline.days.isEmpty
        ? l10n.timelineUnavailable
        : l10n.timelineTitle,
    child: ListenableBuilder(
      listenable: settings,
      builder: (context, _) => _TimelineBody(
        timeline: timeline,
        minPages: settings.timelineMinPages,
      ),
    ),
  );
}

String _dateLabel(UpdateDay day) => day.key;

class _SummaryMetrics extends StatelessWidget {
  const _SummaryMetrics({this.average, this.elapsed});

  final String? average;
  final String? elapsed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final metrics = <Widget>[
      if (average case final value?)
        _Metric(
          label: l10n.timelinePageAverage,
          value: value,
          highlight: RegExp(r'\d+(?:\.\d+)?'),
        ),
      if (elapsed case final value?)
        _Metric(value: value, highlight: RegExp(r'\d+')),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: AppRadius.resolve(context, AppRadius.mdR),
      ),
      child: Row(
        children: [
          for (final (index, metric) in metrics.indexed) ...[
            if (index > 0)
              SizedBox(
                height: 28,
                child: VerticalDivider(
                  width: AppSpacing.lg,
                  color: cs.outlineVariant,
                ),
              ),
            Expanded(child: metric),
          ],
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({this.label, required this.value, required this.highlight});

  final String? label;
  final String value;
  final Pattern highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final highlightStyle = tt.titleMedium?.copyWith(
      color: cs.primary,
      fontSize: 18,
      fontWeight: FontWeight.w600,
    );
    final spans = <TextSpan>[];
    var start = 0;
    for (final match in highlight.allMatches(value)) {
      if (match.start > start) {
        spans.add(TextSpan(text: value.substring(start, match.start)));
      }
      spans.add(TextSpan(text: match[0], style: highlightStyle));
      start = match.end;
    }
    if (start < value.length) {
      spans.add(TextSpan(text: value.substring(start)));
    }
    final valueWidget = Text.rich(
      TextSpan(
        style: AppTypography.meta(tt)?.copyWith(color: cs.onSurfaceVariant),
        children: spans,
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
    if (label case final text?) {
      return Wrap(
        spacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            text,
            style: AppTypography.meta(tt)?.copyWith(color: cs.onSurfaceVariant),
          ),
          valueWidget,
        ],
      );
    }
    return valueWidget;
  }
}

class _TimelineBody extends StatefulWidget {
  const _TimelineBody({required this.timeline, required this.minPages});

  final UpdateTimeline timeline;
  final int minPages;

  @override
  State<_TimelineBody> createState() => _TimelineBodyState();
}

class _TimelineBodyState extends State<_TimelineBody> {
  // 摘要只取明确的话次，副标题仍在时间线节点中完整显示。
  static final _numberedChapter = RegExp(r'^第\s*\d+(?:\.\d+)?\s*[话話回章]');
  final _items = ItemScrollController();
  final _today = DateTime.now();
  late ({List<UpdateDay> days, int? elapsedDays}) _chart;
  UpdateDay? _selected;

  @override
  void initState() {
    super.initState();
    _refreshChart();
  }

  @override
  void didUpdateWidget(_TimelineBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.minPages != widget.minPages) _refreshChart();
  }

  void _refreshChart() {
    _chart = widget.timeline.intervalChart(
      minPages: widget.minPages,
      today: _today,
    );
    // 首日只是基准；选中的柱子消失时才回到最近的有效更新。
    _selected = _chart.days.length < 2
        ? widget.timeline.days.lastOrNull
        : _chart.days
                  .skip(1)
                  .where((day) => day.date == _selected?.date)
                  .firstOrNull ??
              _chart.days.last;
  }

  void _select(UpdateDay day, bool pinned) {
    setState(() => _selected = day);
    final days = widget.timeline.days;
    final index = days.length - 1 - days.indexWhere((d) => d.date == day.date);
    _items.jumpTo(index: pinned ? index : index + 1);
  }

  @override
  Widget build(BuildContext context) {
    final timeline = widget.timeline;
    final days = timeline.days;
    final media = MediaQuery.of(context);
    // 普通竖屏点柱时只移动下面的日志。横屏或大字时，图和日志一起滚动，
    // 避免图表挤掉所有可读空间。按初始高度判断，弹层展开时不重建列表。
    final pinned =
        days.length > 1 &&
        media.size.height * AppSheet.defaultInitialMaxHeightFactor -
                media.viewPadding.bottom >=
            500 &&
        media.size.width >= 320 &&
        media.textScaler.scale(14) <= 16;
    final records = days.length + (timeline.unknown.isEmpty ? 0 : 1);
    final list = ScrollablePositionedList.builder(
      itemScrollController: _items,
      itemCount: records + (pinned ? 0 : 1),
      shrinkWrap: records < 8,
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      itemBuilder: (context, index) {
        if (!pinned && index == 0) return _summary(context, pinned);
        final row = pinned ? index : index - 1;
        final day = row < days.length ? days[days.length - 1 - row] : null;
        return _node(
          context,
          day,
          first: row == 0,
          last: row >= days.length - 1,
        );
      },
    );
    if (!pinned) return list;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _summary(context, pinned),
        Flexible(child: list),
      ],
    );
  }

  String _formatAverage(double days) {
    // 一页最多 100 话。相邻两天批量发布时，避免把平均值舍入成 0。
    if (days < 0.1) return days.toStringAsFixed(2);
    final rounded = days.toStringAsFixed(1);
    return rounded.endsWith('.0')
        ? rounded.substring(0, rounded.length - 2)
        : rounded;
  }

  Widget _summary(BuildContext context, bool pinned) {
    final timeline = widget.timeline;
    final days = timeline.days;
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final meta = AppTypography.meta(
      theme.textTheme,
    )?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final average = timeline.averageDaysPerChapter;
    final elapsed = timeline.daysSinceLatest(_today);
    final finishedDate =
        timeline.isFinished && timeline.coversLatestChapter && days.isNotEmpty
        ? _date(days.last.date)
        : null;
    final secondary = finishedDate != null
        ? l10n.timelineFinishedAt(finishedDate)
        : elapsed == null
        ? null
        : l10n.timelineSinceLatest(elapsed);
    final estimate = timeline.estimateNextUpdate(_today);
    final range = timeline.chapterRange;
    String title(String name) {
      final text = name.trim();
      if (text.isEmpty) return l10n.timelineUnnamed;
      return _numberedChapter.stringMatch(text) ?? text;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (average != null || secondary != null) ...[
            const SizedBox(height: AppSpacing.sm),
            _SummaryMetrics(
              average: average == null
                  ? null
                  : l10n.timelineDaysPerChapter(_formatAverage(average)),
              elapsed: secondary,
            ),
          ],
          if (estimate != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(_estimateLabel(l10n, estimate), style: meta),
          ],
          if (average != null) ...[
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(l10n.timelineIntervalAxis, style: meta),
                Tooltip(
                  message: l10n.timelineMinPages,
                  child: TextButton.icon(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => const _MinPagesDialog(),
                    ),
                    icon: const Icon(AppGlyph.filter, size: AppIconSize.sm),
                    label: Text('≥ ${l10n.pageCountLabel(widget.minPages)}'),
                  ),
                ),
              ],
            ),
            if (_chart.days.length > 1)
              _IntervalChart(
                key: ValueKey(widget.minPages),
                days: _chart.days,
                selected: _selected!,
                elapsedDays: _chart.elapsedDays,
                onSelected: (day) => _select(day, pinned),
              )
            else
              Text(
                l10n.timelineNotEnoughDays,
                style: meta,
                textAlign: TextAlign.center,
              ),
          ],
          if (timeline.totalChapters > 1) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              l10n.timelineChapterRange(
                title(timeline.firstChapter!.name),
                title(timeline.lastChapter!.name),
                timeline.totalChapters,
              ),
              style: meta,
              maxLines: pinned ? 2 : null,
              overflow: pinned ? TextOverflow.ellipsis : null,
            ),
            if (range != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                l10n.timelineDateRange(
                  _date(range.start),
                  _date(range.end),
                  range.span,
                ),
                style: meta,
              ),
            ],
          ],
          if (days.isEmpty && timeline.unknown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: Text(l10n.timelineNoDates, textAlign: TextAlign.center),
            ),
        ],
      ),
    );
  }

  String _date(DateTime date) => date.toIso8601String().split('T').first;

  String _estimateLabel(
    AppLocalizations l10n,
    ({DateTime date, int daysUntil}) estimate,
  ) {
    final date = _date(estimate.date);
    final remaining = estimate.daysUntil;
    if (remaining < 0) return l10n.timelineOverdue(date, -remaining);
    if (remaining == 0) return l10n.timelineExpectedToday(date);
    return l10n.timelineExpected(date, remaining);
  }

  Widget _node(
    BuildContext context,
    UpdateDay? day, {
    required bool first,
    required bool last,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final chapters = day?.chapters ?? widget.timeline.unknown;
    final selected = day != null && day.date == _selected?.date;
    final date = day == null ? l10n.timelineUnknown : _dateLabel(day);
    final label = [
      if (chapters.length > 1) l10n.timelineChapters(chapters.length),
      if (day?.intervalDays case final interval?)
        l10n.timelineInterval(interval),
    ].join(' · ');
    final chapterStyle = tt.titleSmall!.copyWith(
      fontWeight: selected ? FontWeight.bold : FontWeight.w600,
      color: selected ? cs.primary : cs.onSurface,
    );
    final dateStyle = chapterStyle.copyWith(
      fontWeight: FontWeight.w500,
      color: selected ? cs.primary : cs.onSurfaceVariant,
    );
    final center =
        AppSpacing.sm +
        MediaQuery.textScalerOf(context).scale(chapterStyle.fontSize!) *
            (chapterStyle.height ?? 1) /
            2;
    final radius = selected ? 7.0 : 5.0;
    return Semantics(
      key: ValueKey('timeline-day-${day?.key ?? 'unknown'}'),
      container: true,
      selected: selected,
      liveRegion: selected,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        child: TimelineItem(
          first: first || day == null,
          last: last,
          railWidth: AppSpacing.lg,
          markerTop: center - radius,
          marker: Container(
            key: ValueKey('timeline-node-${day?.key ?? 'unknown'}'),
            width: radius * 2,
            height: radius * 2,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? cs.primary : AppSheet.backgroundColor(cs),
              border: Border.all(
                color: selected ? cs.primary : cs.outline,
                width: 2,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.only(
              top: AppSpacing.sm,
              bottom: AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.xs,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.sm,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(date, style: dateStyle),
                    ),
                    if (label.isNotEmpty)
                      Text(
                        label,
                        style: AppTypography.meta(
                          tt,
                        )?.copyWith(color: cs.onSurfaceVariant),
                      ),
                  ],
                ),
                for (final chapter in chapters)
                  Text(chapter.name, style: tt.bodyMedium),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
