part of '../novel_volume_catalog.dart';

enum _CatalogRowKind { volume, chapter, illustrations, status }

class _CatalogChapter {
  const _CatalogChapter(this.title, this.target, {this.depth = 0});

  final String title;
  final NovelReaderTarget target;
  final int depth;
}

class _CatalogRow {
  const _CatalogRow(this.kind, this.volume, {this.chapter, this.number = 0});

  final _CatalogRowKind kind;
  final NovelVolumeCatalogItem volume;
  final _CatalogChapter? chapter;
  final int number;
}

extension _NovelCatalogEntries on _NovelVolumeCatalogState {
  List<_CatalogChapter> _chapters(NovelVolumeDetail detail) {
    if (_chapterLists[detail] case final cached?) return cached;
    final toc = detail.toc;
    final chapters = toc != null && toc.isNotEmpty
        ? [
            for (final item in toc)
              _CatalogChapter(item.title, item.target, depth: item.depth),
          ]
        : [
            for (final (index, entry) in detail.volume.contents.indexed)
              if (!entry.isImage)
                _CatalogChapter(
                  entry.name,
                  NovelReaderTarget(entryIndex: index),
                ),
          ];
    _chapterLists[detail] = chapters;
    return chapters;
  }

  /// Never highlight a different chapter after a directory index was replaced.
  /// EPUB headings can share an entry, so select the nearest paragraph anchor.
  int? _currentChapter(NovelVolumeDetail detail) {
    final progress = widget.lastReadProgress;
    if (progress == null) return null;
    final entries = detail.volume.contents;
    if (progress.entryIndex >= entries.length ||
        entries[progress.entryIndex].isImage) {
      return null;
    }
    final chapters = _chapters(detail);
    if (detail.toc?.isNotEmpty == true) {
      int? selected;
      NovelReaderTarget? nearest;
      for (final (index, chapter) in chapters.indexed) {
        final target = chapter.target;
        if (target.entryIndex > progress.entryIndex ||
            (target.entryIndex == progress.entryIndex &&
                target.paragraphIndex > progress.paragraphIndex)) {
          continue;
        }
        if (nearest == null ||
            target.entryIndex > nearest.entryIndex ||
            (target.entryIndex == nearest.entryIndex &&
                target.paragraphIndex >= nearest.paragraphIndex)) {
          selected = index;
          nearest = target;
        }
      }
      return selected;
    }
    final index = chapters.indexWhere(
      (chapter) => chapter.target.entryIndex == progress.entryIndex,
    );
    if (index < 0) return null;
    String normalize(String name) =>
        stripVolumePrefix(name, detail.volume.name).trim();
    if (progress.chapterName.trim().isNotEmpty &&
        normalize(chapters[index].title) != normalize(progress.chapterName)) {
      return null;
    }
    return index;
  }

  List<_CatalogRow> _rows() => [
    for (final volume in _displayVolumes) ...[
      _CatalogRow(_CatalogRowKind.volume, volume),
      if (_expanded.contains(volume.id))
        if (_details[volume.id] case final detail?) ...[
          for (final (number, chapter) in _chapters(detail).indexed)
            _CatalogRow(
              _CatalogRowKind.chapter,
              volume,
              chapter: chapter,
              number: number,
            ),
          if (detail.volume.contents.any((entry) => entry.isImage))
            _CatalogRow(_CatalogRowKind.illustrations, volume),
          if (detail.volume.contents.isEmpty)
            _CatalogRow(_CatalogRowKind.status, volume),
        ] else
          _CatalogRow(_CatalogRowKind.status, volume),
    ],
  ];

  String _chapterTitle(BuildContext context, _CatalogRow row) {
    final name = row.chapter!.title;
    return name.isEmpty
        ? AppLocalizations.of(
            context,
          )!.novelReaderUnnamedChapter(row.number + 1)
        : stripVolumePrefix(name, _details[row.volume.id]?.volume.name ?? '');
  }

  double _rowExtent(BuildContext context, _CatalogRow row) {
    final scaler = MediaQuery.textScalerOf(context);
    final scale = (scaler.scale(16) / 16).clamp(1.0, double.infinity);
    if (row.kind != _CatalogRowKind.chapter || _listWidth <= 0) {
      return 64 *
          scale *
          (row.kind == _CatalogRowKind.status &&
                  _errors.containsKey(row.volume.id)
              ? 3
              : 1);
    }
    final tt = Theme.of(context).textTheme;
    // Reserve the bold current-chapter geometry, so changing progress cannot
    // reflow rows or shift the stored scroll position.
    final style = DefaultTextStyle.of(
      context,
    ).style.merge(tt.bodyMedium).copyWith(fontWeight: FontWeight.w600);
    final numberStyle = DefaultTextStyle.of(
      context,
    ).style.merge(tt.labelMedium);
    final direction = Directionality.of(context);
    final measureKey = (_listWidth, style, numberStyle, scaler, direction);
    if (_chapterMeasureKey != measureKey) {
      _chapterMeasureKey = measureKey;
      _chapterHeights.clear();
    }
    final chapter = row.chapter!;
    if (_chapterHeights[chapter] case final cached?) return cached;
    final number = TextPainter(
      text: TextSpan(
        text: '${row.number + 1}'.padLeft(2, '0'),
        style: numberStyle,
      ),
      textDirection: direction,
      textScaler: scaler,
    )..layout();
    final width =
        (_listWidth -
                AppSpacing.md * 3 -
                AppSpacing.sm * chapter.depth.clamp(0, 4) -
                number.width)
            .clamp(1.0, double.infinity);
    number.dispose();
    final title = TextPainter(
      text: TextSpan(text: _chapterTitle(context, row), style: style),
      textDirection: direction,
      textScaler: scaler,
    )..layout(maxWidth: width);
    final height = (title.height + AppSpacing.sm * 2).clamp(
      48 * scale,
      double.infinity,
    );
    title.dispose();
    _chapterHeights[chapter] = height;
    return height;
  }
}
