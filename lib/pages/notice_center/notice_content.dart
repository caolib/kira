part of '../notice_center_page.dart';

class _NoticeContent extends StatelessWidget {
  const _NoticeContent({required this.notice, required this.expanded});

  final RemoteNotice notice;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final linkColor =
        InkTheme.maybeOf(context)?.ink ??
        NoticeVisualStyle.of(context, notice.type).accent;
    final expired = !notice.isActive(DateTime.now());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NoticeHeading(
          type: notice.type,
          title: notice.title,
          trailing: Text(
            TimeFormat.relative(
              notice.publishedAt,
              AppLocalizations.of(context)!,
            ),
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ),
        if (expired) ...[
          const SizedBox(height: AppSpacing.sm),
          const Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [_ExpiredChip()],
          ),
        ],
        if (expanded) ...[
          const SizedBox(height: AppSpacing.md),
          _NoticePlainText(data: notice.content, linkColor: linkColor),
          if (notice.url != null) ...[
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _openUrl(notice.url!),
                style: TextButton.styleFrom(
                  foregroundColor: linkColor,
                  iconColor: linkColor,
                ),
                icon: const Icon(AppGlyph.openInNew, size: 18),
                label: Text(AppLocalizations.of(context)!.noticeOpenLink),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _ExpiredChip extends StatelessWidget {
  const _ExpiredChip();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: AppRadius.fullR,
      ),
      child: Text(
        AppLocalizations.of(context)!.noticeExpiredBadge,
        style: TextStyle(
          color: cs.onSurfaceVariant,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

Future<void> _openUrl(String rawUrl) async {
  final uri = Uri.tryParse(rawUrl);
  if (uri == null) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

class _NoticePlainText extends StatefulWidget {
  const _NoticePlainText({required this.data, required this.linkColor});

  final String data;
  final Color linkColor;

  @override
  State<_NoticePlainText> createState() => _NoticePlainTextState();
}

class _NoticePlainTextState extends State<_NoticePlainText> {
  late List<_NoticeTextSegment> _segments;

  @override
  void initState() {
    super.initState();
    _segments = _parseNoticeText(widget.data);
  }

  @override
  void didUpdateWidget(_NoticePlainText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data) {
      _disposeRecognizers();
      _segments = _parseNoticeText(widget.data);
    }
  }

  void _disposeRecognizers() {
    for (final segment in _segments) {
      segment.recognizer?.dispose();
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final baseStyle = tt.bodyMedium?.copyWith(
      color: cs.onSurface,
      height: 1.55,
    );

    return RichText(
      text: TextSpan(
        style: baseStyle,
        children: [
          for (final segment in _segments)
            TextSpan(
              text: segment.text,
              style: segment.isLink
                  ? baseStyle?.copyWith(
                      color: widget.linkColor,
                      decoration: TextDecoration.underline,
                      decorationColor: widget.linkColor,
                      fontWeight: FontWeight.w600,
                    )
                  : baseStyle,
              recognizer: segment.recognizer,
            ),
        ],
      ),
    );
  }
}

class _NoticeTextSegment {
  _NoticeTextSegment.text(this.text) : recognizer = null;

  _NoticeTextSegment.link(this.text)
    : recognizer = (TapGestureRecognizer()..onTap = (() => _openUrl(text)));

  final String text;
  final TapGestureRecognizer? recognizer;

  bool get isLink => recognizer != null;
}

final _noticeUrlPattern = RegExp(r"""https?://[^\s<>"']+""");
final _noticeTrailingPunctuation = RegExp(r'[.,!?;:，。！？；：、\)\]）】]+$');

List<_NoticeTextSegment> _parseNoticeText(String data) {
  final segments = <_NoticeTextSegment>[];
  var index = 0;

  for (final match in _noticeUrlPattern.allMatches(data)) {
    if (match.start > index) {
      segments.add(_NoticeTextSegment.text(data.substring(index, match.start)));
    }

    final rawUrl = match.group(0)!;
    final punctuationMatch = _noticeTrailingPunctuation.firstMatch(rawUrl);
    final punctuation = punctuationMatch?.group(0) ?? '';
    final url = punctuation.isEmpty
        ? rawUrl
        : rawUrl.substring(0, rawUrl.length - punctuation.length);

    if (url.isNotEmpty) {
      segments.add(_NoticeTextSegment.link(url));
    }
    if (punctuation.isNotEmpty) {
      segments.add(_NoticeTextSegment.text(punctuation));
    }
    index = match.end;
  }

  if (index < data.length) {
    segments.add(_NoticeTextSegment.text(data.substring(index)));
  }
  if (segments.isEmpty) {
    segments.add(_NoticeTextSegment.text(data));
  }
  return segments;
}
