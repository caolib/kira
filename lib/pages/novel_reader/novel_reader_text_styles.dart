import 'package:flutter/material.dart';

import '../../models/novel_reader_settings.dart';
import '../../theme/novel_reader_theme.dart';
import 'novel_reader_dialogue.dart';

/// 两种视图的正文基础样式。翻页还需在测量前合并 DefaultTextStyle。
TextStyle novelReaderBodyStyle(
  BuildContext context,
  NovelReaderSettings settings,
  Color foreground,
) => Theme.of(context).textTheme.bodyLarge!.copyWith(
  color: foreground,
  fontSize: settings.fontSize,
  height: settings.lineHeight,
);

/// 各视图独立记录上次排版输入；只改配色时更新对白，但不触发位置恢复。
class NovelReaderTextStyles {
  TextStyle? _body;
  TextStyle? _title;
  NovelDialoguePresentation? _dialogue;

  NovelDialoguePresentation? get dialogue => _dialogue;

  bool update(
    BuildContext context, {
    required NovelReaderSettings settings,
    required NovelReaderPalette palette,
    required TextStyle body,
    required TextStyle title,
  }) {
    final dialogue = resolveNovelDialoguePresentation(
      settings,
      dark: MediaQuery.platformBrightnessOf(context) == Brightness.dark,
      foreground: palette.foreground,
      background: palette.background,
    );
    final dialogueChanged = _dialogue?.layoutKey != dialogue?.layoutKey;
    final textChanged =
        _body?.compareTo(body) == RenderComparison.layout ||
        _title?.compareTo(title) == RenderComparison.layout;
    _dialogue = dialogue;
    _body = body;
    _title = title;
    return dialogueChanged || textChanged;
  }
}
