part of '../novel_reader_page.dart';

extension _NovelReaderSettingsPart on _NovelReaderPageState {
  Future<void> _prepareDialogueContent(NovelVolumeContent content) async {
    while (!_disposed && _settings.dialogueEnabled) {
      final quotes = _settings.dialogueQuotes;
      await novelDialogueCache.prepare(content.entries, quotes: quotes);
      // 预热期间设置可能已提交，换卷时也要使用新的选择。
      if (quotes == _settings.dialogueQuotes) return;
    }
  }

  Future<String?> _loadContentFont(String selection) async {
    try {
      return await loadNovelReaderFont(selection);
    } catch (error, stack) {
      _warn(error, stack, 'font.load');
      if (mounted && !_disposed) {
        showToast(
          context,
          AppLocalizations.of(
            context,
          )!.appearanceFontLoadFailed(error.toString()),
          isError: true,
        );
      }
      return null;
    }
  }

  Future<void> _changeSettings(NovelReaderSettings settings) async {
    if (!mounted || _disposed) return;
    _ttsController?.updateDialogueQuotes(settings.dialogueQuotes);
    final revision = ++_settingsRevision;
    final session = _session;
    final fontFamily = settings.fontFamily == _settings.fontFamily
        ? _contentFontFamily
        : await _loadContentFont(settings.fontFamily);
    if (!_active(session) || revision != _settingsRevision) return;
    final source = _source;
    var layout = _epubLayout;
    if (source is EpubNovelReaderSource &&
        layout == null &&
        settings._preferOriginalEpub) {
      try {
        layout = await source.loadOriginalLayout(_pathWord, allowLegacy: true);
      } catch (error, stack) {
        _warn(error, stack, 'epub.layout.load');
        if (mounted && _active(session) && revision == _settingsRevision) {
          showToast(
            context,
            epubErrorMessage(error, l10n: AppLocalizations.of(context)!),
            isError: true,
          );
        }
        return;
      }
      if (!_active(session) || revision != _settingsRevision) return;
    }
    final original = layout != null && settings._preferOriginalEpub;
    final switchingLayout =
        original != (_epubLayout != null && _settings._preferOriginalEpub);
    if (!original &&
        settings.dialogueEnabled &&
        !settings.dialogueQuotes.isEmpty &&
        (switchingLayout ||
            !_settings.dialogueEnabled ||
            settings.dialogueQuotes != _settings.dialogueQuotes)) {
      int contentRevision;
      do {
        contentRevision = _contentRevision;
        await novelDialogueCache.prepare([
          for (final content in _stackContents.values) ...content.entries,
        ], quotes: settings.dialogueQuotes);
        if (!_active(session) || revision != _settingsRevision) return;
      } while (contentRevision != _contentRevision);
    }
    unawaited(_flush());
    // 切换阅读模式：以当前位置为锚点，新视图接管后进度与落点连续。
    final anchor = switchingLayout && _preserveLayoutLanding
        ? _target
        : switchingLayout || settings.mode != _settings.mode
        ? (_viewerLocation?.anchor ?? _location?.anchor)
        : null;
    // 空行显隐改变文档形状：以当前位置为落点重建，锚点身份不变。
    // 连续阅读的卷栈逐卷重建，已追加的下一卷不会被丢掉。
    final reflow =
        switchingLayout ||
        !original &&
            settings.ignoreBlankParagraphs != _settings.ignoreBlankParagraphs;
    final current = _document;
    _refresh(() {
      _settings = settings;
      _epubLayout = layout;
      _contentFontFamily = fontFamily;
      if (switchingLayout) {
        _location = null;
        _preserveLayoutLanding = true;
      }
      if (anchor != null) _target = anchor;
      if (reflow &&
          _stackVolumes.isNotEmpty &&
          current != null &&
          current.itemCount > 0) {
        for (var index = 0; index < _stackVolumes.length; index++) {
          _stackVolumes[index] = _stackVolumes[index].rebuilt(
            ignoreBlankParagraphs: !original && settings.ignoreBlankParagraphs,
          );
        }
        _stack = NovelReaderStack(List.of(_stackVolumes));
        _document = _stack;
        ++_contentRevision;
        // 文档形状变了，必须重新定位（与单纯追加下一卷区分开）。
        ++_jumpRevision;
        _target = _document!._resolveAnchor(anchor ?? _target);
      }
      _updateEpubWindow();
    });
    _setScreenOn(settings.keepScreenOn);
    _updateVolumeIntercept();
    unawaited(
      settings.save().catchError((Object error, StackTrace stack) {
        _warn(error, stack, 'settings.save');
      }),
    );
  }

  Future<void> _showSettings() async {
    final dragPreview = ValueNotifier<bool>(false);
    ModalRoute<void>? sheetRoute;
    void syncDragPreview() {
      if (!mounted || _settingsDragPreview == dragPreview.value) return;
      // 临时显示专注遮罩并收起阅读 chrome；不改开关或系统栏，保持正文尺寸。
      _refresh(() => _settingsDragPreview = dragPreview.value);
    }

    dragPreview.addListener(syncDragPreview);
    try {
      await showAppSheet<void>(
        context,
        title: AppLocalizations.of(context)!.novelReaderSettings,
        barrierColor: Colors.transparent,
        fadeOutWhen: dragPreview,
        child: Builder(
          builder: (context) {
            sheetRoute = ModalRoute.of<void>(context);
            return NovelReaderSettingsSheet(
              settings: _settings,
              fontFamily: _contentFontFamily,
              systemBrightness: MediaQuery.platformBrightnessOf(context),
              dragPreview: dragPreview,
              showEpubLayout:
                  _source is EpubNovelReaderSource &&
                  NovelReaderOriginalEpub.supported,
              onOpenTtsSettings: _showTtsSettings,
              onChanged: _changeSettings,
            );
          },
        ),
      );
    } finally {
      dragPreview.removeListener(syncDragPreview);
      if (mounted && _settingsDragPreview) {
        _refresh(() => _settingsDragPreview = false);
      }
      // pop 先结束返回值 Future；退出动画期间滑块仍可能收到手势回调。
      if (sheetRoute case final route?) await route.completed;
      dragPreview.dispose();
    }
  }
}
