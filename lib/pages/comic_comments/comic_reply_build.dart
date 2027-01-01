part of '../comic_comments_sheet.dart';

extension _ComicReplyBuild on _ComicCommentsSheetState {
  Widget _buildReplySection(ComicComment comment, _ComicReplyState replyState) {
    final l10n = AppLocalizations.of(context)!;
    final replies = replyState.replies;
    final total = replyState.total > 0 ? replyState.total : comment.replyCount;
    return buildCommentReplySection(
      context,
      total: total,
      skeletonCount: replyState.loading
          ? total.clamp(1, _ComicCommentsSheetState._replyPageSize)
          : 0,
      emptyLabel: l10n.comicCommentEmptyReplies,
      errorLabel: replyState.error == null
          ? null
          : replies.isEmpty
          ? '${l10n.comicCommentReplyLoadFailed}：${replyState.error}'
          : l10n.comicCommentRetryLoadMoreReplies,
      loadMoreLabel: l10n.comicCommentLoadMoreReplies,
      loadingMore: replyState.loadingMore,
      onRetry: () => _loadReplies(comment),
      onLoadMore: () => _loadReplies(comment, loadMore: true),
      dividerIndent: AppSpacing.md,
      replies: [for (final reply in replies) _buildReplyItem(reply, comment)],
    );
  }

  Widget _buildReplyItem(ComicComment reply, ComicComment root) {
    final user = UserManager();
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: () => _showPostCommentDialog(replyTo: reply),
      onLongPress: () => _showCommentActionMenu(reply),
      child: buildCommentReplyRow(
        context,
        avatar: user.commentShowAvatar
            ? _ComicCommentAvatar(imageUrl: reply.userAvatar, size: 22)
            : null,
        userName: reply.userName,
        target: commentReplyTarget(
          parentUserId: reply.parentUserId,
          parentUserName: reply.parentUserName,
          rootUserId: root.userId,
          rootUserName: root.userName,
        ),
        time: user.commentShowTime
            ? Text(
                TimeFormat.relativeOf(
                  reply.createAt,
                  AppLocalizations.of(context)!,
                ),
                style: buildCommentTimeStyle(
                  theme.textTheme,
                  theme.colorScheme,
                ),
              )
            : null,
        textKey: ValueKey('comic-comment-text-${reply.id}'),
        text: reply.comment,
      ),
    );
  }
}
