part of '../novel_reader_page.dart';

extension _NovelReaderViewPart on _NovelReaderPageState {
  /// 听书栏独立显示（未隐藏）时的底部总占位高度（含系统底部安全区）。
  double _ttsBarReservedBottom() {
    if (!_ttsActive || _ttsBarHidden) return 0;
    return (_systemPadding?.bottom ?? 0) +
        NovelTtsBar.reservedHeightFor(context);
  }

  /// 翻页模式正文内边距：在系统安全区基础上避开状态组件与听书状态栏。
  /// 不随工具栏显隐变化，避免呼出/收起工具栏时触发重分页。
  EdgeInsets _pagedContentPadding() {
    final base = _systemPadding ?? EdgeInsets.zero;
    final statusEnabled = _statusSettings.statusOverlay;
    final statusTop =
        statusEnabled && _statusSettings.statusOverlayPosition < 3;
    final statusBottom =
        statusEnabled && _statusSettings.statusOverlayPosition >= 3;
    final statusHeight = statusEnabled
        ? ReaderStatusOverlay.reservedHeightFor(context)
        : 0.0;
    final ttsBottom = _ttsBarReservedBottom();
    final top = statusTop
        ? math.max(base.top, statusHeight + AppSpacing.xs)
        : base.top;
    final double bottom;
    if (ttsBottom > 0) {
      bottom = ttsBottom + (statusBottom ? statusHeight : 0.0) + AppSpacing.xs;
    } else if (statusBottom) {
      bottom = math.max(base.bottom, statusHeight + AppSpacing.xs);
    } else {
      bottom = base.bottom;
    }
    return EdgeInsets.fromLTRB(base.left, top, base.right, bottom);
  }

