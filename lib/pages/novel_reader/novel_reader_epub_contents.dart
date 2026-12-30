import 'package:flutter/material.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../models/novel_reader_rich.dart';
import '../../theme/app_spacing.dart';
import '../../theme/ink_theme.dart';
import 'novel_reader_contents_sheet.dart';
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
    final ink = InkTheme.maybeOf(context);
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
          Divider(height: 1, color: ink?.border),
          Expanded(
            child: ScrollablePositionedList.builder(
              initialScrollIndex: currentRow > 4 ? currentRow - 1 : 0,
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              itemCount: items.length,
              itemBuilder: (context, row) {
                final item = items[row];
                return NovelReaderChapterTile(
                  tileKey: ValueKey('epub-toc-$row'),
                  selected: row == currentRow,
                  depth: item.depth,
                  title: item.title,
                  onTap: () => Navigator.of(context).pop(item.target),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
