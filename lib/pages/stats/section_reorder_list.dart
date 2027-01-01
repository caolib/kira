part of '../stats_page.dart';

/// 设置抽屉里"显示组件"节的可拖拽列表。
///
/// 三行顺序由 [ReaderSettings.readingStatsSectionOrder] 决定；长按行首把手拖动
/// 重排，松手后调 [onReorder] 写回。每行右侧的显示开关走 [onToggle]，关闭
/// 最后一个时会由父级弹出"至少保留一个"提示。
class _SectionReorderList extends StatelessWidget {
  final BuildContext ctx;
  final void Function(void Function()) setSheetState;
  final Future<void> Function(
    BuildContext sheetCtx,
    void Function(void Function()) setSheetState, {
    required String sectionId,
    required bool next,
  })
  onToggle;
  final Future<void> Function(List<String> newOrder) onReorder;
  final List<String> order;
  final Map<String, bool> visibility;
  final bool isNovel;

  const _SectionReorderList({
    required this.ctx,
    required this.setSheetState,
    required this.onToggle,
    required this.onReorder,
    required this.order,
    required this.visibility,
    required this.isNovel,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final meta = <String, ({IconData icon, String label, bool value})>{
      'overview': (
        icon: AppGlyph.comic,
        label: l10n.statsSectionOverview,
        value: visibility['overview']!,
      ),
      'tags': (
        icon: AppGlyph.styleOutlined,
        label: l10n.statsSectionTags,
        value: visibility['tags']!,
      ),
      'activity': (
        icon: AppGlyph.calendar,
        label: l10n.statsSectionActivity,
        value: visibility['activity']!,
      ),
    };

    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: order.length,
      onReorderItem: (oldIndex, newIndex) {
        // onReorderItem 已对 newIndex 做过校正（移除 oldIndex 处的项后），
        // 直接 remove+insert 即可。
        final next = List<String>.of(order);
        final item = next.removeAt(oldIndex);
        next.insert(newIndex, item);
        onReorder(next);
      },
      proxyDecorator: (child, _, _) => Material(
        color: Colors.transparent,
        elevation: InkTheme.maybeOf(context) == null ? 2 : 0,
        borderRadius: BorderRadius.circular(8),
        child: child,
      ),
      itemBuilder: (context, i) {
        final id = order[i];
        final m = meta[id]!;
        return Padding(
          key: ValueKey(id),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: SettingAnchor(
            id:
                'stats.${isNovel ? 'novel' : 'stats'}Section${switch (id) {
                  'overview' => 'Overview',
                  'tags' => 'Tags',
                  _ => 'Activity',
                }}',
            child: Row(
              children: [
                // 拖拽把手：长按启动拖动
                ReorderableDragStartListener(
                  index: i,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Icon(
                      AppGlyph.dragHandle,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
                Icon(m.icon, color: cs.primary),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    m.label,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
                Switch(
                  value: m.value,
                  onChanged: (v) =>
                      onToggle(ctx, setSheetState, sectionId: id, next: v),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
