import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:path_provider/path_provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/novel_reader_rich.dart';
import '../../providers/epub_providers.dart';
import '../../repositories/epub_library.dart';
import '../../theme/app_spacing.dart';
import '../../theme/reader_chrome.dart';
import '../../utils/app_logger.dart';
import '../../widgets/app_loading_indicator.dart';
import '../../widgets/error_retry_view.dart';
import 'novel_reader_document.dart';

class NovelReaderOriginalEpub extends StatefulWidget {
  const NovelReaderOriginalEpub({
    super.key,
    required this.entry,
    required this.load,
    required this.layout,
    required this.target,
    required this.document,
    required this.padding,
    required this.toolbarVisible,
    required this.onPosition,
    required this.onStep,
    required this.onTap,
    required this.onScroll,
    required this.onLink,
    required this.onError,
  });

  static bool get supported =>
      !kIsWeb &&
      switch (defaultTargetPlatform) {
        TargetPlatform.android ||
        TargetPlatform.iOS ||
        TargetPlatform.macOS ||
        TargetPlatform.windows => true,
        _ => false,
      };

  final int entry;
  final Future<EpubOriginalDocument> Function() load;
  final EpubOriginalLayout layout;
  final NovelReaderAnchor target;
  final NovelTextDocument document;
  final EdgeInsets padding;
  final bool toolbarVisible;
  final void Function(NovelReaderLocation, {required bool moved}) onPosition;
  final ValueChanged<int> onStep;
  final VoidCallback onTap;
  final VoidCallback onScroll;
  final ValueChanged<NovelReaderTarget> onLink;
  final VoidCallback onError;

  @override
  State<NovelReaderOriginalEpub> createState() =>
      _NovelReaderOriginalEpubState();
}

