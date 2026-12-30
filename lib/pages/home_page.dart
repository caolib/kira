import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material3_expressive_loading_indicator/material3_expressive_loading_indicator.dart';

import '../l10n/app_localizations.dart';
import '../models/comic.dart' hide Theme;
import '../models/user_manager.dart';
import '../providers/app_providers.dart';
import '../providers/repository_providers.dart';
import '../repositories/manga_home_repository.dart';
import '../routing/app_router.dart';
import '../routing/branch_activation.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../theme/ink_theme.dart';
import '../utils/adaptive_motion.dart';
import '../utils/app_logger.dart';
import '../utils/cover_brightness_filter.dart';
import '../utils/network_error.dart';
import '../utils/settings_rebuild_guard.dart';
import '../utils/time_format.dart';
import '../widgets/app_hero.dart';
import '../widgets/branch_bottom_slack.dart';
import '../widgets/collapsible_content.dart';
import '../widgets/comic_card_surface.dart';
import '../widgets/comic_hero_tags.dart';
import '../widgets/cover_image.dart';
import '../widgets/crossfade_carousel.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/section_header.dart';

part 'home/home_banner.dart';
part 'home/home_cards.dart';
part 'home/home_copy_widgets.dart';
part 'home/home_sections.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

const _mangaHomeCardWidth = 112.0;
const _mangaHomeCardAspectRatio = 0.55;
const _mangaHomeCardSpacing = 12.0;

/// 卡片最大宽度随可用宽度增大：手机保持 112，宽屏（横屏/桌面窗口）
/// 提到 150，避免大屏幕上一排挤十几张小卡片。
double _mangaHomeCardMaxExtent(double availableWidth) =>
    availableWidth >= 720 ? 150.0 : _mangaHomeCardWidth;

int _mangaHomeGridColumns(double crossAxisExtent, {double? maxCardExtent}) =>
    math.max(
      1,
      (crossAxisExtent /
              ((maxCardExtent ?? _mangaHomeCardWidth) + _mangaHomeCardSpacing))
          .ceil(),
    );

double _mangaHomeGridCardWidth(
  double crossAxisExtent, {
  double? maxCardExtent,
}) {
  // 列数与宽度共用同一公式，避免排行容器高度与实际网格不一致。
  final crossAxisCount = _mangaHomeGridColumns(
    crossAxisExtent,
    maxCardExtent: maxCardExtent,
  );
  final usableCrossAxisExtent = math.max(
    0.0,
    crossAxisExtent - _mangaHomeCardSpacing * (crossAxisCount - 1),
  );
  return usableCrossAxisExtent / crossAxisCount;
}

double _copySectionContentWidth(
  BuildContext context,
  BoxConstraints constraints,
) {
  if (constraints.maxWidth.isFinite && constraints.maxWidth > 0) {
    return constraints.maxWidth;
  }
  final screenWidth = MediaQuery.of(context).size.width;
  final contentWidth = screenWidth.clamp(0.0, 900.0).toDouble();
  return math.max(1.0, contentWidth - 56);
}

