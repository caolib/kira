import 'dart:async';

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
    this.onVolumeFinished,
    this.chapterTitleResolver,
    DateTime Function()? now,
  }) : _synthesizer = synthesizer ?? EdgeTtsClient(),
       _player = player ?? AudioplayersNovelTtsPlayer(),
       _mediaBridge = mediaBridge ?? NovelTtsMediaBridge(),
       _settings = settings,
       _dialogueQuotes = dialogueQuotes,
       _now = now ?? DateTime.now {
    _completeSub = _player.onComplete.listen((_) => _onAudioComplete());
    _mediaBridge.attach(_handleMediaAction);
  }

  final NovelTtsSynthesizer _synthesizer;
  final NovelTtsAudioPlayer _player;
  final NovelTtsMediaBridge _mediaBridge;
  final void Function(NovelReaderAnchor anchor, int itemIndex)?
  onParagraphChanged;

  /// 卷末播放完毕时的回调；返回 true 表示外部已开始加载下一卷并稍后调用
  /// [continueWithDocument]，控制器保持 loading 状态等待续播。
  final Future<bool> Function()? onVolumeFinished;

  /// 为系统媒体通知栏解析当前章节名。
  final String Function(int itemIndex)? chapterTitleResolver;
  final DateTime Function() _now;

  late final StreamSubscription<void> _completeSub;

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
  final Map<int, List<String>> _chunkCache = <int, List<String>>{};

  /// 独立对话行的说话人分配缓存（同段子句共用，相邻独立对话行在 A/B 间交替）。
  final Map<int, NovelTtsVoiceRole> _itemVoiceRoles =
      <int, NovelTtsVoiceRole>{};
  int? _lastDialogueEntryIndex;
  NovelTtsVoiceRole? _lastDialogueRole;

  /// 预合成窗口大小：提前预加载当前句之后的若干段，避免短对话连播时等待网络。
  static const int _prefetchAheadCount = 6;

  /// 预合成音频任务缓冲（保留当前句之后的 [_prefetchAheadCount] 段）。
  final Map<_TtsCursor, Future<Uint8List>> _prefetchCache =
      <_TtsCursor, Future<Uint8List>>{};

  /// 已完成合成的音频字节缓存，命中时无需切到 loading 状态即可立即播放。
  final Map<_TtsCursor, Uint8List> _readyAudioCache = <_TtsCursor, Uint8List>{};

  NovelTtsSettings get settings => _settings;
  NovelTtsStatus get status => _status;
  bool get isActive => _status != NovelTtsStatus.idle;
  bool get isPlaying => _status == NovelTtsStatus.playing;
  bool get isPaused => _status == NovelTtsStatus.paused;
  bool get isLoading => _status == NovelTtsStatus.loading;
  NovelReaderAnchor? get currentAnchor => _currentAnchor;
  int? get currentItemIndex => _cursor?.itemIndex;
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
    if (_disposed || _status != NovelTtsStatus.playing) return;
    try {
      await _player.pause();
    } catch (error, stackTrace) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stackTrace,
          source: 'novel_tts',
        ),
      );
    }
    _status = NovelTtsStatus.paused;
    notifyListeners();
    _syncMediaNotification();
  }

  Future<void> resume() async {
    if (_disposed) return;
    if (_status == NovelTtsStatus.paused) {
      try {
        await _player.resume();
        _status = NovelTtsStatus.playing;
        notifyListeners();
        _syncMediaNotification();
        return;
      } catch (error, stackTrace) {
        unawaited(
          AppLogger.instance.recordWarning(
            error,
            stackTrace: stackTrace,
            source: 'novel_tts',
          ),
        );
      }
    }
    final cursor = _cursor;
    if (cursor != null && _document != null) {
      await _playCursor(cursor);
    }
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
    final previousItem = _cursor?.itemIndex;
    _cursor = cursor;
    _currentAnchor = document.anchorFor(cursor.itemIndex);
    _errorMessage = null;

    if (stopCurrent) {
      try {
        await _player.stop();
      } catch (_) {}
      if (_disposed || gen != _generation) return;
    }

    final cachedBytes = _readyAudioCache.remove(cursor);
    final pendingFuture = _prefetchCache.remove(cursor);
    if (cachedBytes == null) {
      _status = NovelTtsStatus.loading;
      notifyListeners();
      if (previousItem != cursor.itemIndex && _currentAnchor != null) {
        onParagraphChanged?.call(_currentAnchor!, cursor.itemIndex);
      }
      _syncMediaNotification();
    }

    try {
      final Uint8List bytes;
      if (cachedBytes != null) {
        bytes = cachedBytes;
      } else {
        bytes =
            await (pendingFuture ??
                _synthesizeForItem(
                  cursor.itemIndex,
                  chunks[cursor.chunkIndex],
                ));
      }
      if (_disposed || gen != _generation) return;

      // 命中缓存时先立刻起播（双播放器热切换），再推进 UI 高亮与预取，避免滚动布局拖慢出声。
      await _player.playBytes(bytes);
      if (_disposed || gen != _generation) return;

      _status = NovelTtsStatus.playing;
      if (cachedBytes != null &&
          previousItem != cursor.itemIndex &&
          _currentAnchor != null) {
        onParagraphChanged?.call(_currentAnchor!, cursor.itemIndex);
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

  void _prefetchAhead(_TtsCursor current) {
    final desired = <_TtsCursor>{};
    var probe = current;
    for (var i = 0; i < _prefetchAheadCount; i++) {
      final next = _cursorAfter(probe);
      if (next == null) break;
      desired.add(next);
      _enqueuePrefetch(next);
      probe = next;
    }
    _prefetchCache.removeWhere((key, _) => !desired.contains(key));
    _readyAudioCache.removeWhere((key, _) => !desired.contains(key));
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
      chunks[cursor.chunkIndex],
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
    if (_status != NovelTtsStatus.playing || _cursor == null) {
      return;
    }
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
          onParagraphChanged?.call(_currentAnchor!, next.itemIndex);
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

  List<String> _chunksFor(int itemIndex) {
    final document = _document;
    if (document == null || itemIndex < 0 || itemIndex >= document.itemCount) {
      return const [];
    }
    return _chunkCache.putIfAbsent(itemIndex, () {
      final paragraph = document.paragraphAt(itemIndex);
      if (paragraph.hasImage) return const [];
      final raw = paragraph.hasTitle && paragraph.text.isNotEmpty
          ? '${paragraph.entry.name}。${paragraph.text}'
          : paragraph.hasTitle
          ? paragraph.entry.name
          : paragraph.text;
      return NovelTtsTextSplitter.split(raw);
    });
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
    _mediaBridge.detach();
    unawaited(_mediaBridge.stop());
    _synthesizer.dispose();
    unawaited(_player.dispose());
    super.dispose();
  }
}
