import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_radius.dart';
import '../theme/app_shadows.dart';
import '../theme/app_spacing.dart';
import '../theme/app_status_colors.dart';
import '../theme/ink_theme.dart';
import '../utils/adaptive_motion.dart';
import 'ink_focus_lines.dart';
import 'update_badge.dart' show InkBurstBadge;

/// 在原有内边距中画集中线，不影响紧凑模式的测量，也不覆盖文字和人数角标。
class CommentCardPadding extends StatelessWidget {
  const CommentCardPadding({
    super.key,
    required this.hot,
    required this.child,
    this.compact = false,
  });

  final bool hot;
  final bool compact;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: compact
          ? const EdgeInsets.fromLTRB(10, 8, 10, 4)
          : const EdgeInsets.all(AppSpacing.md),
      child: child,
    );
    final ink = InkTheme.maybeOf(context);
    if (!hot || ink == null) return content;
    return CustomPaint(
      painter: InkFocusLines(
        ink.ink,
        reach: compact ? const Offset(8, 3) : const Offset(10, 9),
      ),
      child: content,
    );
  }
}

/// 章节与漫画评论共用，成员弹窗保留独立底色且不加阴影。
BoxDecoration commentCardDecoration(
  BuildContext context, {
  required bool highlightAsHot,
  bool withShadow = true,
  Color? backgroundColor,
}) {
  final colorScheme = Theme.of(context).colorScheme;
  final surface = backgroundColor ?? colorScheme.surfaceContainerHigh;
  final ink = InkTheme.maybeOf(context);
  if (ink != null) {
    return BoxDecoration(
      color: surface,
      border: Border.all(
        color: highlightAsHot ? ink.ink : ink.border,
        width: highlightAsHot ? 2 : 1,
      ),
      boxShadow: withShadow ? AppShadows.hard(ink, offset: 2) : null,
    );
  }
  final borderRadius = BorderRadius.circular(10);
  final shadows = withShadow
      ? _buildCommentCardShadows(highlightAsHot: highlightAsHot)
      : null;
  if (!highlightAsHot) {
    return BoxDecoration(
      color: surface,
      borderRadius: borderRadius,
      border: Border.all(
        color: colorScheme.outlineVariant.withValues(alpha: 0.6),
        width: 0.8,
      ),
      boxShadow: shadows,
    );
  }

  return BoxDecoration(
    color: surface,
    borderRadius: borderRadius,
    border: Border.all(
      color: AppStatusColors.hotAccent.withValues(alpha: 0.56),
    ),
    boxShadow: shadows,
  );
}

List<BoxShadow> _buildCommentCardShadows({required bool highlightAsHot}) {
  final shadows = <BoxShadow>[
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.14),
      blurRadius: 14,
      spreadRadius: -1,
      offset: const Offset(0, 4),
    ),
  ];

  if (highlightAsHot) {
    shadows.add(
      BoxShadow(
        color: AppStatusColors.hotAccent.withValues(alpha: 0.16),
        blurRadius: 16,
        spreadRadius: -2,
        offset: const Offset(0, 4),
      ),
    );
  }

  return shadows;
}

/// 漫画与小说共用合并卡片内容，正文仍由各域提供原有组件。
class MergedCommentContent extends StatelessWidget {
  const MergedCommentContent({
    super.key,
    required this.count,
    required this.names,
    required this.avatars,
    required this.body,
    this.userStyle,
    this.compact = false,
    this.contentSpacing = 8,
    this.showAvatar = true,
    this.showUserName = true,
  });

  final int count;
  final List<String> names;
  final List<Widget> avatars;
  final Widget body;
  final TextStyle? userStyle;
  final bool compact;
  final double contentSpacing;
  final bool showAvatar;
  final bool showUserName;

