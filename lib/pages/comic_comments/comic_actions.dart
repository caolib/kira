part of '../comic_comments_sheet.dart';

extension _ComicActions on _ComicCommentsSheetState {
  Future<void> _showCommentActionMenu(
    ComicComment comment, {
    ComicCommentDisplayEntry? entry,
  }) => showCommentActionMenu(
    context,
    content: entry?.content ?? comment.comment,
    userName: comment.userName,
    onPlusOne: _plusOneComment,
    onBlock: entry?.isMerged == true ? null : () => _blockCommentUser(comment),
  );

  Future<void> _blockCommentUser(ComicComment comment) async {
    final l10n = AppLocalizations.of(context)!;
    final name = comment.userName.trim();
    if (!_user.commentBlockNoRemind) {
      final choice = await showCommentBlockDialog(
        context,
        content: name.isEmpty
            ? l10n.chapterCommentsBlockUnnamedConfirm
            : l10n.comicCommentBlockNamedConfirm(name),
      );
      if (choice == null || !mounted) return;
      if (choice.noRemind) await _user.setCommentBlockNoRemind(true);
    }
    await _user.blockCommentUser(comment.userId, name);
    if (!mounted) return;
    _applyBlockedFilter();
    showToast(context, l10n.chapterCommentsUserBlocked);
  }

  ValueChanged<T> _displaySetting<T>(ValueChanged<T> save) => (value) {
    if (!mounted) return;
    _setState(() {});
    save(value);
  };

  Future<void> _showCommentSettings() async {
    await CommentSettingsPanel(
      isChapterComments: false,
      useCompactLayout: _user.commentCompactLayout,
      showUserAvatar: _user.commentShowAvatar,
      showUserName: _user.commentShowUserName,
      showCommentTime: _user.commentShowTime,
      commentFontScale: _user.commentFontScale,
      commentPreload: _user.commentPreload,
      commentInitialPages: _user.commentInitialPages,
      onLayoutChanged: (_) {},
      onShowAvatarChanged: _displaySetting(_user.setCommentShowAvatar),
      onShowUserNameChanged: _displaySetting(_user.setCommentShowUserName),
      onShowCommentTimeChanged: _displaySetting(_user.setCommentShowTime),
      onFontScaleChanged: _displaySetting(_user.setCommentFontScale),
      onPreloadChanged: _user.setCommentPreload,
      onInitialPagesChanged: _user.setCommentInitialPages,
    ).show(context, excludeSemantics: true);
    if (!mounted) return;
    // 编辑屏蔽词/屏蔽用户后，重新过滤已加载的评论。
    _applyBlockedFilter();
  }

  Future<void> _plusOneComment(String content) async {
    final l10n = AppLocalizations.of(context)!;
    if (!_user.isLoggedIn) {
      showToast(
        context,
        l10n.chapterCommentsLoginRequiredToPost,
        isError: true,
      );
      return;
    }

    final length = CommentText.lengthOf(content);
    if (length < CommentText.minLength || length > CommentText.maxLength) {
      showToast(
        context,
        l10n.chapterCommentsPlusOneLengthInvalid,
        isError: true,
      );
      return;
    }

    try {
      await _api.manga.postComicComment(widget.comicId, content);
      if (!mounted) return;
      showToast(context, l10n.chapterCommentsPlusOneSent);
      unawaited(_loadComments());
    } catch (e) {
      if (!mounted) return;
      showToast(context, NetworkError.message(e, l10n: l10n), isError: true);
    }
  }

