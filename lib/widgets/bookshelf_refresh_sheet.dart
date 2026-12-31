import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/user_manager.dart';
import '../theme/app_glyph.dart';
import '../theme/app_spacing.dart';
import 'app_sheet.dart';

/// 底部抽屉：设置书架仅手动刷新、单次刷新页数与缓存有效期。
Future<void> showBookshelfRefreshSheet(BuildContext context, UserManager user) {
  return showAppSheet<void>(
    context,
    title: AppLocalizations.of(context)!.bookshelfRefreshSettings,
    closeIcon: AppGlyph.close,
    avoidKeyboard: true,
    child: BookshelfRefreshSheet(user: user),
  );
}

class BookshelfRefreshSheet extends StatefulWidget {
  const BookshelfRefreshSheet({super.key, required this.user});

  final UserManager user;

  @override
  State<BookshelfRefreshSheet> createState() => _BookshelfRefreshSheetState();
}

class _BookshelfRefreshSheetState extends State<BookshelfRefreshSheet> {
  late bool _manual = widget.user.bookshelfManualRefresh;
  late int _pages = widget.user.bookshelfRefreshPages;
  late int _ttlMinutes = widget.user.bookshelfCacheTtlMinutes;
  late bool _hours = _ttlMinutes >= 60 && _ttlMinutes % 60 == 0;
  late final TextEditingController _ttlController = TextEditingController(
    text: _ttlText(_ttlMinutes, _hours),
  );
  late final FocusNode _ttlFocus = FocusNode()..addListener(_onTtlFocusChanged);

  @override
  void dispose() {
    _ttlFocus
      ..removeListener(_onTtlFocusChanged)
      ..dispose();
    _ttlController.dispose();
    super.dispose();
  }

  static String _ttlText(int minutes, bool hours) {
    if (!hours) return '$minutes';
    final value = minutes / 60;
    if (value == value.roundToDouble()) return '${value.round()}';
    return value
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  void _onTtlChanged(String raw) {
    final value = double.tryParse(raw.trim());
    if (value == null || !value.isFinite || value <= 0) return;
    final minutes = (value * (_hours ? 60 : 1)).round();
    if (minutes < UserManager.minBookshelfCacheTtlMinutes ||
        minutes == _ttlMinutes) {
      return;
    }
    setState(() => _ttlMinutes = minutes);
    unawaited(widget.user.setBookshelfCacheTtlMinutes(minutes));
  }

  void _onTtlFocusChanged() {
    if (_ttlFocus.hasFocus) return;
    final normalized = _ttlText(_ttlMinutes, _hours);
    if (_ttlController.text != normalized) _ttlController.text = normalized;
  }

  void _setHours(bool hours) {
    if (_hours == hours) return;
    setState(() => _hours = hours);
    _ttlController.text = _ttlText(_ttlMinutes, hours);
  }

  void _setManual(bool value) {
    setState(() => _manual = value);
    unawaited(widget.user.setBookshelfManualRefresh(value));
  }

  void _setPages(int pages) {
    setState(() => _pages = pages);
    unawaited(widget.user.setBookshelfRefreshPages(pages));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tt = Theme.of(context).textTheme;
    final segmentedStyle = SegmentedButton.styleFrom(
      visualDensity: VisualDensity.compact,
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.manualRefreshOnly),
            value: _manual,
            onChanged: _setManual,
          ),
          Padding(
            padding: const EdgeInsets.only(
              top: AppSpacing.sm,
              bottom: AppSpacing.sm,
            ),
            child: Text(l10n.refreshPages, style: tt.labelLarge),
          ),
          SegmentedButton<int>(
            showSelectedIcon: false,
            style: segmentedStyle,
            segments: [
              for (
                var pages = UserManager.minBookshelfRefreshPages;
                pages <= UserManager.maxBookshelfRefreshPages;
                pages++
              )
                ButtonSegment(
                  value: pages,
                  label: Text(l10n.pageCountLabel(pages)),
                ),
            ],
            selected: {_pages},
            onSelectionChanged: (values) => _setPages(values.first),
          ),
          Padding(
            padding: const EdgeInsets.only(
              top: AppSpacing.lg,
              bottom: AppSpacing.sm,
            ),
            child: Text(l10n.cacheTtl, style: tt.labelLarge),
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ttlController,
                  focusNode: _ttlFocus,
                  enabled: !_manual,
                  keyboardType: TextInputType.numberWithOptions(
                    decimal: _hours,
                  ),
                  onChanged: _onTtlChanged,
                  onSubmitted: (_) => _ttlFocus.unfocus(),
                  decoration: const InputDecoration(
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                style: segmentedStyle,
                segments: [
                  ButtonSegment(
                    value: false,
                    enabled: !_manual,
                    label: Text(l10n.minutesUnit),
                  ),
                  ButtonSegment(
                    value: true,
                    enabled: !_manual,
                    label: Text(l10n.hoursUnit),
                  ),
                ],
                selected: {_hours},
                onSelectionChanged: _manual
                    ? null
                    : (values) => _setHours(values.first),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
