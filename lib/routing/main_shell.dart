import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_nav_bar/google_nav_bar.dart';

import '../l10n/app_localizations.dart';
import '../models/user_manager.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../utils/adaptive_motion.dart';
import '../utils/app_update.dart';
import '../utils/dialog_width.dart';
import '../utils/remote_notice_service.dart';
import '../utils/settings_rebuild_guard.dart';
import '../utils/toast.dart';
import '../widgets/nav_bar_inset.dart';
import '../widgets/startup_notice_dialog.dart';
import 'branch_activation.dart';
import 'route_contracts.dart';

part 'main_shell_parts/main_shell_badges.dart';
part 'main_shell_parts/main_shell_bottom_inset.dart';
part 'main_shell_parts/main_shell_branch_container.dart';

// Navigation key → branch index mapping.
// The branch order in StatefulShellRoute must match this.
const _navKeyToBranchIndex = {
  'comic': 0,
  'search': 1,
  'bookshelf': 2,
  'profile': 3,
  'novel': 4,
};

List<String> _visibleNavKeys(UserManager user) {
  final showNovel = user.showNovel;
  final keys = user.navOrder
      .where(
        (key) =>
            _navKeyToBranchIndex.containsKey(key) &&
            (key != 'novel' || showNovel),
      )
      .toList();
  return keys.isEmpty ? const [UserManager.defaultNavKey] : keys;
}

/// 底部导航分支容器的 GlobalKey：MainShell 通过它把拖动手势转发给容器做跟手滑动。
final _branchContainerKey = GlobalKey<_AnimatedBranchContainerState>();

/// Keeps every StatefulShellRoute branch alive while animating branch changes.
Widget buildMainShellNavigatorContainer(
  BuildContext context,
  StatefulNavigationShell navigationShell,
  List<Widget> children,
) {
  return _AnimatedBranchContainer(
    key: _branchContainerKey,
    currentIndex: navigationShell.currentIndex,
    children: children,
  );
}

/// Shell widget that wraps the bottom navigation bar around the
/// [StatefulNavigationShell] provided by GoRouter's [StatefulShellRoute].
class MainShell extends StatefulWidget {
  final StatefulNavigationShell navigationShell;

  const MainShell({super.key, required this.navigationShell});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell>
    with SettingsRebuildGuard<MainShell> {
  /// 首次返回后允许「再按一次退出」的窗口期。
  static const _backExitWindow = Duration(seconds: 2);

  final _user = UserManager();

  /// 底栏实际占用高度（含安全区与悬浮留白），用于把页面 FAB 顶到底栏上方。
  final _navBarHeight = ValueNotifier<double>(0);

  bool _didAutoCheckUpdate = false;
  bool _didCheckDisclaimer = false;
  bool _didCheckRemoteNotice = false;
  DateTime? _lastBackAttemptAt;

  @override
  void initState() {
    super.initState();
    _user.addListener(handleSettingsChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runStartupFlow();
    });
  }

  @override
  void dispose() {
    _user.removeListener(handleSettingsChanged);
    _navBarHeight.dispose();
    super.dispose();
  }

  /// 含 build 间接依赖：_visibleNavKeys 会读 navOrder / isLoggedIn。
  /// navOrder 是 List，Record 对它是引用相等，
  /// 必须展平后再参与比较。
  @override
  Object watchedSettings() => (
    _user.updateCheckFrequency,
    _user.bottomNavLabelMode,
    _user.disclaimerAccepted,
    _user.lastNavKey,
    _user.remoteNoticeEnabled,
    _user.isLoggedIn,
    _user.navOrder.join('\u0000'),
    _user.showNovel,
    _user.theme.navSwipeEnabled,
    _user.theme.floatingNavEnabled,
    _user.theme.backExitConfirm,
  );

  Future<void> _runStartupFlow() async {
    await _ensureDisclaimerAccepted();
    if (!mounted) return;
    await showStartupNoticeIfNeeded(context);
    if (!mounted) return;
    _restoreLastBranch();
    _maybeCheckRemoteNotice();
    if (!mounted) return;
    await _maybeAutoCheckUpdate();
  }

