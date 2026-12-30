import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:material3_expressive_loading_indicator/material3_expressive_loading_indicator.dart';

import '../api/novel/novel_api.dart' show novelErrorMessage;
import '../l10n/app_localizations.dart';
import '../models/novel.dart';
import '../models/novel_reader_rich.dart';
import '../models/novel_reading_progress.dart';
import '../models/reader_settings.dart';
import '../pages/comic_detail_page.dart' show chapterTileExtent;
import '../pages/novel_reader/novel_reader_illustrations.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../utils/adaptive_motion.dart';
import '../utils/app_logger.dart';
import '../utils/novel_chapter_display.dart';
import '../utils/toast.dart';
import 'chapter_list_action_style.dart';
import 'error_retry_view.dart';

part 'novel_volume_catalog_parts/entries.dart';
part 'novel_volume_catalog_parts/view.dart';
part 'novel_volume_catalog_parts/locate.dart';

/// Display identities need not equal source volume IDs (each EPUB is a volume).
class NovelVolumeCatalogItem {
  const NovelVolumeCatalogItem({
    required this.id,
    required this.name,
    this.subtitle,
    this.isRead = false,
    this.isDownloaded = false,
    this.isSelected = false,
    this.enabled = true,
    this.progressRatio,
    this.trailing,
  });

  final String id;
  final String name;
  final String? subtitle;
  final bool isRead;
  final bool isDownloaded;
  final bool isSelected;
  final bool enabled;
  final double? progressRatio;
  final Widget? trailing;
}

/// One sliver-based catalogue: lazy volume grids or expandable chapter rows.
/// The host owns reading/selection; this owns only presentation and metadata.
class NovelVolumeCatalog extends StatefulWidget {
  const NovelVolumeCatalog({
    super.key,
    this.groupLabel,
    required this.volumes,
    required this.loadDetail,
    required this.gridItemBuilder,
    required this.onChapterTap,
    this.loadImageBytes,
    this.onVolumeTap,
    this.onVolumeLongPress,
    this.lastReadVolumeId,
    this.lastReadProgress,
    this.locateRevision = 0,
    this.selectionMode = false,
    this.enabled = true,
    this.refreshing = false,
    this.bottomPadding = 80,
    this.errorMessage,
  });

  final String? groupLabel;
  final List<NovelVolumeCatalogItem> volumes;
  final Future<NovelVolumeDetail> Function(String id) loadDetail;
  final Widget Function(BuildContext, NovelVolumeCatalogItem) gridItemBuilder;
  final void Function(String id, NovelReaderTarget target, bool resume)
  onChapterTap;
  final Future<List<int>> Function(String id, String url)? loadImageBytes;
  final ValueChanged<String>? onVolumeTap;
  final ValueChanged<String>? onVolumeLongPress;
  final String? lastReadVolumeId;
  final NovelReadingProgress? lastReadProgress;
  final int locateRevision;
  final bool selectionMode;
  final bool enabled;
  final bool refreshing;
  final double bottomPadding;
  final String Function(Object error)? errorMessage;

  @override
  State<NovelVolumeCatalog> createState() => _NovelVolumeCatalogState();
}

class _NovelVolumeCatalogState extends State<NovelVolumeCatalog> {
  final _settings = ReaderSettings();
  final _contentKey = GlobalKey();
  final Set<String> _expanded = {};
  final Map<String, NovelVolumeDetail> _details = {};
  final Map<String, Future<NovelVolumeDetail?>> _pending = {};
  final Map<String, Object> _errors = {};
  final _chapterLists = Expando<List<_CatalogChapter>>();
  final Map<_CatalogChapter, double> _chapterHeights = {};
  Object? _chapterMeasureKey;
  double _listWidth = 0;
  late bool _listLayout;
  late bool _autoLocate;
  bool _reversed = false;
  bool _saving = false;
  int _locateRequest = 0;

  List<NovelVolumeCatalogItem> get _displayVolumes => _reversed
      ? widget.volumes.reversed.toList(growable: false)
      : widget.volumes;

  @override
  void initState() {
    super.initState();
    _listLayout = _settings.novelDetailListLayout;
    _autoLocate = _settings.novelAutoLocateLastReadChapter;
    _settings.addListener(_onSettingsChanged);
    _scheduleLocation();
  }

