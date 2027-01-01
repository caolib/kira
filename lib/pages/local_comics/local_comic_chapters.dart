part of '../local_comics_page.dart';

extension _LocalComicChapters on _LocalComicDetailPageState {
  List<Widget> _buildChapterSlivers(
    List<LocalComicGroup> grouped,
    List<DownloadedChapterSummary> selectedGroupChapters,
    Comic comic,
    ColorScheme cs,
  ) {
    return <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: grouped.length == 1
                    ? _buildGroupSegments(comic, grouped, cs, expanded: true)
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: _buildGroupSegments(comic, grouped, cs),
                      ),
              ),
              _buildChapterListActions(cs),
            ],
          ),
        ),
      ),
      _buildSelectedGroupChapterSliver(selectedGroupChapters, comic),
    ];
  }

  /// 将 group key 映射为显示名（默认分组显示「本地」，其余优先取漫画分组表）。
  String _groupDisplayName(Comic comic, String group) {
    if (group == ReadingHistory.defaultGroup) {
      return AppLocalizations.of(context)!.historyModeLocal;
    }
    final named = comic.groups?[group]?.name;
    if (named != null && named.trim().isNotEmpty) return named;
    return group;
  }

  Widget _buildGroupSegments(
    Comic comic,
    List<LocalComicGroup> grouped,
    ColorScheme cs, {
    bool expanded = false,
  }) {
    return SegmentedButton<String>(
      key: const ValueKey('local-comic-group'),
      showSelectedIcon: false,
      expandedInsets: expanded ? EdgeInsets.zero : null,
      segments: grouped
          .map(
            (e) => ButtonSegment(
              value: e.group,
              label: Text(
                '${_groupDisplayName(comic, e.group)}(${e.chapters.length})',
                style: const TextStyle(fontSize: 13),
              ),
            ),
          )
          .toList(),
      selected: {_selectedGroup!},
      onSelectionChanged: (v) => _selectGroup(v.first),
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        side: WidgetStatePropertyAll(
          BorderSide(color: controlOutlineColor(cs)),
        ),
      ),
    );
  }

  Widget _buildChapterListActions(ColorScheme cs) => Padding(
    padding: const EdgeInsets.only(left: AppSpacing.sm),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [_buildSortButton(cs), _buildAutoLocateButton(cs)],
    ),
  );

  Widget _buildSortButton(ColorScheme cs) {
    final l10n = AppLocalizations.of(context)!;
    return FilledButton.tonal(
      key: const ValueKey('local-comic-sort'),
      onPressed: _toggleSort,
      style: chapterListActionStyle(cs),
      child: Tooltip(
        message: _reversed ? l10n.sortReverse : l10n.sortNormal,
        child: Icon(
          _reversed ? AppGlyph.descending : AppGlyph.ascending,
          size: AppIconSize.lg,
        ),
      ),
    );
  }

  Widget _buildAutoLocateButton(ColorScheme cs) => ListenableBuilder(
    listenable: _readerSettings,
    builder: (context, _) {
      final l10n = AppLocalizations.of(context)!;
      final enabled = _readerSettings.autoLocateLastReadChapter;
      return Tooltip(
        message: enabled
            ? l10n.comicDetailDisableAutoLocate
            : l10n.comicDetailEnableAutoLocate,
        child: Semantics(
          toggled: enabled,
          child: FilledButton.tonal(
            key: const ValueKey('local-comic-locate'),
            onPressed: _savingAutoLocate ? null : _toggleAutoLocate,
            style: chapterListActionStyle(cs, active: enabled),
            child: Icon(
              enabled ? AppGlyph.locate : AppGlyph.locateOff,
              size: AppIconSize.lg,
            ),
          ),
        ),
      );
    },
  );

  /// 渲染当前选中分组的章节网格。
  Widget _buildSelectedGroupChapterSliver(
    List<DownloadedChapterSummary> groupChapters,
    Comic comic,
  ) {
    final displayChapters = _reversed
        ? groupChapters.reversed.toList()
        : groupChapters;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      sliver: SliverGrid(
        key: _chapterGridKey,
        delegate: SliverChildBuilderDelegate((_, index) {
          final chapter = displayChapters[index];
          final selected = _selectedChapterIds.contains(chapter.chapterUuid);
          final isLastRead = _lastBrowseId == chapter.chapterUuid;
          final isRead = _readChapterUuids.contains(chapter.chapterUuid);
          return _LocalChapterCard(
            summary: chapter,
            selected: selected,
            isLastRead: isLastRead,
            isLocateHighlighted:
                isLastRead && _locateHighlightedId == chapter.chapterUuid,
            isRead: isRead,
            selectionMode: _selectionMode,
            onRetry: () => _retryChapter(chapter.chapterUuid),
            onTap: () => _onChapterTap(comic, chapter, selected: selected),
            onLongPress: () => _onChapterLongPress(chapter.chapterUuid),
          );
        }, childCount: displayChapters.length),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 120,
          mainAxisExtent: chapterTileExtent(
            MediaQuery.textScalerOf(context).scale(1),
          ),
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
        ),
      ),
    );
  }
}
