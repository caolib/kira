part of '../main.dart';

extension _ExternalOpens on _KiraAppState {
  void _listenForEpubs() {
    if (!mounted || kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    final invalidate = ref.read(epubLibraryInvalidatorProvider);
    final incoming = EpubIncomingDocuments(
      library: ref.read(epubLibraryProvider),
      onImported: (book) => invalidate([book.id]),
      onOpened: (book) {
        unawaited(
          _router.pushNamed<void>(
            AppRoutes.novelReader,
            pathParameters: {
              'pathWord': book.id,
              'volumeId': EpubLibrary.volumeId,
            },
            extra: NovelReaderExtra(
              name: book.title,
              resume: true,
              noDetailBelow: true,
            ),
          ),
        );
      },
      onError: (error, stack) {
        unawaited(
          AppLogger.instance.recordWarning(
            error,
            stackTrace: stack,
            source: 'epub_system_open',
          ),
        );
        final messenger = _messengerKey.currentState;
        if (messenger == null) return;
        final l10n = AppLocalizations.of(messenger.context)!;
        messenger.showSnackBar(
          SnackBar(content: Text(epubErrorMessage(error, l10n: l10n))),
        );
      },
    );
    _incomingEpubs = incoming;
    unawaited(incoming.start());
  }

  /// 剪贴板里有漫画分享链接时弹 SnackBar，点击「打开」跳转对应详情页。
  Future<void> _checkSharedLinkClipboard() async {
    if (!mounted || !_user.general.autoCheckClipboardSharedLinks) return;
    try {
      if (!await Clipboard.hasStrings()) return;
      if (!mounted || !_user.general.autoCheckClipboardSharedLinks) return;
      final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      if (text == null || text.isEmpty) return;
      final pathWord = KiraLinks.extractComicPathWord(text);
      if (pathWord == null || pathWord == _lastHandledSharedPathWord) return;
      final handled = await SharedLinkRecord.read();
      // 分享者（分享时已标记）或之前已提示过——同步内存镜像，本次不再弹。
      _lastHandledSharedPathWord = pathWord;
      if (handled == pathWord) return;
      await SharedLinkRecord.markHandled(pathWord);
      _showSharedLink(text, pathWord);
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'shared_link_clipboard',
        ),
      );
    }
  }

  void _showSharedLink(String text, String pathWord) {
    final messengerContext = _messengerKey.currentContext;
    if (messengerContext == null || !messengerContext.mounted) return;
    final l10n = AppLocalizations.of(messengerContext)!;
    final name = KiraLinks.extractComicName(text) ?? pathWord;
    _messengerKey.currentState
      ?..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          // 内置关闭按钮固定使用 Material 图标；保留操作、关闭顺序和常驻行为。
          persist: true,
          padding: const EdgeInsetsDirectional.only(
            start: AppSpacing.lg,
            end: AppSpacing.xs,
          ),
          content: Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                  child: Text(l10n.sharedLinkDetected(name)),
                ),
              ),
              SnackBarAction(
                label: l10n.sharedLinkOpen,
                onPressed: () => _router.push('/comic/$pathWord'),
              ),
              Builder(
                builder: (context) => IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: const Icon(AppGlyph.close),
                  color: DefaultTextStyle.of(context).style.color,
                  onPressed: () => ScaffoldMessenger.of(
                    context,
                  ).hideCurrentSnackBar(reason: SnackBarClosedReason.dismiss),
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 8),
        ),
      );
  }
}
