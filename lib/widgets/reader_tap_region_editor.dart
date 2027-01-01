import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../models/reader_tap_layout.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../utils/app_logger.dart';
import 'app_sheet.dart';
import 'reader_tap_region_canvas.dart';

/// 漫画上方的编辑叠层；只提交已保存的草稿，不改实际阅读模式。
class ReaderTapRegionEditor extends StatefulWidget {
  const ReaderTapRegionEditor({
    super.key,
    required this.initialLayouts,
    required this.isPageMode,
    required this.direction,
    required this.onSave,
    required this.onClose,
  });

  final ReaderTapLayouts initialLayouts;
  final bool isPageMode;
  final int direction;
  final Future<void> Function(ReaderTapLayouts) onSave;
  final VoidCallback onClose;

  @override
  ReaderTapRegionEditorState createState() => ReaderTapRegionEditorState();
}

class ReaderTapRegionEditorState extends State<ReaderTapRegionEditor> {
  // 视觉边线只有数像素，但区域及拖动命中范围不能退化成精确像素操作。
  static const _minimumRegionExtent = 48.0;
  static const _toolsToggleExtent = 56.0;
  late ReaderTapLayouts _draft;
  late bool _pageMode;
  late final List<ReaderTapLayouts> _history;
  int _historyIndex = 0;
  String? _selectedPath;
  ReaderTapLayouts? _dragOriginal;
  Size _viewport = Size.zero;
  bool _saving = false;
  bool _toolsVisible = true;
  Offset _toolsTogglePosition = const Offset(0.9, 0.5);
  final _toolsToggleKey = GlobalKey();
  bool _confirmingClose = false;
  String? _error;

  ReaderTapNode get _layout =>
      _draft.layoutFor(isPageMode: _pageMode, direction: widget.direction);

  @override
  void initState() {
    super.initState();
    _draft = widget.initialLayouts;
    _pageMode = widget.isPageMode;
    _history = [_draft];
    _selectFirstRegion();
  }

  bool _same(ReaderTapLayouts a, ReaderTapLayouts b) =>
      jsonEncode(a.toJson()) == jsonEncode(b.toJson());

  void _selectFirstRegion() => _selectedPath = _layout.regions.first.path;

  void _record(ReaderTapLayouts next) {
    if (_same(_history[_historyIndex], next)) {
      setState(() => _draft = next);
      return;
    }
    setState(() {
      _history.removeRange(_historyIndex + 1, _history.length);
      _history.add(next);
      _historyIndex++;
      _draft = next;
      _error = null;
    });
  }

  void _edit(ReaderTapNode layout) =>
      _record(_draft.withLayout(isPageMode: _pageMode, layout: layout));

  void _undoRedo(int step) {
    setState(() {
      _historyIndex += step;
      _draft = _history[_historyIndex];
      _error = null;
      _selectFirstRegion();
    });
  }

  void _switchMode(bool pageMode) {
    setState(() {
      _pageMode = pageMode;
      _error = null;
      _selectFirstRegion();
    });
  }

  String _actionLabel(ReaderTapAction action) {
    final l10n = AppLocalizations.of(context)!;
    return switch (action) {
      ReaderTapAction.none => l10n.readerTapActionNone,
      ReaderTapAction.toggleToolbar => l10n.readerTapActionToolbar,
      ReaderTapAction.backward => l10n.readerTapActionBackward,
      ReaderTapAction.forward => l10n.readerTapActionForward,
      ReaderTapAction.previousChapter => l10n.readerTapActionPreviousChapter,
      ReaderTapAction.nextChapter => l10n.readerTapActionNextChapter,
    };
  }

  IconData _actionIcon(ReaderTapAction action) => switch (action) {
    ReaderTapAction.none => Icons.do_not_disturb_alt_outlined,
    ReaderTapAction.toggleToolbar => Icons.space_bar,
    ReaderTapAction.backward => Icons.arrow_back,
    ReaderTapAction.forward => Icons.arrow_forward,
    ReaderTapAction.previousChapter => Icons.skip_previous_outlined,
    ReaderTapAction.nextChapter => Icons.skip_next_outlined,
  };

