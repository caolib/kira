import 'package:flutter/foundation.dart' show immutable;

import '../../models/novel_reader_settings.dart';

/// 切分后的朗读分句及其在原始段落文本中的字符区间 [startOffset, endOffset)。
@immutable
class NovelTtsChunk {
  const NovelTtsChunk({
    required this.text,
    required this.startOffset,
    required this.endOffset,
    this.prefixLength = 0,
  });

  final String text;
  final int startOffset;
  final int endOffset;

  /// 当分句开头包含非正文前缀（如章节标题）时的字符数，
  /// 用于按播放进度估算段内字符偏移时扣除前缀时长。
  final int prefixLength;
}

/// 轻小说段落清洗与超长段切句。
///
/// 保持可读语义完整，过滤纯空白、装饰分割线与不可读控制字符，
/// 并将超长段按标点切分为多个短句以降低首句合成延迟。
abstract final class NovelTtsTextSplitter {
  static const int defaultMaxChunkLength = 240;

  static final RegExp _controlChars = RegExp(
    r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F\u200B-\u200D\uFEFF]',
  );
  static final RegExp _whitespace = RegExp(r'\s+');

  /// 至少包含一个汉字、假名、谚文、拉丁字母或数字才视为可朗读文本。
  static final RegExp _speakablePattern = RegExp(
    r'[\u4E00-\u9FFF\u3400-\u4DBF\u3040-\u30FF\uAC00-\uD7AFA-Za-z0-9]',
  );

  /// 强断句标点（句末）。
  static final RegExp _strongBreak = RegExp(r'[。！？!?…]+');

  /// 弱断句标点（句中停顿）。
  static final RegExp _weakBreak = RegExp(r'[；;，,、：:\n]+');

  static String sanitize(String raw) {
    final cleaned = raw
        .replaceAll(_controlChars, '')
        .replaceAll(_whitespace, ' ')
        .trim();
    if (cleaned.isEmpty || !_speakablePattern.hasMatch(cleaned)) {
      return '';
    }
    return cleaned;
  }

  /// 判断段落是否为「单独占一行」的纯对话（而非旁白内部的引用）。
  ///
  /// 规则：去首尾空白后，必须以某个已启用的左引号开头，且与该左引号配对的
  /// 右引号恰好位于整段末尾；若中间夹杂旁白（如「她说：『……』」或
  /// 「『……』她说道。」或两段对话间夹旁白）则视为旁白。
  static bool isStandaloneDialogue(
    String raw, {
    NovelDialogueQuotes quotes = NovelDialogueQuotes.defaults,
  }) {
    if (quotes.isEmpty) return false;
    final text = raw.replaceAll(_controlChars, '').trim();
    if (text.length <= 2) return false;
    if (text.substring(1, text.length - 1).trim().isEmpty) return false;

    for (final quote in NovelDialogueQuote.values) {
      if (!quotes.contains(quote)) continue;
      final open = quote.pair.codeUnitAt(0);
      final close = quote.pair.codeUnitAt(1);
      if (text.codeUnitAt(0) != open ||
          text.codeUnitAt(text.length - 1) != close) {
        continue;
      }
      if (open == close) {
        // 直双引号 "" 左右相同：整段仅首尾为引号时才视为独立对话。
        var hasInnerQuote = false;
        for (var i = 1; i < text.length - 1; i++) {
          if (text.codeUnitAt(i) == open) {
            hasInnerQuote = true;
            break;
          }
        }
        if (!hasInnerQuote) return true;
        continue;
      }
      var depth = 0;
      var closedBeforeEnd = false;
      for (var i = 0; i < text.length; i++) {
        final unit = text.codeUnitAt(i);
        if (unit == open) {
          depth++;
        } else if (unit == close) {
          depth--;
          if (depth == 0 && i < text.length - 1) {
            closedBeforeEnd = true;
            break;
          }
          if (depth < 0) {
            closedBeforeEnd = true;
            break;
          }
        }
      }
      if (!closedBeforeEnd && depth == 0) return true;
    }
    return false;
  }

  /// 将单段清洗并按 [maxLength] 切分为若干可朗读片段。
  /// 返回空列表表示该段不可朗读（例如空行、插图、纯分割线）。
  static List<String> split(
    String raw, {
    int maxLength = defaultMaxChunkLength,
  }) => [
    for (final chunk in splitWithOffsets(raw, maxLength: maxLength)) chunk.text,
  ];

  /// 与 [split] 相同的切分规则，同时返回每个分句在 [raw] 中的起始字符偏移，
  /// 便于翻页模式在长段落跨页时精准定位当前朗读分句所在的页。
  static List<NovelTtsChunk> splitWithOffsets(
    String raw, {
    int maxLength = defaultMaxChunkLength,
  }) {
    final normalized = _sanitizeWithOffsets(raw);
    if (normalized == null) return const [];
    final text = normalized.text;
    final rawOffsets = normalized.rawOffsets;
    if (text.length <= maxLength) {
      return [
        NovelTtsChunk(
          text: text,
          startOffset: rawOffsets.first,
          endOffset: rawOffsets.last + 1,
        ),
      ];
    }

    final result = <NovelTtsChunk>[];
    var start = 0;
    while (start < text.length) {
      final remaining = text.length - start;
      if (remaining <= maxLength) {
        final piece = _sliceChunk(text, rawOffsets, start, text.length);
        if (piece != null) result.add(piece);
        break;
      }
      final windowEnd = start + maxLength;
      final splitAt = _findSplitPoint(text, start, windowEnd);
      final piece = _sliceChunk(text, rawOffsets, start, splitAt);
      if (piece != null) result.add(piece);
      start = splitAt;
      while (start < text.length && text[start] == ' ') {
        start++;
      }
    }
    return result;
  }

  static NovelTtsChunk? _sliceChunk(
    String text,
    List<int> rawOffsets,
    int start,
    int end,
  ) {
    var trimmedStart = start;
    while (trimmedStart < end && text[trimmedStart] == ' ') {
      trimmedStart++;
    }
    var trimmedEnd = end;
    while (trimmedEnd > trimmedStart && text[trimmedEnd - 1] == ' ') {
      trimmedEnd--;
    }
    if (trimmedStart >= trimmedEnd) return null;
    final piece = text.substring(trimmedStart, trimmedEnd);
    if (!_speakablePattern.hasMatch(piece)) return null;
    return NovelTtsChunk(
      text: piece,
      startOffset: rawOffsets[trimmedStart],
      endOffset: rawOffsets[trimmedEnd - 1] + 1,
    );
  }

  static ({String text, List<int> rawOffsets})? _sanitizeWithOffsets(
    String raw,
  ) {
    final buffer = StringBuffer();
    final offsets = <int>[];
    var pendingSpaceOffset = -1;
    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      if (_controlChars.hasMatch(ch)) continue;
      if (_whitespace.hasMatch(ch)) {
        if (buffer.isNotEmpty && pendingSpaceOffset < 0) {
          pendingSpaceOffset = i;
        }
        continue;
      }
      if (pendingSpaceOffset >= 0) {
        buffer.write(' ');
        offsets.add(pendingSpaceOffset);
        pendingSpaceOffset = -1;
      }
      buffer.write(ch);
      offsets.add(i);
    }
    final cleaned = buffer.toString();
    if (cleaned.isEmpty || !_speakablePattern.hasMatch(cleaned)) {
      return null;
    }
    return (text: cleaned, rawOffsets: offsets);
  }

  static int _findSplitPoint(String text, int start, int windowEnd) {
    final window = text.substring(start, windowEnd);
    final minOffset = (window.length * 0.4).floor();

    final strong = _lastMatchEnd(_strongBreak, window, minOffset);
    if (strong != null) return start + strong;

    final weak = _lastMatchEnd(_weakBreak, window, minOffset);
    if (weak != null) return start + weak;

    final space = window.lastIndexOf(' ');
    if (space >= minOffset) return start + space + 1;

    return windowEnd;
  }

  static int? _lastMatchEnd(RegExp pattern, String text, int minOffset) {
    int? best;
    for (final match in pattern.allMatches(text)) {
      if (match.end >= minOffset) {
        best = match.end;
      }
    }
    return best;
  }
}
