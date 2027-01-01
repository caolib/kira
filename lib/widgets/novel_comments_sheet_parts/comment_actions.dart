part of '../novel_comments_sheet.dart';

extension _NovelCommentsActionsPart on _NovelCommentsSheetState {
  String _displayName(NovelComment comment) {
    final name = comment.userName.trim();
    return name.isEmpty
        ? AppLocalizations.of(context)!.commentSettingsAnonymousUser
        : name;
  }

  /// Surface the upstream text (code 210 keeps the whole body) instead of
  /// hiding it behind a generic label.
  String _errorMessage(Object? error, String fallback) =>
      novelErrorMessage(error, fallback: fallback);

  // ── 屏蔽过滤（与漫画评论区共用 UserManager 的屏蔽配置） ────────────────

  bool get _hasBlockFilters =>
      _user.commentBlockedUsers.isNotEmpty ||
      _user.commentBlockwords.isNotEmpty ||
      _user.commentBlockGroupSpam;

  bool _isCommentVisible(NovelComment comment) =>
      !_user.isCommentUserBlocked(comment.userId, comment.userName.trim()) &&
      !_user.isCommentBlockedByWord(comment.comment) &&
      !_user.isCommentGroupSpam(comment.comment);

  /// 主列表按屏蔽配置过滤后的可见评论；无任何屏蔽时直接复用原始列表。
  List<NovelComment> get _visibleComments => !_hasBlockFilters
      ? _comments.items
      : _comments.items.where(_isCommentVisible).toList(growable: false);

  /// 已加载评论中被屏蔽隐藏的条数，用于标题栏「显示数/总数|屏蔽数」。
  int get _blockedCount =>
      !_hasBlockFilters ? 0 : _comments.items.length - _visibleComments.length;

  /// 评论区计数文案，与漫画评论区一致：全部加载且无屏蔽时显示「N 条」；
  /// 有屏蔽时为「显示数/总数|屏蔽数」，屏蔽为 0 则不显示 |屏蔽数。
  String _buildCountLabel(AppLocalizations l10n) {
    final total = _comments.total;
    if (total <= 0) return '';
    final visibleCount = _visibleComments.length;
    final blocked = _blockedCount;
    final allLoaded = _comments.items.length >= total;
    if (allLoaded && blocked == 0) {
      return l10n.chapterCommentsTotalCount(total);
    }
    if (blocked > 0) {
      return l10n.chapterCommentsCountWithBlocked(visibleCount, total, blocked);
    }
    return '$visibleCount/$total';
  }

  // ── 评论长按操作菜单：复制 / +1 / 屏蔽用户（与漫画评论区一致） ──────────

  Future<void> _showCommentActionMenu(
    NovelComment comment, {
    NovelCommentDisplayEntry? entry,
  }) => showCommentActionMenu(
    context,
    content: entry?.content ?? comment.comment,
    userName: comment.userName,
    onPlusOne: _plusOneComment,
    onBlock: entry?.isMerged == true ? null : () => _blockCommentUser(comment),
  );

  Future<void> _plusOneComment(String content) async {
    final l10n = AppLocalizations.of(context)!;
    if (!_user.isCopyLoggedIn) {
      await _login();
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
      await ref
          .read(novelApiProvider)
          .postComment(bookUuid: widget.bookUuid, content: content);
      if (!mounted) return;
      showToast(context, l10n.chapterCommentsPlusOneSent);
      unawaited(_comments.refresh());
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'novel_comments.plus_one',
        ),
      );
      if (mounted) {
        showToast(
          context,
          _errorMessage(e, l10n.novelCommentFailed),
          isError: true,
        );
      }
    }
  }

  Future<void> _blockCommentUser(NovelComment comment) async {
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
    // UserManager 的变更通知会触发 _rebuild，按新黑名单重过滤。
    showToast(context, l10n.chapterCommentsUserBlocked);
  }

  // ── Inline replies (comic-sheet behavior) ──────────────────────────────
}
