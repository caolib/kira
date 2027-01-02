part of '../notice_center_page.dart';

extension _NoticeTimeline on _NoticeCenterPageState {
  List<Widget> _buildRemoteNotices() {
    if (_notices.isEmpty) {
      if (_loading) {
        return const [
          Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xxl),
            child: Center(child: AppLoadingIndicator()),
          ),
        ];
      }
      final error = _error;
      final l10n = AppLocalizations.of(context)!;
      return [
        _NoticeEmptyState(
          icon: error == null ? AppGlyph.notifications : AppGlyph.errorOutline,
          title: error ?? l10n.noticeEmptyTitle,
          actionLabel: error == null ? l10n.refreshButton : l10n.retryButton,
          onAction: () => _load(refreshRemote: true),
        ),
      ];
    }

    final now = DateTime.now();
    final active = <RemoteNotice>[];
    final expired = <RemoteNotice>[];
    for (final notice in _notices) {
      if (!notice.isActive(now)) {
        expired.add(notice);
      } else {
        active.add(notice);
      }
    }
    active.sort(RemoteNotice.compareForTimeline);
    expired.sort(RemoteNotice.compareForTimeline);

    return [
      ..._buildNoticeItems(active),
      if (expired.isNotEmpty)
        _NoticeFoldSection(
          title: AppLocalizations.of(context)!.noticeExpiredTitle,
          count: expired.length,
          expanded: _expiredExpanded,
          onToggle: _toggleExpired,
          children: _buildNoticeItems(expired),
        ),
    ];
  }

  List<Widget> _buildNoticeItems(List<RemoteNotice> notices) {
    return [
      for (var i = 0; i < notices.length; i++)
        Builder(
          builder: (context) {
            final notice = notices[i];
            final seenKey = RemoteNoticeService.seenKeyFor(notice);
            final unread = _isUnreadActive(notice, seenKey: seenKey);
            return _NoticeTimelineItem(
              notice: notice,
              unread: unread,
              expanded: unread || _expandedSeenKeys.contains(seenKey),
              first: i == 0,
              last: i == notices.length - 1,
              onTap: () => _handleNoticeTap(notice),
            );
          },
        ),
    ];
  }
}

class _NoticeFoldSection extends StatelessWidget {
  const _NoticeFoldSection({
    required this.title,
    required this.count,
    required this.expanded,
    required this.onToggle,
    required this.children,
  });

  final String title;
  final int count;
  final bool expanded;
  final VoidCallback onToggle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.only(top: 4, bottom: expanded ? 8 : 12),
      child: Column(
        children: [
          InkWell(
            borderRadius: AppRadius.resolve(context, AppRadius.smR),
            onTap: onToggle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: cs.surfaceBright,
                borderRadius: AppRadius.resolve(context, AppRadius.smR),
                border: Border.all(
                  color: cs.outlineVariant.withValues(alpha: 0.7),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    expanded ? AppGlyph.expand : AppGlyph.more,
                    color: cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      title,
                      style: tt.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '$count',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[const SizedBox(height: AppSpacing.md), ...children],
        ],
      ),
    );
  }
}

class _NoticeEmptyState extends StatelessWidget {
  const _NoticeEmptyState({
    required this.icon,
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: cs.onSurfaceVariant),
            const SizedBox(height: AppSpacing.lg),
            Text(
              title,
              textAlign: TextAlign.center,
              style: tt.titleMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(AppGlyph.refresh),
              label: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoticeTimelineItem extends StatelessWidget {
  const _NoticeTimelineItem({
    required this.notice,
    required this.unread,
    required this.expanded,
    required this.first,
    required this.last,
    required this.onTap,
  });

  final RemoteNotice notice;
  final bool unread;
  final bool expanded;
  final bool first;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = NoticeVisualStyle.of(context, notice.type);

    return TimelineItem(
      first: first,
      last: last,
      marker: _TimelineDot(notice: notice),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: NoticeCard(
          type: notice.type,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, unread ? 32 : 16, 16),
                  child: _NoticeContent(notice: notice, expanded: expanded),
                ),
                if (unread)
                  Positioned(
                    top: 12,
                    right: 12,
                    child: _UnreadDot(
                      noticeId: notice.id,
                      color: InkTheme.maybeOf(context)?.danger ?? style.accent,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TimelineDot extends StatelessWidget {
  const _TimelineDot({required this.notice});

  final RemoteNotice notice;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = NoticeVisualStyle.of(context, notice.type).accent;
    final dot = Container(
      width: notice.isPinned ? 15 : 14,
      height: notice.isPinned ? 15 : 14,
      decoration: BoxDecoration(
        color: cs.surface,
        shape: notice.isPinned ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: notice.isPinned ? BorderRadius.circular(3) : null,
        border: Border.all(color: color, width: 2),
      ),
    );

    return Semantics(
      label: notice.isPinned
          ? AppLocalizations.of(context)!.noticePinnedNodeSemantics
          : AppLocalizations.of(context)!.noticeNodeSemantics,
      child: notice.isPinned
          ? Transform.rotate(angle: 0.785398, child: dot)
          : dot,
    );
  }
}

class _UnreadDot extends StatelessWidget {
  const _UnreadDot({required this.noticeId, required this.color});

  final String noticeId;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: AppLocalizations.of(context)!.noticeUnreadSemantics,
      child: Container(
        key: ValueKey('notice-unread-dot-$noticeId'),
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          boxShadow: InkTheme.maybeOf(context) != null
              ? null
              : [
                  BoxShadow(
                    color: color.withValues(alpha: 0.28),
                    blurRadius: 4,
                  ),
                ],
        ),
      ),
    );
  }
}