  void _restoreLastBranch() {
    // A direct link to another tab takes precedence over the saved destination.
    if (widget.navigationShell.currentIndex != 0) return;
    final lastKey = _user.lastNavKey;
    // 已隐藏的分支不再恢复（如关闭轻小说开关后 lastNavKey 仍是 'novel'）。
    if (!_visibleNavKeys(_user).contains(lastKey)) return;
    final branchIndex = _navKeyToBranchIndex[lastKey];
    if (branchIndex != null &&
        branchIndex != widget.navigationShell.currentIndex) {
      widget.navigationShell.goBranch(branchIndex);
    }
  }

  Future<void> _ensureDisclaimerAccepted() async {
    if (_didCheckDisclaimer || _user.disclaimerAccepted || !mounted) return;
    _didCheckDisclaimer = true;

    final l10n = AppLocalizations.of(context)!;
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _DisclaimerDialog(
        items: _disclaimerItems(l10n),
        confirmLabel: l10n.disclaimerConfirmAgeAndTerms,
      ),
    );
    if (!mounted) return;

    if (accepted == true) {
      await _user.setDisclaimerAccepted(true);
    }
  }

  List<String> _disclaimerItems(AppLocalizations l10n) => [
    l10n.appDisclaimerItem1,
    l10n.appDisclaimerItem2,
    l10n.appDisclaimerItem3,
    l10n.appDisclaimerItem4,
    l10n.appDisclaimerItem5,
    l10n.appDisclaimerItem6,
  ];

  Future<void> _maybeAutoCheckUpdate() async {
    if (!mounted || _didAutoCheckUpdate) return;
    _didAutoCheckUpdate = true;
    await AppUpdateService.checkOnStartup(context);
  }

  void _maybeCheckRemoteNotice() {
    if (!mounted || _didCheckRemoteNotice || !_user.remoteNoticeEnabled) return;
    _didCheckRemoteNotice = true;
    unawaited(RemoteNoticeService.syncSilently());
  }

  static const _navItemData = {
    'comic': _NavItem(
      icon: AppGlyph.comic,
      selectedIcon: AppGlyph.comicSelected,
      labelKey: 'comic',
    ),
    'novel': _NavItem(
      icon: AppGlyph.novel,
      selectedIcon: AppGlyph.novelSelected,
      labelKey: 'novel',
    ),
    'search': _NavItem(
      icon: AppGlyph.search,
      selectedIcon: AppGlyph.searchSelected,
      labelKey: 'search',
    ),
    // 书架用爱心：bookmark 图标留给「书签」功能。
    'bookshelf': _NavItem(
      icon: AppGlyph.heart,
      selectedIcon: AppGlyph.heartFilled,
      labelKey: 'bookshelf',
    ),
    'profile': _NavItem(
      icon: AppGlyph.profile,
      selectedIcon: AppGlyph.profileSelected,
      labelKey: 'profile',
    ),
  };

  static String _navLabel(AppLocalizations l10n, String key) {
    switch (key) {
      case 'comic':
        return l10n.comicTabLabel;
      case 'novel':
        return l10n.novelTitle;
      case 'search':
        return l10n.searchTabLabel;
      case 'bookshelf':
        return l10n.bookshelfTabLabel;
      case 'profile':
        return l10n.profileTabLabel;
      default:
        return key;
    }
  }

  int _selectedIndex(List<String> orderedKeys) {
    final currentBranch = widget.navigationShell.currentIndex;
    // Map current branch index back to nav key
    final currentKey = _navKeyToBranchIndex.entries
        .where((e) => e.value == currentBranch)
        .map((e) => e.key)
        .firstOrNull;
    if (currentKey != null && orderedKeys.contains(currentKey)) {
      return orderedKeys.indexOf(currentKey);
    }
    // Fallback: find the ordered key whose branch index matches
    for (var i = 0; i < orderedKeys.length; i++) {
      final branchIndex = _navKeyToBranchIndex[orderedKeys[i]];
      if (branchIndex == currentBranch) return i;
    }
    return 0;
  }

  void _goToDestination(
    List<String> orderedKeys,
    int index, {
    bool resetIfSelected = false,
  }) {
    final navKey = orderedKeys[index];
    final branchIndex = _navKeyToBranchIndex[navKey];
    if (branchIndex != null) {
      FocusManager.instance.primaryFocus?.unfocus();
      widget.navigationShell.goBranch(
        branchIndex,
        initialLocation:
            resetIfSelected &&
            branchIndex == widget.navigationShell.currentIndex,
      );
    }
    unawaited(_user.setLastNavKey(navKey));
  }

  void _onHorizontalDragEnd(DragEndDetails details, List<String> orderedKeys) {
    // 容器负责收尾动画并返回落点；这里把结果提交给路由（同步 lastNavKey）。
    final state = _branchContainerKey.currentState;
    final destIndex = state?.settleFromPointer(details);
    if (destIndex == null) return;
    _goToDestination(orderedKeys, destIndex);
  }

  /// 双击返回退出：第一次返回只提示，窗口期内再返回才真正退出。
  void _handleBackAttempt() {
    final now = DateTime.now();
    final lastAttempt = _lastBackAttemptAt;
    if (lastAttempt != null && now.difference(lastAttempt) <= _backExitWindow) {
      _lastBackAttemptAt = null;
      SystemNavigator.pop();
      return;
    }

    _lastBackAttemptAt = now;
    showToast(
      context,
      AppLocalizations.of(context)!.backAgainToExitToast,
      duration: _backExitWindow,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ink = InkTheme.maybeOf(context);
    final orderedKeys = _visibleNavKeys(_user);
    final selectedIndex = _selectedIndex(orderedKeys);
    final labelMode = _user.bottomNavLabelMode;
    final size = MediaQuery.sizeOf(context);
    // 宽 > 高且 ≥600 的横屏/宽窗口用左侧 NavigationRail，释放纵向空间；
    // 竖屏维持底部导航（含 capsule 样式与标签模式设置）。
    final useSideNav = size.width > size.height && size.width >= 600;
    final floatingNav = !useSideNav && _user.theme.floatingNavEnabled;

    final bar = useSideNav
        ? null
        : labelMode == BottomNavLabelMode.always
        ? _buildClassicNavBar(
            orderedKeys: orderedKeys,
            selectedIndex: selectedIndex,
            l10n: l10n,
            floating: floatingNav,
          )
        : _buildCapsuleNavBar(
            orderedKeys: orderedKeys,
            selectedIndex: selectedIndex,
            l10n: l10n,
            showSelectedLabel: labelMode == BottomNavLabelMode.selectedOnly,
            floating: floatingNav,
          );

    // canPop=false 只作用于 shell 路由本身：分支内已 push 的页面、根导航栈上
    // 的顶层页面各自先处理返回，走不到这里。
    return PopScope(
      canPop: !_user.theme.backExitConfirm,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleBackAttempt();
      },
      child: Scaffold(
        // 悬浮模式必须让页面内容延伸到导航栏下方，否则底栏四周露出的是
        // Scaffold 背景色，看起来就成了「矩形里套一个胶囊」而非悬浮。
        extendBody: floatingNav,
        // 背景铺到窗口边缘，内容统一避让横屏两侧的刘海/系统栏。
        // 只消费水平 inset，顶部和底部仍由各页面及导航组件处理。
        body: SafeArea(
          top: false,
          bottom: false,
          child: ValueListenableBuilder<double>(
            valueListenable: _navBarHeight,
            builder: (_, barHeight, _) => _BottomInsetForNestedFab(
              // 只在悬浮模式下让位：固定模式底栏不覆盖内容，页面 Scaffold 的
              // contentBottom 已减掉底栏高度，再补一次会让 FAB 抬高两次。
              barHeight: floatingNav ? barHeight : 0,
              child: useSideNav
                  ? Row(
                      children: [
                        _buildSideNavRail(
                          orderedKeys: orderedKeys,
                          selectedIndex: selectedIndex,
                          l10n: l10n,
                        ),
                        VerticalDivider(
                          width: ink == null ? 1 : 2,
                          thickness: ink == null ? 1 : 2,
                          color:
                              ink?.border ??
                              Theme.of(context).colorScheme.outlineVariant
                                  .withValues(alpha: 0.6),
                        ),
                        Expanded(child: _buildBranchArea(orderedKeys)),
                      ],
                    )
                  : _buildBranchArea(orderedKeys),
            ),
          ),
        ),
        bottomNavigationBar: bar == null
            ? null
            : _MeasureHeight(
                onHeight: (height) => _navBarHeight.value = height,
                child: bar,
              ),
      ),
    );
  }

  /// 分支内容区：navSwipeEnabled 时外挂横向拖动手势做分支跟手切换。
  Widget _buildBranchArea(List<String> orderedKeys) {
    return _user.theme.navSwipeEnabled
        ? GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (details) =>
                _branchContainerKey.currentState?.dragBegin(details),
            onHorizontalDragUpdate: (details) =>
                _branchContainerKey.currentState?.dragUpdate(details),
            onHorizontalDragEnd: (details) {
              _onHorizontalDragEnd(details, orderedKeys);
            },
            onHorizontalDragCancel: () =>
                _branchContainerKey.currentState?.dragCancel(),
            child: widget.navigationShell,
          )
        : widget.navigationShell;
  }

  void _openSideNavShortcut(String routeName) {
    FocusManager.instance.primaryFocus?.unfocus();
    context.pushNamed(routeName);
  }

  Widget _buildSideNavRail({
    required List<String> orderedKeys,
    required int selectedIndex,
    required AppLocalizations l10n,
  }) {
    final cs = Theme.of(context).colorScheme;
    final ink = InkTheme.maybeOf(context);
    return ColoredBox(
      color: ink?.paper ?? cs.surfaceContainer,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: NavigationRail(
                  selectedIndex: selectedIndex,
                  onDestinationSelected: (index) => _goToDestination(
                    orderedKeys,
                    index,
                    resetIfSelected: true,
                  ),
                  backgroundColor: Colors.transparent,
                  indicatorColor: ink?.solid,
                  indicatorShape: ink == null ? null : _RailBubble(ink.shadow),
                  selectedIconTheme: ink == null
                      ? null
                      : IconThemeData(color: ink.onSolid),
                  unselectedIconTheme: ink == null
                      ? null
                      : IconThemeData(color: ink.ink),
                  selectedLabelTextStyle: ink == null
                      ? null
                      : Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: ink.ink,
                          fontWeight: FontWeight.w800,
                        ),
                  labelType: NavigationRailLabelType.all,
                  groupAlignment: 0.0,
                  destinations: [
                    for (final key in orderedKeys)
                      _buildRailDestination(
                        key: key,
                        label: _navLabel(l10n, key),
                      ),
                  ],
                  trailing: _buildSideNavShortcuts(l10n),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSideNavShortcuts(AppLocalizations l10n) {
    final cs = Theme.of(context).colorScheme;
    final ink = InkTheme.maybeOf(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: ink == null ? 28 : 48,
            child: Divider(
              height: ink == null ? 1 : 2,
              thickness: ink == null ? 1 : 2,
              color: ink?.border ?? cs.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _SideNavShortcutButton(
            icon: AppGlyph.bookmarks,
            label: l10n.bookmarksTitle,
            onTap: () => _openSideNavShortcut(AppRoutes.bookmarks),
          ),
          _SideNavShortcutButton(
            icon: AppGlyph.history,
            label: l10n.sideNavBrowseLabel,
            tooltip: l10n.browseHistoryTitle,
            onTap: () => _openSideNavShortcut(AppRoutes.browseHistory),
          ),
          _SideNavShortcutButton(
            icon: AppGlyph.download,
            label: l10n.sideNavDownloadLabel,
            tooltip: l10n.downloadCenterTitle,
            onTap: () => _openSideNavShortcut(AppRoutes.downloadCenter),
          ),
        ],
      ),
    );
  }

  NavigationRailDestination _buildRailDestination({
    required String key,
    required String label,
  }) {
    final item = _navItemData[key]!;
    if (key != 'profile') {
      return NavigationRailDestination(
        icon: Icon(item.icon),
        selectedIcon: Icon(item.selectedIcon),
        label: Text(label),
      );
    }

    return NavigationRailDestination(
      icon: _NoticeBadgeIcon(child: Icon(item.icon)),
      selectedIcon: _NoticeBadgeIcon(child: Icon(item.selectedIcon)),
      label: Text(label),
    );
  }

  Widget _buildClassicNavBar({
    required List<String> orderedKeys,
    required int selectedIndex,
    required AppLocalizations l10n,
    required bool floating,
  }) {
    final ink = InkTheme.maybeOf(context);
    return _BottomBarShell(
      floating: floating,
      child: SafeArea(
        top: false,
        child: NavigationBar(
          animationDuration: prefersReducedMotion(context)
              ? Duration.zero
              : null,
          selectedIndex: selectedIndex,
          onDestinationSelected: (index) =>
              _goToDestination(orderedKeys, index, resetIfSelected: true),
          backgroundColor: Colors.transparent,
          elevation: 0,
          indicatorColor: ink?.solid,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: [
            for (final key in orderedKeys)
              _buildClassicDestination(key: key, label: _navLabel(l10n, key)),
          ],
        ),
      ),
    );
  }

  NavigationDestination _buildClassicDestination({
    required String key,
    required String label,
  }) {
    final item = _navItemData[key]!;
    final ink = InkTheme.maybeOf(context);
    final icon = Icon(item.icon, color: ink?.ink);
    final selected = Icon(item.selectedIcon, color: ink?.onSolid);

    return NavigationDestination(
      icon: key == 'profile' ? _NoticeBadgeIcon(child: icon) : icon,
      selectedIcon: key == 'profile'
          ? _NoticeBadgeIcon(child: selected)
          : selected,
      label: label,
    );
  }

  Widget _buildCapsuleNavBar({
    required List<String> orderedKeys,
    required int selectedIndex,
    required AppLocalizations l10n,
    required bool showSelectedLabel,
    required bool floating,
  }) {
    final cs = Theme.of(context).colorScheme;
    final ink = InkTheme.maybeOf(context);
    final speech = floating && ink != null;
    // Keep the icon legible at large text sizes, but spend the extra width on
    // the label instead of making every inactive tab wider. The GNav package
    // lays its tabs in a non-flexing Row, so these values must be derived from
    // the actual available width.
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final reducedMotion = prefersReducedMotion(context);
    return _BottomBarShell(
      floating: floating,
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compactness = (constraints.maxWidth / 360).clamp(0.75, 1.0);
            final iconSize = (24 * textScale.clamp(1.0, 1.1)).clamp(22.0, 26.0);
            final outerHorizontal = 8 * compactness;
            final hPad = (showSelectedLabel ? 8.0 : 10.0) * compactness;
            final vPad = 10.0 * compactness;
            final gap = showSelectedLabel ? 4.0 * compactness : 0.0;
            // GNav 以非弹性 Row 排列各项，先给每个图标和点击留白预留宽度。
            final labelWidth =
                constraints.maxWidth -
                2 * outerHorizontal -
                orderedKeys.length * (iconSize + 2 * hPad) -
                AppSpacing.xs;
            return Padding(
              padding: EdgeInsets.symmetric(
                horizontal: outerHorizontal,
                vertical: 8 * compactness,
              ),
              child: GNav(
                selectedIndex: selectedIndex,
                onTabChange: (index) =>
                    _goToDestination(orderedKeys, index, resetIfSelected: true),
                gap: gap,
                iconSize: iconSize,
                // Match Bettbox's capsule indicator timing/feel.
                duration: adaptiveDuration(
                  context,
                  const Duration(milliseconds: 250),
                ),
                // Linear when reduced motion to avoid residual easing drift.
                curve: reducedMotion ? Curves.linear : Curves.easeInOut,
                color: ink?.ink ?? cs.onSurfaceVariant,
                activeColor: speech
                    ? ink.ink
                    : ink?.onSolid ?? cs.onSecondaryContainer,
                tabBackgroundColor: speech
                    ? Colors.transparent
                    : ink?.solid ?? cs.secondaryContainer,
                rippleColor: cs.onSurface.withValues(alpha: 0.12),
                hoverColor: cs.onSurface.withValues(alpha: 0.08),
                padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                tabs: [
                  for (var index = 0; index < orderedKeys.length; index++)
                    _buildGButton(
                      key: orderedKeys[index],
                      label: showSelectedLabel && index == selectedIndex
                          ? _navLabel(l10n, orderedKeys[index])
                          : '',
                      semanticLabel: _navLabel(l10n, orderedKeys[index]),
                      selected: index == selectedIndex,
                      iconSize: iconSize,
                      labelWidth: labelWidth,
                      bubble: speech && index == selectedIndex
                          ? _SpeechBubble(
                              ink.ink,
                              ink.paper,
                              index == orderedKeys.length - 1,
                            )
                          : null,
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  GButton _buildGButton({
    required String key,
    required String label,
    required String semanticLabel,
    required bool selected,
    required double iconSize,
    required double labelWidth,
    required _SpeechBubble? bubble,
  }) {
    final item = _navItemData[key]!;
    final cs = Theme.of(context).colorScheme;
    final ink = InkTheme.maybeOf(context);
    final foreground =
        bubble?.color ??
        (selected
            ? ink?.onSolid ?? cs.onSecondaryContainer
            : ink?.ink ?? cs.onSurfaceVariant);
    final visual = Semantics(
      button: true,
      label: semanticLabel,
      selected: selected,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            selected ? item.selectedIcon : item.icon,
            size: iconSize,
            color: foreground,
          ),
          if (label.isNotEmpty && labelWidth > 0) ...[
            const SizedBox(width: AppSpacing.xs),
            ExcludeSemantics(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: labelWidth),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: ink == null
                          ? FontWeight.w600
                          : FontWeight.w800,
                      color: foreground,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    final leading = key == 'profile' ? _NoticeBadgeIcon(child: visual) : visual;
    return GButton(
      icon: item.selectedIcon,
      // Render the selected label in leading so the package's cloned GButton
      // does not duplicate it in the semantics tree. The localized name and
      // selected/button flags live on the single accessible leading node.
      leading: bubble == null
          ? leading
          : Transform.translate(
              offset: const Offset(0, -9),
              child: Transform.rotate(
                angle: -.065,
                child: CustomPaint(
                  key: const ValueKey('ink-nav-speech'),
                  painter: bubble,
                  child: leading,
                ),
              ),
            ),
    );
  }
}

/// 气泡尖角指向内容区。选中、悬停和键盘焦点共用这条轮廓，热区仍由侧栏管理。
class _RailBubble extends ShapeBorder {
  const _RailBubble(this.shadow);

  final Color shadow;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  ShapeBorder scale(double t) => this;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final rtl = textDirection == TextDirection.rtl;
    double x(double t) => rect.left + rect.width * (rtl ? 1 - t : t);
    double y(double t) => rect.top + rect.height * t;
    return Path()
      ..moveTo(x(.09), y(.07))
      ..lineTo(x(.84), y(0))
      ..lineTo(x(.85), y(.38))
      ..lineTo(x(1), y(.56))
      ..lineTo(x(.86), y(.62))
      ..lineTo(x(.87), y(.88))
      ..lineTo(x(.06), y(.94))
      ..close();
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final frame = getOuterPath(rect, textDirection: textDirection);
    final offset = Offset(textDirection == TextDirection.rtl ? -3 : 3, 3);
    // ShapeDecoration 已填好气泡，只在轮廓外绘制留白后的硬影。
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        frame.shift(offset),
        frame.shift(offset / 3),
      ),
      Paint()..color = shadow,
    );
  }
}

/// 侧边栏快捷入口按钮：与 [NavigationRailDestination] 保持相同的宽度与图文层级。
class _SideNavShortcutButton extends StatelessWidget {
  const _SideNavShortcutButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final String? tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Tooltip(
      message: tooltip ?? label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: InkTheme.maybeOf(context) == null
              ? AppRadius.lgR
              : BorderRadius.zero,
          onTap: onTap,
          child: SizedBox(
            width: 64,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.sm,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: AppIconSize.xl, color: cs.onSurfaceVariant),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 固定底栏用顶边线分隔内容，悬浮底栏在安全区内留出胶囊和投影的空间。
class _BottomBarShell extends StatelessWidget {
  const _BottomBarShell({required this.floating, required this.child});

  final bool floating;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ink = InkTheme.maybeOf(context);
    final bar = Material(
      color: floating ? Colors.transparent : ink?.paper ?? cs.surfaceContainer,
      elevation: floating || ink != null ? 0 : 3,
      shadowColor: ink == null ? AppShadows.floatingTint() : Colors.transparent,
      shape: floating || ink == null
          ? null
          : Border(top: BorderSide(color: ink.border, width: 2)),
      child: child,
    );
    if (!floating) return bar;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.sm,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ink?.paper ?? cs.surfaceContainer.withValues(alpha: 0.97),
            borderRadius: AppRadius.fullR,
            border: ink == null
                ? Border.all(color: cs.outlineVariant.withValues(alpha: 0.5))
                : Border.all(color: ink.border, width: 2.5),
            boxShadow: ink == null
                ? AppShadows.lg(cs)
                : [BoxShadow(color: ink.shadow, offset: const Offset(3, 3))],
          ),
          child: bar,
        ),
      ),
    );
  }
}

/// 在 GButton 原有的点击范围内抬高当前项。末项把强调线翻到内侧。
class _SpeechBubble extends CustomPainter {
  const _SpeechBubble(this.color, this.paper, this.flip);
  final Color color;
  final Color paper;
  final bool flip;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width + 14;
    final h = size.height + 15;
    canvas.save();
    canvas.translate(-7, -7.5);
    if (flip) {
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
    }
    final frame = Path()
      ..moveTo(0, 1)
      ..lineTo(w - 1, 0)
      ..lineTo(w, h - 1)
      ..lineTo(w * .44, h)
      ..lineTo(w * .22, h + 10)
      ..lineTo(w * .27, h)
      ..lineTo(0, h - 1)
      ..close();
    final paint = Paint()
      ..color = paper
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      frame,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
    canvas.drawPath(
      frame.shift(const Offset(2.5, 2.5)),
      paint
        ..style = PaintingStyle.fill
        ..color = color,
    );
    canvas.drawPath(frame, paint..color = paper);
    canvas.drawPath(
      frame,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color,
    );
    final ticks = Path()
      ..moveTo(w - 5, -4)
      ..lineTo(w - 6, -14)
      ..lineTo(w - 3, -13)
      ..close()
      ..moveTo(w, -3)
      ..lineTo(w + 6, -13)
      ..lineTo(w + 9, -10)
      ..close()
      ..moveTo(w + 3, 1)
      ..lineTo(w + 14, -5)
      ..lineTo(w + 14, -2)
      ..close();
    canvas.drawPath(ticks, paint..style = PaintingStyle.fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpeechBubble oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.paper != paper ||
      oldDelegate.flip != flip;
}