class _NovelReaderOriginalEpubState extends State<NovelReaderOriginalEpub> {
  EpubOriginalDocument? _page;
  String? _browserError;
  Object? _error;
  bool _ready = false;
  bool _initializing = false;
  bool _atEnd = false;
  int _generation = 0;
  Timer? _deadline;
  File? _windowsPageFile;
  late final TransformationController _transform = TransformationController();
  Offset _drag = Offset.zero;
  bool _mayTurn = false;
  bool get _fixed => widget.layout.isFixed(widget.entry);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _deadline?.cancel();
    _releaseWindowsPage();
    _transform.dispose();
    super.dispose();
  }

  void _releaseWindowsPage() {
    final file = _windowsPageFile;
    _windowsPageFile = null;
    if (file != null) unawaited(_deleteWindowsPage(file.parent));
  }

  static Future<void> _deleteWindowsPage(Directory directory) async {
    try {
      await directory.delete(recursive: true);
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'epub.original.cleanup',
        ),
      );
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    _deadline?.cancel();
    _releaseWindowsPage();
    _transform.value = Matrix4.identity();
    setState(() {
      _page = null;
      _error = null;
      _browserError = null;
      _ready = false;
      _initializing = false;
      _atEnd = false;
    });
    Directory? staging;
    try {
      if (!NovelReaderOriginalEpub.supported) {
        _failBrowser('', generation);
        return;
      }
      final page = await widget.load();
      if (!mounted || generation != _generation) return;
      if (defaultTargetPlatform == TargetPlatform.windows) {
        // NavigateToString has a 2 MiB limit. Stage only the already sanitized
        // page, never EPUB entries or a copy of the source archive.
        final cache = await getTemporaryDirectory();
        if (!mounted || generation != _generation) return;
        if (cache.uri.host.isNotEmpty) {
          throw const FileSystemException(
            'EPUB page staging requires a local path',
          );
        }
        staging = await cache.createTemp('kira_epub_page_');
        final file = File.fromUri(staging.uri.resolve('page.html'));
        await file.writeAsString(page.html);
        if (!mounted || generation != _generation) return;
        _windowsPageFile = file;
        staging = null;
      }
      setState(() => _page = page);
      _deadline = Timer(
        const Duration(seconds: 15),
        () => _failBrowser('', generation),
      );
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'epub.original.load',
        ),
      );
      if (!mounted || generation != _generation) return;
      _releaseWindowsPage();
      setState(() => _error = error);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && generation == _generation) widget.onError();
      });
    } finally {
      if (staging != null) await _deleteWindowsPage(staging);
    }
  }

  void _failBrowser(String reason, int generation) {
    if (!mounted || generation != _generation || _browserError != null) return;
    _deadline?.cancel();
    _releaseWindowsPage();
    setState(() {
      _page = null;
      _ready = false;
      _browserError = reason;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && generation == _generation) widget.onError();
    });
  }

  void _position(
    int paragraph,
    double alignment, {
    required bool moved,
    bool atEnd = false,
  }) {
    final anchor = NovelReaderAnchor(
      entryIndex: widget.entry,
      paragraphIndex: math.max(0, paragraph),
      alignment: alignment.clamp(-1.0, 1.0),
      volumeId: widget.target.volumeId,
    );
    final item = widget.document.itemFor(anchor);
    final location = NovelReaderLocation(
      anchor: widget.document.anchorFor(item, alignment: anchor.alignment),
      itemIndex: item,
      progress: (_fixed || atEnd) && widget.layout.isLastLinear(widget.entry)
          ? 1
          : widget.document.progressAt(item, 0),
    );
    widget.onPosition(location, moved: moved);
  }

  Future<void> _initializeBrowser(
    InAppWebViewController controller,
    int generation,
  ) async {
    if (!mounted ||
        generation != _generation ||
        _initializing ||
        _browserError != null) {
      return;
    }
    _initializing = true;
    if (_fixed) {
      _deadline?.cancel();
      setState(() => _ready = true);
      _position(0, 0, moved: false);
      return;
    }
    try {
      final alignment = widget.target.alignment.isFinite
          ? widget.target.alignment.clamp(-1.0, 1.0)
          : 0;
      await controller.evaluateJavascript(
        source:
            '''
($_positionScript)(${widget.target.paragraphIndex}, $alignment);
''',
      );
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'epub.original.position',
        ),
      );
      _failBrowser('', generation);
    }
  }

  // Only receive typed data for the current detached document; the book itself
  // cannot run script (the rebuilt document starts with a script-src 'none' CSP).
  void _onBrowserEvent(
    List<dynamic> args,
    EpubOriginalDocument page,
    int generation,
  ) {
    if (!mounted || generation != _generation || _browserError != null) return;
    switch (args) {
      case [
            'position',
            final int slot,
            final num alignment,
            final bool atEnd,
            final bool moved,
          ]
          when slot >= 0 && alignment.isFinite:
        if (!_ready || _atEnd != atEnd) {
          _deadline?.cancel();
          setState(() {
            _atEnd = atEnd;
            _ready = true;
          });
        }
        if (moved && widget.toolbarVisible) widget.onScroll();
        _position(slot, alignment.toDouble(), moved: moved, atEnd: atEnd);
      case ['link', final int index]
          when index >= 0 && index < page.links.length:
        widget.onLink(page.links[index]);
      case ['tap']:
        widget.onTap();
    }
  }

  Widget _webView(EpubOriginalDocument page) {
    final generation = _generation;
    final android = defaultTargetPlatform == TargetPlatform.android;
    final windowsPage = _windowsPageFile;
    final pageUri = windowsPage?.uri;
    const blank = 'about:blank';

    bool isCurrentPage(WebUri? url) =>
        pageUri != null &&
        url?.uriValue == pageUri &&
        mounted &&
        generation == _generation &&
        identical(_windowsPageFile, windowsPage);

    const externalSchemes = [
      'http',
      'https',
      'ftp',
      'file',
      'content',
      'ws',
      'wss',
    ];
    return InAppWebView(
      key: ValueKey(generation),
      initialData: pageUri == null
          ? InAppWebViewInitialData(data: page.html, baseUrl: WebUri(blank))
          : null,
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: !_fixed,
        allowContentAccess: false,
        allowFileAccess: false,
        blockNetworkLoads: true,
        domStorageEnabled: false,
        databaseEnabled: false,
        cacheEnabled: false,
        safeBrowsingEnabled: false,
        suppressesIncrementalRendering: true,
        allowsLinkPreview: false,
        minimumFontSize: 0,
        supportZoom: false,
        disableVerticalScroll: _fixed,
        disableHorizontalScroll: true,
        useShouldOverrideUrlLoading: true,
        useShouldInterceptRequest: android || pageUri != null,
        useOnRenderProcessGone: true,
        contentBlockers: [
          if (!android && pageUri == null)
            for (final scheme in externalSchemes)
              ContentBlocker(
                trigger: ContentBlockerTrigger(urlFilter: '^$scheme:'),
                action: ContentBlockerAction(
                  type: ContentBlockerActionType.BLOCK,
                ),
              ),
        ],
      ),
      shouldOverrideUrlLoading: (_, action) async {
        final url = action.request.url;
        return (pageUri == null && url?.toString() == blank) ||
                (action.isForMainFrame && isCurrentPage(url))
            ? NavigationActionPolicy.ALLOW
            : NavigationActionPolicy.CANCEL;
      },
      shouldInterceptRequest: android || pageUri != null
          ? (_, request) async {
              final url = request.url;
              if (url.toString() == blank ||
                  url.scheme == 'data' ||
                  (request.method == 'GET' && isCurrentPage(url))) {
                return null;
              }
              return WebResourceResponse(
                contentType: 'text/plain',
                data: Uint8List(0),
              );
            }
          : null,
      onCreateWindow: (_, _) async => false,
      onWebViewCreated: (controller) async {
        if (!mounted || generation != _generation || _browserError != null) {
          return;
        }
        if (!_fixed) {
          controller.addJavaScriptHandler(
            handlerName: 'kiraEpubPosition',
            callback: (args) {
              _onBrowserEvent(args, page, generation);
            },
          );
        }
        if (pageUri == null) return;
        // Wait until Windows has connected the Dart interception callbacks.
        try {
          await controller.loadUrl(
            urlRequest: URLRequest(url: WebUri.uri(pageUri)),
          );
        } catch (error, stack) {
          unawaited(
            AppLogger.instance.recordWarning(
              error,
              stackTrace: stack,
              source: 'epub.original.navigate',
            ),
          );
          _failBrowser(error.toString(), generation);
        }
      },
      onLoadStop: (controller, url) {
        // WebView2 can report its initial blank document before the file.
        if (pageUri == null || isCurrentPage(url)) {
          unawaited(_initializeBrowser(controller, generation));
        }
      },
      onReceivedError: (_, request, error) {
        if (request.isForMainFrame == true) {
          _failBrowser(error.description, generation);
        }
      },
      onRenderProcessGone: (_, _) => _failBrowser('', generation),
      onWebContentProcessDidTerminate: (_) => _failBrowser('', generation),
    );
  }

  Widget _fixedView(EpubOriginalDocument page) {
    final size = page.size!;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = math.min(
          constraints.maxWidth / size.width,
          constraints.maxHeight / size.height,
        );
        if (scale <= 0) return const SizedBox.shrink();
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: InteractiveViewer(
            transformationController: _transform,
            minScale: 1,
            maxScale: 4,
            onInteractionStart: (_) {
              _drag = Offset.zero;
              _mayTurn = _transform.value.getMaxScaleOnAxis() <= 1.001;
            },
            onInteractionUpdate: (details) {
              if (details.pointerCount != 1 || details.scale != 1) {
                _mayTurn = false;
              }
              _drag += details.focalPointDelta;
            },
            onInteractionEnd: (_) {
              if (!_mayTurn ||
                  _drag.dx.abs() < 36 ||
                  _drag.dx.abs() < 1.3 * _drag.dy.abs()) {
                return;
              }
              final forward = widget.layout.rightToLeft
                  ? _drag.dx > 0
                  : _drag.dx < 0;
              widget.onStep(forward ? 1 : -1);
            },
            child: SizedBox.expand(
              child: Center(
                child: SizedBox(
                  width: size.width * scale,
                  height: size.height * scale,
                  child: OverflowBox(
                    minWidth: size.width,
                    maxWidth: size.width,
                    minHeight: size.height,
                    maxHeight: size.height,
                    child: Transform.scale(
                      scale: scale,
                      child: IgnorePointer(child: _webView(page)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final browserError = _browserError;
    if (_error != null || browserError != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: ErrorRetryView(
            message: browserError == null
                ? epubErrorMessage(_error, l10n: l10n)
                : browserError.isEmpty
                ? l10n.epubOriginalLayoutUnavailable
                : browserError,
            onRetry: () => unawaited(_load()),
          ),
        ),
      );
    }
    final page = _page;
    return Padding(
      padding: widget.padding,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (page != null)
            ColoredBox(
              color: ReaderChrome.epubPaper,
              child: _fixed ? _fixedView(page) : _webView(page),
            ),
          if (!_ready)
            Center(
              child: AppLoadingIndicator(
                color: page == null ? null : ReaderChrome.epubInk,
                backgroundColor: page == null ? null : ReaderChrome.epubPaper,
              ),
            ),
          if (_ready &&
              !_fixed &&
              _atEnd &&
              !widget.toolbarVisible &&
              widget.layout.adjacent(widget.entry, 1) != null)
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: FilledButton.tonal(
                  key: const ValueKey('epub-original-next-chapter'),
                  onPressed: () => widget.onStep(1),
                  child: Text(l10n.epubNextChapter),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Executed only by the app's controller. No book text is interpolated into JS.
const _positionScript = r'''(slot, alignment) => {
  const bridge = (...args) => window.flutter_inappwebview.callHandler('kiraEpubPosition', ...args);
  const nodes = Array.from(document.querySelectorAll('[data-kira-p]'));
  const scroll = document.scrollingElement;
  // Reserve room for the native chapter button at the end, outside book styles.
  const spacer = document.createElement('div');
  spacer.style.cssText = 'display:block!important;position:relative!important;height:64px!important;pointer-events:none!important';
  document.body.append(spacer);
  let moved = false, pending = false, landing = null, lastTop = 0;
  const report = () => {
    pending = false;
    const height = Math.max(1, window.innerHeight);
    let chosen = landing;
    if (moved) {
      let distance = Infinity;
      chosen = null;
      for (const node of nodes) {
        const rect = node.getBoundingClientRect();
        if (rect.height <= 0 || rect.width <= 0) continue;
        const d = rect.top <= 0 && rect.bottom > 0 ? 0 : Math.abs(rect.top) + (rect.bottom <= 0 ? height : 0);
        if (d < distance) { chosen = node; distance = d; }
      }
    }
    const rect = chosen?.getBoundingClientRect();
    const top = scroll.scrollTop;
    bridge('position', chosen ? Number(chosen.dataset.kiraP) : 0,
      rect ? rect.top / height : 0, top + height >= scroll.scrollHeight - 3, moved && top !== lastTop);
    lastTop = top;
  };
  const schedule = () => {
    if (pending) return;
    pending = true;
    setTimeout(report, 100);
  };
  const start = () => {
    landing = nodes.find(node => {
      const rect = node.getBoundingClientRect();
      return Number(node.dataset.kiraP) === slot && rect.width > 0 && rect.height > 0;
    });
    scroll.scrollTop = landing ? landing.getBoundingClientRect().top + scroll.scrollTop - alignment * innerHeight : 0;
    requestAnimationFrame(() => {
      const noteInteraction = () => { moved = true; };
      window.addEventListener('wheel', noteInteraction, {passive:true});
      window.addEventListener('touchmove', noteInteraction, {passive:true});
      window.addEventListener('keydown', noteInteraction);
      window.addEventListener('pointerdown', noteInteraction, {passive:true});
      window.addEventListener('scroll', schedule, {passive:true});
      window.addEventListener('resize', schedule, {passive:true});
      report();
    });
  };
  document.addEventListener('click', event => {
    const link = event.target.closest?.('[data-kira-link]');
    if (link) {
      event.preventDefault();
      bridge('link', Number(link.dataset.kiraLink));
    } else if (!window.getSelection()?.toString()) {
      bridge('tap');
    }
  }, true);
  Promise.race([document.fonts?.ready ?? Promise.resolve(), new Promise(resolve => setTimeout(resolve, 1000))])
    .then(start);
}''';