  @override
  Widget build(BuildContext context) {
    final avatarSize = compact ? 22.0 : 26.0;
    final overlap = compact ? 8.0 : 10.0;
    final avatarItems = avatars.take(5).toList(growable: false);
    final hasAvatars = showAvatar && avatarItems.isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (hasAvatars) ...[
              SizedBox(
                width:
                    avatarSize +
                    (avatarItems.length - 1) * (avatarSize - overlap),
                height: avatarSize,
                child: Stack(
                  children: [
                    for (var i = 0; i < avatarItems.length; i++)
                      Positioned(
                        left: i * (avatarSize - overlap),
                        child: Container(
                          width: avatarSize,
                          height: avatarSize,
                          padding: EdgeInsets.all(compact ? 1.5 : 2),
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).colorScheme.surfaceContainerHigh,
                            shape: BoxShape.circle,
                          ),
                          child: avatarItems[i],
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(width: compact ? 6 : AppSpacing.sm),
            ],
            if (showUserName)
              Expanded(
                child: _RotatingCommentUserName(names: names, style: userStyle),
              )
            else
              const Spacer(),
            if (count > 1) ...[
              const SizedBox(width: AppSpacing.sm),
              MergedCommentCountTag(count: count, compact: compact),
            ],
          ],
        ),
        SizedBox(
          height: hasAvatars
              ? contentSpacing + (compact ? 1 : 2)
              : (compact ? 4 : 6),
        ),
        body,
      ],
    );
  }
}

class _RotatingCommentUserName extends StatefulWidget {
  const _RotatingCommentUserName({required this.names, this.style});

  final List<String> names;
  final TextStyle? style;

  @override
  State<_RotatingCommentUserName> createState() =>
      _RotatingCommentUserNameState();
}

class _RotatingCommentUserNameState extends State<_RotatingCommentUserName> {
  Timer? _timer;
  int _index = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTimer();
  }

  @override
  void didUpdateWidget(_RotatingCommentUserName oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_index >= widget.names.length) _index = 0;
    _syncTimer();
  }

  void _syncTimer() {
    final rotate =
        widget.names.length > 1 &&
        !prefersReducedMotion(context) &&
        TickerMode.valuesOf(context).enabled;
    if (!rotate) {
      _timer?.cancel();
      _timer = null;
      _index = 0;
    } else {
      _timer ??= Timer.periodic(const Duration(milliseconds: 2500), (_) {
        if (!mounted) return;
        setState(() => _index = (_index + 1) % widget.names.length);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.names.isEmpty) return const SizedBox.shrink();
    final name = widget.names[_index].trim();
    return AnimatedSwitcher(
      duration: adaptiveDuration(context, const Duration(milliseconds: 250)),
      layoutBuilder: (child, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previous, ?child],
      ),
      child: Text(
        name.isEmpty
            ? AppLocalizations.of(context)!.commentSettingsAnonymousUser
            : name,
        key: ValueKey('rotating-name-$_index'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: widget.style,
      ),
    );
  }
}

/// 合并评论人数角标。热评使用爆炸形，普通合并评论保留圆形人数标识。
class MergedCommentCountTag extends StatelessWidget {
  const MergedCommentCountTag({
    super.key,
    required this.count,
    required this.compact,
  });

  final int count;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hot = count >= 10;
    final ink = InkTheme.maybeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final hotColor = AppStatusColors.hotOf(context);
    final foreground = ink != null
        ? (hot ? (dark ? ink.ink : ink.paper) : ink.onSolid)
        : (hot ? hotColor : cs.onPrimary);
    final background = ink != null
        ? (hot ? ink.paper : ink.solid)
        : (hot
              ? Color.lerp(cs.surfaceContainerLow, hotColor, 0.08)
              : cs.primary);
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          '$count',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w900,
            letterSpacing: 0,
            height: 1,
          ),
        ),
      ],
    );

    if (ink != null && hot) {
      return InkBurstBadge(
        key: const ValueKey('merged-comment-count-tag-surface'),
        outline: dark ? ink.ink : ink.paper,
        fill: dark ? ink.paper : ink.solid,
        width: hot ? (compact ? 58 : 64) : (compact ? 48 : 54),
        height: compact ? 32 : 40,
        layoutHeight: compact ? 24 : 28,
        padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 10),
        child: FittedBox(fit: BoxFit.scaleDown, child: content),
      );
    }

    return Container(
      key: const ValueKey('merged-comment-count-tag-surface'),
      constraints: BoxConstraints(
        minWidth: hot ? (compact ? 34 : 40) : (compact ? 24 : 28),
        minHeight: compact ? 24 : 28,
      ),
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : AppSpacing.sm),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadius.fullR,
        border: hot
            ? Border.all(color: hotColor.withValues(alpha: 0.58))
            : null,
      ),
      child: content,
    );
  }
}
