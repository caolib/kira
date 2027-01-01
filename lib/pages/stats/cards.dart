part of '../stats_page.dart';

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;
  const _InfoRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Row(
      children: [
        Icon(icon, size: 20, color: cs.primary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text, style: tt.bodyMedium)),
      ],
    );
  }
}

class _OverviewCard extends StatelessWidget {
  final int books;
  final int middleCount;
  final int lastCount;
  final int words;
  final bool isNovel;
  const _OverviewCard({
    required this.books,
    required this.middleCount,
    required this.lastCount,
    required this.words,
    required this.isNovel,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final cells = [
      _StatCell(
        icon: AppGlyph.comic,
        value: _format(books),
        label: isNovel ? l10n.statsNovelsRead : l10n.statsComicsRead,
      ),
      _StatCell(
        icon: isNovel ? AppGlyph.libraryBooksOutlined : AppGlyph.viewList,
        value: _format(middleCount),
        label: isNovel ? l10n.statsNovelVolumesRead : l10n.statsChaptersRead,
      ),
      _StatCell(
        icon: isNovel ? AppGlyph.viewList : AppGlyph.image,
        value: _format(lastCount),
        label: isNovel ? l10n.statsChaptersRead : l10n.statsPagesRead,
      ),
      if (isNovel)
        _StatCell(
          icon: AppGlyph.textFields,
          value: _format(words),
          label: l10n.statsNovelWordsRead,
        ),
    ];
    return Card(
      color: cs.surfaceBright,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            if (constraints.maxWidth >=
                cells.length * 80 * scale.clamp(1.0, 1.5)) {
              return IntrinsicHeight(
                child: Row(
                  children: [
                    for (final (index, cell) in cells.indexed) ...[
                      if (index > 0)
                        const VerticalDivider(
                          width: 1,
                          indent: 8,
                          endIndent: 8,
                        ),
                      Expanded(child: cell),
                    ],
                  ],
                ),
              );
            }
            return Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.lg,
              children: [
                for (final cell in cells)
                  SizedBox(
                    width: (constraints.maxWidth - AppSpacing.sm) / 2,
                    child: cell,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// 千位逗号：1234 → '1,234'。统计值可能很大，逗号便于快速读取。
  static String _format(int n) {
    final s = n.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buffer.write(',');
      buffer.write(s[i]);
    }
    return buffer.toString();
  }
}

class _StatCell extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  const _StatCell({
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: cs.primary),
        const SizedBox(height: AppSpacing.xs),
        FittedBox(
          child: Text(
            value,
            style: tt.headlineMedium?.copyWith(
              color: cs.onSurface,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _TagsCard extends StatelessWidget {
  final List<TagCount> tags;
  const _TagsCard({required this.tags});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final maxCount = tags.isEmpty ? 1 : tags.first.count;
    return Card(
      color: cs.surfaceBright,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(AppGlyph.styleOutlined, size: 20, color: cs.primary),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(l10n.statsTopTags, style: tt.titleMedium)),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (tags.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Center(
                  child: Text(
                    l10n.statsNoTags,
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
              )
            else
              for (final t in tags)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: _TagBar(name: t.name, count: t.count, max: maxCount),
                ),
          ],
        ),
      ),
    );
  }
}

class _TagBar extends StatelessWidget {
  final String name;
  final int count;
  final int max;
  const _TagBar({required this.name, required this.count, required this.max});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final ratio = max <= 0 ? 0.0 : count / max;
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(
            name,
            style: tt.bodySmall,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: ClipRRect(
            borderRadius: AppRadius.xsR,
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 10,
              backgroundColor: cs.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation(cs.primary),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          '$count',
          style: tt.labelSmall?.copyWith(color: cs.onSurface),
          textAlign: TextAlign.end,
        ),
      ],
    );
  }
}

/// 阅读活跃度图表卡片。
///
/// 根据 [ReaderSettings.readingStatsChartStyle] 渲染热力图或条形图；
/// 图例同步切换。卡片标题保持"阅读活跃度"。
class _ActivityChartCard extends StatelessWidget {
  final Map<String, int> daily;
  final DateTime? since;
  final bool isNovel;
  const _ActivityChartCard({
    required this.daily,
    required this.isNovel,
    this.since,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final reader = ReaderSettings();
    final style = isNovel
        ? reader.novelReadingStatsChartStyle
        : reader.readingStatsChartStyle;
    final useBar = style == 1;
    final countLabel = isNovel
        ? l10n.statsNovelWordsOnDate
        : l10n.statsPagesOnDate;
    return Card(
      color: cs.surfaceBright,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  useBar ? AppGlyph.stats : AppGlyph.calendar,
                  size: 20,
                  color: cs.primary,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(l10n.statsActivityHeatmap, style: tt.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            useBar
                ? BarChartGrid(dailyCounts: daily, countLabel: countLabel)
                : HeatmapGrid(
                    dailyCounts: daily,
                    countLabel: countLabel,
                    thresholds: isNovel
                        ? const [1000, 5000, 10000]
                        : const [50, 150, 300],
                  ),
            const SizedBox(height: AppSpacing.sm),
            if (!useBar)
              const Align(
                alignment: Alignment.centerRight,
                child: HeatmapLegend(),
              ),
            if (since != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  l10n.statsRecordingSince(_formatDate(since!)),
                  style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _formatDate(DateTime t) =>
    '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
