import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:gal/gal.dart';

import '../../l10n/app_localizations.dart';
import '../../models/user_manager.dart';
import '../../theme/app_glyph.dart';
import '../../theme/app_icon_sizes.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/ink_theme.dart';
import '../../theme/reader_chrome.dart';
import '../../utils/app_logger.dart';
import '../../utils/network_error.dart';
import '../../utils/reader_image_saver.dart';
import '../../utils/toast.dart';
import '../../widgets/app_loading_indicator.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/settings_section.dart';
import 'reader_settings_controls.dart';

/// Full-screen single-image viewer shared by the manga reader and the novel
/// illustration gallery. Accepts a network URL, a downloaded file path, or
/// in-memory bytes (novel illustrations are fetched by the novel API).
class ReaderImageViewer extends StatefulWidget {
  final String imageSource;
  final Uint8List? imageBytes;
  final bool isDownloaded;
  final BaseCacheManager? cacheManager;
  final int pageNumber;
  final int pageCount;

  const ReaderImageViewer({
    super.key,
    this.imageSource = '',
    this.imageBytes,
    this.isDownloaded = false,
    this.cacheManager,
    required this.pageNumber,
    required this.pageCount,
  }) : assert(
         imageBytes != null || isDownloaded || cacheManager != null,
         'Network images need a cache manager',
       );

  // PageRouteBuilder 不像 showDialog 会自动捕获调用处的阅读主题。
  Route<void> asRoute() => PageRouteBuilder<void>(
    pageBuilder: (_, _, _) => ReaderTheme(child: this),
  );

  @override
  State<ReaderImageViewer> createState() => _ReaderImageViewerState();
}

class _ReaderImageViewerState extends State<ReaderImageViewer> {
  static const _doubleTapScale = 2.5;
  static const _zoomedScaleThreshold = 1.01;