  Future<ReaderTapAction?> _pickAction({ReaderTapAction? selected}) {
    final l10n = AppLocalizations.of(context)!;
    return showAppSheet<ReaderTapAction>(
      context,
      title: l10n.readerTapChooseAction,
      maxHeightFactor: 0.8,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final action in ReaderTapAction.values)
              ListTile(
                leading: Icon(_actionIcon(action)),
                title: Text(_actionLabel(action)),
                selected: action == selected,
                trailing: action == selected ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(context, action),
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }

  void _selectRegion(String path) {
    if (_saving) return;
    setState(() => _selectedPath = path);
  }

  Future<void> _editRegionAction(String path) async {
    if (_saving) return;
    _selectRegion(path);
    final action = await _pickAction(selected: _layout.nodeAt(path).action);
    if (!mounted || action == null) return;
    _edit(_layout.withAction(path, action));
  }

  bool _canSplit(ReaderTapAxis axis) {
    final path = _selectedPath;
    if (path == null || !_layout.nodeAt(path).isLeaf) return false;
    final region = _layout.regions.firstWhere((r) => r.path == path);
    final extent = axis == ReaderTapAxis.vertical
        ? region.bounds.width * _viewport.width
        : region.bounds.height * _viewport.height;
    return extent >= _minimumRegionExtent * 2;
  }

  void _split(ReaderTapAxis axis) {
    final path = _selectedPath!;
    _edit(_layout.splitAt(path, axis));
    setState(() => _selectedPath = '${path}0');
  }

  String _presetLabel(ReaderTapPreset preset, AppLocalizations l10n) =>
      switch (preset) {
        ReaderTapPreset.verticalThirds => l10n.readerTapPresetVerticalThirds,
        ReaderTapPreset.horizontalThirds =>
          l10n.readerTapPresetHorizontalThirds,
        ReaderTapPreset.grid => l10n.readerTapPresetGrid,
      };

  bool _canApplyPreset(ReaderTapPreset preset) {
    if (_saving || !_layout.isLeaf) return false;
    final enoughWidth = _viewport.width >= _minimumRegionExtent * 3;
    final enoughHeight = _viewport.height >= _minimumRegionExtent * 3;
    return switch (preset) {
      ReaderTapPreset.verticalThirds => enoughWidth,
      ReaderTapPreset.horizontalThirds => enoughHeight,
      ReaderTapPreset.grid => enoughWidth && enoughHeight,
    };
  }

  void _applyPreset(ReaderTapPreset preset) {
    if (!_canApplyPreset(preset)) return;
    final layout = ReaderTapNode.preset(preset);
    _edit(layout);
    setState(() {
      _selectedPath = layout.regions
          .singleWhere(
            (region) => region.action == ReaderTapAction.toggleToolbar,
          )
          .path;
    });
  }

  String? get _deleteParentPath {
    final path = _selectedPath;
    if (path == null || path.isEmpty || !_layout.nodeAt(path).isLeaf) {
      return null;
    }
    final parent = path.substring(0, path.length - 1);
    final node = _layout.nodeAt(parent);
    return node.first!.isLeaf && node.second!.isLeaf ? parent : null;
  }

  void _deleteRegion() {
    final parent = _deleteParentPath;
    if (parent == null) return;
    final node = _layout.nodeAt(parent);
    final neighbor = _selectedPath!.endsWith('0') ? node.second! : node.first!;
    _edit(_layout.mergeAt(parent, neighbor.action));
    setState(() => _selectedPath = parent);
  }

  (double, double) _resizeRange(String path) {
    final divider = _layout.dividers.firstWhere((d) => d.path == path);
    final node = _layout.nodeAt(path);
    final vertical = divider.axis == ReaderTapAxis.vertical;
    final extent = vertical
        ? divider.bounds.width * _viewport.width
        : divider.bounds.height * _viewport.height;
    if (extent <= 0) return (divider.ratio, divider.ratio);
    final minimum = _minimumRegionExtent / extent;
    // 其他边界固定，只限制直接接触当前分界线的区域，防止越界或重合。
    final lower = node.first!.regions
        .where(
          (region) =>
              (vertical ? region.bounds.right : region.bounds.bottom) == 1,
        )
        .map(
          (region) =>
              divider.ratio *
                  (vertical ? region.bounds.left : region.bounds.top) +
              minimum,
        )
        .reduce(math.max);
    final upper = node.second!.regions
        .where(
          (region) => (vertical ? region.bounds.left : region.bounds.top) == 0,
        )
        .map(
          (region) =>
              divider.ratio +
              (1 - divider.ratio) *
                  (vertical ? region.bounds.right : region.bounds.bottom) -
              minimum,
        )
        .reduce(math.min);
    return lower < upper ? (lower, upper) : (divider.ratio, divider.ratio);
  }

  void _resizeStart() => _dragOriginal = _draft;

  void _resize(String path, double ratio) {
    final (lower, upper) = _resizeRange(path);
    if (lower == upper) return;
    setState(() {
      _draft = _draft.withLayout(
        isPageMode: _pageMode,
        layout: _layout.resizeDividerAt(path, ratio.clamp(lower, upper)),
      );
    });
  }

  void _resizeEnd() {
    if (_dragOriginal == null) return;
    _dragOriginal = null;
    _record(_draft);
  }

  void _resizeCancel() {
    final original = _dragOriginal;
    _dragOriginal = null;
    if (original != null) setState(() => _draft = original);
  }

  Future<bool> _confirm(String question) async {
    final l10n = AppLocalizations.of(context)!;
    return await showDialog<bool>(
          context: ReaderTheme.panelContextOf(context),
          builder: (dialogContext) => AlertDialog(
            content: Text(question),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(l10n.cancelButton),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: InkTheme.maybeOf(dialogContext)?.danger,
                ),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(l10n.confirmButton),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> requestClose() async {
    if (_saving || _confirmingClose) return;
    if (!_toolsVisible) {
      setState(() => _toolsVisible = true);
      return;
    }
    _confirmingClose = true;
    try {
      if (!_same(_draft, widget.initialLayouts) &&
          !await _confirm(
            AppLocalizations.of(context)!.readerTapDiscardQuestion,
          )) {
        return;
      }
      if (mounted) widget.onClose();
    } finally {
      _confirmingClose = false;
    }
  }

  Future<void> _restoreDefault() async {
    if (!await _confirm(
          AppLocalizations.of(context)!.readerTapRestoreDefaultQuestion,
        ) ||
        !mounted) {
      return;
    }
    _record(_draft.withLayout(isPageMode: _pageMode, layout: null));
    setState(_selectFirstRegion);
  }

  Future<void> _save() async {
    if (_saving) return;
    for (final mode in [false, true]) {
      final custom = _draft.customFor(mode);
      if (custom != null && !custom.hasToolbar) {
        setState(() {
          _pageMode = mode;
          _selectFirstRegion();
          _error = AppLocalizations.of(context)!.readerTapToolbarRequired;
        });
        return;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(_draft);
      if (mounted) widget.onClose();
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'reader.tap_regions.save',
        ),
      );
      if (mounted) {
        setState(
          () => _error = AppLocalizations.of(
            context,
          )!.readerTapSaveFailed(error.toString()),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _header(AppLocalizations l10n, ColorScheme cs) => Material(
    color: cs.surface.withValues(alpha: 0.97),
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        child: Row(
          children: [
            IconButton(
              tooltip: l10n.cancelButton,
              onPressed: _saving ? null : requestClose,
              icon: const Icon(Icons.close),
            ),
            Expanded(
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                style: const ButtonStyle(
                  padding: WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                  ),
                ),
                segments: [
                  ButtonSegment(
                    value: false,
                    label: Text(
                      l10n.readerScrollMode,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text(
                      l10n.readerPageMode,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                selected: {_pageMode},
                onSelectionChanged: _saving
                    ? null
                    : (selection) => _switchMode(selection.single),
              ),
            ),
            IconButton(
              tooltip: l10n.readerTapRestoreDefault,
              onPressed: _saving ? null : _restoreDefault,
              icon: const Icon(Icons.restart_alt),
            ),
            IconButton(
              tooltip: l10n.readerTapFullCanvas,
              onPressed: _saving
                  ? null
                  : () => setState(() => _toolsVisible = false),
              icon: const Icon(Icons.fullscreen),
            ),
            TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              ),
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l10n.readerTapSave),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _tools(AppLocalizations l10n, ColorScheme cs) {
    final ink = InkTheme.maybeOf(ReaderTheme.panelContextOf(context));
    return Material(
      color: cs.surface.withValues(alpha: 0.97),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: cs.error),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  if (_layout.isLeaf)
                    for (final preset in ReaderTapPreset.values)
                      OutlinedButton(
                        onPressed: _canApplyPreset(preset)
                            ? () => _applyPreset(preset)
                            : null,
                        child: Text(_presetLabel(preset, l10n)),
                      ),
                  OutlinedButton.icon(
                    onPressed: !_saving && _canSplit(ReaderTapAxis.horizontal)
                        ? () => _split(ReaderTapAxis.horizontal)
                        : null,
                    icon: const Icon(Icons.horizontal_split_outlined),
                    label: Text(l10n.readerTapSplitHorizontal),
                  ),
                  OutlinedButton.icon(
                    onPressed: !_saving && _canSplit(ReaderTapAxis.vertical)
                        ? () => _split(ReaderTapAxis.vertical)
                        : null,
                    icon: const Icon(Icons.vertical_split_outlined),
                    label: Text(l10n.readerTapSplitVertical),
                  ),
                  Tooltip(
                    message: _deleteParentPath == null
                        ? l10n.readerTapDeleteUnavailable
                        : l10n.readerTapDeleteRegion,
                    child: OutlinedButton.icon(
                      style: ink == null
                          ? null
                          : OutlinedButton.styleFrom(
                              foregroundColor: ink.danger,
                            ),
                      onPressed: !_saving && _deleteParentPath != null
                          ? _deleteRegion
                          : null,
                      icon: const Icon(Icons.delete_outline),
                      label: Text(l10n.readerTapDeleteRegion),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _floatingToolsToggle(AppLocalizations l10n) {
    final cs = Theme.of(context).colorScheme;
    return Positioned.fill(
      child: SafeArea(
        minimum: const EdgeInsets.all(AppSpacing.sm),
        child: LayoutBuilder(
          builder: (context, constraints) => Align(
            // 按剩余可移动空间定位，窗口变化后仍保留完整点击范围。
            alignment: FractionalOffset(
              _toolsTogglePosition.dx,
              _toolsTogglePosition.dy,
            ),
            child: GestureDetector(
              onPanUpdate: (details) {
                final button = _toolsToggleKey.currentContext
                    ?.findRenderObject();
                if (button is! RenderBox || !button.hasSize) return;
                final travelX = constraints.maxWidth - button.size.width;
                final travelY = constraints.maxHeight - button.size.height;
                setState(
                  () => _toolsTogglePosition = Offset(
                    (_toolsTogglePosition.dx +
                            (travelX > 0 ? details.delta.dx / travelX : 0))
                        .clamp(0.0, 1.0),
                    (_toolsTogglePosition.dy +
                            (travelY > 0 ? details.delta.dy / travelY : 0))
                        .clamp(0.0, 1.0),
                  ),
                );
              },
              child: Tooltip(
                message: l10n.readerTapShowTools,
                child: FilledButton(
                  key: _toolsToggleKey,
                  style:
                      FilledButton.styleFrom(
                        backgroundColor: cs.primary,
                        foregroundColor: cs.onPrimary,
                        elevation: 4,
                        shadowColor: cs.shadow,
                        side: BorderSide(color: cs.surface, width: 2),
                        minimumSize: const Size.square(_toolsToggleExtent),
                        fixedSize: const Size.square(_toolsToggleExtent),
                        padding: EdgeInsets.zero,
                        shape: const CircleBorder(),
                      ).copyWith(
                        mouseCursor: const WidgetStatePropertyAll(
                          SystemMouseCursors.move,
                        ),
                      ),
                  onPressed: () => setState(() => _toolsVisible = true),
                  child: const Icon(
                    Icons.fullscreen_exit,
                    size: AppIconSize.xl,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): () {
          if (!_saving && _historyIndex > 0) {
            _undoRedo(-1);
          }
        },
        const SingleActivator(
          LogicalKeyboardKey.keyZ,
          control: true,
          shift: true,
        ): () {
          if (!_saving && _historyIndex + 1 < _history.length) {
            _undoRedo(1);
          }
        },
        const SingleActivator(LogicalKeyboardKey.keyY, control: true): () {
          if (!_saving && _historyIndex + 1 < _history.length) {
            _undoRedo(1);
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            _viewport = constraints.biggest;
            return Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: cs.shadow.withValues(alpha: 0.4)),
                ReaderTapRegionCanvas(
                  key: ValueKey(_pageMode),
                  layout: _layout,
                  selectedPath: _selectedPath,
                  actionLabel: _actionLabel,
                  regionLabel: l10n.readerTapRegionNumber,
                  onRegionTap: _selectRegion,
                  onActionTap: _editRegionAction,
                  onResizeStart: _resizeStart,
                  onResize: _resize,
                  onResizeEnd: _resizeEnd,
                  onResizeCancel: _resizeCancel,
                  enabled: !_saving,
                ),
                if (_toolsVisible) ...[
                  Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: _viewport.height * 0.45,
                      ),
                      child: SingleChildScrollView(child: _header(l10n, cs)),
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: _viewport.height * 0.45,
                      ),
                      child: SingleChildScrollView(child: _tools(l10n, cs)),
                    ),
                  ),
                ] else
                  _floatingToolsToggle(l10n),
              ],
            );
          },
        ),
      ),
    );
  }
}
