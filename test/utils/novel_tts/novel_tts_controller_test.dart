import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_category.dart';
import 'package:kira/models/novel.dart';
import 'package:kira/pages/novel_reader/novel_reader_document.dart';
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
  int playCount = 0;
  int prepareCount = 0;
  Uint8List? lastPreparedBytes;
  int pauseCount = 0;
  int resumeCount = 0;
  int stopCount = 0;

  @override
  Stream<void> get onComplete => _completeController.stream;

  @override
  Future<void> playBytes(Uint8List bytes) async {
    playCount++;
  }

  @override
  Future<void> prepareNext(Uint8List bytes) async {
    prepareCount++;
    lastPreparedBytes = bytes;
  }

  @override
  Future<void> pause() async {
    pauseCount++;
  }

  @override
  Future<void> resume() async {
    resumeCount++;
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  void completeCurrent() {
    _completeController.add(null);
  }

  @override
  Future<void> dispose() async {
    await _completeController.close();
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

      // item 0 是空行但带章标题，所以 item 0 会朗读章标题，随后预合成后续可读段（item 1、3、4，跳过 item 2 纯标点）
      expect(controller.status, NovelTtsStatus.playing);
      expect(controller.currentItemIndex, 0);
      expect(player.playCount, 1);
      expect(visited, [0]);
      expect(synth.requests.length, 4);

      // 让预取微任务落入已就绪缓存，验证切句时不闪烁 loading 状态
      await Future<void>.delayed(Duration.zero);
      final statuses = <NovelTtsStatus>[];
      controller.addListener(() => statuses.add(controller.status));

      player.completeCurrent();
      await Future<void>.delayed(Duration.zero);

      expect(controller.currentItemIndex, 1);
      expect(player.playCount, 2);
      expect(visited, [0, 1]);
      expect(statuses, isNot(contains(NovelTtsStatus.loading)));
    },
  );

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
