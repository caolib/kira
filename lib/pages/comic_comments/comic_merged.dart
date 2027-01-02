part of '../comic_comments_sheet.dart';

extension _ComicMerged on _ComicCommentsSheetState {
  /// 点击合并评论：展示成员，按时间从新到旧排列；选中后关闭列表再回复。
  Future<void> _showMergedCommentUsersDialog(
    ComicCommentDisplayEntry entry,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final selected = await showAppSheet<ComicComment>(
      context,
      title: l10n.comicCommentTitle,
      child: buildMergedCommentMembers(
        entry.comments,
        l10n: l10n,
        timeOf: (comment) => comment.createAt,
        timeStyle: (tt, cs) => tt.labelSmall?.copyWith(
          color: cs.onSurfaceVariant.withValues(alpha: 0.72),
        ),
        buildCard: _buildMergedUserCard,
      ),
    );
    if (!mounted || selected == null) return;
    await _showPostCommentDialog(replyTo: selected);
  }

  /// 合并评论用户卡片：按内容宽度自适应，多个卡片同行排列放不下才换行。
  Widget _buildMergedUserCard(
    BuildContext context,
    ComicComment comment,
    AppLocalizations l10n,
    double maxWidth,
  ) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final timeStyle = tt.labelSmall?.copyWith(color: cs.onSurfaceVariant);
    final borderRadius = AppRadius.resolve(
      context,
      BorderRadius.circular(_mergedCardCornerRadius),
    );
    const avatarGap = 6.0;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth * 0.8),
      child: IntrinsicWidth(
        child: Material(
          color: Colors.transparent,
          borderRadius: borderRadius,
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: commentCardDecoration(
              context,
              highlightAsHot: false,
              withShadow: false,
              backgroundColor: _comicCommentCardInsetColor(cs),
            ),
            child: InkWell(
              key: ValueKey('comic-merged-member-${comment.id}'),
              borderRadius: borderRadius,
              onTap: () => Navigator.of(context).pop(comment),
              onLongPress: () => _showCommentActionMenu(comment),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_user.commentShowAvatar) ...[
                        _ComicCommentAvatar(
                          imageUrl: comment.userAvatar,
                          size: 20,
                        ),
                        const SizedBox(width: avatarGap),
                      ],
                      Flexible(
                        child: buildMergedMemberLabel(
                          context,
                          l10n,
                          userName: comment.userName,
                          createAt: comment.createAt,
                          timeStyle: timeStyle,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
