import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_category.dart';
import 'package:kira/models/novel.dart';
import 'package:kira/models/novel_reader_document.dart';
import 'package:kira/models/novel_reader_rich.dart';
import 'package:kira/utils/novel_tts/edge_tts_client.dart';
import 'package:kira/utils/novel_tts/novel_tts_audio_player.dart';
import 'package:kira/utils/novel_tts/novel_tts_controller.dart';
import 'package:kira/utils/novel_tts/novel_tts_media_bridge.dart';
import 'package:kira/utils/novel_tts/novel_tts_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSynthesizer implements NovelTtsSynthesizer {
  final List<NovelTtsRequest> requests = [];

  @override
  Future<Uint8List> synthesize(NovelTtsRequest request) async {
    requests.add(request);
    return Uint8List.fromList([1, 2, 3, requests.length]);
  }

  @override
  void dispose() {}
}

class _FakeAudioPlayer implements NovelTtsAudioPlayer {
  final _completeController = StreamController<void>.broadcast();
  final _positionController = StreamController<Duration>.broadcast();
  int playCount = 0;
  int prepareCount = 0;
  Uint8List? lastPreparedBytes;
  int pauseCount = 0;
  int resumeCount = 0;
  int stopCount = 0;
  Duration position = Duration.zero;
  Duration? duration;
  Duration? lastStartPosition;
  Uint8List? lastPlayedBytes;
  bool stallOnResume = false;
  bool stallOnPlay = false;
  bool _advancing = false;

  @override
  Stream<void> get onComplete => _completeController.stream;

  @override
  Stream<Duration> get onPositionChanged => _positionController.stream;

  @override
  Future<void> playBytes(Uint8List bytes, {Duration? position}) async {
    playCount++;
    lastPlayedBytes = bytes;
    lastStartPosition = position;
    this.position = position ?? Duration.zero;
    _advancing = !stallOnPlay;
  }

  @override
  Future<Duration?> getCurrentPosition() async {
    if (_advancing) position += const Duration(milliseconds: 100);
    return position;
  }

  @override
  Future<Duration?> getDuration() async => duration;

  void emitPosition(Duration next) {
    position = next;
    _positionController.add(next);
  }

  @override
  Future<void> prepareNext(Uint8List bytes) async {
    prepareCount++;
    lastPreparedBytes = bytes;
  }

  @override
  Future<void> pause() async {
    pauseCount++;
    _advancing = false;
  }

  @override
  Future<void> resume() async {
    resumeCount++;
    _advancing = !stallOnResume;
  }

  @override
  Future<void> stop() async {
    stopCount++;
    _advancing = false;
    position = Duration.zero;
  }

  void completeCurrent() {
    _completeController.add(null);
  }

  @override
  Future<void> dispose() async {
    await _completeController.close();
    await _positionController.close();
  }
}

