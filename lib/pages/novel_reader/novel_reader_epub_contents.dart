import 'package:flutter/material.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../l10n/app_localizations.dart';
import '../../models/novel_reader_rich.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import 'novel_reader_document.dart';

class NovelReaderEpubContents extends StatelessWidget {
  const NovelReaderEpubContents({
    super.key,
    required this.items,
    required this.document,
    required this.position,
  });

  final List<NovelReaderTocItem> items;
  final NovelTextDocument document;
  final NovelReaderAnchor position;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final currentItem = document.itemFor(position);
    var currentRow = -1;
    var nearestItem = -1;
    for (final (row, item) in items.indexed) {
      final index = document.itemFor(
        NovelReaderAnchor(
          entryIndex: item.target.entryIndex,
          paragraphIndex: item.target.paragraphIndex,
        ),
      );
      if (index <= currentItem && index >= nearestItem) {
        nearestItem = index;
        currentRow = row;
      }
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: AppSpacing.md,
                  ),
                  child: Text(
                    l10n.novelReaderContents,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ),
              IconButton(
                tooltip: l10n.closeButton,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const Divider(height: 1),
          Expanded(
            child: ScrollablePositionedList.builder(
              initialScrollIndex: currentRow > 4 ? currentRow - 1 : 0,
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              itemCount: items.length,
              itemBuilder: (context, row) {
                final item = items[row];
                final selected = row == currentRow;
                return Material(
                  color: selected
                      ? colors.secondaryContainer
                      : Colors.transparent,
                  borderRadius: AppRadius.mdR,
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    key: ValueKey('epub-toc-$row'),
                    selected: selected,
                    selectedColor: colors.onSecondaryContainer,
                    contentPadding: EdgeInsetsDirectional.only(
                      start:
                          AppSpacing.md +
                          AppSpacing.sm * item.depth.clamp(0, 4),
                      end: AppSpacing.md,
                    ),
                    title: Text(item.title),
                    onTap: () => Navigator.of(context).pop(item.target),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
