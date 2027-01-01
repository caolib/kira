part of '../main_shell.dart';

/// 三种导航共用的图标、文案和红点策略。只存文案的读取方式，不缓存当前语言。
final _navItems = {
  'comic': _NavItem(
    AppGlyph.comic,
    AppGlyph.comicSelected,
    (l10n) => l10n.comicTabLabel,
  ),
  'novel': _NavItem(
    AppGlyph.novel,
    AppGlyph.novelSelected,
    (l10n) => l10n.novelTitle,
  ),
  'search': _NavItem(
    AppGlyph.search,
    AppGlyph.searchSelected,
    (l10n) => l10n.searchTabLabel,
  ),
  // 书架用爱心：bookmark 图标留给「书签」功能。
  'bookshelf': _NavItem(
    AppGlyph.heart,
    AppGlyph.heartFilled,
    (l10n) => l10n.bookshelfTabLabel,
  ),
  'profile': _NavItem(
    AppGlyph.profile,
    AppGlyph.profileSelected,
    (l10n) => l10n.profileTabLabel,
    noticeBadge: true,
  ),
};

class _NavItem {
  const _NavItem(
    this.icon,
    this.selectedIcon,
    this.label, {
    this.noticeBadge = false,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String Function(AppLocalizations) label;
  final bool noticeBadge;

  // 经典栏/侧栏只包图标，胶囊则包住含标签和语义的整个 leading。
  Widget withBadge(Widget child) =>
      noticeBadge ? _NoticeBadgeIcon(child: child) : child;
}

/// 每次宿主构建时按同一可见序生成。分支切换、焦点和记忆仍由 MainShell 处理。
class _ShellNavigation {
  _ShellNavigation({
    required this.l10n,
    required List<String> orderedKeys,
    required this.selectedIndex,
    required this.onSelected,
  }) : items = [for (final key in orderedKeys) _navItems[key]!];

  final AppLocalizations l10n;
  final List<_NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  Widget buildRail(BuildContext context, ValueChanged<String> openShortcut) {
    final cs = Theme.of(context).colorScheme;
    final ink = InkTheme.maybeOf(context);
    return ColoredBox(
      color: ink?.paper ?? cs.surfaceContainer,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (layoutContext, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: NavigationRail(
                  selectedIndex: selectedIndex,
                  onDestinationSelected: onSelected,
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
                      : Theme.of(layoutContext).textTheme.labelMedium?.copyWith(
                          color: ink.ink,
                          fontWeight: FontWeight.w800,
                        ),
                  labelType: NavigationRailLabelType.all,
                  groupAlignment: 0.0,
                  destinations: [
                    for (final item in items)
                      NavigationRailDestination(
                        icon: item.withBadge(Icon(item.icon)),
                        selectedIcon: item.withBadge(Icon(item.selectedIcon)),
                        label: Text(item.label(l10n)),
                      ),
                  ],
                  trailing: _buildSideNavShortcuts(context, openShortcut),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSideNavShortcuts(
    BuildContext context,
    ValueChanged<String> openShortcut,
  ) {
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
            onTap: () => openShortcut(AppRoutes.bookmarks),
          ),
          _SideNavShortcutButton(
            icon: AppGlyph.history,
            label: l10n.sideNavBrowseLabel,
            tooltip: l10n.browseHistoryTitle,
            onTap: () => openShortcut(AppRoutes.browseHistory),
          ),
          _SideNavShortcutButton(
            icon: AppGlyph.download,
            label: l10n.sideNavDownloadLabel,
            tooltip: l10n.downloadCenterTitle,
            onTap: () => openShortcut(AppRoutes.downloadCenter),
          ),
        ],
      ),
    );
  }

  Widget buildBottomBar(
    BuildContext context,
    BottomNavLabelMode labelMode, {
    required bool floating,
  }) {
    final child = labelMode == BottomNavLabelMode.always
        ? _buildClassicNavBar(context)
        : _buildCapsuleNavBar(
            context,
            showSelectedLabel: labelMode == BottomNavLabelMode.selectedOnly,
            floating: floating,
          );
    return _BottomBarShell(
      floating: floating,
      child: SafeArea(top: false, child: child),
    );
  }

  Widget _buildClassicNavBar(BuildContext context) {
    final ink = InkTheme.maybeOf(context);
    return NavigationBar(
      animationDuration: prefersReducedMotion(context) ? Duration.zero : null,
      selectedIndex: selectedIndex,
      onDestinationSelected: onSelected,
      backgroundColor: Colors.transparent,
      elevation: 0,
      indicatorColor: ink?.solid,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      destinations: [
        for (final item in items)
          NavigationDestination(
            icon: item.withBadge(Icon(item.icon, color: ink?.ink)),
            selectedIcon: item.withBadge(
              Icon(item.selectedIcon, color: ink?.onSolid),
            ),
            label: item.label(l10n),
          ),
      ],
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
