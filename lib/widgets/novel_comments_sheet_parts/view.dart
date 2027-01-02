part of '../novel_comments_sheet.dart';

extension _NovelCommentsViewPart on _NovelCommentsSheetState {
  Widget _buildList(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return RefreshIndicator(
      onRefresh: _comments.refresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onListScrollNotification,
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (_comments.loading && _comments.items.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                sliver: SliverList.separated(
                  itemCount: 6,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, _) => const CommentSkeleton(),
                ),
              )
            else if (_comments.error != null && _comments.items.isEmpty)
              SliverErrorRetryView(
                message: _errorMessage(
                  _comments.error,
                  l10n.novelCommentsFailed,
                ),
                onRetry: _comments.refresh,
              )
            else if (_comments.items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: NovelEmptyView(
                  message: l10n.novelNoComments,
                  icon: AppGlyph.chatBubbleOutline,
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                sliver: Builder(
                  builder: (context) {
                    // 屏蔽过滤在构建时套用，配置变化经 _rebuild 自动刷新。
                    final entries = groupNovelComments(
                      _visibleComments,
                      replyCountOf: (comment) =>
                          _replyCount(comment, _replyStateOf(comment.id)),
                      mergeEnabled: widget.replyId == null,
                    );
                    return SliverList.separated(
                      itemCount: entries.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final entry = entries[index];
                        return entry.isMerged
                            ? _buildMergedCommentCard(context, entry)
                            : _buildCommentCard(context, entry.primaryComment);
                      },
                    );
                  },
                ),
              ),
            if (_comments.items.isNotEmpty && _comments.hasMore)
              SliverToBoxAdapter(
                child: _comments.error != null
                    ? LoadMoreFooter(
                        loading: false,
                        onPressed: _comments.loadMore,
                        label: l10n.novelLoadMoreFailed,
                        detail: _errorMessage(_comments.error, ''),
                      )
                    : _comments.loading
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Center(child: AppLoadingIndicator()),
                      )
                    : const SizedBox(height: 32),
              ),
            SliverToBoxAdapter(child: SizedBox(height: _listBottomPadding)),
          ],
        ),
      ),
    );
  }

  /// 向下滚动隐藏，向上滚动或抵达底部时恢复。
  Widget _buildFloatingButtons(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return Positioned(
      right: AppSpacing.lg,
      bottom: AppSpacing.lg,
      child: ValueListenableBuilder<bool>(
        valueListenable: _showFloatingButtons,
        builder: (context, visible, child) {
          final duration = adaptiveDuration(
            context,
            const Duration(milliseconds: 220),
          );
          return ExcludeFocus(
            excluding: !visible,
            child: IgnorePointer(
              ignoring: !visible,
              child: ExcludeSemantics(
                excluding: !visible,
                child: AnimatedSlide(
                  offset: visible ? Offset.zero : const Offset(0, 1.2),
                  curve: Curves.easeInOutCubic,
                  duration: duration,
                  child: AnimatedOpacity(
                    key: const ValueKey(
                      'novel-comment-floating-buttons-opacity',
                    ),
                    opacity: visible ? 1 : 0,
                    duration: duration,
                    child: child!,
                  ),
                ),
              ),
            ),
          );
        },
        child: SafeArea(
          top: false,
          child: Row(
            key: _floatingButtonsKey,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              floatingToolbarButton(
                context,
                key: const ValueKey('novel-comment-post-action'),
                backgroundColor: cs.primary,
                foregroundColor: cs.onPrimary,
                onPressed: _posting || !widget.allowPosting
                    ? null
                    : () => _showPostDialog(),
                icon: const Icon(
                  AppGlyph.commentOutlined,
                  size: AppIconSize.lg,
                ),
                label: Text(l10n.chapterCommentsComment),
              ),
              const SizedBox(width: AppSpacing.sm),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  floatingToolbarButton(
                    context,
                    key: const ValueKey('novel-comment-scroll-top-action'),
                    tooltip: l10n.backToTop,
                    onPressed: _scrollToTop,
                    icon: const Icon(AppGlyph.ascending),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  floatingToolbarButton(
                    context,
                    key: const ValueKey('novel-comment-close-action'),
                    tooltip: l10n.closeButton,
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(AppGlyph.expand),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCommentCard(BuildContext context, NovelComment comment) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final showTime = _settings.showTime && comment.createAt.isNotEmpty;
    final showHeader =
        _settings.showAvatar || _settings.showUserName || showTime;
    final replyState = _replyStateOf(comment.id);
    final canExpandReplies =
        _replyCount(comment, replyState) > 0 || replyState.expanded;
    final displayName = comment.userName.trim().isEmpty
        ? l10n.commentSettingsAnonymousUser
        : comment.userName;

    return Container(
      key: ValueKey('novel-comment-${comment.id}'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: AppRadius.resolve(context, AppRadius.lgR),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.6),
          width: 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 只让主评论内容响应“回复楼主”；回复子树不再被父级
          // GestureDetector 包住，避免点击楼中楼时错误地使用楼主 id。
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _showPostDialog(replyTo: comment),
            onLongPress: () => _showCommentActionMenu(comment),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showHeader) ...[
                  Row(
                    children: [
                      if (_settings.showAvatar) ...[
                        AccountAvatar(avatar: comment.userAvatar, radius: 14),
                        const SizedBox(width: AppSpacing.sm),
                      ],
                      Expanded(
                        child: _settings.showUserName
                            ? Text(
                                displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: buildCommentUserStyle(
                                  tt,
                                  cs,
                                  compact: false,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      if (showTime) ...[
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            TimeFormat.relativeOf(comment.createAt, l10n),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: buildCommentTimeStyle(tt, cs),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                ExpandableCommentText(
                  key: ValueKey('novel-comment-text-${comment.id}'),
                  text: comment.comment,
                  style: buildCommentBodyStyle(tt, compact: false),
                  backgroundColor: cs.surfaceContainerHigh,
                ),
              ],
            ),
          ),
          if (canExpandReplies) ...[
            const SizedBox(height: 10),
            buildCommentReplyToggle(
              context,
              expanded: replyState.expanded,
              label: replyState.expanded
                  ? l10n.novelCommentCollapseReplies
                  : l10n.novelCommentExpandReplies(
                      _replyCount(comment, replyState),
                    ),
              onTap: () => _toggleReplies(comment),
            ),
          ],
          if (canExpandReplies && replyState.expanded)
            _buildReplySection(context, comment, replyState),
        ],
      ),
    );
  }

  Widget _buildReplySection(
    BuildContext context,
    NovelComment comment,
    _NovelReplyState replyState,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final replies = replyState.replies;
    final total = _replyCount(comment, replyState);
    return buildCommentReplySection(
      context,
      total: total,
      skeletonCount: replyState.loading
          ? total.clamp(1, _NovelCommentsSheetState._replyPageSize)
          : 0,
      emptyLabel: l10n.novelCommentEmptyReplies,
      errorLabel: replyState.error == null
          ? null
          : replies.isEmpty
          ? _errorMessage(replyState.error, l10n.novelCommentReplyLoadFailed)
          : l10n.novelCommentRetryLoadMoreReplies,
      loadMoreLabel: l10n.novelCommentLoadMoreReplies,
      loadingMore: replyState.loadingMore,
      onRetry: () => _loadReplies(comment),
      onLoadMore: () => _loadReplies(comment, loadMore: true),
      dividerIndent: AppSpacing.xxl,
      replies: [
        for (final reply in replies) _buildReplyItem(context, reply, comment),
      ],
    );
  }

  Widget _buildReplyItem(
    BuildContext context,
    NovelComment reply,
    NovelComment root,
  ) {
    final theme = Theme.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _showPostDialog(replyTo: reply),
      onLongPress: () => _showCommentActionMenu(reply),
      child: buildCommentReplyRow(
        context,
        avatar: _settings.showAvatar
            ? AccountAvatar(avatar: reply.userAvatar, radius: 11)
            : null,
        userName: reply.userName,
        target: commentReplyTarget(
          parentUserId: reply.parentUserId,
          parentUserName: reply.parentUserName,
          rootUserId: root.userId,
          rootUserName: root.userName,
        ),
        time: _settings.showTime && reply.createAt.isNotEmpty
            ? Text(
                TimeFormat.relativeOf(
                  reply.createAt,
                  AppLocalizations.of(context)!,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: buildCommentTimeStyle(
                  theme.textTheme,
                  theme.colorScheme,
                ),
              )
            : null,
        textKey: ValueKey('novel-comment-text-${reply.id}'),
        text: reply.comment,
      ),
    );
  }
}
