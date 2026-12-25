import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../models/novel_reader_settings.dart';
import '../../pages/novel_reader/novel_reader_document.dart';
import '../app_logger.dart';
import 'edge_tts_client.dart';
import 'novel_tts_audio_player.dart';
import 'novel_tts_media_bridge.dart';
import 'novel_tts_settings.dart';
import 'novel_tts_text_splitter.dart';

enum NovelTtsStatus { idle, loading, playing, paused, error }

/// 使用正文原始坐标，兼容 EPUB 分节窗口和跨卷阅读。
typedef NovelTtsParagraphKey = (
  String volumeId,
  int entryIndex,
  int paragraphIndex,
);

extension NovelTtsParagraphIdentity on NovelReaderParagraph {
  NovelTtsParagraphKey get ttsKey =>
      (volumeId, entry.entryIndex, paragraphIndex);
}

enum NovelTtsSleepTimerMode {
  off,
  minutes15,
  minutes30,
  minutes60,
  endOfChapter;

  Duration? get duration => switch (this) {
    off || endOfChapter => null,
    minutes15 => const Duration(minutes: 15),
    minutes30 => const Duration(minutes: 30),
    minutes60 => const Duration(minutes: 60),
  };
}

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

/// 轻小说在线 Edge TTS 听书控制器。
///
/// 负责按段/句推进、预合成下一句、定时关闭、通知栏媒体状态同步与卷末连播。
class NovelTtsController extends ChangeNotifier {
  NovelTtsController({
    NovelTtsSynthesizer? synthesizer,
    NovelTtsAudioPlayer? player,
    NovelTtsMediaBridge? mediaBridge,
    NovelTtsSettings settings = const NovelTtsSettings(),
    NovelDialogueQuotes dialogueQuotes = NovelDialogueQuotes.defaults,
    this.onParagraphChanged,
    this.onCursorChanged,
    this.onVolumeFinished,
    this.chapterTitleResolver,
    DateTime Function()? now,
  }) : _synthesizer =
           synthesizer ??
           EdgeTtsClient(
             onLog: (message, context) => unawaited(
               AppLogger.instance.recordWarning(
                 message,
                 source: 'novel_tts',
                 context: context,
               ),
             ),
           ),
       _player = player ?? AudioplayersNovelTtsPlayer(),
       _mediaBridge = mediaBridge ?? NovelTtsMediaBridge(),
       _settings = settings,
       _dialogueQuotes = dialogueQuotes,
       _now = now ?? DateTime.now {
    _completeSub = _player.onComplete.listen((_) => _onAudioComplete());
    _positionSub = _player.onPositionChanged.listen(_onPositionChanged);
    _mediaBridge.attach(_handleMediaAction);
  }

  final NovelTtsSynthesizer _synthesizer;
  final NovelTtsAudioPlayer _player;
  final NovelTtsMediaBridge _mediaBridge;
  final void Function(NovelReaderAnchor anchor, int itemIndex)?
  onParagraphChanged;

  /// 朗读位置推进到新分句（含同一长段跨页切句）时的回调，携带段内字符偏移。
  final void Function(NovelReaderAnchor anchor, int itemIndex, int textOffset)?
  onCursorChanged;

  /// 卷末播放完毕时的回调；返回 true 表示外部已开始加载下一卷并稍后调用
  /// [continueWithDocument]，控制器保持 loading 状态等待续播。
  final Future<bool> Function()? onVolumeFinished;

  /// 为系统媒体通知栏解析当前章节名。
  final String Function(int itemIndex)? chapterTitleResolver;
  final DateTime Function() _now;

  late final StreamSubscription<void> _completeSub;
  late final StreamSubscription<Duration> _positionSub;

  NovelTtsSettings _settings;
  NovelDialogueQuotes _dialogueQuotes;
  NovelTtsStatus _status = NovelTtsStatus.idle;
  NovelTextDocument? _document;
  String _bookTitle = '';
  _TtsCursor? _cursor;
  NovelReaderAnchor? _currentAnchor;
  String? _errorMessage;
  bool _disposed = false;
  int _generation = 0;
  // 仅保留当前正文的音频。切句、换音色或试听后，旧音频不能用于续播。
  ({int generation, Uint8List bytes})? _currentAudio;
  Duration? _currentDuration;
  int _currentTextOffset = 0;
  Duration? _pausedPosition;
  int? _resumingGeneration;
  bool get _resuming => _resumingGeneration == _generation;
  bool _previewLoading = false;
  bool _previewPlaying = false;
  String? _previewVoiceId;
  String? _previewError;
  final List<NovelTtsRequest> _previewQueue = <NovelTtsRequest>[];

  NovelTtsSleepTimerMode _sleepMode = NovelTtsSleepTimerMode.off;
  DateTime? _sleepDeadline;
  Timer? _sleepTicker;
  int? _sleepStopEntryIndex;

