part of '../update_timeline_sheet.dart';

class _MinPagesDialog extends StatefulWidget {
  const _MinPagesDialog();

  @override
  State<_MinPagesDialog> createState() => _MinPagesDialogState();
}

class _MinPagesDialogState extends State<_MinPagesDialog> {
  final _settings = ReaderSettings();
  late int? _value = _settings.timelineMinPages;
  bool _saving = false;
  Object? _error;

  Future<void> _save() async {
    final pages = _value;
    if (_saving || pages == null || pages < 1) return;
    setState(() => _saving = true);
    try {
      await _settings.setTimelineMinPages(pages);
      if (mounted) Navigator.pop(context);
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'timeline.min_pages',
        ),
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final valid = (_value ?? 0) > 0;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.timelineMinPages),
      content: TextFormField(
        initialValue: _settings.timelineMinPages.toString(),
        autofocus: true,
        selectAllOnFocus: true,
        readOnly: _saving,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          helperText: l10n.timelineMinPagesHint,
          helperMaxLines: 4,
          errorMaxLines: 4,
          errorText: !valid
              ? l10n.backupRetentionInvalid
              : _error == null
              ? null
              : l10n.readerTapSaveFailed(_error.toString()),
        ),
        onChanged: (text) => setState(() {
          _value = int.tryParse(text.trim(), radix: 10);
          _error = null;
        }),
        onFieldSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(l10n.cancelButton),
        ),
        FilledButton(
          onPressed: valid && !_saving ? _save : null,
          child: Text(l10n.confirmButton),
        ),
      ],
    );
  }
}
