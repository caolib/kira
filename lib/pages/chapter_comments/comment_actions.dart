part of '../chapter_comments_sheet.dart';

extension _ChapterCommentActions on _ChapterCommentsSheetState {
  /// 点击合并评论：弹窗展示所有发表该评论的用户，按时间从新到旧排列。
  Future<void> _showMergedCommentUsersDialog(
    ChapterCommentDisplayEntry entry,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    await showAppSheet<void>(
      context,
      title: l10n.chapterCommentsComment,
      child: buildMergedCommentMembers(
        entry.comments,
        l10n: l10n,
        timeOf: (comment) => comment.createAt,
        timeStyle: buildCommentTimeStyle,
        buildCard: _buildMergedUserCard,
      ),
    );
  }

  /// 合并评论用户卡片：按内容宽度自适应，多个卡片同行排列放不下才换行。
  Widget _buildMergedUserCard(
    BuildContext context,
    ChapterComment comment,
    AppLocalizations l10n,
    double maxWidth,
  ) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final timeStyle = buildCommentTimeStyle(
      tt,
      cs,
    )?.copyWith(color: cs.onSurfaceVariant);
    const avatarGap = 6.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPressStart: (details) => _showCommentActions(
        content: comment.comment,
        comment: comment,
        canBlock: true,
        position: details.globalPosition,
      ),
      onSecondaryTapDown: (details) => _showCommentActions(
        content: comment.comment,
        comment: comment,
        canBlock: true,
        position: details.globalPosition,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth * 0.8),
        child: IntrinsicWidth(
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
            decoration: commentCardDecoration(
              context,
              highlightAsHot: false,
              withShadow: false,
              backgroundColor: _commentCardInsetColor(cs),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_showUserAvatar) ...[
                  _CommentAvatar(imageUrl: comment.userAvatar, size: 20),
                  const SizedBox(width: avatarGap),
                ],
                buildMergedMemberLabel(
                  context,
                  l10n,
                  userName: comment.userName,
                  createAt: comment.createAt,
                  timeStyle: timeStyle,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showCommentActionMenu(
    ChapterCommentDisplayEntry entry,
    Offset position,
  ) => _showCommentActions(
    content: entry.content,
    comment: entry.primaryComment,
    // 合并评论对应多个用户，屏蔽需在用户卡片上单独操作。
    canBlock: !entry.isMerged,
    position: position,
  );

  /// 评论操作菜单（长按 / 右键弹出），单个用户才提供屏蔽入口。
  Future<void> _showCommentActions({
    required String content,
    required ChapterComment comment,
    required bool canBlock,
    required Offset position,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    content = content.trim();
    if (content.isEmpty) return;

    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        position.dx,
        position.dy,
      ),
      items: [
        PopupMenuItem<String>(
          value: 'copy',
          height: 40,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(AppGlyph.copyText, size: 18),
              const SizedBox(width: AppSpacing.sm),
              Text(l10n.copyButton),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'plus_one',
          height: 40,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(AppGlyph.addCommentOutlined, size: 18),
              SizedBox(width: AppSpacing.sm),
              Text('+1'),
            ],
          ),
        ),
        if (canBlock)
          PopupMenuItem<String>(
            value: 'block',
            height: 40,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(AppGlyph.blockOutlined, size: 18),
                const SizedBox(width: AppSpacing.sm),
                Text(l10n.chapterCommentsBlockUser),
              ],
            ),
          ),
      ],
    );

    if (!mounted || action == null) return;
    if (action == 'copy') {
      await Clipboard.setData(ClipboardData(text: content));
      if (!mounted) return;
      showToast(context, l10n.chapterCommentsCopied);
    } else if (action == 'plus_one') {
      await _plusOneComment(content);
    } else if (action == 'block') {
      await _blockCommentUser(comment);
    }
  }

  Future<void> _blockCommentUser(ChapterComment comment) async {
    final l10n = AppLocalizations.of(context)!;
    final name = comment.userName.trim();
    if (!_user.commentBlockNoRemind) {
      final choice = await showCommentBlockDialog(
        context,
        content: name.isEmpty
            ? l10n.chapterCommentsBlockUnnamedConfirm
            : l10n.chapterCommentsBlockNamedConfirm(name),
      );
      if (choice == null || !mounted) return;
      if (choice.noRemind) await _user.setCommentBlockNoRemind(true);
    }
    await _user.blockCommentUser(comment.userId, name);
    if (!mounted) return;
    _setState(_rebuildGroupedEntries);
    showToast(context, l10n.chapterCommentsUserBlocked);
  }

  Future<void> _plusOneComment(String content) async {
    final l10n = AppLocalizations.of(context)!;
    if (!checkCommentLogin(context, l10n, _user.isLoggedIn)) return;
    if (!checkPlusOneLength(context, l10n, content)) return;

    try {
      await _api.manga.postChapterComment(widget.chapterUuid, content);
      if (!mounted) return;
      showToast(context, l10n.chapterCommentsPlusOneSent);
      await _refreshFirstPage();
    } catch (e) {
      if (!mounted) return;
      await _showPostCommentErrorDialog(e);
    }
  }
}
