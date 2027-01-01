part of '../stats_page.dart';

extension _StatsSettingsSheet on _StatsPageState {
  /// 沿用阅读设置的 AppSheet / 分段切换；主统计页仍同时展示两类数据。
  void _showSettingsSheet({String? targetId}) {
    final searchTarget = targetId ?? SettingSearchScope.targetOf(context);
    final l10n = AppLocalizations.of(context)!;
    var isNovel = searchTarget?.startsWith('stats.novel') == true;
    showAppSheet<void>(
      context,
      title: l10n.statsSettings,
      child: SettingSearchScope(
        targetId: searchTarget,
        child: StatefulBuilder(
          builder: (ctx, setSheetState) => SingleChildScrollView(
            key: PageStorageKey(
              'stats-${isNovel ? 'novel' : 'comic'}-settings',
            ),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SettingsSection(
                  child: SettingAnchor(
                    id: 'stats.statsDisableButton',
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: const Icon(AppGlyph.insightsRounded),
                      title: Text(l10n.statsDisableButton),
                      value: _reader.readingStatsEnabled,
                      onChanged: (value) async {
                        if (!value) {
                          await _reader.setReadingStatsEnabled(false);
                          if (!ctx.mounted) return;
                          setSheetState(() {});
                          if (!mounted) return;
                          _resetAfterDisable();
                          Navigator.pop(ctx);
                        }
                        // 开启在未开启态的 body 内处理，此抽屉仅在已开启态可见。
                      },
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                SegmentedButton<bool>(
                  key: const ValueKey('stats-settings-tabs'),
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: false,
                      label: Text(
                        l10n.comicTabLabel,
                        key: const ValueKey('stats-settings-comic-tab'),
                      ),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text(
                        l10n.novelTitle,
                        key: const ValueKey('stats-settings-novel-tab'),
                      ),
                    ),
                  ],
                  selected: {isNovel},
                  onSelectionChanged: (selection) =>
                      setSheetState(() => isNovel = selection.single),
                ),
                const SizedBox(height: AppSpacing.sm),
                ..._buildDomainSettings(ctx, setSheetState, isNovel: isNovel),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildDomainSettings(
    BuildContext ctx,
    StateSetter setSheetState, {
    required bool isNovel,
  }) {
    final l10n = AppLocalizations.of(ctx)!;
    final cs = Theme.of(ctx).colorScheme;
    final tt = Theme.of(ctx).textTheme;
    final danger = InkTheme.maybeOf(ctx)?.danger;
    final domain = isNovel ? 'novel' : 'comic';
    return [
      SettingAnchor(
        id: isNovel ? 'stats.novelTitle' : 'stats.comicTabLabel',
        child: SwitchListTile(
          key: ValueKey('stats-$domain-visible'),
          contentPadding: EdgeInsets.zero,
          title: Text(isNovel ? l10n.novelTitle : l10n.comicTabLabel),
          subtitle: Text(l10n.statsVisibilityHint, style: tt.bodySmall),
          value: isNovel
              ? _reader.readingStatsShowNovels
              : _reader.readingStatsShowComics,
          onChanged: (value) async {
            final otherVisible = isNovel
                ? _reader.readingStatsShowComics
                : _reader.readingStatsShowNovels;
            if (!value && !otherVisible) {
              showToast(ctx, l10n.statsKeepAtLeastOneType, isError: true);
              return;
            }
            await _saveStatsSetting(
              ctx,
              setSheetState,
              () => isNovel
                  ? _reader.setReadingStatsShowNovels(value)
                  : _reader.setReadingStatsShowComics(value),
            );
          },
        ),
      ),
      SettingsSection(
        key: ValueKey(
          isNovel
              ? 'stats-novel-section-settings-card'
              : 'stats-section-settings-card',
        ),
        child: Column(
          children: [
            // 显示组件：概览 / 常看类型 / 阅读活跃度，至少保留一个。
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    l10n.statsShowSections,
                    style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  Text(
                    l10n.statsDragToReorder,
                    style: tt.labelSmall?.copyWith(color: cs.outline),
                  ),
                ],
              ),
            ),
            // 可拖拽排序 + 显示开关。拖拽把手在行首，长按拖动。
            SettingAnchor(
              id: isNovel
                  ? 'stats.novelShowSections'
                  : 'stats.statsShowSections',
              child: _SectionReorderList(
                ctx: ctx,
                setSheetState: setSheetState,
                isNovel: isNovel,
                order: _sectionOrder(isNovel),
                visibility: _sectionVisibility(isNovel),
                onToggle:
                    (sheetCtx, update, {required sectionId, required next}) =>
                        _toggleSection(
                          sheetCtx,
                          update,
                          isNovel: isNovel,
                          sectionId: sectionId,
                          next: next,
                        ),
                onReorder: (newOrder) => _saveStatsSetting(
                  ctx,
                  setSheetState,
                  () => isNovel
                      ? _reader.setNovelReadingStatsSectionOrder(newOrder)
                      : _reader.setReadingStatsSectionOrder(newOrder),
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      SettingsSection(
        key: ValueKey(
          isNovel
              ? 'stats-novel-chart-settings-card'
              : 'stats-chart-settings-card',
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 图表样式：热力图 / 条形图
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                l10n.statsChartStyle,
                style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
            SettingAnchor(
              id: isNovel ? 'stats.novelChartStyle' : 'stats.statsChartStyle',
              child: RadioGroup<int>(
                groupValue: isNovel
                    ? _reader.novelReadingStatsChartStyle
                    : _reader.readingStatsChartStyle,
                onChanged: (value) async {
                  if (value == null) return;
                  await _saveStatsSetting(
                    ctx,
                    setSheetState,
                    () => isNovel
                        ? _reader.setNovelReadingStatsChartStyle(value)
                        : _reader.setReadingStatsChartStyle(value),
                  );
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RadioListTile<int>(
                      value: 0,
                      title: Text(l10n.statsChartStyleHeatmap),
                      subtitle: Text(
                        l10n.statsChartStyleHeatmapDesc,
                        style: tt.bodySmall,
                      ),
                      dense: true,
                    ),
                    RadioListTile<int>(
                      value: 1,
                      title: Text(l10n.statsChartStyleBar),
                      subtitle: Text(
                        isNovel
                            ? l10n.statsNovelChartStyleBarDesc
                            : l10n.statsChartStyleBarDesc,
                        style: tt.bodySmall,
                      ),
                      dense: true,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      SettingsSection(
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(AppGlyph.deleteSweepOutlined),
          iconColor: danger,
          textColor: danger,
          key: ValueKey('stats-$domain-clear'),
          title: Text(l10n.statsClearButton),
          onTap: () {
            Navigator.pop(ctx);
            _clearData(isNovel: isNovel);
          },
        ),
      ),
    ];
  }
}