  /// 段落切分缓存（仅按需计算当前卷附近的段落，切文档时清空）。
  final Map<int, List<NovelTtsChunk>> _chunkCache =
      <int, List<NovelTtsChunk>>{};

  /// 独立对话行的说话人分配缓存（同段子句共用，相邻独立对话行在 A/B 间交替）。
  final Map<int, NovelTtsVoiceRole> _itemVoiceRoles =
      <int, NovelTtsVoiceRole>{};
  int? _lastDialogueEntryIndex;
  NovelTtsVoiceRole? _lastDialogueRole;

  /// 预合成窗口策略：按累计字数动态决定预取条数，并随播放倍速小幅缩放目标字数。
  /// 1.0x 下目标 400 字（0.5x -> 300 字，2.0x -> 600 字），条数限制在 3~16 之间。
  static const int _prefetchBaseTargetChars = 400;
  static const int _prefetchMinTargetChars = 300;
  static const int _prefetchMaxTargetChars = 600;
  static const int _prefetchMinCount = 3;
  static const int _prefetchMaxCount = 16;

  /// 预合成音频任务缓冲（保留当前句之后的动态预取窗口）。
  final Map<_TtsCursor, Future<Uint8List>> _prefetchCache =
      <_TtsCursor, Future<Uint8List>>{};

  /// 已完成合成的音频字节缓存，命中时无需切到 loading 状态即可立即播放。
  final Map<_TtsCursor, Uint8List> _readyAudioCache = <_TtsCursor, Uint8List>{};

  // 预取完成只刷新段首标记，避免每合成一句都重建整个阅读页。
  final _readyParagraphs = ValueNotifier<Set<NovelTtsParagraphKey>>(const {});
  ValueListenable<Set<NovelTtsParagraphKey>> get readyParagraphs =>
      _readyParagraphs;

  NovelTtsSettings get settings => _settings;
  NovelTtsStatus get status => _status;
  bool get isActive => _status != NovelTtsStatus.idle;
  bool get isPlaying => _status == NovelTtsStatus.playing;
  bool get isPaused => _status == NovelTtsStatus.paused;
  bool get isLoading => _status == NovelTtsStatus.loading;

  /// Edge TTS 输出固定为 48kbps MP3（6000 字节/秒），当播放器尚未返回时长时作兜底。
  static const int _fallbackMp3BytesPerSecond = 6000;

  NovelReaderAnchor? get currentAnchor => _currentAnchor;
  int? get currentItemIndex => _cursor?.itemIndex;
  int get currentTextOffset => _cursor == null ? 0 : _currentTextOffset;

  String? get errorMessage => _errorMessage;
  NovelTtsSleepTimerMode get sleepMode => _sleepMode;
  bool get isPreviewLoading => _previewLoading;
  bool get isPreviewPlaying => _previewPlaying;
  bool get isPreviewing => _previewLoading || _previewPlaying;
  String? get previewVoiceId => _previewVoiceId;
  String? get previewError => _previewError;