  @override
  void didUpdateWidget(covariant NovelVolumeCatalog oldWidget) {
    super.didUpdateWidget(oldWidget);
    final ids = widget.volumes.map((volume) => volume.id).toSet();
    _expanded.retainAll(ids);
    _details.removeWhere((id, _) => !ids.contains(id));
    _errors.removeWhere((id, _) => !ids.contains(id));
    final changedVolumes =
        oldWidget.volumes.length != widget.volumes.length ||
        !oldWidget.volumes.indexed.every(
          (entry) => entry.$2.id == widget.volumes[entry.$1].id,
        );
    if (changedVolumes ||
        oldWidget.lastReadVolumeId != widget.lastReadVolumeId ||
        oldWidget.lastReadProgress != widget.lastReadProgress ||
        oldWidget.locateRevision != widget.locateRevision ||
        oldWidget.selectionMode != widget.selectionMode) {
      _scheduleLocation();
    }
  }

  @override
  void dispose() {
    ++_locateRequest;
    _settings.removeListener(_onSettingsChanged);
    super.dispose();
  }

  void _setState(VoidCallback update) => setState(update);

  void _onSettingsChanged() {
    if (!mounted) return;
    final list = _settings.novelDetailListLayout;
    final locate = _settings.novelAutoLocateLastReadChapter;
    if (_listLayout == list && _autoLocate == locate) return;
    final layoutChanged = _listLayout != list;
    final locateChanged = _autoLocate != locate;
    setState(() {
      if (layoutChanged) _expanded.clear();
      _listLayout = list;
      _autoLocate = locate;
    });
    if (locateChanged && _autoLocate) {
      _scheduleLocation();
    } else if (layoutChanged || locateChanged) {
      // Changing presentation is not a request to jump back to reading progress.
      _cancelLocation();
    }
  }

  void _cancelLocation() {
    ++_locateRequest;
    final sliverContext = _contentKey.currentContext;
    if (sliverContext == null) return;
    final position = Scrollable.maybeOf(
      sliverContext,
      axis: Axis.vertical,
    )?.position;
    if (position?.isScrollingNotifier.value == true) {
      position!.jumpTo(position.pixels);
    }
  }

  Future<void> _saveSetting(Future<void> Function() save) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await save();
    } catch (error, stack) {
      await AppLogger.instance.recordWarning(
        error,
        stackTrace: stack,
        source: 'novel_catalog.settings',
      );
      if (mounted) showToast(context, novelErrorMessage(error), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _toggleVolume(String id) {
    ++_locateRequest;
    if (widget.selectionMode) {
      widget.onVolumeTap?.call(id);
      return;
    }
    setState(() {
      if (!_expanded.add(id)) _expanded.remove(id);
    });
    if (_expanded.contains(id)) unawaited(_loadDetail(id));
  }

  Future<NovelVolumeDetail?> _loadDetail(String id) {
    if (_details[id] case final detail?) return Future.value(detail);
    if (_pending[id] case final pending?) return pending;
    setState(() => _errors.remove(id));
    final pending = _fetchDetail(id);
    _pending[id] = pending;
    return pending;
  }

  Future<NovelVolumeDetail?> _fetchDetail(String id) async {
    try {
      // Future.sync also handles a loader that throws before returning a future.
      final detail = await Future.sync(() => widget.loadDetail(id));
      if (!mounted || !widget.volumes.any((volume) => volume.id == id)) {
        return null;
      }
      setState(() => _details[id] = detail);
      return detail;
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'novel_catalog.directory',
        ),
      );
      if (mounted && widget.volumes.any((volume) => volume.id == id)) {
        setState(() => _errors[id] = error);
      }
      return null;
    } finally {
      unawaited(_pending.remove(id));
    }
  }

  Future<void> _showIllustrations(
    NovelVolumeCatalogItem volume,
    NovelVolumeDetail detail,
  ) async {
    final loader = widget.loadImageBytes;
    if (loader == null || detail.isLocked) return;
    await showDialog<void>(
      context: context,
      useSafeArea: false,
      builder: (_) => ReaderTheme(
        child: NovelReaderIllustrations(
          volumeName: volume.name,
          illustrations: detail.volume.contents
              .where((e) => e.isImage)
              .toList(),
          loadBytes: (url) => loader(volume.id, url),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _buildCatalog();
}
