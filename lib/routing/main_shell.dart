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
part 'main_shell_parts/main_shell_capsule.dart';
part 'main_shell_parts/main_shell_navigation.dart';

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

/// 分支与可见序共用同一映射；隐藏时返回 -1，由导航选中态和滑动页位分别回退。
int _visibleIndexOfBranch(List<String> orderedKeys, int branchIndex) =>
    orderedKeys.indexWhere((key) => _navKeyToBranchIndex[key] == branchIndex);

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
    final visibleIndex = _visibleIndexOfBranch(
      orderedKeys,
      widget.navigationShell.currentIndex,
    );
    final navigation = _ShellNavigation(
      l10n: l10n,
      orderedKeys: orderedKeys,
      selectedIndex: visibleIndex < 0 ? 0 : visibleIndex,
      onSelected: (index) =>
          _goToDestination(orderedKeys, index, resetIfSelected: true),
    );
    final labelMode = _user.bottomNavLabelMode;
    final size = MediaQuery.sizeOf(context);
    // 宽 > 高且 ≥600 的横屏/宽窗口用左侧 NavigationRail，释放纵向空间；
    // 竖屏维持底部导航（含 capsule 样式与标签模式设置）。
    final useSideNav = size.width > size.height && size.width >= 600;
    final floatingNav = !useSideNav && _user.theme.floatingNavEnabled;

    final bar = useSideNav
        ? null
        : navigation.buildBottomBar(context, labelMode, floating: floatingNav);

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
                        navigation.buildRail(context, _openSideNavShortcut),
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
}