  /// 状态组件：与漫画阅读器同一套摆放规则（六位 + 中间对齐），
  /// 工具栏隐藏时显示；点按唤出工具栏。
  Widget _buildStatusOverlay() {
    // 0左上 1顶中 2右上 3右下 4底中 5左下
    final position = _statusSettings.statusOverlayPosition;
    final isTop = position < 3;
    final isLeft = {0: true, 5: true}[position] ?? false;
    final isCenter = position == 1 || position == 4;
    final bottomOffset = !isTop ? _ttsBarReservedBottom() : 0.0;
    return Positioned(
      key: const ValueKey('novel-status-overlay'),
      top: isTop ? 0 : null,
      bottom: isTop ? null : bottomOffset,
      left: isCenter || isLeft ? 0 : null,
      right: isCenter || !isLeft ? 0 : null,
      child: Visibility(
        visible: !_toolbarVisible,
        maintainState: true,
        child: TickerMode(
          enabled: !_toolbarVisible,
          child: Semantics(
            button: true,
            label: AppLocalizations.of(context)!.novelReaderShowToolbar,
            child: InkWell(
              key: const ValueKey('novel-reader-show-toolbar'),
              onTap: () => _setToolbarVisible(true),
              child: isCenter
                  ? Align(
                      alignment: isTop
                          ? Alignment.topCenter
                          : Alignment.bottomCenter,
                      child: _statusOverlayChild(),
                    )
                  : _statusOverlayChild(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusOverlayChild() => RepaintBoundary(
    child: ValueListenableBuilder<int>(
      valueListenable: _locationRevision,
      builder: (context, revision, child) {
        final palette = NovelReaderPalette.resolve(
          _settings,
          MediaQuery.platformBrightnessOf(context),
        );
        return ReaderStatusOverlay(
          // 浮层进度降为一位小数（紧凑、与电量数字区分）；工具栏滑杆
          // 标签仍用两位小数的 _progressLabel。
          progressLabel: _overlayProgressLabel(_location?.progress ?? 0),
          chapterLabel: _chapterName(AppLocalizations.of(context)!),
          prefs: _statusSettings,
          // 未手动指定颜色时，状态组件底色/字色跟随当前阅读主题。
          defaultForeground: palette.foreground,
          defaultBackground: palette.background,
          // 角落位 Positioned 只锚一侧、约束无界：传屏幕宽让章节名的
          // Flexible 有界，超长才会截断。
          maxWidth: MediaQuery.sizeOf(context).width,
        );
      },
    ),
  );

  String _overlayProgressLabel(double progress) {
    final percent = progress * 100;
    // 未到结尾不得显示成 100%；一位小数。
    final capped = progress >= 1
        ? 100.0
        : percent > 99.9
        ? 99.9
        : percent;
    return '${capped.toStringAsFixed(1)}%';
  }

  Widget _buildHeader() {
    final l10n = AppLocalizations.of(context)!;
    final bookName = _content?.detail.book.name ?? _fallbackName;
    final isBookmarked = _bookmarksLoaded && _isBookmarked;
    return ColoredBox(
      color: ReaderChrome.surface,
      // 工具栏位于全屏 Stack 顶层（覆盖到状态栏底下），内部避开系统栏。
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: kToolbarHeight,
          child: Row(
            children: [
              IconButton(
                key: const ValueKey('novel-reader-back'),
                tooltip: l10n.novelReaderBack,
                color: ReaderChrome.onSurface,
                onPressed: _back,
                icon: const Icon(Icons.arrow_back),
              ),
              Expanded(
                child: Text(
                  bookName.isEmpty ? l10n.novelReaderTitle : bookName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: ReaderChrome.onSurface,
                  ),
                ),
              ),
              if (_linkOrigin != null && _toolbarVisible)
                IconButton(
                  key: const ValueKey('epub-return-to-text'),
                  tooltip: l10n.epubReturnToText,
                  color: ReaderChrome.onSurface,
                  onPressed: _returnToLinkOrigin,
                  icon: const Icon(Icons.reply_outlined),
                ),
              if (_hasCurrentVolumeIllustrations)
                IconButton(
                  key: const ValueKey('novel-reader-illustrations'),
                  tooltip: l10n.novelReaderIllustration,
                  color: ReaderChrome.onSurface,
                  onPressed: _loading ? null : _openIllustrations,
                  icon: const Icon(Icons.collections_outlined),
                ),
              IconButton(
                key: const ValueKey('novel-reader-bookmark'),
                tooltip: isBookmarked ? l10n.bookmarkRemove : l10n.bookmarkAdd,
                // 与漫画阅读器一致，书签高亮不随正文配色改变。
                color: isBookmarked
                    ? Colors.amberAccent
                    : ReaderChrome.onSurface,
                onPressed: _loading || _bookmarking || _location == null
                    ? null
                    : _toggleBookmark,
                icon: Icon(
                  isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    final l10n = AppLocalizations.of(context)!;
    final document = _document;
    final request = _request;
    if (_loading) return const Center(child: ExpressiveLoadingIndicator());
    if (_error != null) return _buildError();
    if (document == null || document.itemCount == 0) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: ErrorRetryView(
            icon: Icons.menu_book_outlined,
            message: l10n.novelReaderEmptyVolume,
            onRetry: () => unawaited(
              _loadVolume(_volumeId, anchor: _target, refresh: true),
            ),
          ),
        ),
      );
    }
    final palette = NovelReaderPalette.resolve(
      _settings,
      MediaQuery.platformBrightnessOf(context),
    );
    final window = _epubWindow;
    bool isCurrentView() =>
        _request == request &&
        identical(_document, document) &&
        identical(_epubWindow, window);
    void onPosition(NovelReaderLocation location) {
      if (isCurrentView() && !_usesOriginalLayout) {
        _recordLocation(window?.toSourceLocation(location) ?? location);
      }
    }

    void onVisibleText(List<NovelVisibleTextRange> ranges) {
      if (isCurrentView() && !_usesOriginalLayout) _recordVisibleText(ranges);
    }

    final layout = _epubLayout;
    final source = _source;
    if (_usesOriginalLayout &&
        layout != null &&
        source is EpubNovelReaderSource) {
      final entry = _target.entryIndex;
      final jump = _jumpRevision;
      final path = _pathWord;
      return NovelReaderOriginalEpub(
        key: ValueKey((request, jump)),
        entry: entry,
        load: () => source.loadOriginalDocument(path, layout, entry),
        layout: layout,
        target: _target,
        document: document,
        padding: _systemPadding ?? EdgeInsets.zero,
        toolbarVisible: _toolbarVisible,
        onPosition: (location, {required moved}) {
          if (_request == request &&
              _jumpRevision == jump &&
              identical(_document, document)) {
            _recordLocation(location, releaseLanding: moved);
          }
        },
        onTap: () => _setToolbarVisible(!_toolbarVisible),
        onScroll: () => _setToolbarVisible(false),
        onStep: _stepOriginal,
        onLink: _followLocalLink,
        onError: () {
          if (_request == request && _jumpRevision == jump) {
            _refresh(() => _location = null);
            _setToolbarVisible(true);
          }
        },
      );
    }

    final collectStats = _canCollectReadingStats;
    final readingDocument = window ?? document;
    final ttsReady = _ttsActive ? _ttsController?.readyParagraphs : null;
    final ttsLoading = _ttsActive ? _ttsController?.loadingParagraphs : null;
    final ttsFailed = _ttsActive ? _ttsController?.failedParagraphs : null;
    final chapterStart = source is EpubNovelReaderSource
        ? _epubChapterStart
        : null;
    final previous = _adjacentEpubSection(-1);
    final next = _adjacentEpubSection(1);
    if (_paged) {
      return NovelReaderPageView(
        key: _pageViewKey,
        document: readingDocument,
        chapterStart: chapterStart,
        settings: _settings,
        fontFamily: _contentFontFamily,
        palette: palette,
        target: _target,
        jumpRevision: _jumpRevision,
        emptyChapterText: l10n.novelReaderEmptyChapter,
        contentPadding: _pagedContentPadding(),
        onPosition: onPosition,
        onLink: _followLocalLink,
        onVisibleText: collectStats ? onVisibleText : null,
        canSampleVisibleText: () => _canCollectReadingStats,
        toolbarVisible: _toolbarVisible,
        onTap: () => _setToolbarVisible(!_toolbarVisible),
        onParagraphLongPress: (paragraph, position) =>
            unawaited(_showParagraphMenu(paragraph, position)),
        highlight: _highlight,
        highlightOpacity: _highlightFade,
        ttsHighlight: _ttsHighlightAnchor,
        ttsReady: ttsReady,
        ttsLoading: ttsLoading,
        ttsFailed: ttsFailed,
        onPageTurned: () {
          _releaseLayoutLanding();
          _clearHighlight();
          _onUserManualBrowseDuringTts();
          _setToolbarVisible(false);
        },
        onBoundary: (forward) {
          if (!isCurrentView()) return;
          final direction = forward ? 1 : -1;
          final entry = forward ? next : previous;
          if (entry != null) {
            _stepEpub(entry, direction);
          } else {
            _stepVolume(direction);
          }
        },
      );
    }
    Widget sectionButton(int entry, int direction) => Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: FilledButton.tonal(
          key: ValueKey(('epub-section-step', direction)),
          onPressed: () {
            if (isCurrentView()) _stepEpub(entry, direction);
          },
          child: Text(
            direction < 0 ? l10n.epubPreviousChapter : l10n.epubNextChapter,
          ),
        ),
      ),
    );
    return NovelReaderViewport(
      key: _viewportKey,
      document: readingDocument,
      chapterStart: chapterStart,
      settings: _settings,
      fontFamily: _contentFontFamily,
      contentPadding: _systemPadding ?? EdgeInsets.zero,
      palette: palette,
      target: _target,
      jumpRevision: _jumpRevision,
      contentRevision: _contentRevision,
      seam: next == null ? _buildSeam() : sectionButton(next, 1),
      headSeam: previous == null
          ? _buildHeadSeam()
          : sectionButton(previous, -1),
      onApproachEnd: layout == null ? _prefetchNextVolume : null,
      onReachSeam: layout == null ? () => unawaited(_appendNextVolume()) : null,
      onApproachStart: layout == null ? _prefetchPreviousVolume : null,
      onReachStart: layout == null
          ? () => unawaited(_prependPreviousVolume())
          : null,
      highlight: _highlight,
      highlightOpacity: _highlightFade,
      ttsHighlight: _ttsHighlightAnchor,
      ttsReady: ttsReady,
      ttsLoading: ttsLoading,
      ttsFailed: ttsFailed,
      onPosition: onPosition,
      onLink: _followLocalLink,
      onVisibleText: collectStats ? onVisibleText : null,
      canSampleVisibleText: () => _canCollectReadingStats,
      onTap: () => _setToolbarVisible(!_toolbarVisible),
      onParagraphLongPress: (paragraph, position) =>
          unawaited(_showParagraphMenu(paragraph, position)),
      onScroll: () {
        _releaseLayoutLanding();
        _clearHighlight();
        _onUserManualBrowseDuringTts();
        _setToolbarVisible(false);
      },
    );
  }

  String _progressLabel(double progress) {
    final percent = progress * 100;
    // 四舍五入到两位小数，但未到结尾不得显示成 100%。
    final capped = progress >= 1
        ? 100.0
        : percent > 99.99
        ? 99.99
        : percent;
    return '${capped.toStringAsFixed(2)}%';
  }

  /// 滑杆落点：滑杆坐标是当前卷内的 item 下标，换算成卷栈里的绝对下标。
  void _jumpToLocalItem(int local) {
    final document = _document;
    if (document == null || document.itemCount == 0) return;
    final item = (_location?.itemIndex ?? document.itemFor(_target)).clamp(
      0,
      document.itemCount - 1,
    );
    final absolute = item - document.localItemFor(item) + local;
    _jumpTo(document.anchorFor(absolute.clamp(0, document.itemCount - 1)));
  }

  String _chapterName(AppLocalizations l10n) {
    final document = _document;
    final item = _location?.itemIndex ?? 0;
    if (document == null || document.itemCount == 0) {
      return _accessDetail?.volume.name ?? l10n.novelReaderTitle;
    }
    final paragraph = document.paragraphAt(item);
    final detail = _currentVolumeDetail;
    if (detail?.toc != null) {
      final chapter = epubChapterName(
        detail!,
        entryIndex: paragraph.entry.entryIndex,
        paragraphIndex: paragraph.paragraphIndex,
      );
      return chapter.isEmpty ? detail.volume.name : chapter;
    }
    return paragraph.entry.name.isEmpty
        ? l10n.novelReaderUnnamedChapter(document.entrySlotFor(item) + 1)
        : paragraph.entry.name;
  }

  Widget _buildToolbar() {
    final l10n = AppLocalizations.of(context)!;
    final primary = Theme.of(context).colorScheme.primary;
    final document = _document;
    final total = document?.itemCount ?? 0;
    // 进度按当前卷计算：连续阅读跨卷后滑杆与百分比回到新卷的 0..1。
    final count = document == null
        ? 0
        : document.localItemCountFor(
            (_location?.itemIndex ?? document.itemFor(_target)).clamp(
              0,
              math.max(0, total - 1),
            ),
          );
    final current = document == null
        ? 0
        : _sliderValue?.round() ??
              document.localItemFor(
                (_location?.itemIndex ?? document.itemFor(_target)).clamp(
                  0,
                  math.max(0, total - 1),
                ),
              );
    final value = _sliderValue ?? current.toDouble();
    final progress = _sliderValue != null
        ? (count > 1 ? value.round() / (count - 1) : 0.0)
        : (_location?.progress ?? (count > 1 ? current / (count - 1) : 0.0));
    final progressLabel = _progressLabel(progress);
    final original = _usesOriginalLayout ? _epubLayout : null;
    final entry = _target.entryIndex;
    final rtl = original?.rightToLeft ?? false;
    Widget stepButton(int direction) {
      final previous = direction < 0;
      final fixed = original!.isFixed(entry);
      return IconButton(
        key: ValueKey(previous ? 'novel-reader-previous' : 'novel-reader-next'),
        tooltip: previous
            ? (fixed ? l10n.epubPreviousPage : l10n.epubPreviousChapter)
            : (fixed ? l10n.epubNextPage : l10n.epubNextChapter),
        onPressed: original.adjacent(entry, direction) == null
            ? null
            : () => _stepOriginal(direction),
        icon: Icon(previous != rtl ? Icons.chevron_left : Icons.chevron_right),
      );
    }

    return ColoredBox(
      color: ReaderChrome.surface,
      // 工具栏位于全屏 Stack 底部顶层（延伸到导航栏底下），内部避开系统栏。
      child: SafeArea(
        top: false,
        child: IconTheme(
          data: const IconThemeData(color: ReaderChrome.onSurface),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Row(
                    children: [
                      if (_offline)
                        const Padding(
                          padding: EdgeInsets.only(right: AppSpacing.xs),
                          child: Icon(Icons.offline_pin_outlined, size: 16),
                        ),
                      Expanded(
                        child: Text(
                          _chapterName(l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: ReaderChrome.onSurfaceMuted),
                        ),
                      ),
                      Text(
                        progressLabel,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: ReaderChrome.onSurfaceMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                SliderTheme(
                  // 与漫画阅读器底栏进度条同一套配色/粗细/滑块；唯一差别是
                  // 小说的「刻度」不是等距分页，而是按章节段落偏移定位的圆点。
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 7,
                    ),
                    trackShape: NovelChapterSliderTrackShape(
                      chapterStarts: document == null
                          ? const []
                          : document.chapterStartsFor(
                              (_location?.itemIndex ?? 0).clamp(
                                0,
                                math.max(0, total - 1),
                              ),
                            ),
                      activeColor: primary,
                      inactiveColor: ReaderChrome.trackInactive,
                    ),
                    activeTrackColor: primary,
                    inactiveTrackColor: ReaderChrome.trackInactive,
                    thumbColor: primary,
                    overlayColor: primary.withValues(alpha: 0.2),
                  ),
                  child: Slider(
                    key: const ValueKey('novel-reader-progress'),
                    value: value.clamp(0, count > 1 ? count - 1.0 : 1.0),
                    max: count > 1 ? count - 1.0 : 1,
                    label: progressLabel,
                    onChanged: count > 1 && !_loading
                        ? _onSliderValueChanged
                        : null,
                    onChangeEnd: count > 1 && !_loading
                        ? (value) => _jumpToLocalItem(value.round())
                        : null,
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    if (original != null)
                      stepButton(rtl ? 1 : -1)
                    else
                      IconButton(
                        key: const ValueKey('novel-reader-previous'),
                        tooltip: l10n.novelReaderPrevious,
                        onPressed: _canStepVolume(-1)
                            ? () => _stepVolume(-1)
                            : null,
                        // 与漫画阅读器底栏一致：颜色显式指定，禁用态仍可见。
                        icon: Icon(
                          Icons.skip_previous,
                          color: _canStepVolume(-1)
                              ? ReaderChrome.onSurface
                              : ReaderChrome.onSurfaceFaint,
                        ),
                      ),
                    IconButton(
                      key: const ValueKey('novel-reader-contents'),
                      tooltip: l10n.novelReaderContents,
                      onPressed:
                          _source is EpubNovelReaderSource && _document == null
                          ? null
                          : _showContents,
                      icon: const Icon(Icons.format_list_bulleted),
                    ),
                    IconButton(
                      key: const ValueKey('novel-reader-tts'),
                      tooltip: l10n.novelTtsTitle,
                      color: _ttsActive
                          ? ReaderChrome.accentOnSurface(
                              Theme.of(context).colorScheme,
                            )
                          : ReaderChrome.onSurface,
                      onPressed: _loading
                          ? null
                          : () => unawaited(_toggleTts()),
                      icon: const Icon(Icons.headphones_outlined),
                    ),
                    IconButton(
                      key: const ValueKey('novel-reader-focus-mode'),
                      tooltip: l10n.novelReaderFocusMode,
                      color: _settings.focusModeEnabled
                          ? ReaderChrome.accentOnSurface(
                              Theme.of(context).colorScheme,
                            )
                          : ReaderChrome.onSurface,
                      onPressed: _loading
                          ? null
                          : () => _changeSettings(
                              _settings.copyWith(
                                focusModeEnabled: !_settings.focusModeEnabled,
                              ),
                            ),
                      icon: const Icon(Icons.center_focus_strong),
                    ),
                    IconButton(
                      key: const ValueKey('novel-reader-settings'),
                      tooltip: l10n.novelReaderSettings,
                      onPressed: _loading ? null : _showSettings,
                      icon: const Icon(Icons.settings_outlined),
                    ),
                    if (original != null)
                      stepButton(rtl ? -1 : 1)
                    else
                      IconButton(
                        key: const ValueKey('novel-reader-next'),
                        tooltip: l10n.novelReaderNext,
                        onPressed: _canStepVolume(1)
                            ? () => _stepVolume(1)
                            : null,
                        icon: Icon(
                          Icons.skip_next,
                          color: _canStepVolume(1)
                              ? ReaderChrome.onSurface
                              : ReaderChrome.onSurfaceFaint,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildError() {
    final l10n = AppLocalizations.of(context)!;
    final error = _error;
    final locked = _accessDetail?.isLocked ?? false;
    final unauthorized = error is NovelApiException && error.isUnauthorized;
    final canLogin =
        unauthorized ||
        (error is NovelAccessException &&
            (!error.detail.isLoggedIn || !_api.hasCopyToken));
    final epub = _source is EpubNovelReaderSource;
    final message = epub
        ? epubErrorMessage(
            error,
            l10n: l10n,
            fallback: l10n.novelReaderLoadFailed,
          )
        : error is NovelDownloadUnavailableException
        ? l10n.novelDownloadUnavailable
        : locked
        ? l10n.novelReaderLocked
        : error is _NoCachedVolume
        ? l10n.novelReaderNoCache
        : error is NovelAccessException
        ? l10n.novelReaderEmptyVolume
        : unauthorized
        ? l10n.novelReaderLoginRequired
        : novelErrorMessage(error, fallback: l10n.novelReaderLoadFailed);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ErrorRetryView(
            icon: locked ? Icons.lock_outline : Icons.cloud_off_outlined,
            message: message,
            onRetry: () => unawaited(
              _loadVolume(_volumeId, anchor: _target, refresh: true),
            ),
          ),
          if (canLogin)
            TextButton.icon(
              key: const ValueKey('novel-reader-login'),
              onPressed: _login,
              icon: const Icon(Icons.login),
              label: Text(l10n.novelReaderCopyLogin),
            ),
          if (epub)
            TextButton.icon(
              key: const ValueKey('novel-reader-open-epub-library'),
              onPressed: () async {
                final session = _session;
                await context.pushNamed(AppRoutes.epubLibrary);
                if (_active(session)) {
                  await _loadVolume(_volumeId, anchor: _target);
                }
              },
              icon: const Icon(Icons.library_books_outlined),
              label: Text(l10n.epubLibraryTitle),
            )
          else if (_source.localOnly)
            TextButton.icon(
              key: const ValueKey('novel-reader-open-downloads'),
              onPressed: () async {
                final session = _session;
                await context.pushNamed(
                  AppRoutes.downloadCenter,
                  queryParameters: {'tab': '2'},
                );
                if (_active(session)) {
                  await _loadVolume(_volumeId, anchor: _target);
                }
              },
              icon: const Icon(Icons.download_outlined),
              label: Text(l10n.downloadCenterTitle),
            )
          else
            TextButton.icon(
              key: const ValueKey('novel-reader-open-cache'),
              onPressed: () => unawaited(
                _loadVolume(_volumeId, anchor: _target, cachedOnly: true),
              ),
              icon: const Icon(Icons.offline_pin_outlined),
              label: Text(l10n.novelReaderOpenCache),
            ),
        ],
      ),
    );
  }
}
