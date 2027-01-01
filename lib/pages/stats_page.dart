import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../models/reader_settings.dart';
import '../providers/novel_providers.dart';
import '../theme/app_glyph.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../theme/ink_theme.dart';
import '../utils/app_logger.dart';
import '../utils/reading_stats.dart';
import '../utils/screen_layout.dart';
import '../utils/toast.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_loading_indicator.dart';
import '../widgets/app_sheet.dart';
import '../widgets/bar_chart_grid.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/fab_frame.dart';
import '../widgets/heatmap_grid.dart';
import '../widgets/section_header.dart';
import '../widgets/setting_search_target.dart';
import '../widgets/settings_section.dart';
import '../widgets/shimmer_skeleton.dart';

part 'stats/cards.dart';
part 'stats/section_reorder_list.dart';
part 'stats/settings_sheet.dart';

/// 阅读统计页。
///
/// 两态：
/// - 未开启（`reader.readingStatsEnabled == false`）：显示开启引导——说明
///   记录什么、可随时关闭/清除、数据仅本地，加一个开启按钮。点击开启后转为
///   已开启态，小说统计全零时可从本地断点初始化，之后随实际阅读增量累积。
/// - 已开启：同一滚动页展示漫画与小说分区；各自配置概览、常看类型及
///   阅读活跃度。所有数据只读本地统计快照，零网络。
class StatsPage extends ConsumerStatefulWidget {
  const StatsPage({super.key});