NovelReaderDocument _sampleDocument() => NovelReaderDocument([
  const NovelReaderEntry(
    entryIndex: 0,
    entry: NovelContentEntry(name: '第一章', contentType: 1),
    paragraphs: ['', '第一段正文内容。', '……', '第二段正文内容。'],
  ),
  const NovelReaderEntry(
    entryIndex: 1,
    entry: NovelContentEntry(name: '第二章', contentType: 1),
    paragraphs: ['第二章第一段。'],
  ),
]);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'NovelTtsSettings persists and is registered in settings backup',
    () async {
      expect(
        BackupSchema.categoryOf(NovelTtsSettings.storageKey),
        BackupCategory.settings,
      );
      expect(BackupSchema.typeOf(NovelTtsSettings.storageKey), 'string');

      const custom = NovelTtsSettings(
        voiceId: 'zh-CN-YunxiNeural',
        rate: 1.35,
        pitchHz: -10,
        autoNextVolume: false,
        separateDialogueVoices: true,
        dialogueVoiceAId: 'zh-CN-XiaoxiaoNeural',
        dialogueRateA: 1.15,
        dialoguePitchHzA: 15,
        dialogueVoiceBId: 'zh-CN-YunjianNeural',
        dialogueRateB: 0.9,
        dialoguePitchHzB: -20,
      );
      expect(await NovelTtsSettings.save(custom), isTrue);
      final loaded = await NovelTtsSettings.load();
      expect(loaded, equals(custom));
    },
  );

  test(
    'skips blank/punctuation paragraphs, prefetches ahead, and advances on complete',
    () async {
      final synth = _FakeSynthesizer();
      final player = _FakeAudioPlayer();
      final visited = <int>[];
      final controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
        onParagraphChanged: (anchor, itemIndex) => visited.add(itemIndex),
      );
      addTearDown(controller.dispose);

      final doc = _sampleDocument();
      await controller.start(
        document: doc,
        startItemIndex: 0,
        bookTitle: '测试小说',
      );

      // item 0 是空行但带章标题，所以 item 0 会朗读章标题，随后严格按序预合成后续可读段（item 1、3、4，跳过 item 2 纯标点）
      expect(controller.status, NovelTtsStatus.playing);
      expect(controller.currentItemIndex, 0);
      expect(player.playCount, 1);
      expect(visited, [0]);

      // 让严格按序预取微任务依次落入已就绪缓存，验证切句时不闪烁 loading 状态
      await Future<void>.delayed(Duration.zero);
      expect(synth.requests.length, 4);
      expect(controller.readyParagraphs.value, {
        ('', 0, 1),
        ('', 0, 3),
        ('', 1, 0),
      });
      final statuses = <NovelTtsStatus>[];
      controller.addListener(() => statuses.add(controller.status));

      player.completeCurrent();
      await Future<void>.delayed(Duration.zero);

      expect(controller.currentItemIndex, 1);
      expect(player.playCount, 2);
      expect(visited, [0, 1]);
      expect(statuses, isNot(contains(NovelTtsStatus.loading)));
      expect(controller.readyParagraphs.value, {('', 0, 3), ('', 1, 0)});
      await controller.stop();
      expect(controller.readyParagraphs.value, isEmpty);
    },
  );

  test(
    'manual navigation skips images and returns to the last body chunk',
    () async {
      final synth = _FakeSynthesizer();
      final player = _FakeAudioPlayer();
      final paragraphs = <int>[];
      final cursors = <(int, int, NovelTtsStatus)>[];
      late final NovelTtsController controller;
      controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
        onParagraphChanged: (_, item) => paragraphs.add(item),
        onCursorChanged: (_, item, offset) =>
            cursors.add((item, offset, controller.status)),
      );
      addTearDown(controller.dispose);
      final document = NovelReaderDocument([
        NovelReaderEntry(
          entryIndex: 7,
          entry: const NovelContentEntry(name: '章名', contentType: 1),
          paragraphs: ['甲' * 245, '……', '插图说明', '  ', '段尾'],
          richParagraphs: const {
            2: NovelReaderRichParagraph(imagePath: 'p.png'),
          },
        ),
      ]);
      await controller.start(document: document, startItemIndex: -1);
      await Future<void>.delayed(Duration.zero);
      expect(synth.requests.map((r) => r.text), [
        '章名。${'甲' * 237}',
        '甲' * 8,
        '段尾',
      ]);

      await controller.previousSentence(); // 首句不回退
      await controller.nextSentence();
      await controller.jumpToItem(1);
      await controller.jumpToItem(document.itemCount); // 越界不改位置
      await controller.previousSentence();
      await controller.previousSentence();

      expect(paragraphs, [0, 4, 0]);
      expect(cursors, [
        (0, 0, NovelTtsStatus.loading),
        (0, 237, NovelTtsStatus.playing),
        (4, 0, NovelTtsStatus.playing),
        (0, 237, NovelTtsStatus.loading),
        (0, 0, NovelTtsStatus.loading),
      ]);
      expect(player.stopCount, 4);
      expect(player.playCount, 5);
    },
  );

  test('a paragraph is ready only after every chunk is cached', () async {
    final synth = _DelayedSecondSynthesizer();
    final controller = NovelTtsController(
      synthesizer: synth,
      player: _FakeAudioPlayer(),
      mediaBridge: NovelTtsMediaBridge(supported: false),
    );
    addTearDown(controller.dispose);
    final document = NovelReaderDocument([
      NovelReaderEntry(
        entryIndex: 0,
        entry: const NovelContentEntry(name: '', contentType: 1),
        paragraphs: ['开头。', '长段落' * 100],
      ),
    ]);
    await controller.start(document: document, startItemIndex: 0);
    await controller.pause();
    expect(controller.readyParagraphs.value, isEmpty);
    expect(controller.loadingParagraphs.value, {('', 0, 1)});
    synth._pending.first.complete(Uint8List.fromList([1]));
    await Future<void>.delayed(Duration.zero);
    expect(controller.readyParagraphs.value, isEmpty);
    expect(controller.loadingParagraphs.value, {('', 0, 1)});
    synth.releasePending();
    await Future<void>.delayed(Duration.zero);
    expect(controller.readyParagraphs.value, {('', 0, 1)});
    expect(controller.loadingParagraphs.value, isEmpty);
    await controller.updateSettings(const NovelTtsSettings(rate: 1.2));
    expect(controller.readyParagraphs.value, isEmpty);
    expect(controller.loadingParagraphs.value, isEmpty);
  });

  group('manual pause and resume', () {
    late _FakeSynthesizer synth;
    late _FakeAudioPlayer player;
    late NovelTtsController controller;
    const pausedAt = Duration(milliseconds: 1250);

    setUp(() async {
      synth = _FakeSynthesizer();
      player = _FakeAudioPlayer();
      controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
      );
      addTearDown(controller.dispose);
      await controller.start(document: _sampleDocument(), startItemIndex: 1);
      player.position = pausedAt;
      await controller.togglePlayPause();
      expect(controller.isPaused, isTrue);
    });

    test('resumes in place once when playback advances', () async {
      final first = controller.togglePlayPause();
      await controller.togglePlayPause();
      await first;
      expect(controller.isPlaying, isTrue);
      expect(player.position, greaterThan(pausedAt));
      expect(player.resumeCount, 1);
      expect(player.playCount, 1);
      expect(player.stopCount, 0);
    });

    test(
      'silent resume reloads the same bytes at the paused position',
      () async {
        player.stallOnResume = true;
        final bytes = player.lastPlayedBytes;
        final requests = synth.requests.length;
        final pending = controller.togglePlayPause();
        await Future<void>.delayed(Duration.zero);
        expect(controller.isPlaying, isFalse);
        await pending;
        expect(controller.isPlaying, isTrue);
        expect(player.playCount, 2);
        expect(player.lastPlayedBytes, same(bytes));
        expect(player.lastStartPosition, pausedAt);
        expect(synth.requests.length, requests);
        expect(controller.currentItemIndex, 1);

        player.completeCurrent();
        await Future<void>.delayed(Duration.zero);
        expect(controller.currentItemIndex, 3);
      },
    );

    test('a stalled retry never reports playing', () async {
      player.stallOnResume = true;
      player.stallOnPlay = true;
      final statuses = <NovelTtsStatus>[];
      controller.addListener(() => statuses.add(controller.status));
      await controller.togglePlayPause();
      expect(statuses, [NovelTtsStatus.error]);
      expect(player.playCount, 2);
    });

    test('a sentence ending during resume advances exactly once', () async {
      final pending = controller.resume();
      player.completeCurrent();
      await pending;
      expect(controller.currentItemIndex, 3);
      expect(controller.isPlaying, isTrue);
      expect(player.playCount, 2);
    });

    test(
      'a second pause and resume supersedes the first progress check',
      () async {
        final first = controller.resume();
        await Future<void>.delayed(Duration.zero);
        await controller.pause();
        player.stallOnResume = true;
        final second = controller.resume();
        await Future.wait([first, second]);
        expect(controller.isPlaying, isTrue);
        expect(player.resumeCount, 2);
        expect(player.playCount, 2);
        expect(player.lastStartPosition, pausedAt);
      },
    );

    test('stop cancels recovery of a stalled sentence', () async {
      player.stallOnResume = true;
      final pending = controller.resume();
      await controller.stop();
      await pending;
      expect(controller.status, NovelTtsStatus.idle);
      expect(player.playCount, 1);
    });

    test('changing voice discards the paused audio', () async {
      await controller.updateSettings(
        const NovelTtsSettings(voiceId: 'zh-CN-YunxiNeural'),
      );
      await controller.resume();
      expect(player.resumeCount, 0);
      expect(player.playCount, 2);
      expect(synth.requests.last.voice, 'zh-CN-YunxiNeural');
    });
  });

  test(
    'endOfChapter sleep timer pauses when crossing into next chapter',
    () async {
      final synth = _FakeSynthesizer();
      final player = _FakeAudioPlayer();
      final controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
      );
      addTearDown(controller.dispose);

      final doc = _sampleDocument();
      await controller.start(document: doc, startItemIndex: 3);
      controller.setSleepTimer(NovelTtsSleepTimerMode.endOfChapter);

      player.completeCurrent();
      await Future<void>.delayed(Duration.zero);

      expect(controller.status, NovelTtsStatus.paused);
      expect(controller.sleepMode, NovelTtsSleepTimerMode.off);
      expect(controller.currentItemIndex, 4);
      await controller.resume();
      expect(controller.isPlaying, isTrue);
      expect(player.resumeCount, 0);
      expect(player.playCount, 2);
      expect(player.lastPlayedBytes, same(player.lastPreparedBytes));
    },
  );

  test('autoNextVolume triggers onVolumeFinished at end of volume', () async {
    final synth = _FakeSynthesizer();
    final player = _FakeAudioPlayer();
    var finishedCalls = 0;
    final controller = NovelTtsController(
      synthesizer: synth,
      player: player,
      mediaBridge: NovelTtsMediaBridge(supported: false),
      onVolumeFinished: () async {
        finishedCalls++;
        return true;
      },
    );
    addTearDown(controller.dispose);

    final doc = _sampleDocument();
    await controller.start(document: doc, startItemIndex: 4);
    expect(controller.status, NovelTtsStatus.playing);

    player.completeCurrent();
    await Future<void>.delayed(Duration.zero);

    expect(finishedCalls, 1);
    expect(controller.status, NovelTtsStatus.loading);
  });

  test(
    'preview keeps the media cursor paused and disposal rejects late prefetch',
    () async {
      final player = _FakeAudioPlayer();
      final pending = Completer<Uint8List>();
      NovelTtsCancelToken? token;
      final synth = _ScriptedSynthesizer((request) {
        if (request.priority == NovelTtsRequestPriority.prefetch) {
          token = request.cancelToken;
          return pending.future;
        }
        return Future.value(Uint8List.fromList([1]));
      });
      final media = <(int, NovelTtsStatus)>[];
      late final NovelTtsController controller;
      controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
        chapterTitleResolver: (item) {
          media.add((item, controller.status));
          return '章节';
        },
      );
      await controller.start(document: _sampleDocument(), startItemIndex: 1);
      await controller.preview('试听');
      player.completeCurrent();
      await Future<void>.delayed(Duration.zero);
      expect(controller.isPreviewing, isFalse);
      expect(controller.isPaused, isTrue);
      expect(controller.currentItemIndex, 1);
      expect(media, [
        (1, NovelTtsStatus.loading),
        (1, NovelTtsStatus.playing),
        (1, NovelTtsStatus.paused),
      ]);
      expect(token?.isCancelled, isFalse);
      controller.dispose();
      expect(token?.isCancelled, isTrue);
      pending.complete(Uint8List.fromList([2]));
      await Future<void>.delayed(Duration.zero);
      expect(synth.requestedTexts, ['第一段正文内容。', '第二段正文内容。', '试听']);
      expect(player.playCount, 2);
      expect(player.prepareCount, 0);
    },
  );

  test('preview plays sample text without advancing reading cursor', () async {
    final synth = _FakeSynthesizer();
    final player = _FakeAudioPlayer();
    final controller = NovelTtsController(
      synthesizer: synth,
      player: player,
      mediaBridge: NovelTtsMediaBridge(supported: false),
      settings: const NovelTtsSettings(
        voiceId: 'zh-CN-YunxiNeural',
        rate: 1.2,
        pitchHz: 10,
      ),
    );
    addTearDown(controller.dispose);

    await controller.preview('试听测试文本。');
    expect(controller.isPreviewPlaying, isTrue);
    expect(controller.status, NovelTtsStatus.idle);
    expect(synth.requests.last.voice, 'zh-CN-YunxiNeural');
    expect(synth.requests.last.rate, 1.2);
    expect(synth.requests.last.pitchHz, 10);

    player.completeCurrent();
    await Future<void>.delayed(Duration.zero);

    expect(controller.isPreviewPlaying, isFalse);
    expect(controller.status, NovelTtsStatus.idle);
  });

  test(
    'separateDialogueVoices alternates A/B on standalone dialogues and resets per chapter',
    () async {
      final synth = _FakeSynthesizer();
      final player = _FakeAudioPlayer();
      final controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
        settings: const NovelTtsSettings(
          rate: 1.1,
          pitchHz: -5,
          separateDialogueVoices: true,
          dialogueRateA: 1.25,
          dialoguePitchHzA: 10,
          dialogueRateB: 0.95,
          dialoguePitchHzB: -15,
        ),
      );
      addTearDown(controller.dispose);

      final doc = NovelReaderDocument([
        const NovelReaderEntry(
          entryIndex: 0,
          entry: NovelContentEntry(name: '第一章', contentType: 1),
          paragraphs: [
            '旁白开场。',
            '「第一句对话。」',
            '她说：「这是旁白里的引用。」',
            '「第二句对话。」',
            '「第三句对话。」',
          ],
        ),
        const NovelReaderEntry(
          entryIndex: 1,
          entry: NovelContentEntry(name: '第二章', contentType: 1),
          paragraphs: ['旁白进入新章节。', '「新章节第一句对话。」'],
        ),
      ]);

      await controller.start(document: doc, startItemIndex: 0);
      // 依次播完所有段落，确保每个段落都被合成
      for (var i = 0; i < 6; i++) {
        player.completeCurrent();
        await Future<void>.delayed(Duration.zero);
      }

      // 顺序：旁白(含章标题) -> 对话A -> 旁白内嵌引用(旁白) -> 对话B -> 对话A -> 新章旁白 -> 新章对话A(重置)
      expect(synth.requests.map((r) => (r.voice, r.rate, r.pitchHz)).toList(), [
        ('zh-CN-XiaoxiaoNeural', 1.1, -5),
        ('zh-CN-XiaoyiNeural', 1.25, 10),
        ('zh-CN-XiaoxiaoNeural', 1.1, -5),
        ('zh-CN-YunxiNeural', 0.95, -15),
        ('zh-CN-XiaoyiNeural', 1.25, 10),
        ('zh-CN-XiaoxiaoNeural', 1.1, -5),
        ('zh-CN-XiaoyiNeural', 1.25, 10),
      ]);
    },
  );

  test(
    'preview plays narration, dialogue A, and dialogue B sequentially when enabled',
    () async {
      final synth = _FakeSynthesizer();
      final player = _FakeAudioPlayer();
      final controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
        settings: const NovelTtsSettings(
          rate: 1.1,
          pitchHz: -5,
          separateDialogueVoices: true,
          dialogueRateA: 1.25,
          dialoguePitchHzA: 10,
          dialogueRateB: 0.95,
          dialoguePitchHzB: -15,
        ),
      );
      addTearDown(controller.dispose);

      await controller.preview(
        '旁白试听。',
        dialogueSampleA: '「对话甲试听。」',
        dialogueSampleB: '「对话乙试听。」',
      );
      expect(controller.isPreviewPlaying, isTrue);
      expect(synth.requests.length, 1);
      expect(synth.requests.last.voice, 'zh-CN-XiaoxiaoNeural');

      player.completeCurrent();
      await Future<void>.delayed(Duration.zero);
      expect(controller.isPreviewPlaying, isTrue);
      expect(synth.requests.length, 2);
      expect(synth.requests.last.voice, 'zh-CN-XiaoyiNeural');

      player.completeCurrent();
      await Future<void>.delayed(Duration.zero);
      expect(controller.isPreviewPlaying, isTrue);
      expect(synth.requests.length, 3);
      expect(synth.requests.last.voice, 'zh-CN-YunxiNeural');

      player.completeCurrent();
      await Future<void>.delayed(Duration.zero);
      expect(controller.isPreviewPlaying, isFalse);
    },
  );

  test(
    'failed prefetch is evicted and retried cleanly when playback advances',
    () async {
      final synth = _FlakySecondRequestSynthesizer();
      final player = _FakeAudioPlayer();
      final controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
      );
      addTearDown(controller.dispose);

      await controller.start(document: _sampleDocument(), startItemIndex: 0);
      expect(controller.status, NovelTtsStatus.playing);
      expect(controller.currentItemIndex, 0);

      // 让预取的异常微任务完成并从缓存中淘汰
      await Future<void>.delayed(Duration.zero);

      player.completeCurrent();
      await Future<void>.delayed(Duration.zero);

      expect(controller.status, NovelTtsStatus.playing);
      expect(controller.currentItemIndex, 1);
      expect(player.playCount, 2);
    },
  );

  test(
    'in-flight prefetch retryable failure triggers foreground fallback synthesis',
    () async {
      final doc = _sampleDocument();
      final secondText = doc.paragraphAt(1).text;
      final synth = _InFlightFailingPrefetchSynthesizer(targetText: secondText);
      final player = _FakeAudioPlayer();
      final controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
      );
      addTearDown(controller.dispose);

      await controller.start(document: doc, startItemIndex: 0);
      expect(controller.status, NovelTtsStatus.playing);
      expect(synth.targetCalls, 1); // 后台已发起第 1 句预取

      // 第 0 句播完时，第 1 句的预取仍在挂起；切句后预取才失败
      player.completeCurrent();
      await Future<void>.delayed(Duration.zero);
      expect(controller.status, NovelTtsStatus.loading);
      expect(controller.currentItemIndex, 1);

      synth.failPending(const EdgeTtsException('语音连接意外断开', retryable: true));
      await Future<void>.delayed(Duration.zero);

      expect(controller.status, NovelTtsStatus.playing);
      expect(controller.currentItemIndex, 1);
      expect(player.playCount, 2);
      expect(synth.targetCalls, 2); // 前台自动补发一次合成并成功
    },
  );

  test(
    'in-flight prefetch non-retryable failure surfaces error without fallback',
    () async {
      final doc = _sampleDocument();
      final secondText = doc.paragraphAt(1).text;
      final synth = _InFlightFailingPrefetchSynthesizer(targetText: secondText);
      final player = _FakeAudioPlayer();
      final controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
      );
      addTearDown(controller.dispose);

      await controller.start(document: doc, startItemIndex: 0);
      player.completeCurrent();
      await Future<void>.delayed(Duration.zero);

      synth.failPending(const EdgeTtsException('语音连接意外断开（Unsupported voice）'));
      await Future<void>.delayed(Duration.zero);

      expect(controller.status, NovelTtsStatus.error);
      expect(controller.errorMessage, contains('Unsupported voice'));
      expect(synth.targetCalls, 1); // 不可重试错误不触发前台补发
    },
  );

  test(
    'prefetch window scales dynamically by character count with min/max bounds',
    () async {
      // 1) 极短对话连播：未达目标字数时扩展到上限（16 条）
      final shortSynth = _FakeSynthesizer();
      final shortController = NovelTtsController(
        synthesizer: shortSynth,
        player: _FakeAudioPlayer(),
        mediaBridge: NovelTtsMediaBridge(supported: false),
      );
      addTearDown(shortController.dispose);

      final shortDoc = NovelReaderDocument([
        NovelReaderEntry(
          entryIndex: 0,
          entry: const NovelContentEntry(name: '', contentType: 1),
          paragraphs: List.generate(25, (i) => '「好$i。」'),
        ),
      ]);
      await shortController.start(document: shortDoc, startItemIndex: 0);
      await Future<void>.delayed(Duration.zero);
      // 当前句 1 条 + 预取上限 16 条 = 17 条
      expect(shortSynth.requests.length, 17);

      // 2) 长段落：达到最小条数（3 条）且累计字数已超过目标（400 字）即停止预取
      final longSynth = _FakeSynthesizer();
      final longController = NovelTtsController(
        synthesizer: longSynth,
        player: _FakeAudioPlayer(),
        mediaBridge: NovelTtsMediaBridge(supported: false),
      );
      addTearDown(longController.dispose);

      final longParagraph = '这是一段足够长的旁白文本。' * 15; // 195 字（单 chunk 内）
      final longDoc = NovelReaderDocument([
        NovelReaderEntry(
          entryIndex: 0,
          entry: const NovelContentEntry(name: '', contentType: 1),
          paragraphs: List.generate(10, (_) => longParagraph),
        ),
      ]);
      await longController.start(document: longDoc, startItemIndex: 0);
      await Future<void>.delayed(Duration.zero);
      // 当前句 1 条 + 预取 3 条（585 字 >= 400）= 4 条
      expect(longSynth.requests.length, 4);

      // 3) 播放倍速影响目标字数：每段 120 字时
      //    0.5x 目标 300 字 -> 预取 3 条（360 字）
      //    1.0x 目标 400 字 -> 预取 4 条（480 字）
      //    2.0x 目标 600 字 -> 预取 5 条（600 字）
      final mediumParagraph = '中长段落测试文本。' * 12; // 108 字，单 chunk
      final mediumDoc = NovelReaderDocument([
        NovelReaderEntry(
          entryIndex: 0,
          entry: const NovelContentEntry(name: '', contentType: 1),
          paragraphs: List.generate(12, (_) => mediumParagraph),
        ),
      ]);

      Future<int> countRequestsForRate(
        double rate, {
        NovelTtsSettings settings = const NovelTtsSettings(),
      }) async {
        final synth = _FakeSynthesizer();
        final controller = NovelTtsController(
          synthesizer: synth,
          player: _FakeAudioPlayer(),
          mediaBridge: NovelTtsMediaBridge(supported: false),
          settings: settings.copyWith(rate: rate),
        );
        addTearDown(controller.dispose);
        await controller.start(document: mediumDoc, startItemIndex: 0);
        await Future<void>.delayed(Duration.zero);
        return synth.requests.length;
      }

      expect(await countRequestsForRate(0.5), 4); // 当前 1 + 预取 3（324 >= 300）
      expect(await countRequestsForRate(1.0), 5); // 当前 1 + 预取 4（432 >= 400）
      expect(await countRequestsForRate(2.0), 7); // 当前 1 + 预取 6（648 >= 600）

      // 只有开启分角色朗读才按三者的最快语速计算窗口。
      const voices = NovelTtsSettings(dialogueRateA: 1.5, dialogueRateB: 2);
      expect(await countRequestsForRate(1, settings: voices), 5);
      final separate = voices.copyWith(separateDialogueVoices: true);
      expect(await countRequestsForRate(1, settings: separate), 7);
      expect(
        await countRequestsForRate(
          1,
          settings: separate.copyWith(dialogueRateB: 1),
        ),
        6,
      );
    },
  );

  test(
    'starting from a new paragraph while playing stops current audio immediately',
    () async {
      final synth = _DelayedSecondSynthesizer();
      final player = _FakeAudioPlayer();
      final controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
      );
      addTearDown(controller.dispose);

      final doc = _sampleDocument();
      await controller.start(document: doc, startItemIndex: 0);
      expect(controller.status, NovelTtsStatus.playing);
      expect(player.stopCount, 0);

      // 触发从另一处开始朗读；新句尚未合成完毕时，旧音频应已立刻停止。
      final restartFuture = controller.start(document: doc, startItemIndex: 3);
      await Future<void>.delayed(Duration.zero);

      expect(player.stopCount, 1);
      expect(controller.status, NovelTtsStatus.loading);
      expect(controller.currentItemIndex, 3);

      synth.releasePending();
      await restartFuture;
      expect(controller.status, NovelTtsStatus.playing);
      expect(player.playCount, 2);
    },
  );

  test(
    'previewVoice plays specified voice/rate/pitch and toggles on repeat tap',
    () async {
      final synth = _FakeSynthesizer();
      final player = _FakeAudioPlayer();
      final controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
      );
      addTearDown(controller.dispose);

      await controller.previewVoice(
        'zh-CN-YunxiNeural',
        '单音色试听。',
        rate: 1.3,
        pitchHz: 15,
      );
      expect(controller.isPreviewPlaying, isTrue);
      expect(controller.previewVoiceId, 'zh-CN-YunxiNeural');
      expect(synth.requests.last.voice, 'zh-CN-YunxiNeural');
      expect(synth.requests.last.rate, 1.3);
      expect(synth.requests.last.pitchHz, 15);

      // 切换到另一个声音应立即停掉前一个试听并播放新声音
      await controller.previewVoice(
        'zh-CN-XiaoyiNeural',
        '切换声音试听。',
        rate: 0.9,
        pitchHz: -10,
      );
      expect(player.stopCount, 1);
      expect(controller.previewVoiceId, 'zh-CN-XiaoyiNeural');
      expect(synth.requests.last.voice, 'zh-CN-XiaoyiNeural');
      expect(synth.requests.last.rate, 0.9);
      expect(synth.requests.last.pitchHz, -10);

      // 再次点击同一声音则停止试听
      await controller.previewVoice('zh-CN-XiaoyiNeural', '切换声音试听。');
      expect(controller.isPreviewing, isFalse);
      expect(controller.previewVoiceId, isNull);
    },
  );

  test(
    'onCursorChanged reports increasing text offsets across chunks of one paragraph',
    () async {
      final synth = _FakeSynthesizer();
      final player = _FakeAudioPlayer();
      final cursors = <(int itemIndex, int textOffset)>[];
      final controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
        onCursorChanged: (anchor, itemIndex, textOffset) =>
            cursors.add((itemIndex, textOffset)),
      );
      addTearDown(controller.dispose);

      final longParagraph = List.filled(20, '这是一句足够长用于测试跨页自动翻页的轻小说正文。').join();
      final document = NovelReaderDocument([
        NovelReaderEntry(
          entryIndex: 0,
          entry: const NovelContentEntry(name: '', contentType: 1),
          paragraphs: [longParagraph, '下一段正文。'],
        ),
      ]);

      await controller.start(document: document, startItemIndex: 0);
      await Future<void>.delayed(Duration.zero);
      expect(cursors, hasLength(1));
      expect(cursors.first.$1, 0);
      expect(cursors.first.$2, 0);
      expect(controller.currentTextOffset, 0);

      player.completeCurrent();
      await Future<void>.delayed(Duration.zero);
      expect(cursors, hasLength(2));
      expect(cursors[1].$1, 0);
      expect(cursors[1].$2, greaterThan(0));
      expect(controller.currentTextOffset, cursors[1].$2);

      // 播完该段所有分句后进入下一段，偏移重置为 0
      while (controller.currentItemIndex == 0) {
        player.completeCurrent();
        await Future<void>.delayed(Duration.zero);
      }
      expect(controller.currentItemIndex, 1);
      expect(cursors.last, (1, 0));
      expect(controller.currentTextOffset, 0);
    },
  );

  test(
    'onPositionChanged advances textOffset within a single-chunk paragraph for page-boundary turns',
    () async {
      final synth = _FakeSynthesizer();
      final player = _FakeAudioPlayer()..duration = const Duration(seconds: 10);
      final cursors = <(int itemIndex, int textOffset)>[];
      final controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
        onCursorChanged: (anchor, itemIndex, textOffset) =>
            cursors.add((itemIndex, textOffset)),
      );
      addTearDown(controller.dispose);

      // 不足 240 字的单 chunk 旁白段落（例如跨在当前页底部与下一页顶部）
      final paragraph = List.filled(10, '跨页交界处的旁白内容').join();
      final document = NovelReaderDocument([
        NovelReaderEntry(
          entryIndex: 0,
          entry: const NovelContentEntry(name: '', contentType: 1),
          paragraphs: [paragraph],
        ),
      ]);

      await controller.start(document: document, startItemIndex: 0);
      await Future<void>.delayed(Duration.zero);
      expect(cursors, [(0, 0)]);

      // 播到 50% 时，偏移应推进到段落中段附近，无需等整段播完
      player.emitPosition(const Duration(seconds: 5));
      await Future<void>.delayed(Duration.zero);
      expect(controller.currentTextOffset, closeTo(paragraph.length ~/ 2, 2));
      expect(cursors.last, (0, controller.currentTextOffset));

      // 播放器位置轻微回跳时不应把偏移往回推
      final peak = controller.currentTextOffset;
      player.emitPosition(const Duration(seconds: 4));
      await Future<void>.delayed(Duration.zero);
      expect(controller.currentTextOffset, peak);

      // 播到 90% 时继续向前推进且不超过段落末字符
      player.emitPosition(const Duration(seconds: 9));
      await Future<void>.delayed(Duration.zero);
      expect(controller.currentTextOffset, greaterThan(peak));
      expect(controller.currentTextOffset, lessThan(paragraph.length));
    },
  );

  test(
    'sequential prefetch pauses on retryable failure, marks failedParagraphs, and retries on advance',
    () async {
      final doc = NovelReaderDocument([
        const NovelReaderEntry(
          entryIndex: 0,
          entry: NovelContentEntry(name: '', contentType: 1),
          paragraphs: ['第零段。', '第一段。', '第二段。', '第三段。'],
        ),
      ]);
      var failSecondOnce = true;
      final synth = _ScriptedSynthesizer((req) async {
        if (req.text == '第二段。' && failSecondOnce) {
          failSecondOnce = false;
          throw const EdgeTtsException('语音连接意外断开（code 1006）', retryable: true);
        }
        return Uint8List.fromList([1, 2, 3]);
      });
      final player = _FakeAudioPlayer();
      final controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
      );
      addTearDown(controller.dispose);

      await controller.start(document: doc, startItemIndex: 0);
      await Future<void>.delayed(Duration.zero);

      // 第零段起播 -> 第一段预取成功 -> 第二段预取失败并暂停 -> 不应预取第三段
      expect(synth.requestedTexts, ['第零段。', '第一段。', '第二段。']);
      expect(controller.readyParagraphs.value, {('', 0, 1)});
      expect(controller.failedParagraphs.value, {('', 0, 2)});

      // 播完第零段切到第一段：自动清除暂停并优先补拉第二段，成功后继续预取第三段
      player.completeCurrent();
      await Future<void>.delayed(Duration.zero);

      expect(controller.currentItemIndex, 1);
      expect(controller.failedParagraphs.value, isEmpty);
      expect(controller.readyParagraphs.value, {('', 0, 2), ('', 0, 3)});
      expect(synth.requestedTexts, ['第零段。', '第一段。', '第二段。', '第二段。', '第三段。']);
    },
  );

  test(
    'non-retryable prefetch error skips failing paragraph without blocking later paragraphs',
    () async {
      final doc = NovelReaderDocument([
        const NovelReaderEntry(
          entryIndex: 0,
          entry: NovelContentEntry(name: '', contentType: 1),
          paragraphs: ['第零段。', '非法段。', '第二段。'],
        ),
      ]);
      final synth = _ScriptedSynthesizer((req) async {
        if (req.text == '非法段。') {
          throw const EdgeTtsException(
            '语音连接意外断开（Unsupported text）',
            statusCode: 1007,
          );
        }
        return Uint8List.fromList([1, 2, 3]);
      });
      final controller = NovelTtsController(
        synthesizer: synth,
        player: _FakeAudioPlayer(),
        mediaBridge: NovelTtsMediaBridge(supported: false),
      );
      addTearDown(controller.dispose);

      await controller.start(document: doc, startItemIndex: 0);
      await Future<void>.delayed(Duration.zero);

      expect(controller.failedParagraphs.value, isEmpty);
      expect(controller.readyParagraphs.value, {('', 0, 2)});
      expect(synth.requestedTexts, ['第零段。', '非法段。', '第二段。']);
    },
  );

  test(
    'syncDocument preserves ready audio cache across prepended volume and continues prefetch',
    () async {
      final vol2Doc = NovelReaderDocument([
        const NovelReaderEntry(
          entryIndex: 0,
          entry: NovelContentEntry(name: '', contentType: 1),
          paragraphs: ['卷二段一。', '卷二段二。', '卷二段三。'],
        ),
      ]);
      final vol2 = NovelReaderVolumeDocument(
        volumeId: 'v2',
        volumeName: '卷二',
        document: vol2Doc,
      );
      final initialStack = NovelReaderStack([vol2]);
      final synth = _FakeSynthesizer();
      final player = _FakeAudioPlayer();
      final controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
      );
      addTearDown(controller.dispose);

      await controller.start(document: initialStack, startItemIndex: 0);
      await Future<void>.delayed(Duration.zero);
      expect(controller.readyParagraphs.value, {('v2', 0, 1), ('v2', 0, 2)});
      final requestsBeforeSync = synth.requests.length;

      // 在前面拼接卷一，导致卷二所有段落的 itemIndex 后移 2 位
      final vol1 = NovelReaderVolumeDocument(
        volumeId: 'v1',
        volumeName: '卷一',
        document: NovelReaderDocument([
          const NovelReaderEntry(
            entryIndex: 0,
            entry: NovelContentEntry(name: '', contentType: 1),
            paragraphs: ['卷一段一。', '卷一段二。'],
          ),
        ]),
      );
      final combined = NovelReaderStack([vol1, vol2]);
      controller.syncDocument(combined);
      await Future<void>.delayed(Duration.zero);

      expect(controller.currentItemIndex, 2);
      expect(controller.readyParagraphs.value, {('v2', 0, 1), ('v2', 0, 2)});
      expect(synth.requests.length, requestsBeforeSync);

      // 切到卷二段二时应直接命中保留下来的缓存，不再触发重新合成
      player.completeCurrent();
      await Future<void>.delayed(Duration.zero);
      expect(controller.currentItemIndex, 3);
      expect(synth.requests.length, requestsBeforeSync);
    },
  );

  test(
    'togglePlayPause while loading cancels playback, keeps prefetching while paused, and resumes from cache',
    () async {
      final firstCompleter = Completer<Uint8List>();
      var calls = 0;
      NovelTtsCancelToken? capturedToken;
      final synth = _ScriptedSynthesizer((req) {
        calls++;
        if (calls == 1) {
          capturedToken = req.cancelToken;
          return firstCompleter.future;
        }
        return Future.value(Uint8List.fromList([7, 8, 9]));
      });
      final player = _FakeAudioPlayer();
      final controller = NovelTtsController(
        synthesizer: synth,
        player: player,
        mediaBridge: NovelTtsMediaBridge(supported: false),
      );
      addTearDown(controller.dispose);

      final startFuture = controller.start(
        document: _sampleDocument(),
        startItemIndex: 1,
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.isLoading, isTrue);

      await controller.togglePlayPause();
      expect(controller.isPaused, isTrue);
      expect(capturedToken?.isCancelled, isTrue);

      // 即使旧前台合成随后完成也不应自动起播，但后台预加载会继续缓存当前句和后续段
      firstCompleter.complete(Uint8List.fromList([1, 2, 3]));
      await startFuture;
      await Future<void>.delayed(Duration.zero);
      expect(controller.isPaused, isTrue);
      expect(player.playCount, 0);
      expect(controller.readyParagraphs.value, {
        ('', 0, 1),
        ('', 0, 3),
        ('', 1, 0),
      });

      // 再次点击恢复时直接命中预加载缓存瞬间起播，无需再次合成
      final callsBeforeResume = calls;
      await controller.togglePlayPause();
      expect(controller.isPlaying, isTrue);
      expect(player.playCount, 1);
      expect(calls, callsBeforeResume);
    },
  );
}