  Duration? get remainingSleepDuration {
    final deadline = _sleepDeadline;
    if (deadline == null) return null;
    final remaining = deadline.difference(_now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  Future<void> start({
    required NovelTextDocument document,
    required int startItemIndex,
    String bookTitle = '',
  }) async {
    if (_disposed) return;
    final wasPlayingOrPaused =
        _status == NovelTtsStatus.playing ||
        _status == NovelTtsStatus.paused ||
        _previewPlaying;
    _generation++;
    _clearPreviewState();
    _document = document;
    _bookTitle = bookTitle;
    _chunkCache.clear();
    _clearPrefetchCaches();
    _clearVoiceRoles();
    _errorMessage = null;

    if (wasPlayingOrPaused) {
      try {
        await _player.stop();
      } catch (_) {}
      if (_disposed) return;
    }

    final first = _findNextSpeakable(startItemIndex, inclusive: true);
    if (first == null) {
      _status = NovelTtsStatus.error;
      _errorMessage = '当前位置之后没有可朗读的正文';
      notifyListeners();
      return;
    }

    if (_sleepMode == NovelTtsSleepTimerMode.endOfChapter) {
      _sleepStopEntryIndex = document
          .paragraphAt(first.itemIndex)
          .entry
          .entryIndex;
    }
    await _playCursor(first);
  }

  /// 卷末连播加载完新卷后调用，从新卷首句无缝续播。
  Future<void> continueWithDocument({
    required NovelTextDocument document,
    int startItemIndex = 0,
    String? bookTitle,
  }) async {
    if (_disposed || !isActive) return;
    await start(
      document: document,
      startItemIndex: startItemIndex,
      bookTitle: bookTitle ?? _bookTitle,
    );
  }

  /// 当底层文档因连续滚动拼接上一卷/下一卷而更新时，同步文档引用并重映射位置。
  void syncDocument(NovelTextDocument document, {String? bookTitle}) {
    if (_disposed || !isActive) return;
    _document = document;
    if (bookTitle != null) _bookTitle = bookTitle;
    _chunkCache.clear();
    _clearPrefetchCaches();
    _clearVoiceRoles();
    final anchor = _currentAnchor;
    if (anchor != null && document.itemCount > 0) {
      final mappedItem = document.itemFor(anchor);
      final currentChunk = _cursor?.chunkIndex ?? 0;
      final chunks = _chunksFor(mappedItem);
      final safeChunk = chunks.isEmpty
          ? 0
          : currentChunk.clamp(0, chunks.length - 1);
      _cursor = _TtsCursor(mappedItem, safeChunk);
    }
  }

  Future<void> pause() async {
    if (_disposed || (!isPlaying && !_resuming)) return;
    final gen = _generation;
    _resumingGeneration = null;
    Duration? position;
    try {
      await _player.pause();
      if (_disposed || gen != _generation) return;
      position = await _player.getCurrentPosition();
    } catch (error, stackTrace) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stackTrace,
          source: 'novel_tts',
        ),
      );
    }
    if (_disposed || gen != _generation) return;
    _pausedPosition = position;
    _status = NovelTtsStatus.paused;
    notifyListeners();
    _syncMediaNotification();
  }

  Future<void> resume() async {
    if (_disposed ||
        _resuming ||
        (!isPaused && _status != NovelTtsStatus.error)) {
      return;
    }
    final cursor = _cursor;
    if (cursor == null || _document == null) return;
    final audio = _currentAudio;
    if (!isPaused || audio == null || audio.generation != _generation) {
      if (isPreviewing) await stopPreview();
      await _playCursor(cursor);
      return;
    }

    // 每次恢复独立编号，避免上一次进度检查覆盖快速暂停后发起的新请求。
    final gen = ++_generation;
    _currentAudio = (generation: gen, bytes: audio.bytes);
    _resumingGeneration = gen;
    final position = _pausedPosition;
    try {
      var advanced = false;
      try {
        await _player.resume();
        advanced = await _waitForProgress(gen, position);
      } catch (error, stackTrace) {
        unawaited(
          AppLogger.instance.recordWarning(
            error,
            stackTrace: stackTrace,
            source: 'novel_tts',
          ),
        );
      }
      if (!_resuming || gen != _generation) return;
      if (!advanced) {
        // 原生 resume 可能正常返回但播放头不动。用同一份音频从暂停点重试一次。
        await _player.stop();
        if (!_resuming || gen != _generation) return;
        await _player.playBytes(
          audio.bytes,
          position: position != null && position > Duration.zero
              ? position
              : null,
        );
        // 解码器可能将 seek 对齐到相邻帧，按实际落点确认进度。
        advanced = await _waitForProgress(gen, null);
        if (!_resuming || gen != _generation) return;
      }
      if (!advanced) {
        await _player.stop();
        if (!_resuming || gen != _generation) return;
        _status = NovelTtsStatus.error;
      } else {
        _status = NovelTtsStatus.playing;
        _prepareNextAudio(_cursor!);
      }
    } catch (error, stackTrace) {
      if (!_resuming || gen != _generation) return;
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stackTrace,
          source: 'novel_tts',
        ),
      );
      _status = NovelTtsStatus.error;
      _errorMessage = error.toString();
    } finally {
      if (_resumingGeneration == gen) _resumingGeneration = null;
    }
    notifyListeners();
    _syncMediaNotification();
  }

  Future<bool> _waitForProgress(int gen, Duration? position) async {
    if (!_resuming || gen != _generation) return false;
    var baseline = position ?? await _player.getCurrentPosition();
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (!_resuming || gen != _generation) return false;
      final current = await _player.getCurrentPosition();
      if (current == null) continue;
      baseline ??= current;
      if (current > baseline) return true;
    }
    return false;
  }

  Future<void> togglePlayPause() async {
    if (_status == NovelTtsStatus.playing) {
      await pause();
    } else if (_status == NovelTtsStatus.paused ||
        _status == NovelTtsStatus.error) {
      await resume();
    }
  }

  Future<void> nextSentence() async {
    if (_disposed || _document == null || _cursor == null) return;
    final next = _cursorAfter(_cursor!);
    if (next != null) {
      await _playCursor(next, stopCurrent: true);
      return;
    }
    await _handleEndOfVolume();
  }

  Future<void> previousSentence() async {
    if (_disposed || _document == null || _cursor == null) return;
    final prev = _cursorBefore(_cursor!);
    if (prev != null) {
      await _playCursor(prev, stopCurrent: true);
    }
  }

  Future<void> jumpToItem(int itemIndex) async {
    if (_disposed || _document == null) return;
    final target = _findNextSpeakable(itemIndex, inclusive: true);
    if (target != null) {
      await _playCursor(target, stopCurrent: true);
    }
  }

  Future<void> stop() async {
    if (_disposed) return;
    _generation++;
    _clearPreviewState();
    _cancelSleepTimer(resetMode: true);
    _clearPrefetchCaches();
    _chunkCache.clear();
    _clearVoiceRoles();
    _document = null;
    _currentAudio = null;
    _currentDuration = null;
    _currentTextOffset = 0;
    _cursor = null;
    _currentAnchor = null;
    _errorMessage = null;
    _status = NovelTtsStatus.idle;
    notifyListeners();
    try {
      await _player.stop();
    } catch (_) {}
    await _mediaBridge.stop();
  }

  void updateDialogueQuotes(NovelDialogueQuotes quotes) {
    if (_disposed || quotes == _dialogueQuotes) return;
    _dialogueQuotes = quotes;
    _clearVoiceRoles();
    _clearPrefetchCaches();
  }

  void _clearPrefetchCaches() {
    _prefetchCache.clear();
    _readyAudioCache.clear();
    _readyParagraphs.value = const {};
  }

  void _syncReadyParagraphs() {
    final document = _document;
    if (document == null) return;
    final counts = <int, int>{};
    for (final cursor in _readyAudioCache.keys) {
      final item = cursor.itemIndex;
      counts[item] = (counts[item] ?? 0) + 1;
    }
    // 长段落拆成多句时，只有全部就绪才标记。
    final ready = <NovelTtsParagraphKey>{
      for (final entry in counts.entries)
        if (entry.value == _chunksFor(entry.key).length)
          document.paragraphAt(entry.key).ttsKey,
    };
    if (!setEquals(ready, _readyParagraphs.value)) {
      _readyParagraphs.value = Set.unmodifiable(ready);
    }
  }

  void _clearVoiceRoles() {
    _itemVoiceRoles.clear();
    _lastDialogueEntryIndex = null;
    _lastDialogueRole = null;
  }

  Future<void> updateSettings(NovelTtsSettings next) async {
    if (_disposed || next == _settings) return;
    final synthChanged =
        next.voiceId != _settings.voiceId ||
        next.rate != _settings.rate ||
        next.pitchHz != _settings.pitchHz ||
        next.separateDialogueVoices != _settings.separateDialogueVoices ||
        next.dialogueVoiceAId != _settings.dialogueVoiceAId ||
        next.dialogueRateA != _settings.dialogueRateA ||
        next.dialoguePitchHzA != _settings.dialoguePitchHzA ||
        next.dialogueVoiceBId != _settings.dialogueVoiceBId ||
        next.dialogueRateB != _settings.dialogueRateB ||
        next.dialoguePitchHzB != _settings.dialoguePitchHzB;
    _settings = next;
    unawaited(NovelTtsSettings.save(next));
    notifyListeners();
    if (!synthChanged) return;

    _clearPrefetchCaches();
    _clearVoiceRoles();
    if (_cursor != null && _document != null) {
      if (_status == NovelTtsStatus.playing ||
          _status == NovelTtsStatus.loading) {
        await _playCursor(_cursor!, stopCurrent: true);
      } else if (_status == NovelTtsStatus.paused) {
        // 暂停态下修改语音参数，先停掉旧音频，恢复时按新参数重合成当前句。
        _generation++;
        try {
          await _player.stop();
        } catch (_) {}
      }
    }
  }

  void setSleepTimer(NovelTtsSleepTimerMode mode) {
    if (_disposed) return;
    _cancelSleepTimer(resetMode: false);
    _sleepMode = mode;
    final duration = mode.duration;
    if (duration != null) {
      _sleepDeadline = _now().add(duration);
      _sleepTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_disposed) return;
        final remaining = remainingSleepDuration;
        if (remaining == null || remaining <= Duration.zero) {
          unawaited(pause());
          _cancelSleepTimer(resetMode: true);
        } else {
          notifyListeners();
        }
      });
    } else if (mode == NovelTtsSleepTimerMode.endOfChapter &&
        _document != null &&
        _cursor != null) {
      _sleepStopEntryIndex = _document!
          .paragraphAt(_cursor!.itemIndex)
          .entry
          .entryIndex;
    }
    notifyListeners();
  }

  void _cancelSleepTimer({required bool resetMode}) {
    _sleepTicker?.cancel();
    _sleepTicker = null;
    _sleepDeadline = null;
    _sleepStopEntryIndex = null;
    if (resetMode) {
      _sleepMode = NovelTtsSleepTimerMode.off;
    }
  }

  Future<void> _playCursor(
    _TtsCursor cursor, {
    bool stopCurrent = false,
  }) async {
    final document = _document;
    if (_disposed || document == null) return;
    final chunks = _chunksFor(cursor.itemIndex);
    if (chunks.isEmpty || cursor.chunkIndex >= chunks.length) return;

    final gen = ++_generation;
    final previousCursor = _cursor;
    final previousItem = previousCursor?.itemIndex;
    _cursor = cursor;
    _currentAnchor = document.anchorFor(cursor.itemIndex);
    final chunk = chunks[cursor.chunkIndex];
    _currentDuration = null;
    _currentTextOffset = chunk.startOffset;
    _errorMessage = null;

    if (stopCurrent) {
      try {
        await _player.stop();
      } catch (_) {}
      if (_disposed || gen != _generation) return;
    }

    final cachedBytes = _readyAudioCache.remove(cursor);
    if (cachedBytes != null) _syncReadyParagraphs();
    final pendingFuture = _prefetchCache.remove(cursor);
    if (cachedBytes == null) {
      _status = NovelTtsStatus.loading;
      notifyListeners();
      if (_currentAnchor != null) {
        if (previousItem != cursor.itemIndex) {
          onParagraphChanged?.call(_currentAnchor!, cursor.itemIndex);
        }
        if (previousCursor != cursor) {
          onCursorChanged?.call(
            _currentAnchor!,
            cursor.itemIndex,
            chunk.startOffset,
          );
        }
      }
      _syncMediaNotification();
    }

    try {
      Uint8List bytes;
      if (cachedBytes != null) {
        bytes = cachedBytes;
      } else if (pendingFuture != null) {
        try {
          bytes = await pendingFuture;
        } catch (error) {
          if (_disposed || gen != _generation) return;
          // 后台预取在切句前可能已消耗完重试次数；若是可重试错误，前台补发一次完整合成。
          if (error is EdgeTtsException && !error.retryable) rethrow;
          bytes = await _synthesizeForItem(cursor.itemIndex, chunk.text);
        }
      } else {
        bytes = await _synthesizeForItem(cursor.itemIndex, chunk.text);
      }
      if (_disposed || gen != _generation) return;

      // 命中缓存时先立刻起播（双播放器热切换），再推进 UI 高亮与预取，避免滚动布局拖慢出声。
      await _player.playBytes(bytes);
      if (_disposed || gen != _generation) return;

      _currentAudio = (generation: gen, bytes: bytes);
      _currentDuration = _estimateDurationFromBytes(bytes);
      unawaited(_refreshCurrentDuration(gen));
      _status = NovelTtsStatus.playing;
      if (cachedBytes != null && _currentAnchor != null) {
        if (previousItem != cursor.itemIndex) {
          onParagraphChanged?.call(_currentAnchor!, cursor.itemIndex);
        }
        if (previousCursor != cursor) {
          onCursorChanged?.call(
            _currentAnchor!,
            cursor.itemIndex,
            chunk.startOffset,
          );
        }
      }
      notifyListeners();
      _syncMediaNotification();
      _prefetchAhead(cursor);
      _prepareNextAudio(cursor);
    } catch (error, stackTrace) {
      if (_disposed || gen != _generation) return;
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stackTrace,
          source: 'novel_tts',
        ),
      );
      _status = NovelTtsStatus.error;
      _errorMessage = error.toString();
      notifyListeners();
      _syncMediaNotification();
    }
  }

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

  void _prefetchAhead(_TtsCursor current) {
    final targetChars = _prefetchTargetChars();
    final desired = <_TtsCursor>{};
    var probe = current;
    var queuedChars = 0;
    while (desired.length < _prefetchMaxCount) {
      if (desired.length >= _prefetchMinCount && queuedChars >= targetChars) {
        break;
      }
      final next = _cursorAfter(probe);
      if (next == null) break;
      desired.add(next);
      final chunks = _chunksFor(next.itemIndex);
      if (next.chunkIndex < chunks.length) {
        queuedChars += chunks[next.chunkIndex].text.length;
      }
      _enqueuePrefetch(next);
      probe = next;
    }
    _prefetchCache.removeWhere((key, _) => !desired.contains(key));
    _readyAudioCache.removeWhere((key, _) => !desired.contains(key));
    _syncReadyParagraphs();
  }

  void _enqueuePrefetch(_TtsCursor cursor) {
    if (_readyAudioCache.containsKey(cursor) ||
        _prefetchCache.containsKey(cursor)) {
      return;
    }
    final chunks = _chunksFor(cursor.itemIndex);
    if (cursor.chunkIndex >= chunks.length) return;
    final future = _synthesizeForItem(
      cursor.itemIndex,
      chunks[cursor.chunkIndex].text,
    );
    _prefetchCache[cursor] = future;
    // 合成完成后写入已就绪字节缓存；若恰好是下一句则立即预加载到备用播放器。
    // 失败时立即淘汰，避免播到该句时复用过期错误。
    unawaited(
      future.then<void>(
        (bytes) {
          if (_disposed || !identical(_prefetchCache[cursor], future)) return;
          _prefetchCache.remove(cursor);
          _readyAudioCache[cursor] = bytes;
          _syncReadyParagraphs();
          if (_status == NovelTtsStatus.playing &&
              _cursor != null &&
              _cursorAfter(_cursor!) == cursor) {
            unawaited(_player.prepareNext(bytes));
          }
        },
        onError: (Object _, StackTrace _) {
          if (identical(_prefetchCache[cursor], future)) {
            _prefetchCache.remove(cursor);
          }
        },
      ),
    );
  }

  void _prepareNextAudio(_TtsCursor current) {
    final next = _cursorAfter(current);
    if (next == null) return;
    final nextBytes = _readyAudioCache[next];
    if (nextBytes != null) {
      unawaited(_player.prepareNext(nextBytes));
    }
  }

  NovelTtsVoiceRole _roleForItem(int itemIndex) {
    if (!_settings.separateDialogueVoices) return NovelTtsVoiceRole.narration;
    final cached = _itemVoiceRoles[itemIndex];
    if (cached != null) return cached;
    final document = _document;
    if (document == null || itemIndex < 0 || itemIndex >= document.itemCount) {
      return NovelTtsVoiceRole.narration;
    }
    final paragraph = document.paragraphAt(itemIndex);
    final isDialogue =
        !paragraph.hasTitle &&
        NovelTtsTextSplitter.isStandaloneDialogue(
          paragraph.text,
          quotes: _dialogueQuotes,
        );
    if (!isDialogue) {
      _itemVoiceRoles[itemIndex] = NovelTtsVoiceRole.narration;
      return NovelTtsVoiceRole.narration;
    }
    final entryIndex = paragraph.entry.entryIndex;
    final NovelTtsVoiceRole assigned;
    if (_lastDialogueEntryIndex != entryIndex || _lastDialogueRole == null) {
      assigned = NovelTtsVoiceRole.dialogueA;
    } else {
      assigned = _lastDialogueRole == NovelTtsVoiceRole.dialogueA
          ? NovelTtsVoiceRole.dialogueB
          : NovelTtsVoiceRole.dialogueA;
    }
    _lastDialogueEntryIndex = entryIndex;
    _lastDialogueRole = assigned;
    _itemVoiceRoles[itemIndex] = assigned;
    return assigned;
  }

  Future<Uint8List> _synthesizeForItem(int itemIndex, String text) {
    final role = _roleForItem(itemIndex);
    return _synthesizeText(
      text,
      voiceId: _settings.voiceIdFor(role),
      rate: _settings.rateFor(role),
      pitchHz: _settings.pitchHzFor(role),
    );
  }

  Future<Uint8List> _synthesizeText(
    String text, {
    String? voiceId,
    double? rate,
    int? pitchHz,
  }) => _synthesizer.synthesize(
    NovelTtsRequest(
      text: text,
      voice: voiceId ?? _settings.voiceId,
      rate: rate ?? _settings.rate,
      pitchHz: pitchHz ?? _settings.pitchHz,
    ),
  );

  /// 试听指定声音：再次点击同一声音则停止，点击其他声音则立刻切换试听。
  Future<void> previewVoice(
    String voiceId,
    String sampleText, {
    double? rate,
    int? pitchHz,
  }) async {
    if (_disposed) return;
    if (isPreviewing && _previewVoiceId == voiceId) {
      await stopPreview();
      return;
    }
    final text = NovelTtsTextSplitter.sanitize(sampleText);
    if (text.isEmpty) return;

    if (isPreviewing) {
      _generation++;
      _clearPreviewState();
      try {
        await _player.stop();
      } catch (_) {}
      if (_disposed) return;
    } else if (_status == NovelTtsStatus.playing) {
      await pause();
    }

    _previewQueue
      ..clear()
      ..add(
        NovelTtsRequest(
          text: text,
          voice: voiceId,
          rate: rate ?? _settings.rate,
          pitchHz: pitchHz ?? _settings.pitchHz,
        ),
      );
    await _playNextPreviewItem();
  }

  /// 用当前音色、语速和音调试听一段样本；开启旁白/对话区分时依次试听旁白与对话 A/B。
  Future<void> preview(
    String sampleText, {
    String? dialogueSampleA,
    String? dialogueSampleB,
  }) async {
    if (_disposed) return;
    if (isPreviewing) {
      await stopPreview();
      return;
    }
    final queue = <NovelTtsRequest>[];
    final narration = NovelTtsTextSplitter.sanitize(sampleText);
    if (narration.isNotEmpty) {
      queue.add(
        NovelTtsRequest(
          text: narration,
          voice: _settings.voiceId,
          rate: _settings.rate,
          pitchHz: _settings.pitchHz,
        ),
      );
    }
    if (_settings.separateDialogueVoices) {
      final sampleA = NovelTtsTextSplitter.sanitize(dialogueSampleA ?? '');
      if (sampleA.isNotEmpty) {
        queue.add(
          NovelTtsRequest(
            text: sampleA,
            voice: _settings.dialogueVoiceAId,
            rate: _settings.dialogueRateA,
            pitchHz: _settings.dialoguePitchHzA,
          ),
        );
      }
      final sampleB = NovelTtsTextSplitter.sanitize(dialogueSampleB ?? '');
      if (sampleB.isNotEmpty) {
        queue.add(
          NovelTtsRequest(
            text: sampleB,
            voice: _settings.dialogueVoiceBId,
            rate: _settings.dialogueRateB,
            pitchHz: _settings.dialoguePitchHzB,
          ),
        );
      }
    }
    if (queue.isEmpty) return;

    if (_status == NovelTtsStatus.playing) {
      await pause();
    }
    _previewQueue
      ..clear()
      ..addAll(queue);
    await _playNextPreviewItem();
  }

  Future<void> _playNextPreviewItem() async {
    if (_disposed || _previewQueue.isEmpty) {
      _previewLoading = false;
      _previewPlaying = false;
      _previewVoiceId = null;
      notifyListeners();
      return;
    }
    final request = _previewQueue.removeAt(0);
    final gen = ++_generation;
    _previewLoading = true;
    _previewPlaying = false;
    _previewVoiceId = request.voice;
    _previewError = null;
    notifyListeners();

    try {
      final bytes = await _synthesizer.synthesize(request);
      if (_disposed || gen != _generation) return;
      await _player.playBytes(bytes);
      if (_disposed || gen != _generation) return;
      _previewLoading = false;
      _previewPlaying = true;
      notifyListeners();
    } catch (error, stackTrace) {
      if (_disposed || gen != _generation) return;
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stackTrace,
          source: 'novel_tts',
        ),
      );
      _previewQueue.clear();
      _previewLoading = false;
      _previewPlaying = false;
      _previewVoiceId = null;
      _previewError = error.toString();
      notifyListeners();
    }
  }

  Future<void> stopPreview() async {
    if (_disposed || !isPreviewing) return;
    _generation++;
    _clearPreviewState();
    notifyListeners();
    try {
      await _player.stop();
    } catch (_) {}
  }

  void _clearPreviewState() {
    _previewQueue.clear();
    _previewLoading = false;
    _previewPlaying = false;
    _previewVoiceId = null;
    _previewError = null;
  }

  void _onAudioComplete() {
    if (_disposed) return;
    if (_previewPlaying) {
      if (_previewQueue.isNotEmpty) {
        unawaited(_playNextPreviewItem());
      } else {
        _previewPlaying = false;
        _previewVoiceId = null;
        notifyListeners();
      }
      return;
    }
    if ((!isPlaying && !_resuming) || _cursor == null) {
      return;
    }
    // 短句可能在恢复进度检查前已播完，完成事件优先推进游标。
    _generation++;
    _currentAudio = null;
    _currentDuration = null;
    final document = _document;
    if (document == null) return;

    final next = _cursorAfter(_cursor!);
    if (next != null) {
      if (_sleepMode == NovelTtsSleepTimerMode.endOfChapter &&
          _sleepStopEntryIndex != null) {
        final nextEntry = document.paragraphAt(next.itemIndex).entry.entryIndex;
        if (nextEntry != _sleepStopEntryIndex) {
          _cursor = next;
          _currentAnchor = document.anchorFor(next.itemIndex);
          _currentTextOffset = 0;
          onParagraphChanged?.call(_currentAnchor!, next.itemIndex);
          onCursorChanged?.call(_currentAnchor!, next.itemIndex, 0);
          _cancelSleepTimer(resetMode: true);
          _status = NovelTtsStatus.paused;
          notifyListeners();
          _syncMediaNotification();
          return;
        }
      }
      unawaited(_playCursor(next));
      return;
    }

    if (_sleepMode == NovelTtsSleepTimerMode.endOfChapter) {
      _cancelSleepTimer(resetMode: true);
      _status = NovelTtsStatus.paused;
      notifyListeners();
      _syncMediaNotification();
      return;
    }

    unawaited(_handleEndOfVolume());
  }

  Future<void> _handleEndOfVolume() async {
    if (_settings.autoNextVolume && onVolumeFinished != null) {
      _status = NovelTtsStatus.loading;
      notifyListeners();
      final loadingNext = await onVolumeFinished!();
      if (loadingNext || _disposed) return;
    }
    _status = NovelTtsStatus.paused;
    notifyListeners();
    _syncMediaNotification();
  }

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

  Duration _estimateDurationFromBytes(Uint8List bytes) {
    if (bytes.isEmpty) return Duration.zero;
    final ms = math.max(1, bytes.length * 1000 ~/ _fallbackMp3BytesPerSecond);
    return Duration(milliseconds: ms);
  }

  Future<void> _refreshCurrentDuration(int gen) async {
    try {
      final duration = await _player.getDuration();
      if (_disposed || gen != _generation) return;
      if (duration != null && duration > Duration.zero) {
        _currentDuration = duration;
      }
    } catch (_) {}
  }

  void _onPositionChanged(Duration position) {
    if (_disposed ||
        !isPlaying ||
        _previewPlaying ||
        _cursor == null ||
        _currentAnchor == null) {
      return;
    }
    final cursor = _cursor!;
    final chunks = _chunksFor(cursor.itemIndex);
    if (cursor.chunkIndex < 0 || cursor.chunkIndex >= chunks.length) return;
    final chunk = chunks[cursor.chunkIndex];
    if (chunk.endOffset <= chunk.startOffset) return;
    final duration = _currentDuration;
    if (duration == null || duration <= Duration.zero) return;

    final ratio = (position.inMicroseconds / duration.inMicroseconds).clamp(
      0.0,
      1.0,
    );
    final totalChars = chunk.text.length;
    if (totalChars <= 0) return;
    final spokenChars = totalChars * ratio;
    if (spokenChars <= chunk.prefixLength) return;

    final bodyChars = totalChars - chunk.prefixLength;
    if (bodyChars <= 0) return;
    final bodyRatio = ((spokenChars - chunk.prefixLength) / bodyChars).clamp(
      0.0,
      1.0,
    );
    final span = chunk.endOffset - chunk.startOffset;
    final estimated = (chunk.startOffset + (span * bodyRatio).floor()).clamp(
      chunk.startOffset,
      chunk.endOffset - 1,
    );
    if (estimated > _currentTextOffset) {
      _currentTextOffset = estimated;
      onCursorChanged?.call(_currentAnchor!, cursor.itemIndex, estimated);
    }
  }

  _TtsCursor? _findNextSpeakable(int fromItem, {required bool inclusive}) {
    final document = _document;
    if (document == null || document.itemCount == 0) return null;
    final start = (inclusive ? fromItem : fromItem + 1).clamp(
      0,
      document.itemCount,
    );
    for (var i = start; i < document.itemCount; i++) {
      if (_chunksFor(i).isNotEmpty) {
        return _TtsCursor(i, 0);
      }
    }
    return null;
  }

  _TtsCursor? _findPreviousSpeakable(int beforeItem) {
    final document = _document;
    if (document == null || document.itemCount == 0) return null;
    final start = (beforeItem - 1).clamp(-1, document.itemCount - 1);
    for (var i = start; i >= 0; i--) {
      final chunks = _chunksFor(i);
      if (chunks.isNotEmpty) {
        return _TtsCursor(i, chunks.length - 1);
      }
    }
    return null;
  }

  _TtsCursor? _cursorAfter(_TtsCursor cursor) {
    final chunks = _chunksFor(cursor.itemIndex);
    if (cursor.chunkIndex + 1 < chunks.length) {
      return _TtsCursor(cursor.itemIndex, cursor.chunkIndex + 1);
    }
    return _findNextSpeakable(cursor.itemIndex, inclusive: false);
  }

  _TtsCursor? _cursorBefore(_TtsCursor cursor) {
    if (cursor.chunkIndex > 0) {
      return _TtsCursor(cursor.itemIndex, cursor.chunkIndex - 1);
    }
    return _findPreviousSpeakable(cursor.itemIndex);
  }

  void _handleMediaAction(NovelTtsMediaAction action) {
    if (_disposed || !isActive) return;
    switch (action) {
      case NovelTtsMediaAction.play:
        unawaited(resume());
      case NovelTtsMediaAction.pause:
      case NovelTtsMediaAction.noisy:
        unawaited(pause());
      case NovelTtsMediaAction.toggle:
        unawaited(togglePlayPause());
      case NovelTtsMediaAction.next:
        unawaited(nextSentence());
      case NovelTtsMediaAction.previous:
        unawaited(previousSentence());
      case NovelTtsMediaAction.stop:
        unawaited(stop());
    }
  }

  void _syncMediaNotification() {
    if (!isActive) return;
    final item = _cursor?.itemIndex ?? 0;
    final subtitle = chapterTitleResolver?.call(item) ?? '';
    unawaited(
      _mediaBridge.update(
        title: _bookTitle.isEmpty ? '轻小说听书' : _bookTitle,
        subtitle: subtitle,
        playing:
            _status == NovelTtsStatus.playing ||
            _status == NovelTtsStatus.loading,
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _cancelSleepTimer(resetMode: true);
    _completeSub.cancel();
    _positionSub.cancel();
    _readyParagraphs.dispose();
    _mediaBridge.detach();
    unawaited(_mediaBridge.stop());
    _synthesizer.dispose();
    unawaited(_player.dispose());
    super.dispose();
  }
}
