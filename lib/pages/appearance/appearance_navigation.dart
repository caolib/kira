part of '../appearance_page.dart';

extension _AppearanceNavigation on _AppearancePageState {
  static const _navMeta = {
    'comic': (AppGlyph.comic, AppGlyph.comicSelected),
    'novel': (AppGlyph.novel, AppGlyph.novelSelected),
    'search': (AppGlyph.search, AppGlyph.searchSelected),
    'bookshelf': (AppGlyph.heart, AppGlyph.heartFilled),
    'profile': (AppGlyph.profile, AppGlyph.profileSelected),
  };

  String _navLabel(String key, AppLocalizations l10n) => switch (key) {
    'comic' => l10n.comicTabLabel,
    'novel' => l10n.novelTitle,
    'search' => l10n.searchTabLabel,
    'bookshelf' => l10n.bookshelfTabLabel,
    'profile' => l10n.profileTabLabel,
    _ => key,
  };

  String _bottomNavLabelModeLabel(
    BottomNavLabelMode mode,
    AppLocalizations l10n,
  ) => switch (mode) {
    BottomNavLabelMode.selectedOnly =>
      l10n.appearanceBottomNavLabelModeSelectedOnly,
    BottomNavLabelMode.hidden => l10n.appearanceBottomNavLabelModeHidden,
    BottomNavLabelMode.always => l10n.appearanceBottomNavLabelModeAlways,
  };

  Future<void> _selectBottomNavLabelMode(BottomNavLabelMode mode) async {
    await _user.setBottomNavLabelMode(mode);
    if (!mounted ||
        mode != BottomNavLabelMode.always ||
        !_user.theme.floatingNavEnabled ||
        _user.bottomNavLabelMode != BottomNavLabelMode.selectedOnly) {
      return;
    }
    showToast(
      context,
      AppLocalizations.of(context)!.appearanceFloatingNavLabelModeHint,
      duration: const Duration(seconds: 3),
    );
  }

  /// Give the selected capsule a bit more room so icon+label doesn't overflow
  /// the equally-split preview slots. On narrow screens, fall back to a
  /// scrollable min-width so labels can ellipsize instead of overflowing.
  List<double> _navPreviewItemWidths({
    required double availableWidth,
    required int itemCount,
    required int selectedIndex,
    required BottomNavLabelMode labelMode,
  }) {
    if (itemCount <= 0) return const [];
    final minWidth = switch (labelMode) {
      BottomNavLabelMode.always => 56.0,
      BottomNavLabelMode.selectedOnly => 48.0,
      BottomNavLabelMode.hidden => 44.0,
    };
    final equal = availableWidth / itemCount;
    if (equal < minWidth) {
      return List<double>.filled(itemCount, minWidth);
    }
    if (labelMode != BottomNavLabelMode.selectedOnly ||
        selectedIndex < 0 ||
        selectedIndex >= itemCount ||
        equal >= 72) {
      return List<double>.filled(itemCount, equal);
    }

    final selectedWidth = (equal + 28).clamp(equal, availableWidth * 0.34);
    final remaining = availableWidth - selectedWidth;
    final otherWidth = (remaining / (itemCount - 1)).clamp(minWidth, equal);
    return [
      for (var i = 0; i < itemCount; i++)
        i == selectedIndex ? selectedWidth.toDouble() : otherWidth.toDouble(),
    ];
  }

  List<Widget> _buildNavTiles(
    AppLocalizations l10n,
    ThemeData theme,
    InkTheme? ink,
  ) {
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    return [
      SettingAnchor(
        id: 'appearance.appearanceBottomNavLabelMode',
        child: SettingsChoiceTile(
          leading: Icon(AppGlyph.textFields, color: cs.onSurfaceVariant),
          title: Text(l10n.appearanceBottomNavLabelMode),
          trailing: SelectTile<BottomNavLabelMode>(
            wrapPillLabel: ink != null,
            value: _user.bottomNavLabelMode,
            items: [
              for (final mode in BottomNavLabelMode.values)
                SelectItem(mode, _bottomNavLabelModeLabel(mode, l10n)),
            ],
            onChanged: _selectBottomNavLabelMode,
          ),
        ),
      ),
      SettingAnchor(
        id: 'appearance.appearanceNavSwipeTitle',
        child: SettingsSwitchTile(
          secondary: Icon(AppGlyph.swipeOutlined, color: cs.onSurfaceVariant),
          title: Text(l10n.appearanceNavSwipeTitle),
          value: _user.theme.navSwipeEnabled,
          onChanged: (value) =>
              unawaited(_user.theme.setNavSwipeEnabled(value)),
        ),
      ),
      SettingAnchor(
        id: 'appearance.appearanceFloatingNavTitle',
        child: SettingsSwitchTile(
          secondary: Icon(AppGlyph.layersOutlined, color: cs.onSurfaceVariant),
          title: Text(l10n.appearanceFloatingNavTitle),
          value: _user.theme.floatingNavEnabled,
          onChanged: (value) =>
              unawaited(_user.theme.setFloatingNavEnabled(value)),
        ),
      ),
      SettingAnchor(
        id: 'appearance.appearanceNavOrder',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      AppGlyph.sort,
                      color: cs.onSurfaceVariant,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.appearanceNavOrder, style: tt.titleSmall),
                        const SizedBox(height: 2),
                        Text(
                          l10n.appearanceNavOrderDragHint,
                          style: tt.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              _buildNavOrderPreview(l10n, ink),
              const SizedBox(height: AppSpacing.xs),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _buildNavOrderPreview(AppLocalizations l10n, InkTheme? ink) =>
      SizedBox(
        height: _user.bottomNavLabelMode == BottomNavLabelMode.always ? 80 : 56,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // 与底部导航一致：轻小说关闭时不参与排序预览。
            final navOrder = _user.navOrder
                .where((key) => key != 'novel' || _user.showNovel)
                .toList();
            final itemCount = navOrder.length;
            final widths = _navPreviewItemWidths(
              availableWidth: constraints.maxWidth,
              itemCount: itemCount,
              selectedIndex: navOrder.indexOf(_user.lastNavKey),
              labelMode: _user.bottomNavLabelMode,
            );

            return ReorderableListView.builder(
              scrollDirection: Axis.horizontal,
              buildDefaultDragHandles: false,
              padding: EdgeInsets.zero,
              itemCount: itemCount,
              onReorderItem: (oldIndex, newIndex) {
                final order = List<String>.of(navOrder);
                final item = order.removeAt(oldIndex);
                order.insert(newIndex, item);
                _user.setNavOrder(order);
              },
              itemBuilder: (context, index) {
                final key = navOrder[index];
                final meta = _navMeta[key]!;
                // 漫绘预览允许标签按实际字宽展开，超出行宽时由列表横向滚动。
                return ConstrainedBox(
                  key: ValueKey(key),
                  constraints: BoxConstraints(
                    minWidth: widths[index],
                    maxWidth: ink == null ? widths[index] : double.infinity,
                  ),
                  child: ReorderableDragStartListener(
                    index: index,
                    child: _NavOrderDestination(
                      icon: meta.$1,
                      selectedIcon: meta.$2,
                      label: _navLabel(key, l10n),
                      selected: key == _user.lastNavKey,
                      labelMode: _user.bottomNavLabelMode,
                    ),
                  ),
                );
              },
            );
          },
        ),
      );
}
