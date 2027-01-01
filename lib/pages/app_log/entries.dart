part of '../app_log_page.dart';

/// 记录已关闭时的空态：一眼看出是「没在记」而不是「没出错」。
class _LogDisabledView extends StatelessWidget {
  const _LogDisabledView({required this.onEnable});

  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(AppGlyph.visibilityOff, size: 48, color: cs.outline),
            const SizedBox(height: AppSpacing.lg),
            Text(
              l10n.appLogDisabledTitle,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.tonal(
              onPressed: onEnable,
              child: Text(l10n.appLogRecordLogs),
            ),
          ],
        ),
      ),
    );
  }
}

/// 记录已关闭但仍有历史记录：列表顶部提示，不遮挡已有内容。
class _LogDisabledBanner extends StatelessWidget {
  const _LogDisabledBanner({required this.onEnable});

  final VoidCallback onEnable;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: AppRadius.mdR,
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(AppGlyph.visibilityOff, size: 18, color: cs.outline),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              l10n.appLogDisabledTitle,
              style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
          TextButton(onPressed: onEnable, child: Text(l10n.appLogRecordLogs)),
        ],
      ),
    );
  }
}

class _LogEntryCard extends StatefulWidget {
  const _LogEntryCard({required this.entry});

  final AppLogEntry entry;

  @override
  State<_LogEntryCard> createState() => _LogEntryCardState();
}

class _LogEntryCardState extends State<_LogEntryCard> {
  bool _copying = false;
  bool _expanded = false;

  AppLogEntry get entry => widget.entry;

  Future<void> _copyEntry() async {
    final l10n = AppLocalizations.of(context)!;
    if (_copying) return;
    setState(() => _copying = true);
    try {
      await Clipboard.setData(ClipboardData(text: entry.toPlainText()));
      if (mounted) {
        showToast(context, l10n.appLogCopied);
      }
    } catch (e) {
      if (mounted) {
        showToast(context, l10n.appLogCopyFailed('$e'), isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _copying = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final stackTrace = entry.stackTrace;

    return Card(
      color: cs.surfaceBright,
      child: ExpansionTile(
        trailing: const AppExpansionArrow(),
        leading: Icon(
          _levelGlyph(entry.level),
          color: _levelColor(context, entry.level),
        ),
        onExpansionChanged: (expanded) => setState(() => _expanded = expanded),
        title: Text(
          entry.message,
          // 展开后不再截断：长异常直接看全文，不必再去翻导出文件。
          maxLines: _expanded ? null : 2,
          overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
          style: TextStyle(
            color:
                InkTheme.maybeOf(context) == null &&
                    (entry.level == AppLogLevel.warning ||
                        entry.level == AppLogLevel.error)
                ? _levelColor(context, entry.level)
                : null,
          ),
        ),
        subtitle: Text(
          '${_formatLogTime(entry.timestamp)} · ${entry.level.displayName(l10n)} · ${entry.source}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: IconButton(
              tooltip: l10n.appLogCopyThisLogTooltip,
              onPressed: _copying ? null : _copyEntry,
              icon: _copying
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(AppGlyph.copyText, size: 20),
            ),
          ),
          if (entry.context.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(l10n.appLogContextTitle, style: tt.labelLarge),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final item in entry.context.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _LogTextBlock(text: '${item.key}: ${item.value}'),
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (stackTrace != null && stackTrace.isNotEmpty) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Text(l10n.appLogStackTitle, style: tt.labelLarge),
            ),
            const SizedBox(height: AppSpacing.sm),
            _LogTextBlock(text: stackTrace),
          ],
        ],
      ),
    );
  }
}

class _LogTextBlock extends StatelessWidget {
  const _LogTextBlock({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: AppRadius.smR,
      ),
      child: SelectableText(
        text,
        style: TextStyle(
          color: cs.onSurfaceVariant,
          fontFamily: 'monospace',
          fontSize: 12,
          height: 1.35,
        ),
      ),
    );
  }
}

String _formatLogTime(DateTime time) {
  final local = time.toLocal();
  final year = local.year.toString().padLeft(4, '0');
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  final second = local.second.toString().padLeft(2, '0');
  return '$year-$month-$day $hour:$minute:$second';
}
