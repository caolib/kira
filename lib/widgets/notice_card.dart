import 'package:flutter/material.dart';

import '../models/remote_notice.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_status_colors.dart';

/// 通知中心与启动通知共用的类型配色、底纹和边框。
class NoticeVisualStyle {
  const NoticeVisualStyle({
    required this.accent,
    required this.surface,
    required this.iconSurface,
    required this.titleColor,
    required this.icon,
  });

  factory NoticeVisualStyle.forType(ColorScheme cs, RemoteNoticeType type) {
    final dark = cs.brightness == Brightness.dark;
    final (accent, icon) = switch (type) {
      RemoteNoticeType.tip => (
        AppStatusColors.success(cs),
        Icons.lightbulb_outline,
      ),
      RemoteNoticeType.warning => (
        AppStatusColors.noticeWarning(cs),
        Icons.warning_amber_rounded,
      ),
      RemoteNoticeType.important => (
        AppStatusColors.noticeImportant(cs),
        Icons.priority_high_rounded,
      ),
      RemoteNoticeType.caution => (
        AppStatusColors.danger(cs),
        Icons.report_gmailerrorred_rounded,
      ),
      RemoteNoticeType.note => (cs.primary, Icons.info_outline_rounded),
    };
    return NoticeVisualStyle(
      accent: accent,
      surface: Color.alphaBlend(
        accent.withValues(alpha: dark ? 0.10 : 0.045),
        cs.surface,
      ),
      iconSurface: accent.withValues(alpha: dark ? 0.18 : 0.11),
      titleColor: cs.onSurface,
      icon: icon,
    );
  }

  final Color accent;
  Color get border => accent;
  final Color surface;
  final Color iconSurface;
  final Color titleColor;
  final IconData icon;
}

class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    required this.type,
    required this.child,
    this.margin,
  });

  final RemoteNoticeType type;
  final Widget child;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final style = NoticeVisualStyle.forType(
      Theme.of(context).colorScheme,
      type,
    );
    return Card(
      margin: margin,
      color: style.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgR,
        side: BorderSide(color: style.border, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

/// 仅识别成对的 ** / **** 粗体标记，其余内容按纯文本显示。
class NoticeBody extends StatelessWidget {
  const NoticeBody({super.key, required this.type, required this.data});

  final RemoteNoticeType type;
  final String data;

  static final _emphasisPattern = RegExp(r'(\*{4}|\*{2})(.+?)\1', dotAll: true);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = NoticeVisualStyle.forType(theme.colorScheme, type);
    final spans = <TextSpan>[];
    var offset = 0;
    for (final match in _emphasisPattern.allMatches(data)) {
      if (match.start > offset) {
        spans.add(TextSpan(text: data.substring(offset, match.start)));
      }
      spans.add(
        TextSpan(
          text: match.group(2),
          style: TextStyle(fontWeight: FontWeight.w700, color: style.accent),
        ),
      );
      offset = match.end;
    }
    if (offset < data.length || spans.isEmpty) {
      spans.add(TextSpan(text: data.substring(offset)));
    }
    return Text.rich(
      TextSpan(
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurface,
          height: 1.55,
        ),
        children: spans,
      ),
    );
  }
}

class NoticeHeading extends StatelessWidget {
  const NoticeHeading({
    super.key,
    required this.type,
    required this.title,
    this.trailing,
  });

  final RemoteNoticeType type;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = NoticeVisualStyle.forType(theme.colorScheme, type);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 28,
          height: 28,
          margin: const EdgeInsets.only(right: AppSpacing.md),
          decoration: BoxDecoration(
            color: style.iconSurface,
            borderRadius: AppRadius.smR,
          ),
          child: Icon(style.icon, size: AppIconSize.md, color: style.accent),
        ),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: style.titleColor,
            ),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.md),
          trailing!,
        ],
      ],
    );
  }
}