class _ScriptedSynthesizer implements NovelTtsSynthesizer {
  _ScriptedSynthesizer(this._handler);

  final Future<Uint8List> Function(NovelTtsRequest request) _handler;
  final List<String> requestedTexts = [];

  @override
  Future<Uint8List> synthesize(NovelTtsRequest request) {
    requestedTexts.add(request.text);
    return _handler(request);
  }

  @override
  void dispose() {}
}

class _DelayedSecondSynthesizer implements NovelTtsSynthesizer {
  int _calls = 0;
  final List<Completer<Uint8List>> _pending = [];

  @override
  Future<Uint8List> synthesize(NovelTtsRequest request) {
    _calls++;
    if (_calls == 1) {
      return Future.value(Uint8List.fromList([1, 2, 3]));
    }
    final completer = Completer<Uint8List>();
    _pending.add(completer);
    return completer.future;
  }

  void releasePending() {
    for (final c in _pending) {
      if (!c.isCompleted) {
        c.complete(Uint8List.fromList([4, 5, 6]));
      }
    }
    _pending.clear();
  }

  @override
  void dispose() {}
}

class _FlakySecondRequestSynthesizer implements NovelTtsSynthesizer {
  int _calls = 0;

  @override
  Future<Uint8List> synthesize(NovelTtsRequest request) async {
    _calls++;
    if (_calls == 2) {
      throw const EdgeTtsException('语音连接意外断开', retryable: true);
    }
    return Uint8List.fromList([1, 2, 3, _calls]);
  }

  @override
  void dispose() {}
}

class _InFlightFailingPrefetchSynthesizer implements NovelTtsSynthesizer {
  _InFlightFailingPrefetchSynthesizer({required this.targetText});

  final String targetText;
  int targetCalls = 0;
  Completer<Uint8List>? _targetCompleter;

  @override
  Future<Uint8List> synthesize(NovelTtsRequest request) {
    if (request.text == targetText) {
      targetCalls++;
      if (targetCalls == 1) {
        _targetCompleter = Completer<Uint8List>();
        return _targetCompleter!.future;
      }
    }
    return Future.value(Uint8List.fromList([1, 2, 3, targetCalls]));
  }

  void failPending(Object error) {
    final completer = _targetCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.completeError(error);
    }
  }

  @override
  void dispose() {}
}
