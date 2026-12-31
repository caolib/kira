import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';

/// 书架顶栏的筛选按钮：图标触发轻量锚定菜单，勾选「有更新」「未读」即时
/// 生效且菜单保持打开，点外部关闭；菜单底部提供刷新设置入口。
class BookshelfFilterButton extends StatelessWidget {
  const BookshelfFilterButton({
    super.key,
    required this.showUpdateOnly,
    required this.showUnread,
    required this.onUpdateOnlyChanged,
    required this.onUnreadChanged,
    required this.onOpenRefreshSettings,
  });

  final bool showUpdateOnly;
  final bool showUnread;
  final ValueChanged<bool> onUpdateOnlyChanged;
  final ValueChanged<bool> onUnreadChanged;
  final VoidCallback onOpenRefreshSettings;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final ink = InkTheme.maybeOf(context);
    final count = (showUpdateOnly ? 1 : 0) + (showUnread ? 1 : 0);
    final itemStyle = MenuItemButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      minimumSize: const Size(176, 44),
      foregroundColor: cs.onSurface,
      textStyle: tt.bodyMedium,
    );

    Widget item({
      required bool selected,
      required String label,
      required VoidCallback onTap,
    }) {
      return MenuItemButton(
        closeOnActivate: false,
        style: itemStyle,
        leadingIcon: Icon(
          selected ? AppGlyph.checked : AppGlyph.unchecked,
          size: AppIconSize.md,
          color: selected ? cs.primary : cs.onSurfaceVariant,
        ),
        onPressed: onTap,
        child: Text(label),
      );
    }

    return MenuAnchor(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(
          ink?.paper ?? cs.surfaceContainerHigh,
        ),
        elevation: WidgetStatePropertyAll(ink == null ? 3 : 0),
        side: ink == null
            ? null
            : WidgetStatePropertyAll(BorderSide(color: ink.border, width: 2)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: AppSpacing.xs),
        ),
        minimumSize: const WidgetStatePropertyAll(Size(176, 0)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: ink == null ? AppRadius.mdR : BorderRadius.zero,
          ),
        ),
      ),
      menuChildren: [
        item(
          selected: showUpdateOnly,
          label: l10n.hasUpdate,
          onTap: () => onUpdateOnlyChanged(!showUpdateOnly),
        ),
        item(
          selected: showUnread,
          label: l10n.unread,
          onTap: () => onUnreadChanged(!showUnread),
        ),
        const Divider(height: 1),
        MenuItemButton(
          style: itemStyle,
          leadingIcon: Icon(
            AppGlyph.settings,
            size: AppIconSize.md,
            color: cs.onSurfaceVariant,
          ),
          onPressed: onOpenRefreshSettings,
          child: Text(l10n.bookshelfRefreshSettings),
        ),
      ],
      builder: (context, controller, _) => ActionChip(
        avatar: const Icon(AppGlyph.filter, size: AppIconSize.md),
        label: count > 0 ? Text('$count') : const SizedBox.shrink(),
        labelPadding: count > 0 ? null : EdgeInsets.zero,
        tooltip: l10n.filterLabel,
        backgroundColor: count > 0 ? cs.secondaryContainer : null,
        shape: ink == null ? null : const RoundedRectangleBorder(),
        side: ink == null
            ? null
            : BorderSide(color: ink.border, width: count > 0 ? 2 : 1),
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}