  @override
  ConsumerState<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends ConsumerState<StatsPage> {
  final _reader = ReaderSettings();

  bool _loading = false;
  bool _initializing = false;
  String? _error;
  ReadingStatsSnapshot? _snapshot;
  bool _searchTargetHandled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final targetId = SettingSearchScope.targetOf(context);
    if (_searchTargetHandled || targetId?.startsWith('stats.') != true) return;
    _searchTargetHandled = true;
    if (!_reader.readingStatsEnabled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showSettingsSheet(targetId: targetId);
    });
  }

  @override
  void initState() {
    super.initState();
    if (_reader.readingStatsEnabled) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ReadingStats.initializeNovelsFromHistory();
      if (!mounted) return;
      await ReadingStats.fillMissingNovelTags(ref.read(localNovelTagsProvider));
      final snap = await ReadingStats.load();
      if (!mounted) return;
      setState(() {
        _snapshot = snap;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  /// 开启统计，小说统计全零时导入本地断点，之后随实际阅读增量累积。
  Future<void> _enableStats() async {
    setState(() => _initializing = true);
    try {
      await _reader.setReadingStatsEnabled(true);
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      setState(() => _initializing = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _initializing = false;
      });
    }
  }

  Future<void> _clearData({required bool isNovel}) async {
    final l10n = AppLocalizations.of(context)!;
    final type = isNovel ? l10n.novelTitle : l10n.comicTabLabel;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.statsClearTypeConfirmTitle(type)),
        content: Text(l10n.statsClearTypeConfirmContent(type)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancelButton),
          ),
          FilledButton.tonal(
            style: InkTheme.maybeOf(ctx)?.dangerButtonStyle,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.statsClearButton),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ReadingStats.clear(novel: isNovel);
      if (!mounted) return;
      await _load();
    } catch (error, stack) {
      await AppLogger.instance.recordWarning(
        error,
        stackTrace: stack,
        source: 'stats_page.clear',
      );
      if (!mounted) return;
      showToast(context, error.toString(), isError: true);
    }
  }

  void _resetAfterDisable() {
    setState(() {
      _snapshot = null;
      _loading = false;
      _error = null;
    });
  }

  List<String> _sectionOrder(bool isNovel) => isNovel
      ? _reader.novelReadingStatsSectionOrder
      : _reader.readingStatsSectionOrder;

  Map<String, bool> _sectionVisibility(bool isNovel) => {
    'overview': isNovel
        ? _reader.novelReadingStatsShowOverview
        : _reader.readingStatsShowOverview,
    'tags': isNovel
        ? _reader.novelReadingStatsShowTags
        : _reader.readingStatsShowTags,
    'activity': isNovel
        ? _reader.novelReadingStatsShowActivityChart
        : _reader.readingStatsShowActivityChart,
  };

  /// 切换某个统计组件的显示开关。
  ///
  /// 关闭时若其余可见组件为 0，则拒绝并提示"至少保留一个"，保持开关回弹到开。
  ///
  /// [sectionId] 为 `overview` / `tags` / `activity`，借此解析当前值、其余可见
  /// 数与对应 setter，避免调用方手算。
  Future<void> _toggleSection(
    BuildContext sheetCtx,
    void Function(void Function()) setSheetState, {
    required bool isNovel,
    required String sectionId,
    required bool next,
  }) async {
    final show = _sectionVisibility(isNovel);
    final current = show[sectionId]!;
    final othersVisible = show.entries
        .where((e) => e.key != sectionId)
        .fold(0, (s, e) => s + (e.value ? 1 : 0));
    Future<void> apply() {
      switch (sectionId) {
        case 'overview':
          return isNovel
              ? _reader.setNovelReadingStatsShowOverview(next)
              : _reader.setReadingStatsShowOverview(next);
        case 'tags':
          return isNovel
              ? _reader.setNovelReadingStatsShowTags(next)
              : _reader.setReadingStatsShowTags(next);
        case 'activity':
          return isNovel
              ? _reader.setNovelReadingStatsShowActivityChart(next)
              : _reader.setReadingStatsShowActivityChart(next);
      }
      return Future.value();
    }

    if (current && !next && othersVisible == 0) {
      final l10n = AppLocalizations.of(context)!;
      if (mounted) {
        // 顶部 toast 提示；用 sheet 的 ctx 让 Overlay 正确锚定在可见层级。
        showToast(sheetCtx, l10n.statsKeepAtLeastOne, isError: true);
        setSheetState(() {}); // 让开关回弹
      }
      return;
    }
    await _saveStatsSetting(sheetCtx, setSheetState, apply);
  }

  Future<void> _saveStatsSetting(
    BuildContext sheetCtx,
    StateSetter setSheetState,
    Future<void> Function() save,
  ) async {
    try {
      await save();
    } catch (error, stack) {
      await AppLogger.instance.recordWarning(
        error,
        stackTrace: stack,
        source: 'stats_page.settings',
      );
      if (sheetCtx.mounted) {
        showToast(sheetCtx, error.toString(), isError: true);
      }
      return;
    }
    if (sheetCtx.mounted) setSheetState(() {});
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final enabled = _reader.readingStatsEnabled;
    return Scaffold(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(l10n.statsTitle),
      ),
      body: enabled ? _buildEnabledBody() : _buildDisabledBody(),
      floatingActionButton: enabled
          ? FabFrame(
              child: FloatingActionButton(
                onPressed: _showSettingsSheet,
                tooltip: l10n.statsSettings,
                child: const Icon(AppGlyph.settings),
              ),
            )
          : null,
    );
  }

  // ── 未开启态 ──────────────────────────────────────────────────────

  Widget _buildDisabledBody() {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              AppGlyph.insightsRounded,
              size: 72,
              color: cs.primary.withValues(alpha: 0.6),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(l10n.statsEnableTitle, style: tt.titleLarge),
            const SizedBox(height: AppSpacing.xl),
            // 记录内容说明卡
            Card(
              color: cs.surfaceBright,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _InfoRow(
                      icon: AppGlyph.comic,
                      text: l10n.statsRecordComics,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _InfoRow(
                      icon: AppGlyph.viewList,
                      text: l10n.statsRecordChapters,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _InfoRow(icon: AppGlyph.image, text: l10n.statsRecordPages),
                    const SizedBox(height: AppSpacing.sm),
                    _InfoRow(
                      icon: AppGlyph.styleOutlined,
                      text: l10n.statsRecordTags,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _InfoRow(
                      icon: AppGlyph.calendar,
                      text: l10n.statsRecordHeatmap,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              l10n.statsPrivacyNote,
              textAlign: TextAlign.center,
              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.xl),
            if (_initializing)
              const AppLoadingIndicator()
            else
              SettingAnchor(
                id:
                    SettingSearchScope.targetOf(context) ??
                    'stats.statsDisableButton',
                child: FilledButton.icon(
                  onPressed: _enableStats,
                  icon: const Icon(AppGlyph.powerSettingsNewRounded),
                  label: Text(l10n.statsEnableButton),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ── 已开启态 ──────────────────────────────────────────────────────

  Widget _buildEnabledBody() {
    if (_loading && _snapshot == null) return _buildLoadingBody();
    if (_error != null && _snapshot == null) {
      return ErrorRetryView(message: _error, onRetry: _load);
    }
    final screenWidth = MediaQuery.sizeOf(context).width;
    final hp = ScreenLayout.horizontalPadding(screenWidth);
    final sections = [
      if (_reader.readingStatsShowComics) _buildDomain(isNovel: false),
      if (_reader.readingStatsShowNovels) _buildDomain(isNovel: true),
    ];
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final useColumns =
        sections.length == 2 &&
        screenWidth - hp * 2 >= 840 * textScale.clamp(1.0, 2.0);
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        key: const PageStorageKey('reading-stats'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (_loading)
            const SliverToBoxAdapter(
              child: LinearProgressIndicator(minHeight: 2),
            ),
          SliverPadding(
            // 预留悬浮设置按钮与系统安全区，页底提示不被遮挡。
            padding: EdgeInsets.fromLTRB(
              hp,
              AppSpacing.lg,
              hp,
              AppSpacing.xxl + 56 + MediaQuery.paddingOf(context).bottom,
            ),
            sliver: SliverList.list(
              children: [
                if (useColumns)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: sections[0]),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(child: sections[1]),
                    ],
                  )
                else
                  for (final (index, section) in sections.indexed) ...[
                    if (index > 0) const SizedBox(height: AppSpacing.xl),
                    section,
                  ],
                const SizedBox(height: AppSpacing.lg),
                Text(
                  AppLocalizations.of(context)!.statsAccuracyHint,
                  key: const ValueKey('stats-accuracy-hint'),
                  textAlign: TextAlign.center,
                  style: AppTypography.meta(Theme.of(context).textTheme)
                      ?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDomain({required bool isNovel}) {
    final l10n = AppLocalizations.of(context)!;
    final snap = _snapshot;
    // 无数据时不显示空态，直接按 0 渲染（热力图、tag 列表自然为空）。
    final booksCount = snap == null
        ? 0
        : isNovel
        ? novelsReadCount(snap)
        : comicsReadCount(snap);
    final middleCount = snap == null
        ? 0
        : isNovel
        ? novelVolumesReadCount(snap)
        : chaptersReadCount(snap);
    final lastCount = snap == null
        ? 0
        : isNovel
        ? novelChaptersReadCount(snap)
        : pagesReadCount(snap);
    final tags = snap == null
        ? const <TagCount>[]
        : isNovel
        ? topNovelTags(snap)
        : topTags(snap);
    final daily =
        (isNovel ? snap?.novelDaily : snap?.daily) ?? const <String, int>{};
    final since = isNovel ? snap?.novelSince : snap?.since;
    final overview = _OverviewCard(
      books: booksCount,
      middleCount: middleCount,
      lastCount: lastCount,
      words: isNovel && snap != null ? novelWordsReadCount(snap) : 0,
      isNovel: isNovel,
    );
    final entries = <(String, Widget)>[];
    for (final id in _sectionOrder(isNovel)) {
      final visible = _sectionVisibility(isNovel)[id] ?? false;
      if (!visible) continue;
      final card = switch (id) {
        'overview' => overview,
        'tags' => _TagsCard(tags: tags),
        'activity' => _ActivityChartCard(
          daily: daily,
          since: since,
          isNovel: isNovel,
        ),
        _ => null,
      };
      if (card == null) continue;
      entries.add((id, card));
    }
    // 至少保留一个由设置抽屉层强制；此处防御性兜底。
    if (entries.isEmpty) {
      entries.add(('overview', overview));
    }

    final domain = isNovel ? 'novel' : 'comic';
    return Column(
      key: ValueKey('stats-$domain'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: isNovel ? l10n.novelTitle : l10n.comicTabLabel,
          icon: isNovel ? AppGlyph.novel : AppGlyph.comic,
        ),
        for (final entry in entries) ...[
          const SizedBox(height: AppSpacing.md),
          KeyedSubtree(
            key: ValueKey('stats-$domain-${entry.$1}'),
            child: entry.$2,
          ),
        ],
      ],
    );
  }

  Widget _buildLoadingBody() {
    return const Padding(
      padding: EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: [
          ShimmerShell(
            child: ShimmerBox(
              width: double.infinity,
              height: 100,
              radius: AppRadius.lg,
            ),
          ),
          SizedBox(height: AppSpacing.md),
          ShimmerShell(
            child: ShimmerBox(
              width: double.infinity,
              height: 160,
              radius: AppRadius.lg,
            ),
          ),
          SizedBox(height: AppSpacing.md),
          ShimmerShell(
            child: ShimmerBox(
              width: double.infinity,
              height: 140,
              radius: AppRadius.lg,
            ),
          ),
        ],
      ),
    );
  }
}
