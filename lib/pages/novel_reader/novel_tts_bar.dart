import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/novel_reader_settings.dart';
import '../../theme/app_icon_sizes.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/reader_chrome.dart';
import '../../utils/novel_tts/novel_tts_controller.dart';
import 'novel_reader_document.dart';

/// 阅读器底部的紧凑听书控制条。
class NovelTtsBar extends StatelessWidget {
  static const double _barControlHeight = 40;

  /// 听书状态栏自身高度（不含底部系统安全区），供翻页模式计算正文避让。
  static double reservedHeightFor(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    var style =
        Theme.of(context).textTheme.bodySmall ??
        DefaultTextStyle.of(context).style;
    if (MediaQuery.boldTextOf(context)) {
      style = style.copyWith(fontWeight: FontWeight.bold);
    }
    if (MediaQuery.maybeLineHeightScaleFactorOverrideOf(context)
        case final height?) {
      style = style.copyWith(height: height);
    }
    final painter = TextPainter(
      text: TextSpan(text: '1.00x', style: style),
      textDirection: Directionality.of(context),
      textScaler: textScaler,
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
      textHeightBehavior: DefaultTextHeightBehavior.maybeOf(context),
    )..layout();
    final textHeight = painter.height;
    painter.dispose();
    return math.max(_barControlHeight, textHeight) + AppSpacing.xs * 2;
  }

  const NovelTtsBar({
    super.key,
    required this.controller,
    required this.following,
    required this.hidden,
    required this.onReturnToReading,
    required this.onToggleHidden,
    required this.onOpenSettings,
    required this.onClose,
    this.useBottomSafeArea = true,
  });

  final NovelTtsController controller;
  final bool following;
  final bool hidden;
  final VoidCallback onReturnToReading;
  final VoidCallback onToggleHidden;
  final VoidCallback onOpenSettings;
  final VoidCallback onClose;
  final bool useBottomSafeArea;

  String _sleepLabel(AppLocalizations l10n, NovelTtsSleepTimerMode mode) =>
      switch (mode) {
        NovelTtsSleepTimerMode.off => l10n.novelTtsSleepOff,
        NovelTtsSleepTimerMode.minutes15 => l10n.novelTtsSleepMinutes(15),
        NovelTtsSleepTimerMode.minutes30 => l10n.novelTtsSleepMinutes(30),
        NovelTtsSleepTimerMode.minutes60 => l10n.novelTtsSleepMinutes(60),
        NovelTtsSleepTimerMode.endOfChapter => l10n.novelTtsSleepEndOfChapter,
      };

