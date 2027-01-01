import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';
import '../l10n/app_localizations.dart';
import '../models/api_ordering.dart';
import '../models/comic.dart' as m;
import '../models/comic.dart' hide Theme;
import '../models/user_manager.dart';
import '../repositories/search_init_repository.dart';
import '../routing/branch_activation.dart';
import '../routing/route_contracts.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../utils/app_logger.dart';
import '../utils/network_error.dart';
import '../utils/screen_layout.dart';
import '../widgets/app_loading_indicator.dart';
import '../widgets/back_to_top_button.dart';
import '../widgets/branch_bottom_slack.dart';
import '../widgets/comic_card_skeleton.dart';
import '../widgets/comic_hero_tags.dart';
import '../widgets/error_retry_view.dart';
import '../widgets/filter_chip_row.dart';
import '../widgets/ink_illustration.dart';
import '../widgets/load_more_footer.dart';
import '../widgets/nav_bar_inset.dart';
import '../widgets/result_scroll_listener.dart';
import '../widgets/section_header.dart';
import '../widgets/sliver_comic_grid_skeleton.dart';
import 'home_page.dart' show ComicCard;
import 'search/search_tab_layout.dart';

part 'search/discover_tab.dart';
part 'search/search_tab.dart';
part 'search/search_widgets.dart';

/// 搜索页容器：顶部两个标签页——「搜索」与「发现」。
///
/// 两者职责刻意分开，因为服务端能力不同：
/// - **搜索**：只有关键字，固定走 HOT 源的 `/api/v3/search/comic`；
/// - **发现**：没有搜索框，靠题材 tag / 大分类筛选，可在 HOT / COPY 两个源之间切换。
///
/// 这个接口差异是硬约束——`/api/v3/search/comic` 不认 `theme` / `top`，
/// 而 `/api/v3/comics` 不认关键字，所以两者无法合并成一个界面。
/// 轻小说的关键字搜索与题材筛选则完全留在轻小说界面（见 NovelSearchTab），
/// 因为小说题材与漫画题材是两套数据，重复搬到这里只会出现两份相同列表。
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.api, this.initRepository});

  final ApiClient? api;
  final SearchInitRepository? initRepository;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage>
    with SingleTickerProviderStateMixin {
  final _user = UserManager();
  late final _api = widget.api ?? ApiClient();
  late final _initRepository =
      widget.initRepository ?? SearchInitRepository(api: _api);
  late final TabController _tabController = TabController(
    length: 2,
    // 冷启动回到上次停留的标签（「发现」页用得多的用户不必每次手动切）。
    initialIndex: _user.searchTabIndex,
    vsync: this,
  );

  @override
  void initState() {
    super.initState();
    _tabController.addListener(_onTabChanged);
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  /// 只在滑动/切换真正停下时落盘，避免 [TabController] 动画期间频繁写入。
  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    unawaited(_user.setSearchTabIndex(_tabController.index));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final topInset = MediaQuery.of(context).padding.top;

    return Scaffold(
      body: Column(
        children: [
          // 标签栏固定在顶部不参与滚动：两个 tab 的滚动区域各自独立。
          Padding(
            padding: EdgeInsets.only(top: topInset),
            child: TabBar(
              controller: _tabController,
              onTap: (_) => FocusManager.instance.primaryFocus?.unfocus(),
              tabs: [
                Tab(text: l10n.searchTabLabel),
                Tab(text: l10n.discoverTabLabel),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              // 横滑留给主导航，内部标签通过顶部 TabBar 切换。
              physics: const NeverScrollableScrollPhysics(),
              children: [
                AnimatedBuilder(
                  animation: _tabController,
                  builder: (context, _) => ExcludeFocus(
                    excluding: _tabController.index != 0,
                    child: _SearchTab(
                      api: _api,
                      initRepository: _initRepository,
                      isActive: _tabController.index == 0,
                    ),
                  ),
                ),
                _DiscoverTab(api: _api, initRepository: _initRepository),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
