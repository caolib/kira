part of 'novel_tts_controller.dart';

@immutable
class _TtsCursor {
  const _TtsCursor(this.itemIndex, this.chunkIndex);

  final int itemIndex;
  final int chunkIndex;

  @override
  bool operator ==(Object other) =>
      other is _TtsCursor &&
      itemIndex == other.itemIndex &&
      chunkIndex == other.chunkIndex;

  @override
  int get hashCode => Object.hash(itemIndex, chunkIndex);
}

/// 手动跳句、播完推进和预取共用同一条分句序列。只按需切分，不推进播放状态。
extension _TtsCursorNavigation on NovelTtsController {
  List<NovelTtsChunk> _chunksFor(int itemIndex) {
    final document = _document;
    if (document == null || itemIndex < 0 || itemIndex >= document.itemCount) {
      return const [];
    }
    return _chunkCache.putIfAbsent(itemIndex, () {
      final paragraph = document.paragraphAt(itemIndex);
      if (paragraph.hasImage) return const [];
      if (paragraph.hasTitle && paragraph.text.isNotEmpty) {
        final prefixLen = paragraph.entry.name.length + 1;
        final raw = '${paragraph.entry.name}。${paragraph.text}';
        return [
          for (final chunk in NovelTtsTextSplitter.splitWithOffsets(raw))
            NovelTtsChunk(
              text: chunk.text,
              startOffset: chunk.startOffset <= prefixLen
                  ? 0
                  : chunk.startOffset - prefixLen,
              endOffset: chunk.endOffset <= prefixLen
                  ? 0
                  : chunk.endOffset - prefixLen,
              prefixLength: chunk.startOffset < prefixLen
                  ? math.min(chunk.text.length, prefixLen - chunk.startOffset)
                  : 0,
            ),
        ];
      }
      if (paragraph.hasTitle) {
        return [
          for (final chunk in NovelTtsTextSplitter.splitWithOffsets(
            paragraph.entry.name,
          ))
            NovelTtsChunk(text: chunk.text, startOffset: 0, endOffset: 0),
        ];
      }
      return NovelTtsTextSplitter.splitWithOffsets(paragraph.text);
    });
  }

  _TtsCursor? _firstSpeakableFrom(int fromItem) {
    final document = _document;
    if (document == null || document.itemCount == 0) return null;
    final start = fromItem.clamp(0, document.itemCount);
    for (var i = start; i < document.itemCount; i++) {
      if (_chunksFor(i).isNotEmpty) {
        return _TtsCursor(i, 0);
      }
    }
    return null;
  }

  _TtsCursor? _cursorAfter(_TtsCursor cursor) {
    final chunks = _chunksFor(cursor.itemIndex);
    if (cursor.chunkIndex + 1 < chunks.length) {
      return _TtsCursor(cursor.itemIndex, cursor.chunkIndex + 1);
    }
    return _firstSpeakableFrom(cursor.itemIndex + 1);
  }

  _TtsCursor? _cursorBefore(_TtsCursor cursor) {
    if (cursor.chunkIndex > 0) {
      return _TtsCursor(cursor.itemIndex, cursor.chunkIndex - 1);
    }
    final document = _document;
    if (document == null || document.itemCount == 0) return null;
    final start = (cursor.itemIndex - 1).clamp(-1, document.itemCount - 1);
    for (var i = start; i >= 0; i--) {
      final chunks = _chunksFor(i);
      if (chunks.isNotEmpty) {
        return _TtsCursor(i, chunks.length - 1);
      }
    }
    return null;
  }

  /// 预合成窗口策略：按累计字数动态决定预取条数，并随播放倍速小幅缩放目标字数。
  /// 1.0x 下目标 400 字（0.5x -> 300 字，2.0x -> 600 字），条数限制在 3~16 之间。
  static const int _prefetchBaseTargetChars = 400;
  static const int _prefetchMinTargetChars = 300;
  static const int _prefetchMaxTargetChars = 600;
  static const int _prefetchMinCount = 3;
  static const int _prefetchMaxCount = 16;

  int _prefetchTargetChars() {
    var effectiveRate = _settings.rate;
    if (_settings.separateDialogueVoices) {
      if (_settings.dialogueRateA > effectiveRate) {
        effectiveRate = _settings.dialogueRateA;
      }
      if (_settings.dialogueRateB > effectiveRate) {
        effectiveRate = _settings.dialogueRateB;
      }
    }
    final factor = 1.0 + (effectiveRate - NovelTtsSettings.defaultRate) * 0.5;
    return (_prefetchBaseTargetChars * factor).round().clamp(
      _prefetchMinTargetChars,
      _prefetchMaxTargetChars,
    );
  }

  /// 游标严格向前，集合按插入顺序供串行预取遍历，也供缓存淘汰查找。
  Set<_TtsCursor> _prefetchWindow(
    _TtsCursor current, {
    required bool includeCurrent,
  }) {
    final targetChars = _prefetchTargetChars();
    final window = <_TtsCursor>{};
    var queuedChars = 0;
    var next = includeCurrent ? current : _cursorAfter(current);
    while (next != null) {
      window.add(next);
      final chunks = _chunksFor(next.itemIndex);
      if (next.chunkIndex < chunks.length) {
        queuedChars += chunks[next.chunkIndex].text.length;
      }
      if (window.length >= _prefetchMaxCount ||
          (window.length >= _prefetchMinCount && queuedChars >= targetChars)) {
        break;
      }
      next = _cursorAfter(next);
    }
    return window;
  }
}