  String _formatRemaining(Duration duration) {
    final totalSeconds = duration.inSeconds;
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  String _statusLabel(AppLocalizations l10n) {
    if (controller.status == NovelTtsStatus.error) {
      return controller.errorMessage ?? l10n.novelTtsRetry;
    }
    if (controller.isLoading) {
      return l10n.novelTtsLoading;
    }
    final rate = '${controller.settings.rate.toStringAsFixed(2)}x';
    final sleep = switch (controller.sleepMode) {
      NovelTtsSleepTimerMode.off => '',
      NovelTtsSleepTimerMode.endOfChapter =>
        ' · ${l10n.novelTtsSleepEndOfChapter}',
      _ =>
        controller.remainingSleepDuration == null
            ? ''
            : ' · ${_formatRemaining(controller.remainingSleepDuration!)}',
    };
    if (controller.isPaused) {
      return '${l10n.novelTtsPaused} · $rate$sleep';
    }
    return '$rate$sleep';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final accentColor = ReaderChrome.accentOnSurface(cs);
    final isError = controller.status == NovelTtsStatus.error;
    final sleepActive = controller.sleepMode != NovelTtsSleepTimerMode.off;
    final compactButtonStyle = IconButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: const Size(36, 40),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    final toggleButtonStyle = IconButton.styleFrom(
      padding: EdgeInsets.zero,
      minimumSize: const Size(40, 40),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!following)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: FilledButton.tonalIcon(
              key: const ValueKey('novel-tts-return-to-reading'),
              onPressed: onReturnToReading,
              icon: const Icon(Icons.my_location, size: AppIconSize.sm),
              label: Text(l10n.novelTtsReturnToReading),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                shape: const StadiumBorder(),
              ),
            ),
          ),
        Material(
          color: ReaderChrome.surface,
          child: SafeArea(
            top: false,
            bottom: useBottomSafeArea,
            child: IconTheme(
              data: const IconThemeData(color: ReaderChrome.onSurface),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                      vertical: AppSpacing.xs,
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        // 右侧 6 个操作按钮均匀分布，为左侧状态文字保留合适上限，
                        // 避免文字过短时右侧按钮挤在一起、过长时挤爆窄屏。
                        final statusMaxWidth = math.max(
                          44.0,
                          math.min(160.0, constraints.maxWidth - 264.0),
                        );
                        return Row(
                          children: [
                            IconButton(
                              key: const ValueKey('novel-tts-close'),
                              tooltip: l10n.novelTtsClose,
                              style: compactButtonStyle,
                              onPressed: onClose,
                              icon: controller.isLoading
                                  ? SizedBox(
                                      width: AppIconSize.md,
                                      height: AppIconSize.md,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: accentColor,
                                      ),
                                    )
                                  : Icon(
                                      Icons.headphones_outlined,
                                      size: AppIconSize.lg,
                                      color: isError ? cs.error : accentColor,
                                    ),
                            ),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: statusMaxWidth,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  right: AppSpacing.xs,
                                ),
                                child: Text(
                                  _statusLabel(l10n),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tt.bodySmall?.copyWith(
                                    color: isError
                                        ? cs.error
                                        : ReaderChrome.onSurfaceMuted,
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceEvenly,
                                children: [
                                  IconButton(
                                    key: const ValueKey('novel-tts-prev'),
                                    tooltip: l10n.novelTtsPrevious,
                                    style: compactButtonStyle,
                                    onPressed: controller.previousSentence,
                                    icon: const Icon(
                                      Icons.skip_previous,
                                      size: AppIconSize.lg + 2,
                                    ),
                                  ),
                                  IconButton(
                                    key: const ValueKey('novel-tts-toggle'),
                                    tooltip: controller.isPlaying
                                        ? l10n.novelTtsPause
                                        : l10n.novelTtsPlay,
                                    style: toggleButtonStyle,
                                    onPressed: controller.togglePlayPause,
                                    icon: Icon(
                                      controller.isPlaying
                                          ? Icons.pause_circle_filled
                                          : Icons.play_circle_filled,
                                      size: AppIconSize.xl + 4,
                                      color: accentColor,
                                    ),
                                  ),
                                  IconButton(
                                    key: const ValueKey('novel-tts-next'),
                                    tooltip: l10n.novelTtsNext,
                                    style: compactButtonStyle,
                                    onPressed: controller.nextSentence,
                                    icon: const Icon(
                                      Icons.skip_next,
                                      size: AppIconSize.lg + 2,
                                    ),
                                  ),
                                  PopupMenuButton<NovelTtsSleepTimerMode>(
                                    key: const ValueKey('novel-tts-sleep-menu'),
                                    tooltip: l10n.novelTtsSleepTimer,
                                    initialValue: controller.sleepMode,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 120,
                                    ),
                                    color: cs.surfaceContainerHigh,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    onSelected: controller.setSleepTimer,
                                    itemBuilder: (context) => [
                                      for (final mode
                                          in NovelTtsSleepTimerMode.values)
                                        PopupMenuItem<NovelTtsSleepTimerMode>(
                                          value: mode,
                                          child: Text(
                                            _sleepLabel(l10n, mode),
                                            style: tt.bodyMedium?.copyWith(
                                              color:
                                                  controller.sleepMode == mode
                                                  ? cs.primary
                                                  : cs.onSurface,
                                              fontWeight:
                                                  controller.sleepMode == mode
                                                  ? FontWeight.w600
                                                  : null,
                                            ),
                                          ),
                                        ),
                                    ],
                                    child: SizedBox(
                                      width: 36,
                                      height: 40,
                                      child: Center(
                                        child: Icon(
                                          sleepActive
                                              ? Icons.timer
                                              : Icons.timer_outlined,
                                          size: AppIconSize.lg,
                                          color: sleepActive
                                              ? accentColor
                                              : ReaderChrome.onSurface,
                                        ),
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    key: const ValueKey(
                                      'novel-tts-toggle-hidden',
                                    ),
                                    tooltip: hidden
                                        ? l10n.novelTtsShowBar
                                        : l10n.novelTtsHideBar,
                                    style: compactButtonStyle,
                                    onPressed: onToggleHidden,
                                    icon: Icon(
                                      hidden
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                      size: AppIconSize.lg,
                                      color: hidden
                                          ? accentColor
                                          : ReaderChrome.onSurface,
                                    ),
                                  ),
                                  IconButton(
                                    key: const ValueKey('novel-tts-settings'),
                                    tooltip: l10n.novelTtsSettings,
                                    style: compactButtonStyle,
                                    onPressed: onOpenSettings,
                                    icon: const Icon(
                                      Icons.tune,
                                      size: AppIconSize.lg,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  if (!useBottomSafeArea)
                    Divider(
                      height: 1,
                      thickness: 0.5,
                      color: ReaderChrome.onSurfaceFaint.withValues(
                        alpha: 0.35,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

typedef NovelTtsReadyParagraphs = ValueListenable<Set<NovelTtsParagraphKey>>;

/// 在首行左侧的阅读边距里画一个小点，预取状态变化只触发重绘。
class NovelTtsReadyPainter extends CustomPainter {
  NovelTtsReadyPainter({
    required this.ready,
    required NovelReaderParagraph paragraph,
    required this.color,
    required NovelReaderSettings settings,
    required TextScaler textScaler,
  }) : paragraphKey = paragraph.ttsKey,
       lineHeight = textScaler.scale(settings.fontSize) * settings.lineHeight,
       super(repaint: ready);

  final NovelTtsReadyParagraphs ready;
  final NovelTtsParagraphKey paragraphKey;
  final Color color;
  final double lineHeight;

  @override
  void paint(Canvas canvas, Size size) {
    if (!ready.value.contains(paragraphKey)) return;
    canvas.drawCircle(
      Offset(-AppSpacing.sm, math.min(lineHeight, size.height) / 2),
      2,
      Paint()..color = color.withValues(alpha: 0.4),
    );
  }

  @override
  bool shouldRepaint(NovelTtsReadyPainter oldDelegate) =>
      oldDelegate.ready != ready ||
      oldDelegate.paragraphKey != paragraphKey ||
      oldDelegate.color != color ||
      oldDelegate.lineHeight != lineHeight;
}

/// 正文朗读段落高亮画笔：与书签闪光高亮一致，向外扩绘在留白内，不参与布局、零位移。
class NovelTtsHighlightPainter extends CustomPainter {
  const NovelTtsHighlightPainter({required this.color, required this.fontSize});

  final Color color;
  final double fontSize;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      -fontSize * 0.5,
      -fontSize * 0.35,
      size.width + fontSize,
      size.height + fontSize * 0.7,
    );
    final rrect = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(AppRadius.sm),
    );
    canvas.drawRRect(rrect, Paint()..color = color.withValues(alpha: 0.14));
  }

  @override
  bool shouldRepaint(NovelTtsHighlightPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.fontSize != fontSize;
}
