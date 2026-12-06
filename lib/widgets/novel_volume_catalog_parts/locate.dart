part of '../novel_volume_catalog.dart';

extension _NovelCatalogLocate on _NovelVolumeCatalogState {
  void _scheduleLocation() {
    final request = ++_locateRequest;
    if (!_autoLocate ||
        widget.selectionMode ||
        widget.lastReadVolumeId == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_canLocate(request)) unawaited(_locate(request));
    });
  }

  bool _canLocate(int request) =>
      mounted &&
      request == _locateRequest &&
      _autoLocate &&
      !widget.selectionMode &&
      (ModalRoute.isCurrentOf(context) ?? true);

  Future<void> _locate(int request) async {
    final id = widget.lastReadVolumeId;
    if (id == null || !widget.volumes.any((volume) => volume.id == id)) return;
    if (_listLayout) {
      _setState(() {
        _expanded
          ..clear()
          ..add(id);
      });
      await _loadDetail(id);
      if (!_canLocate(request)) return;
    }
    // Metadata, expanded rows and FAB clearance must all reach scroll layout.
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      if (!_canLocate(request)) return;
      binding.addPostFrameCallback((_) {
        if (_canLocate(request)) _scrollToTarget(id);
      });
      binding.scheduleFrame();
    });
    binding.scheduleFrame();
  }

  void _scrollToTarget(String id) {
    final sliverContext = _contentKey.currentContext;
    final render = sliverContext?.findRenderObject();
    if (sliverContext == null || render is! RenderSliver || !render.attached) {
      return;
    }
    final position = Scrollable.maybeOf(
      sliverContext,
      axis: Axis.vertical,
    )?.position;
    if (position == null || !position.hasContentDimensions) return;
    double itemOffset;
    double itemExtent;
    if (_listLayout) {
      final rows = _rows();
      final detail = _details[id];
      final current = detail == null ? null : _currentChapter(detail);
      // Missing/deleted chapters fall back to the first chapter, without a toast.
      var index = rows.indexWhere(
        (row) =>
            row.volume.id == id &&
            row.kind == _CatalogRowKind.chapter &&
            row.number == (current ?? 0),
      );
      if (index < 0) {
        index = rows.indexWhere(
          (row) => row.volume.id == id && row.kind == _CatalogRowKind.volume,
        );
      }
      if (index < 0) return;
      itemOffset = 0;
      for (final row in rows.take(index)) {
        itemOffset += _rowExtent(context, row);
      }
      itemExtent = _rowExtent(context, rows[index]);
    } else {
      if (render is! RenderSliverGrid) return;
      final index = _displayVolumes.indexWhere((volume) => volume.id == id);
      if (index < 0) return;
      final tile = render.gridDelegate
          .getLayout(render.constraints)
          .getGeometryForChildIndex(index);
      itemOffset = tile.scrollOffset;
      itemExtent = tile.mainAxisExtent;
    }
    // Use the sliver's real origin: offscreen rows need not exist as widgets.
    final start = RenderAbstractViewport.of(
      render,
    ).getOffsetToReveal(render, 0).offset;
    final visibleExtent = (position.viewportDimension - widget.bottomPadding)
        .clamp(0.0, position.viewportDimension);
    final inset = ((visibleExtent - itemExtent) / 2).clamp(
      0.0,
      position.viewportDimension,
    );
    final offset = (start + itemOffset - inset).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    final duration = adaptiveDuration(
      context,
      const Duration(milliseconds: 240),
    );
    if (duration == Duration.zero) {
      position.jumpTo(offset);
    } else {
      unawaited(
        position.animateTo(
          offset,
          duration: duration,
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }
}
