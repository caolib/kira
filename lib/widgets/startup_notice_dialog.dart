import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/general_settings.dart';
import '../models/remote_notice.dart';
import '../theme/app_spacing.dart';
import '../theme/app_status_colors.dart';
import '../utils/app_logger.dart';
import '../utils/dialog_width.dart';
import 'notice_card.dart';

/// 启动自动检查：公告只自动显示一次，首次阅读需要等待 15 秒。
Future<void> showStartupNoticeIfNeeded(BuildContext context) async {
  if (!context.mounted || !GeneralSettings().showStartupNotice) return;
  await showStartupNotice(context);
}

/// 主动打开公告，不受已读状态限制。
/// 调试预览每次强制倒计时，但不写入已读记录。
Future<void> showStartupNotice(
  BuildContext context, {
  bool preview = false,
}) async {
  if (!context.mounted) return;
  final settings = GeneralSettings();
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _StartupNoticeDialog(
      settings: settings,
      requireReading: preview || !settings.startupNoticeRead,
      persistRead: !preview,
    ),
  );
}

class _StartupNoticeDialog extends StatefulWidget {
  const _StartupNoticeDialog({
    required this.settings,
    required this.requireReading,
    required this.persistRead,
  });

  final GeneralSettings settings;
  final bool requireReading;
  final bool persistRead;

  @override
  State<_StartupNoticeDialog> createState() => _StartupNoticeDialogState();
}

class _StartupNoticeDialogState extends State<_StartupNoticeDialog>
    with WidgetsBindingObserver {
  Timer? _timer;
  late int _remainingSeconds;
  bool _saving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _remainingSeconds = widget.requireReading ? 15 : 0;
    WidgetsBinding.instance.addObserver(this);
    // 首帧显示通知之后再计时，不把之前的启动/免责声明耗时算入阅读。
    WidgetsBinding.instance.addPostFrameCallback((_) => _startCountdown());
  }

  void _startCountdown() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (!mounted ||
        _remainingSeconds == 0 ||
        _timer != null ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed)) {
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _remainingSeconds--);
      if (_remainingSeconds == 0) {
        timer.cancel();
        _timer = null;
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startCountdown();
    } else {
      // 后台/失焦时间不计入强制阅读，重新回到前台继续倒计时。
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _close() async {
    if (_remainingSeconds > 0 || _saving) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      if (widget.persistRead) {
        await widget.settings.completeStartupNotice();
      }
      if (mounted) Navigator.of(context).pop();
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'startup_notice.save',
        ),
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = AppLocalizations.of(
          context,
        )!.startupNoticeSaveFailed(error.toString());
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      child: AlertDialog(
        semanticLabel: l10n.startupNoticeTitle,
        scrollable: true,
        content: SizedBox(
          width: dialogContentWidth(context, 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NoticeCard(
                type: RemoteNoticeType.caution,
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      NoticeHeading(
                        type: RemoteNoticeType.caution,
                        title: l10n.startupNoticeTitle,
                      ),
                      if (l10n.startupNoticeBody.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        NoticeBody(
                          type: RemoteNoticeType.caution,
                          data: l10n.startupNoticeBody,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (_saveError != null)
                Text(
                  _saveError!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppStatusColors.danger(theme.colorScheme),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: _remainingSeconds == 0 && !_saving ? _close : null,
            child: Text(
              _remainingSeconds > 0
                  ? l10n.startupNoticeAcknowledgeCountdown(_remainingSeconds)
                  : l10n.startupNoticeAcknowledge,
            ),
          ),
        ],
      ),
    );
  }
}