class _HomePageState extends ConsumerState<HomePage>
    with SettingsRebuildGuard<HomePage>, BranchDeferredInit {
  MangaHomeRepository get _repo => ref.read(mangaHomeRepositoryProvider);
  late final UserManager _user = ref.read(userManagerProvider);
  MangaHome? _home;
  CopyMangaHome? _copyHome;
  String? _activeSource; // 当前已加载的数据源
  List<Comic> _rankingPreview = [];
  bool _loading = true;
  bool _refreshing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _user.addListener(handleSettingsChanged);
    _activeSource = _user.mangaHomeSource;
    deferInitialLoadToBranchActivation();
  }

  @override
  void onBranchFirstActivated() {
    _loadFromCache();
    _load();
  }

  @override
  void dispose() {
    _user.removeListener(handleSettingsChanged);
    super.dispose();
  }

  /// 首页只用到这两项；其余设置（阅读器亮度等）变化时不再重建整棵树。
  @override
  Object watchedSettings() => (_user.bannerVisible, _user.mangaHomeSource);

  @override
  void onWatchedSettingsChanged() {
    // 数据源切换时重新加载对应数据；分支未激活过时只更新目标源，
    // 首次加载回调会按当前源拉取。
    if (_activeSource != _user.mangaHomeSource) {
      _activeSource = _user.mangaHomeSource;
      if (branchInitialLoadStarted) {
        _loading = true;
        _error = null;
        _home = null;
        _copyHome = null;
        _loadFromCache();
        _load();
      }
    }
    setState(() {});
  }

  bool get _isCopySource => _user.mangaHomeSource == 'copy';

  Future<void> _loadFromCache() async {
    if (_isCopySource) {
      final cached = await _repo.loadBFromCache();
      if (!mounted || cached == null || !cached.home.hasContent || !_loading) {
        return;
      }
      setState(() {
        _copyHome = cached.home;
        _loading = false;
      });
      return;
    }
    final cached = await _repo.loadAFromCache();
    if (!mounted || cached == null || !_loading) return;
    setState(() {
      _home = cached.home;
      _rankingPreview = cached.ranking;
      _loading = false;
    });
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (_isCopySource) return _loadCopy(forceRefresh: forceRefresh);
    final hasData = _home != null;
    if (!hasData) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _refreshing = true);
    }
    try {
      final data = await _repo.loadA();
      if (!mounted) return;
      setState(() {
        _home = data.home;
        _rankingPreview = data.ranking;
        _loading = false;
        _refreshing = false;
        _error = null;
      });
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'home_page.load',
        ),
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        _error = NetworkError.message(e, l10n: AppLocalizations.of(context)!);
      });
    }
  }

  Future<void> _loadCopy({bool forceRefresh = false}) async {
    final hasData = _copyHome?.hasContent ?? false;
    if (!hasData) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _refreshing = true);
    }
    try {
      final data = await _repo.loadB();
      if (!mounted) return;
      setState(() {
        _copyHome = data.home;
        _loading = false;
        _refreshing = false;
        _error = null;
      });
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'home_page.load_copy',
        ),
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        _error = e is EmptyCopyMangaHomeException
            ? AppLocalizations.of(context)!.copyHomeEmptyResponse
            : NetworkError.message(e, l10n: AppLocalizations.of(context)!);
      });
    }
  }

  void _openComic(Comic comic, String heroTagBase) {
    context.pushNamed(
      AppRoutes.comicDetail,
      pathParameters: {'pathWord': comic.pathWord},
      extra: ComicDetailExtra(initialComic: comic, heroTagBase: heroTagBase),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _buildContent(context, constraints.maxWidth),
  );

  Widget _buildContent(BuildContext context, double availableWidth) {
    // 使用页面实际宽度，避免侧栏或分屏使宽屏档位误判。
    const hp = AppSpacing.lg;
    final home = _home;
    final copyHome = _copyHome;
    final isCopy = _isCopySource;

    if (_loading) {
      return Scaffold(
        floatingActionButton: _buildSourceFab(),
        body: const Center(child: ExpressiveLoadingIndicator()),
      );
    }

    final hasData = isCopy ? (copyHome?.hasContent ?? false) : home != null;
    if (!hasData && (_error != null || isCopy)) {
      return Scaffold(
        floatingActionButton: _buildSourceFab(),
        body: ErrorRetryView(
          message:
              _error ?? AppLocalizations.of(context)!.copyHomeEmptyResponse,
          onRetry: _load,
        ),
      );
    }

    final slivers = <Widget>[
      SliverToBoxAdapter(
        child: SizedBox(height: MediaQuery.of(context).padding.top),
      ),
      if (_refreshing)
        const SliverToBoxAdapter(child: LinearProgressIndicator(minHeight: 2)),
      if (_error != null && hasData)
        SliverToBoxAdapter(
          child: MaterialBanner(
            content: Text(
              AppLocalizations.of(context)!.refreshFailedDetail(_error!),
            ),
            actions: [
              TextButton(
                onPressed: _refreshing ? null : _load,
                child: Text(AppLocalizations.of(context)!.retryButton),
              ),
            ],
          ),
        ),
    ];

    if (isCopy && copyHome != null) {
      slivers.addAll(_buildCopySlivers(copyHome, hp));
    } else if (home != null) {
      final bannerItems = home.banners
          .map(_MangaBannerItem.fromBanner)
          .where((item) => item.cover.isNotEmpty)
          .toList();
      final Widget? bannerCarousel =
          bannerItems.isNotEmpty && _user.bannerVisible
          ? _MangaBannerCarousel(
              items: bannerItems,
              hp: hp,
              onTap: (comic) => _openComic(
                comic,
                ComicHeroTags.base(
                  scope: 'home-banner',
                  pathWord: comic.pathWord,
                  index: 0,
                ),
              ),
            )
          : null;
      // 宽屏：推荐（左）与排行榜（右）并排，共用整页选定的卡片档位。
      final twoPane =
          availableWidth >= 720 &&
          home.recommendations.isNotEmpty &&
          _rankingPreview.isNotEmpty;
      if (twoPane) {
        final cardExtent = _mangaHomeCardMaxExtent(availableWidth);
        slivers.add(
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            sliver: SliverLayoutBuilder(
              builder: (context, constraints) {
                final halfWidth =
                    (constraints.crossAxisExtent - _mangaHomeCardSpacing) / 2;
                return SliverToBoxAdapter(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 宽屏下 banner 与推荐同栏同宽（半栏 16:9），不再整行居中。
                            if (bannerCarousel != null) ...[
                              _PaneScope(
                                width: halfWidth,
                                child: bannerCarousel,
                              ),
                              const SizedBox(height: 12),
                            ],
                            _SectionHeader(
                              title: AppLocalizations.of(context)!.hotRecommend,
                              icon: Icons.auto_awesome,
                              onMore: () =>
                                  context.pushNamed(AppRoutes.recommend),
                            ),
                            const SizedBox(height: 6),
                            _PaneScope(
                              width: halfWidth,
                              child: _MangaHorizontalList(
                                items: home.recommendations,
                                onTap: _openComic,
                                maxCardExtent: cardExtent,
                                horizontalPadding: 0,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: _mangaHomeCardSpacing),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _SectionHeader(
                              title: AppLocalizations.of(context)!.comicRanking,
                              icon: Icons.leaderboard,
                              onMore: () =>
                                  context.pushNamed(AppRoutes.ranking),
                            ),
                            const SizedBox(height: 6),
                            _PaneScope(
                              width: halfWidth,
                              child: _RankingPaneGrid(
                                items: _rankingPreview,
                                onTap: _openComic,
                                maxCardExtent: cardExtent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      } else if (home.recommendations.isNotEmpty) {
        if (!twoPane && bannerCarousel != null) {
          slivers.add(SliverToBoxAdapter(child: bannerCarousel));
        }
        slivers.add(
          _MangaSection(
            title: AppLocalizations.of(context)!.hotRecommend,
            icon: Icons.auto_awesome,
            hp: hp,
            onMore: () => context.pushNamed(AppRoutes.recommend),
            child: _MangaHorizontalList(
              items: home.recommendations,
              onTap: _openComic,
            ),
          ),
        );
      }
      if (!twoPane && bannerCarousel != null && home.recommendations.isEmpty) {
        slivers.add(SliverToBoxAdapter(child: bannerCarousel));
      }
      if (!twoPane && _rankingPreview.isNotEmpty) {
        final rankingPreview = _rankingPreview.take(6).toList(growable: false);
        slivers.add(
          _SectionTitle(
            title: AppLocalizations.of(context)!.comicRanking,
            icon: Icons.leaderboard,
            hp: hp,
            onMore: () => context.pushNamed(AppRoutes.ranking),
          ),
        );
        slivers.add(
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: hp),
            sliver: SliverLayoutBuilder(
              builder: (context, constraints) {
                final cardExtent = _mangaHomeCardMaxExtent(
                  constraints.crossAxisExtent,
                );
                return SliverGrid(
                  delegate: SliverChildBuilderDelegate((_, i) {
                    final comic = rankingPreview[i];
                    final heroTagBase = ComicHeroTags.base(
                      scope: 'home-ranking',
                      pathWord: comic.pathWord,
                      index: i,
                    );
                    return ComicCard(
                      comic: comic,
                      heroTagBase: heroTagBase,
                      onTap: () => _openComic(comic, heroTagBase),
                    );
                  }, childCount: rankingPreview.length),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: cardExtent,
                    childAspectRatio: _mangaHomeCardAspectRatio,
                    mainAxisSpacing: _mangaHomeCardSpacing,
                    crossAxisSpacing: _mangaHomeCardSpacing,
                  ),
                );
              },
            ),
          ),
        );
      }
    }

    slivers.add(const SliverToBoxAdapter(child: BranchBottomSlack(extra: 88)));

    return Scaffold(
      floatingActionButton: _buildSourceFab(),
      body: RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: CustomScrollView(slivers: slivers),
      ),
    );
  }

  /// 右下角切换 hot / copy 首页数据源的悬浮按钮，图标旁显示当前数据源
  Widget _buildSourceFab() {
    final isCopy = _isCopySource;
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final ink = theme.extension<InkTheme>();
    final button = FloatingActionButton.extended(
      heroTag: 'home-source-switch',
      tooltip: isCopy ? l10n.switchToHotHome : l10n.switchToCopyHome,
      onPressed: () => _user.setMangaHomeSource(isCopy ? 'hot' : 'copy'),
      backgroundColor: ink?.paper,
      foregroundColor: ink?.ink,
      shape: ink == null
          ? null
          : RoundedRectangleBorder(
              side: BorderSide(color: ink.border, width: 2),
            ),
      icon: const Icon(Icons.swap_horiz, size: AppIconSize.lg),
      label: Text(
        isCopy ? l10n.homeSourceCopy : l10n.homeSourceHot,
        style: ink == null
            ? AppTypography.themedFabLabel(theme)
            : AppTypography.fabLabel(
                theme.textTheme,
              )?.copyWith(color: ink.ink, fontWeight: FontWeight.w900),
      ),
    );
    if (ink == null) return button;
    return DecoratedBox(
      decoration: BoxDecoration(
        boxShadow: [BoxShadow(color: ink.shadow, offset: const Offset(3, 3))],
      ),
      child: button,
    );
  }

  /// COPY 首页各板块
  List<Widget> _buildCopySlivers(CopyMangaHome home, double hp) {
    final l10n = AppLocalizations.of(context)!;
    final bannerSlivers = <Widget>[];
    final sections = <Widget>[];
    final primarySections = <Widget>[];
    final secondarySections = <Widget>[];
    Widget? bannerCarousel;

    final bannerItems = home.banners
        .map(_MangaBannerItem.fromBanner)
        .where((item) => item.cover.isNotEmpty)
        .toList();
    if (bannerItems.isNotEmpty && _user.bannerVisible) {
      bannerCarousel = _MangaBannerCarousel(
        items: bannerItems,
        hp: hp,
        onTap: (comic) => _openComic(
          comic,
          ComicHeroTags.base(
            scope: 'copy-banner',
            pathWord: comic.pathWord,
            index: 0,
          ),
        ),
      );
      bannerSlivers.add(SliverToBoxAdapter(child: bannerCarousel));
    }

    void addSection(
      String title,
      IconData icon,
      List<Comic> list, {
      required String scope,
      bool twoRowGrid = false,
      VoidCallback? onMore,
      double topPadding = 0,
    }) {
      if (list.isEmpty) return;
      final section = _CopyCollapsibleSection(
        storageKey: scope,
        title: title,
        icon: icon,
        hp: hp,
        onMore: onMore,
        topPadding: topPadding,
        child: twoRowGrid
            ? _CopyTwoRowComicGrid(items: list, onTap: _openComic, scope: scope)
            : _CopyHorizontalComicList(
                items: list,
                onTap: _openComic,
                scope: scope,
              ),
      );
      // 宽屏双栏时推荐/排行榜进左窄栏，其余板块进右宽栏。
      (scope == 'copy-rec' || scope == 'copy-ranking'
              ? primarySections
              : secondarySections)
          .add(section);
      sections.add(section);
    }

    addSection(
      l10n.copyRecommend,
      Icons.auto_awesome,
      home.recComics,
      scope: 'copy-rec',
      topPadding: 8,
      onMore: () => context.pushNamed(
        AppRoutes.copyMangaList,
        pathParameters: {'kind': 'recommendations'},
      ),
    );
    if (home.rankDayComics.isNotEmpty ||
        home.rankWeekComics.isNotEmpty ||
        home.rankMonthComics.isNotEmpty) {
      final rankingSection = _CopyCollapsibleSection(
        storageKey: 'copy-ranking',
        title: l10n.copyRanking,
        icon: Icons.leaderboard,
        hp: hp,
        onMore: () => context.pushNamed(
          AppRoutes.copyMangaList,
          pathParameters: {'kind': 'ranking'},
        ),
        child: _CopyRankingTabs(
          dayItems: home.rankDayComics,
          weekItems: home.rankWeekComics,
          monthItems: home.rankMonthComics,
          onTap: _openComic,
        ),
      );
      primarySections.add(rankingSection);
      sections.add(rankingSection);
    }
    addSection(
      l10n.copyHotUpdate,
      Icons.local_fire_department,
      home.hotComics,
      scope: 'copy-hot',
    );
    addSection(
      l10n.copyNewArrival,
      Icons.fiber_new,
      home.newComics,
      scope: 'copy-new',
      onMore: () => context.pushNamed(
        AppRoutes.copyMangaList,
        pathParameters: {'kind': 'newest'},
      ),
    );
    addSection(
      l10n.copyFinished,
      Icons.done_all,
      home.finishComics,
      scope: 'copy-finish',
      onMore: () => context.pushNamed(
        AppRoutes.copyMangaList,
        pathParameters: {'kind': 'finished'},
      ),
    );

    final topicSection = _CopyTopicEntry(
      title: l10n.copyTopics,
      hp: hp,
      onTap: () => context.pushNamed(AppRoutes.copyTopics),
    );
    // 专题是独立入口，不参与普通板块的展开/收起。
    secondarySections.add(topicSection);
    sections.add(topicSection);

    final slivers = <Widget>[];
    if (MediaQuery.sizeOf(context).width >= 720) {
      // 宽屏：左窄栏放 banner + 推荐 + 排行榜，右宽栏放其余板块（2:3）。
      final left = <Widget>[
        if (bannerCarousel != null)
          Padding(
            padding: EdgeInsets.fromLTRB(hp, 8, hp, 12),
            child: bannerCarousel,
          ),
        ...primarySections,
      ];
      final right = secondarySections;
      slivers.add(
        SliverToBoxAdapter(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(flex: 2, child: Column(children: left)),
              const SizedBox(width: _mangaHomeCardSpacing),
              Flexible(flex: 3, child: Column(children: right)),
            ],
          ),
        ),
      );
    } else {
      // 竖屏：banner 在顶部全宽，板块逐块纵向叠放。
      // _CopyCollapsibleSection 已是普通盒子组件，需各自包 SliverToBoxAdapter。
      slivers.addAll(bannerSlivers);
      slivers.addAll([
        for (final section in sections) SliverToBoxAdapter(child: section),
      ]);
    }

    return slivers;
  }
}