  Future<void> _showPostCommentDialog({ComicComment? replyTo}) async {
    final l10n = AppLocalizations.of(context)!;
    if (!_user.isLoggedIn) {
      showToast(
        context,
        l10n.chapterCommentsLoginRequiredToPost,
        isError: true,
      );
      return;
    }

    var submitting = false;
    String? errorText;

    final isReply = replyTo != null;
    final replyRoot = replyTo == null ? null : _rootCommentOf(replyTo);
    final title = isReply
        ? l10n.comicCommentReplyTitle(replyTo.userName)
        : l10n.chapterCommentsPostTitle;
    final hintText = isReply
        ? l10n.comicCommentReplyHint(replyTo.userName)
        : l10n.comicCommentPostHint;

    Future<void> submit(
      BuildContext dialogContext,
      StateSetter setLocal,
      TextEditingController controller,
    ) async {
      final content = controller.text.trim();
      final length = CommentText.lengthOf(content);
      if (length < CommentText.minLength || length > CommentText.maxLength) {
        setLocal(() => errorText = l10n.chapterCommentsLengthRange);
        return;
      }

      setLocal(() {
        submitting = true;
        errorText = null;
      });

      try {
        await _api.manga.postComicComment(
          widget.comicId,
          content,
          replyId: isReply ? replyTo.id : null,
        );
        if (!mounted) return;
        if (dialogContext.mounted) {
          Navigator.of(dialogContext).pop();
        }
        showToast(
          context,
          isReply ? l10n.comicCommentReplyPosted : l10n.chapterCommentsPosted,
        );
        if (isReply && replyRoot != null) {
          final index = _comments.indexWhere((c) => c.id == replyRoot.id);
          final root = index >= 0 ? _comments[index] : replyRoot;
          final replyCount = _knownReplyCount(root) + 1;
          final updated = ComicComment(
            id: root.id,
            createAt: root.createAt,
            userId: root.userId,
            userName: root.userName,
            userAvatar: root.userAvatar,
            comment: root.comment,
            replyCount: replyCount,
            parentId: root.parentId,
            parentUserId: root.parentUserId,
            parentUserName: root.parentUserName,
          );
          final currentState = _replyStateOf(root.id);
          _setState(() {
            if (index >= 0) _comments[index] = updated;
            _replyStates[root.id] = currentState.copyWith(
              expanded: true,
              total: replyCount,
              error: null,
            );
            _rebuildGroupedEntries();
          });
          unawaited(_loadReplies(updated));
        } else {
          unawaited(_loadComments());
        }
      } catch (e) {
        if (!dialogContext.mounted) return;
        setLocal(() {
          submitting = false;
          errorText = NetworkError.message(e, l10n: l10n);
        });
      }
    }

    // 控制器交给 TextControllerScope 托管：弹窗退出动画期间子树仍会重建，
    // 提前 dispose 会命中 “used after being disposed” 断言。
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return TextControllerScope(
          builder: (dialogContext, controller) {
            return StatefulBuilder(
              builder: (dialogContext, setLocal) {
                final length = CommentText.lengthOf(controller.text);
                final canSubmit =
                    !submitting &&
                    length >= CommentText.minLength &&
                    length <= CommentText.maxLength;
                return AlertDialog(
                  title: Text(title),
                  content: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (isReply) ...[
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Theme.of(
                                context,
                              ).colorScheme.surfaceContainerLow,
                              borderRadius: AppRadius.mdR,
                            ),
                            child: Text(
                              replyTo.comment,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                        ],
                        TextField(
                          controller: controller,
                          autofocus: true,
                          enabled: !submitting,
                          minLines: 3,
                          maxLines: 6,
                          maxLength: CommentText.maxLength,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(200),
                          ],
                          textInputAction: TextInputAction.newline,
                          decoration: InputDecoration(
                            hintText: hintText,
                            helperText: l10n.chapterCommentsLengthHelper,
                            errorText: errorText,
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (_) => setLocal(() => errorText = null),
                        ),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: submitting
                          ? null
                          : () => Navigator.of(dialogContext).pop(),
                      child: Text(l10n.cancelButton),
                    ),
                    FilledButton(
                      onPressed: canSubmit
                          ? () => submit(dialogContext, setLocal, controller)
                          : null,
                      child: submitting
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              isReply
                                  ? l10n.comicCommentReplyButton
                                  : l10n.chapterCommentsPublish,
                            ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}