  final _user = UserManager();
  final TransformationController _transformationController =
      TransformationController();
  ImageStream? _imageStream;
  ImageStreamListener? _imageStreamListener;
  Size? _imageSize;
  Offset? _lastDoubleTapLocalPosition;
  int _quarterTurns = 0;
  bool _hasManualRotation = false;
  bool _savingImage = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveImageSize();
  }

  @override
  void dispose() {
    final listener = _imageStreamListener;
    if (listener != null) {
      _imageStream?.removeListener(listener);
    }
    _transformationController.dispose();
    super.dispose();
  }

  ImageProvider _imageProvider() {
    final bytes = widget.imageBytes;
    if (bytes != null) return MemoryImage(bytes);
    if (widget.isDownloaded) return FileImage(File(widget.imageSource));
    return CachedNetworkImageProvider(
      widget.imageSource,
      cacheManager: widget.cacheManager,
    );
  }

  void _resolveImageSize() {
    if (_imageStreamListener != null) return;

    final stream = _imageProvider().resolve(
      createLocalImageConfiguration(context),
    );
    final listener = ImageStreamListener((imageInfo, _) {
      final nextSize = Size(
        imageInfo.image.width.toDouble(),
        imageInfo.image.height.toDouble(),
      );
      imageInfo.dispose();
      if (!mounted || _imageSize == nextSize) return;
      setState(() {
        _imageSize = nextSize;
        _applyAutoRotateForCurrentImage();
      });
    });
    _imageStream = stream;
    _imageStreamListener = listener;
    stream.addListener(listener);
  }

  bool get _isLandscapeImage {
    final imageSize = _imageSize;
    if (imageSize == null) return false;
    return imageSize.width > imageSize.height;
  }

  int get _autoRotationQuarterTurns {
    if (!_user.imageViewerAutoRotateLandscape || !_isLandscapeImage) return 0;
    return _normalizeQuarterTurns(_user.imageViewerLandscapeRotation);
  }

  int _normalizeQuarterTurns(int turns) {
    final normalized = turns % 4;
    return normalized < 0 ? normalized + 4 : normalized;
  }

  void _applyAutoRotateForCurrentImage({bool force = false}) {
    if (_hasManualRotation && !force) return;
    _quarterTurns = _autoRotationQuarterTurns;
    _transformationController.value = Matrix4.identity();
  }

  void _resetView() {
    setState(() {
      _hasManualRotation = false;
      _applyAutoRotateForCurrentImage(force: true);
      _transformationController.value = Matrix4.identity();
    });
  }

  void _rotate(int delta) {
    setState(() {
      _hasManualRotation = true;
      _quarterTurns = (_quarterTurns + delta) % 4;
      if (_quarterTurns < 0) _quarterTurns += 4;
      _transformationController.value = Matrix4.identity();
    });
  }

  void _handleDoubleTapDown(TapDownDetails details) {
    _lastDoubleTapLocalPosition = details.localPosition;
  }

  void _handleDoubleTap() {
    final currentScale = _transformationController.value.getMaxScaleOnAxis();
    if (currentScale > _zoomedScaleThreshold) {
      _transformationController.value = Matrix4.identity();
      return;
    }

    final tapPosition = _lastDoubleTapLocalPosition ?? Offset.zero;
    final scenePoint = _transformationController.toScene(tapPosition);
    _transformationController.value = Matrix4.identity()
      ..translateByDouble(
        tapPosition.dx - scenePoint.dx * _doubleTapScale,
        tapPosition.dy - scenePoint.dy * _doubleTapScale,
        0,
        1,
      )
      ..scaleByDouble(_doubleTapScale, _doubleTapScale, _doubleTapScale, 1);
  }

  Size _fittedImageSize(BoxConstraints constraints) {
    final imageSize = _imageSize;
    final isSideways = _quarterTurns.isOdd;
    final availableSize = Size(
      isSideways ? constraints.maxHeight : constraints.maxWidth,
      isSideways ? constraints.maxWidth : constraints.maxHeight,
    );

    if (imageSize == null ||
        imageSize.width <= 0 ||
        imageSize.height <= 0 ||
        availableSize.width <= 0 ||
        availableSize.height <= 0) {
      return availableSize;
    }

    return applyBoxFit(BoxFit.contain, imageSize, availableSize).destination;
  }

  Rect _imageTapRect(BoxConstraints constraints) {
    final fittedSize = _fittedImageSize(constraints);
    final displayedSize = _quarterTurns.isOdd
        ? Size(fittedSize.height, fittedSize.width)
        : fittedSize;
    final left = (constraints.maxWidth - displayedSize.width) / 2;
    final top = (constraints.maxHeight - displayedSize.height) / 2;
    return Offset(left, top) & displayedSize;
  }

  Future<void> _copyImageSource() async {
    await Clipboard.setData(ClipboardData(text: widget.imageSource));
    if (!mounted) return;
    showToast(
      context,
      widget.isDownloaded
          ? AppLocalizations.of(context)!.readerImagePathCopied
          : AppLocalizations.of(context)!.readerImageUrlCopied,
    );
  }

  Future<void> _saveImage() async {
    if (_savingImage) return;
    setState(() => _savingImage = true);
    final l10n = AppLocalizations.of(context)!;
    try {
      if (!await ReaderImageSaver.requestAccess()) {
        if (mounted) {
          showToast(
            context,
            l10n.readerSaveImagePermissionDenied,
            isError: true,
          );
        }
        return;
      }
      final Uint8List bytes;
      if (widget.imageBytes != null) {
        bytes = widget.imageBytes!;
      } else if (widget.isDownloaded) {
        bytes = await File(widget.imageSource).readAsBytes();
      } else {
        final fileInfo = await widget.cacheManager!.getFileFromCache(
          widget.imageSource,
        );
        if (fileInfo != null) {
          bytes = await fileInfo.file.readAsBytes();
        } else {
          bytes = await _downloadImageBytes();
        }
      }
      if (!mounted) return;
      await ReaderImageSaver.save(bytes);
      if (mounted) showToast(context, l10n.readerImageSaved);
    } catch (error, stackTrace) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stackTrace,
          source: 'reader_image_viewer',
        ),
      );
      if (mounted) {
        showToast(
          context,
          l10n.readerSaveImageFailedDetail(
            NetworkError.message(
              error is GalException ? error.platformException : error,
              l10n: l10n,
            ),
          ),
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _savingImage = false);
    }
  }

  Future<Uint8List> _downloadImageBytes() async {
    final response = await Dio().get<List<int>>(
      widget.imageSource,
      options: Options(responseType: ResponseType.bytes),
    );
    final data = response.data;
    if (data == null) {
      throw StateError('图片下载失败: ${response.statusCode}');
    }
    return Uint8List.fromList(data);
  }

  void _showViewerSettings() {
    showAppSheet<void>(
      context,
      title: AppLocalizations.of(context)!.readerImageViewerSettingsTitle,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: _ReaderImageViewerSettingsPanel(
        onChanged: () {
          if (!mounted) return;
          setState(() {
            _hasManualRotation = false;
            _applyAutoRotateForCurrentImage(force: true);
          });
        },
      ),
    );
  }

  Widget _buildImage() {
    Widget image;

    if (widget.imageBytes != null) {
      image = Image.memory(
        widget.imageBytes!,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const _ReaderImageViewerError(),
      );
    } else if (widget.isDownloaded) {
      image = Image.file(
        File(widget.imageSource),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const _ReaderImageViewerError(),
      );
    } else {
      image = CachedNetworkImage(
        imageUrl: widget.imageSource,
        cacheManager: widget.cacheManager,
        fit: BoxFit.contain,
        placeholder: (_, _) => const Center(child: AppLoadingIndicator.image()),
        errorWidget: (_, _, _) => const _ReaderImageViewerError(),
      );
    }

    if (Theme.of(context).brightness == Brightness.dark &&
        _user.readerDimming > 0) {
      image = Stack(
        children: [
          image,
          Positioned.fill(
            child: IgnorePointer(
              child: ColoredBox(
                color: ReaderChrome.dimOverlay(_user.readerDimming),
              ),
            ),
          ),
        ],
      );
    }

    return image;
  }

  Widget _buildViewport() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final imageSize = _fittedImageSize(constraints);
        final imageTapRect = _imageTapRect(constraints);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTapDown: (details) {
            if (imageTapRect.contains(details.localPosition)) {
              _handleDoubleTapDown(details);
            } else {
              _lastDoubleTapLocalPosition = null;
            }
          },
          onDoubleTap: () {
            if (_lastDoubleTapLocalPosition != null) {
              _handleDoubleTap();
            }
          },
          child: InteractiveViewer(
            transformationController: _transformationController,
            minScale: 1,
            maxScale: 5,
            child: SizedBox(
              width: constraints.maxWidth,
              height: constraints.maxHeight,
              child: Center(
                child: RotatedBox(
                  quarterTurns: _quarterTurns,
                  child: SizedBox(
                    width: imageSize.width,
                    height: imageSize.height,
                    child: _buildImage(),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildIconButton(
    ReaderToolbarStyle bar, {
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    final ink = bar.ink;
    return IconButton(
      icon: Icon(icon, color: bar.foreground, size: AppIconSize.lg),
      tooltip: tooltip,
      onPressed: onPressed,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        backgroundColor: ink?.paper ?? ReaderChrome.controlScrim,
        disabledBackgroundColor: ink?.paper,
        side: ink == null ? null : BorderSide(color: ink.border, width: 1.5),
        shape: ink == null ? null : const RoundedRectangleBorder(),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }

  Widget _buildTopBar(ReaderToolbarStyle bar) {
    final ink = bar.ink;
    final l10n = AppLocalizations.of(context)!;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: ink?.paper ?? ReaderChrome.controlScrim,
                borderRadius: ink == null ? AppRadius.lgR : null,
                border: ink == null
                    ? null
                    : Border.all(color: ink.border, width: 1.5),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Text(
                  '${widget.pageNumber}/${widget.pageCount}',
                  style: bar.theme.textTheme.bodyMedium?.copyWith(
                    color: bar.foreground,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const Spacer(),
            _buildIconButton(
              bar,
              icon: AppGlyph.saveImage,
              tooltip: l10n.readerSaveImage,
              onPressed: _savingImage ? null : _saveImage,
            ),
            if (widget.imageBytes == null) ...[
              const SizedBox(width: AppSpacing.sm),
              _buildIconButton(
                bar,
                icon: AppGlyph.copyText,
                tooltip: widget.isDownloaded
                    ? l10n.readerCopyImagePath
                    : l10n.readerCopyImageUrl,
                onPressed: _copyImageSource,
              ),
            ],
            const SizedBox(width: AppSpacing.sm),
            _buildIconButton(
              bar,
              icon: AppGlyph.gear,
              tooltip: l10n.readerImageViewerSettingsTooltip,
              onPressed: _showViewerSettings,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bar = ReaderToolbarStyle.of(context);
    return PopScope(
      child: Scaffold(
        backgroundColor: ReaderChrome.surface,
        body: Stack(
          children: [
            Positioned.fill(child: _buildViewport()),
            Align(alignment: Alignment.topCenter, child: _buildTopBar(bar)),
            SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      _buildIconButton(
                        bar,
                        icon: AppGlyph.focus,
                        tooltip: AppLocalizations.of(context)!.resetButton,
                        onPressed: _resetView,
                      ),
                      _buildIconButton(
                        bar,
                        icon: AppGlyph.rotateLeft,
                        tooltip: AppLocalizations.of(context)!.readerRotateLeft,
                        onPressed: () => _rotate(-1),
                      ),
                      _buildIconButton(
                        bar,
                        icon: AppGlyph.rotateRight,
                        tooltip: AppLocalizations.of(
                          context,
                        )!.readerRotateRight,
                        onPressed: () => _rotate(1),
                      ),
                      _buildIconButton(
                        bar,
                        icon: AppGlyph.close,
                        tooltip: AppLocalizations.of(context)!.closeButton,
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReaderImageViewerError extends StatelessWidget {
  const _ReaderImageViewerError();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Icon(
        AppGlyph.brokenCover,
        color: ReaderChrome.onSurfaceSubtle,
        size: 56,
      ),
    );
  }
}

class _ReaderImageViewerSettingsPanel extends StatefulWidget {
  final VoidCallback onChanged;

  const _ReaderImageViewerSettingsPanel({required this.onChanged});

  @override
  State<_ReaderImageViewerSettingsPanel> createState() =>
      _ReaderImageViewerSettingsPanelState();
}

class _ReaderImageViewerSettingsPanelState
    extends State<_ReaderImageViewerSettingsPanel> {
  final _user = UserManager();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsSection(
            key: const ValueKey('reader-image-rotation-card'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    AppLocalizations.of(context)!.readerAutoRotateLandscape,
                  ),
                  subtitle: Text(
                    AppLocalizations.of(context)!.readerAutoRotateLandscapeDesc,
                  ),
                  value: _user.imageViewerAutoRotateLandscape,
                  onChanged: (value) {
                    _user.setImageViewerAutoRotateLandscape(value);
                    setState(() {});
                    widget.onChanged();
                  },
                ),
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: _user.imageViewerAutoRotateLandscape ? 1 : 0.45,
                  child: IgnorePointer(
                    ignoring: !_user.imageViewerAutoRotateLandscape,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const ReaderSettingsDivider(),
                        ReaderSettingsControlLabel(
                          title: AppLocalizations.of(
                            context,
                          )!.readerRotationDirection,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<int>(
                            segments: [
                              ButtonSegment(
                                value: -1,
                                icon: const Icon(AppGlyph.rotateLeft),
                                label: Text(
                                  AppLocalizations.of(
                                    context,
                                  )!.readerRotateLeftShort,
                                ),
                              ),
                              ButtonSegment(
                                value: 1,
                                icon: const Icon(AppGlyph.rotateRight),
                                label: Text(
                                  AppLocalizations.of(
                                    context,
                                  )!.readerRotateRightShort,
                                ),
                              ),
                            ],
                            selected: {_user.imageViewerLandscapeRotation},
                            onSelectionChanged: (selection) {
                              _user.setImageViewerLandscapeRotation(
                                selection.first,
                              );
                              setState(() {});
                              widget.onChanged();
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
