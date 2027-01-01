part of '../novel_volume_catalog.dart';

extension _NovelCatalogView on _NovelVolumeCatalogState {
  Widget _action({
    required String keyName,
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
    bool active = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        label: tooltip,
        toggled: active,
        child: FilledButton.tonal(
          key: ValueKey(keyName),
          onPressed: onPressed,
          style: chapterListActionStyle(cs, active: active),
          child: Icon(icon, size: AppIconSize.lg),
        ),
      ),
    );
  }

  Widget _buildCatalog() {
    final l10n = AppLocalizations.of(context)!;
    final volumes = _displayVolumes;
    final rows = _listLayout ? _rows() : const <_CatalogRow>[];
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: widget.groupLabel == null
                      ? const SizedBox.shrink()
                      : SegmentedButton<String>(
                          key: const ValueKey('novel-catalog-group'),
                          expandedInsets: EdgeInsets.zero,
                          showSelectedIcon: false,
                          segments: [
                            ButtonSegment(
                              value: 'volumes',
                              label: Text(widget.groupLabel!),
                            ),
                          ],
                          selected: const {'volumes'},
                          onSelectionChanged: (_) {},
                          style: ButtonStyle(
                            textStyle: WidgetStatePropertyAll(
                              Theme.of(
                                context,
                              ).textTheme.bodyMedium?.copyWith(fontSize: 13),
                            ),
                            visualDensity: VisualDensity.compact,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            side: WidgetStatePropertyAll(
                              BorderSide(
                                color: controlOutlineColor(
                                  Theme.of(context).colorScheme,
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
                if (widget.refreshing)
                  const SizedBox.square(
                    key: ValueKey('novel-catalog-refreshing'),
                    dimension: 38,
                    child: Center(
                      child: SizedBox.square(
                        dimension: 22,
                        child: AppLoadingIndicator(),
                      ),
                    ),
                  ),
                const SizedBox(width: AppSpacing.sm),
                _action(
                  keyName: 'novel-catalog-layout',
                  tooltip: _listLayout
                      ? l10n.novelDetailGridLayout
                      : l10n.novelDetailListLayout,
                  icon: _listLayout ? AppGlyph.gridView : AppGlyph.viewList,
                  onPressed: _saving
                      ? null
                      : () => unawaited(
                          _saveSetting(
                            () => _settings.setNovelDetailListLayout(
                              !_listLayout,
                            ),
                          ),
                        ),
                ),
                _action(
                  keyName: 'novel-catalog-sort',
                  tooltip: _reversed ? l10n.sortReverse : l10n.sortNormal,
                  icon: _reversed ? AppGlyph.descending : AppGlyph.ascending,
                  onPressed: () {
                    _setState(() => _reversed = !_reversed);
                    _scheduleLocation();
                  },
                ),
                _action(
                  keyName: 'novel-catalog-locate',
                  tooltip: _autoLocate
                      ? l10n.comicDetailDisableAutoLocate
                      : l10n.comicDetailEnableAutoLocate,
                  icon: _autoLocate ? AppGlyph.locate : AppGlyph.locateOff,
                  active: _autoLocate,
                  onPressed: _saving
                      ? null
                      : () => unawaited(
                          _saveSetting(
                            () => _settings.setNovelAutoLocateLastReadChapter(
                              !_autoLocate,
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            widget.bottomPadding,
          ),
          sliver: _listLayout
              ? SliverLayoutBuilder(
                  builder: (context, constraints) {
                    _listWidth = constraints.crossAxisExtent;
                    return SliverVariedExtentList(
                      key: _contentKey,
                      itemExtentBuilder: (index, _) => index < rows.length
                          ? _rowExtent(context, rows[index])
                          : null,
                      delegate: SliverChildBuilderDelegate(
                        (_, index) => _buildRow(rows[index]),
                        childCount: rows.length,
                      ),
                    );
                  },
                )
              : SliverGrid(
                  key: _contentKey,
                  delegate: SliverChildBuilderDelegate(
                    (context, index) =>
                        widget.gridItemBuilder(context, volumes[index]),
                    childCount: volumes.length,
                  ),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 150,
                    mainAxisExtent: chapterTileExtent(
                      MediaQuery.textScalerOf(context).scale(1),
                    ),
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildRow(_CatalogRow row) {
    final volume = row.volume;
    final l10n = AppLocalizations.of(context)!;
    final detail = _details[volume.id];
    if (row.kind == _CatalogRowKind.status) {
      if (_errors[volume.id] case final error?) {
        return SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: ErrorRetryView(
              icon: AppGlyph.errorOutline,
              message:
                  widget.errorMessage?.call(error) ?? novelErrorMessage(error),
              onRetry: () => unawaited(_loadDetail(volume.id)),
            ),
          ),
        );
      }
      return Center(
        child: detail == null
            ? const AppLoadingIndicator()
            : Text(l10n.novelReaderEmptyVolume),
      );
    }
    final isVolume = row.kind == _CatalogRowKind.volume;
    final isIllustrations = row.kind == _CatalogRowKind.illustrations;
    final currentChapter =
        volume.id == widget.lastReadVolumeId && detail != null
        ? _currentChapter(detail)
        : null;
    final selected = isVolume
        ? volume.id == widget.lastReadVolumeId
        : !isIllustrations && currentChapter == row.number;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final chapterCount = detail == null ? 0 : _chapters(detail).length;
    final hasIllustrations =
        detail?.volume.contents.any((e) => e.isImage) == true;
    final panelRadius = BorderRadius.vertical(
      top:
          row.number == 0 && !isIllustrations ||
              isIllustrations && chapterCount == 0
          ? const Radius.circular(AppRadius.lg)
          : Radius.zero,
      bottom:
          isIllustrations || row.number == chapterCount - 1 && !hasIllustrations
          ? const Radius.circular(AppRadius.lg)
          : Radius.zero,
    );
    final title = isVolume
        ? volume.name
        : isIllustrations
        ? l10n.novelReaderIllustration
        : _chapterTitle(context, row);
    final subtitle = isVolume
        ? [
            if (volume.subtitle?.isNotEmpty == true) volume.subtitle!,
            if (detail != null)
              l10n.novelDetailChapterCount(_chapters(detail).length),
          ].join(' · ')
        : isIllustrations && detail!.isLocked
        ? l10n.novelReaderLocked
        : '';
    final available =
        widget.enabled &&
        volume.enabled &&
        (!isIllustrations ||
            (widget.loadImageBytes != null && !detail!.isLocked));
    final target = row.chapter?.target;
    final key = isVolume
        ? 'novel-volume-${volume.id}'
        : isIllustrations
        ? 'novel-illustrations-${volume.id}'
        : 'novel-chapter-${volume.id}-${target!.entryIndex}-${target.paragraphIndex}';
    return Padding(
      padding: EdgeInsets.symmetric(vertical: isVolume ? AppSpacing.xs : 0),
      child: ClipRRect(
        borderRadius: isVolume ? AppRadius.lgR : panelRadius,
        child: ColoredBox(
          color: isVolume ? Colors.transparent : cs.surfaceContainerLow,
          child: Semantics(
            selected: selected || (isVolume && volume.isSelected),
            expanded: isVolume ? _expanded.contains(volume.id) : null,
            child: Material(
              key: ValueKey(key),
              color: selected
                  ? cs.secondaryContainer
                  : isVolume
                  ? cs.surfaceContainerHigh
                  : cs.surfaceContainerLow,
              borderRadius: isVolume
                  ? AppRadius.lgR
                  : selected
                  ? AppRadius.mdR
                  : panelRadius,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: !available
                    ? null
                    : isVolume
                    ? () => _toggleVolume(volume.id)
                    : widget.selectionMode
                    ? () => widget.onVolumeTap?.call(volume.id)
                    : isIllustrations
                    ? () => unawaited(_showIllustrations(volume, detail!))
                    : () => widget.onChapterTap(volume.id, target!, selected),
                onLongPress:
                    available && isVolume && widget.onVolumeLongPress != null
                    ? () => widget.onVolumeLongPress!(volume.id)
                    : null,
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    start:
                        AppSpacing.md +
                        (isVolume
                            ? 0
                            : AppSpacing.sm *
                                  (row.chapter?.depth ?? 0).clamp(0, 4)),
                    end: AppSpacing.md,
                  ),
                  child: Row(
                    children: [
                      if (isVolume || isIllustrations)
                        Icon(
                          (isIllustrations
                              ? AppGlyph.collectionsOutlined
                              : widget.selectionMode
                              ? volume.isSelected
                                    ? AppGlyph.checkCircleFilled
                                    : AppGlyph.circle
                              : selected
                              ? AppGlyph.chapterMarker
                              : AppGlyph.novel),
                          size: AppIconSize.lg,
                          color: selected
                              ? cs.onSecondaryContainer
                              : cs.onSurfaceVariant,
                        )
                      else
                        Text(
                          '${row.number + 1}'.padLeft(2, '0'),
                          style: tt.labelMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: isVolume || isIllustrations ? 1 : null,
                              overflow: isVolume || isIllustrations
                                  ? TextOverflow.ellipsis
                                  : null,
                              style: tt.bodyMedium?.copyWith(
                                fontWeight: selected ? FontWeight.w600 : null,
                                color: !available
                                    ? cs.onSurface.withValues(alpha: 0.38)
                                    : selected
                                    ? cs.onSecondaryContainer
                                    : cs.onSurface,
                              ),
                            ),
                            if (subtitle.isNotEmpty)
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tt.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            if (isVolume && volume.progressRatio != null)
                              LinearProgressIndicator(
                                value: volume.progressRatio,
                              ),
                          ],
                        ),
                      ),
                      if (isVolume && volume.trailing != null) volume.trailing!,
                      if (isVolume && volume.isDownloaded) ...[
                        const SizedBox(width: AppSpacing.sm),
                        Icon(
                          AppGlyph.checkCircle,
                          size: AppIconSize.sm,
                          color:
                              InkTheme.maybeOf(context)?.success ?? cs.primary,
                        ),
                      ],
                      if (!widget.selectionMode &&
                          (isVolume || isIllustrations))
                        Icon(
                          (isIllustrations
                              ? AppGlyph.more
                              : _expanded.contains(volume.id)
                              ? AppGlyph.collapse
                              : AppGlyph.expand),
                          size: AppIconSize.lg,
                          color: cs.onSurfaceVariant,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
