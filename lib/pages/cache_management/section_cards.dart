part of '../cache_management_page.dart';

class _FileCacheSectionCard extends StatelessWidget {
  _FileCacheSectionCard({
    required _FileCacheSection section,
    required this.selectionMode,
    required this.selected,
    required this.onToggleSelected,
    required this.onClear,
  }) : label = section.label,
       icon = section.icon,
       fileCount = section.fileCount,
       sizeBytes = section.sizeBytes,
       isEmpty = section.isEmpty,
       _fonts = null;

  _FileCacheSectionCard.fonts({
    required _FontCacheSection section,
    required this.selectionMode,
    required this.selected,
    required this.onToggleSelected,
    required this.onClear,
  }) : label = section.label,
       icon = AppGlyph.fontDownloadOutlined,
       fileCount = section.fonts.length,
       sizeBytes = section.sizeBytes,
       isEmpty = section.isEmpty,
       _fonts = section.fonts;

  final String label;
  final IconData icon;
  final int fileCount;
  final int sizeBytes;
  final bool isEmpty;
  // null 表示普通文件卡；搜索定位到空字体列表时仍显示可展开的字体卡。
  final List<_FontCacheEntry>? _fonts;
  final bool selectionMode;
  final bool selected;
  final VoidCallback onToggleSelected;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final sectionIcon = Icon(icon);
    final title = Text(label);
    final subtitle = Text(
      l10n.cacheFileCountSize(fileCount, _formatBytes(sizeBytes)),
      style: tt.bodySmall,
    );
    final fonts = _fonts;
    final Widget tile;
    if (selectionMode) {
      tile = ListTile(
        enabled: !isEmpty,
        onTap: isEmpty ? null : onToggleSelected,
        leading: Checkbox(
          value: selected,
          onChanged: isEmpty ? null : (_) => onToggleSelected(),
        ),
        title: title,
        subtitle: subtitle,
        trailing: sectionIcon,
      );
    } else if (fonts == null) {
      tile = ListTile(
        leading: sectionIcon,
        title: title,
        subtitle: subtitle,
        trailing: FilledButton.tonalIcon(
          style: InkTheme.maybeOf(context)?.dangerButtonStyle,
          onPressed: isEmpty ? null : onClear,
          icon: const Icon(AppGlyph.cleaningServicesRounded),
          label: Text(l10n.cacheClearButton),
        ),
      );
    } else {
      tile = ExpansionTile(
        trailing: const AppExpansionArrow(),
        shape: const Border(),
        collapsedShape: const Border(),
        leading: sectionIcon,
        title: title,
        subtitle: subtitle,
        children: [
          const Divider(height: 1),
          for (final font in fonts)
            ListTile(
              leading: const Icon(AppGlyph.textFields),
              title: Text(font.name),
              trailing: Text(
                _formatBytes(font.sizeBytes),
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(
              children: [
                const Spacer(),
                FilledButton.icon(
                  style: InkTheme.maybeOf(context)?.dangerButtonStyle,
                  onPressed: isEmpty ? null : onClear,
                  icon: const Icon(AppGlyph.delete),
                  label: Text(l10n.deleteButton),
                ),
              ],
            ),
          ),
        ],
      );
    }
    return Card(color: cs.surfaceBright, child: tile);
  }
}
