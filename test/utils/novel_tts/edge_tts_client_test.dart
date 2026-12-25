import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/novel_reader_settings.dart';
import 'package:kira/utils/novel_tts/edge_tts_client.dart';
import 'package:kira/utils/novel_tts/novel_tts_text_splitter.dart';
import 'package:kira/utils/novel_tts/novel_tts_voice.dart';

class _FakeWebSocket extends Stream<dynamic> implements WebSocket {
  _FakeWebSocket({required this.onAdd, int? closeCode, String? closeReason})
    : _closeCode = closeCode,
      _closeReason = closeReason;

  final void Function(_FakeWebSocket socket, dynamic data) onAdd;
  final _controller = StreamController<dynamic>();
  int? _closeCode;
  String? _closeReason;
  bool closed = false;

  void emit(dynamic data) {
    if (!_controller.isClosed) {
      _controller.add(data);
    }
  }

  void closeFromServer({int? code, String? reason}) {
    closed = true;
    _closeCode = code;
    _closeReason = reason;
    if (!_controller.isClosed) {
      unawaited(_controller.close());
    }
  }

  @override
  int get readyState => closed ? WebSocket.closed : WebSocket.open;

  @override
  int? get closeCode => _closeCode;

  @override
  String? get closeReason => _closeReason;

  @override
  void add(dynamic data) => onAdd(this, data);

  @override
  Future<dynamic> close([int? code, String? reason]) async {
    closed = true;
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }

  @override
  StreamSubscription<dynamic> listen(
    void Function(dynamic event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _controller.stream.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Uint8List _audioFrame(List<int> payload) {
  final header = ascii.encode('X-RequestId:abc\r\nPath:audio\r\n');
  final frame = Uint8List(2 + header.length + payload.length);
  frame[0] = (header.length >> 8) & 0xFF;
  frame[1] = header.length & 0xFF;
  frame.setRange(2, 2 + header.length, header);
  frame.setRange(2 + header.length, frame.length, payload);
  return frame;
}

void main() {
  group('EdgeTtsClient', () {
    test(
      'generateSecMsGec produces stable v2 token (<16 hex>-<64 hex>) within 5m window',
      () {
        final t1 = DateTime.utc(2026, 5, 1, 12, 0, 10);
        final t2 = DateTime.utc(2026, 5, 1, 12, 4, 59);
        final t3 = DateTime.utc(2026, 5, 1, 12, 5);

        final g1 = EdgeTtsClient.generateSecMsGec(t1);
        final g2 = EdgeTtsClient.generateSecMsGec(t2);
        final g3 = EdgeTtsClient.generateSecMsGec(t3);

        expect(g1, matches(RegExp(r'^[0-9A-F]{16}-[0-9A-F]{64}$')));
        expect(g1, equals(g2));
        expect(g1, isNot(equals(g3)));
      },
    );

    test('generateSecMsGec respects clockSkewSeconds', () {
      final base = DateTime.utc(2026, 5, 1, 12);
      final shifted = DateTime.utc(2026, 5, 1, 12, 10);

      expect(
        EdgeTtsClient.generateSecMsGec(base, clockSkewSeconds: 600),
        equals(EdgeTtsClient.generateSecMsGec(shifted)),
      );
    });

    test('formatRate and formatPitch clamp and format with sign', () {
      expect(EdgeTtsClient.formatRate(1.0), '+0%');
      expect(EdgeTtsClient.formatRate(1.25), '+25%');
      expect(EdgeTtsClient.formatRate(0.75), '-25%');
      expect(EdgeTtsClient.formatRate(3.0), '+100%');
      expect(EdgeTtsClient.formatRate(0.1), '-50%');

      expect(EdgeTtsClient.formatPitch(0), '+0Hz');
      expect(EdgeTtsClient.formatPitch(15), '+15Hz');
      expect(EdgeTtsClient.formatPitch(-20), '-20Hz');
      expect(EdgeTtsClient.formatPitch(99), '+50Hz');
      expect(EdgeTtsClient.formatPitch(-99), '-50Hz');
    });

    test('buildSsml escapes XML special characters', () {
      final ssml = EdgeTtsClient.buildSsml(
        const NovelTtsRequest(
          text: '「A & B < C > "D" \'E\'」',
          rate: 1.2,
          pitchHz: -5,
        ),
      );
      expect(
        ssml,
        contains(
          "voice name='Microsoft Server Speech Text to Speech Voice "
          "(zh-CN, XiaoxiaoNeural)'",
        ),
      );
      expect(ssml, contains("rate='+20%'"));
      expect(ssml, contains("pitch='-5Hz'"));
      expect(
        ssml,
        contains('「A &amp; B &lt; C &gt; &quot;D&quot; &apos;E&apos;」'),
      );
    });

    test('escapeXml strips invalid XML 1.0 control characters', () {
      const raw = '你好\x00世界\x08\x0B\x0C\x1F\x7F\t下一行\n结束';
      expect(EdgeTtsClient.escapeXml(raw), '你好世界\t下一行\n结束');
    });

    test(
      'extractAudioChunk parses Path:audio binary frames and ignores others',
      () {
        final header = ascii.encode('X-RequestId:abc\r\nPath:audio\r\n');
        final payload = Uint8List.fromList([0xFF, 0xFB, 0x90, 0x64]);
        final frame = Uint8List(2 + header.length + payload.length);
        frame[0] = (header.length >> 8) & 0xFF;
        frame[1] = header.length & 0xFF;
        frame.setRange(2, 2 + header.length, header);
        frame.setRange(2 + header.length, frame.length, payload);

        expect(EdgeTtsClient.extractAudioChunk(frame), equals(payload));

        final otherHeader = ascii.encode('Path:turn.start\r\n');
        final otherFrame = Uint8List(2 + otherHeader.length + 2);
        otherFrame[1] = otherHeader.length;
        otherFrame.setRange(2, 2 + otherHeader.length, otherHeader);
        expect(EdgeTtsClient.extractAudioChunk(otherFrame), isNull);
      },
    );

    test('NovelTtsVoice.ssmlName formats standard and dialect voices', () {
      expect(
        NovelTtsVoice.resolve('zh-CN-XiaoxiaoNeural').ssmlName,
        'Microsoft Server Speech Text to Speech Voice (zh-CN, XiaoxiaoNeural)',
      );
      expect(
        NovelTtsVoice.resolve('zh-CN-liaoning-XiaobeiNeural').ssmlName,
        'Microsoft Server Speech Text to Speech Voice '
        '(zh-CN-liaoning, XiaobeiNeural)',
      );
      expect(
        NovelTtsVoice.resolve('zh-CN-shaanxi-XiaoniNeural').ssmlName,
        'Microsoft Server Speech Text to Speech Voice '
        '(zh-CN-shaanxi, XiaoniNeural)',
      );
    });

    test('retries transient unexpected close (1006) up to 3 times', () async {
      var attempts = 0;
      final client = EdgeTtsClient(
        retryBaseDelay: Duration.zero,
        connect: (uri, headers) async {
          attempts++;
          final currentAttempt = attempts;
          return _FakeWebSocket(
            onAdd: (socket, data) {
              if (data is String && data.contains('Path:ssml')) {
                if (currentAttempt <= 3) {
                  socket.closeFromServer(code: 1006);
                } else {
                  socket.emit(_audioFrame([0xFF, 0xFB, 0x90, 0x64]));
                  socket.emit('Path:turn.end\r\n');
                }
              }
            },
          );
        },
      );
      addTearDown(client.dispose);

      final bytes = await client.synthesize(const NovelTtsRequest(text: '测试'));
      expect(attempts, 4);
      expect(bytes, equals(Uint8List.fromList([0xFF, 0xFB, 0x90, 0x64])));
    });

    test('does not retry on protocol error (1007)', () async {
      var attempts = 0;
      final client = EdgeTtsClient(
        retryBaseDelay: Duration.zero,
        connect: (uri, headers) async {
          attempts++;
          return _FakeWebSocket(
            onAdd: (socket, data) {
              if (data is String && data.contains('Path:ssml')) {
                socket.closeFromServer(code: 1007, reason: 'Unsupported voice');
              }
            },
          );
        },
      );
      addTearDown(client.dispose);

      await expectLater(
        client.synthesize(const NovelTtsRequest(text: '测试')),
        throwsA(isA<EdgeTtsException>()),
      );
      expect(attempts, 1);
    });

    test(
      'retries on policy violation close (1008) and emits retry logs',
      () async {
        var attempts = 0;
        final logs = <(String, Map<String, Object?>)>[];
        final client = EdgeTtsClient(
          retryBaseDelay: Duration.zero,
          onLog: (message, context) => logs.add((message, context)),
          connect: (uri, headers) async {
            attempts++;
            final currentAttempt = attempts;
            return _FakeWebSocket(
              onAdd: (socket, data) {
                if (data is String && data.contains('Path:ssml')) {
                  if (currentAttempt == 1) {
                    socket.closeFromServer(code: 1008);
                  } else {
                    socket.emit(_audioFrame([9, 8, 7]));
                    socket.emit('Path:turn.end\r\n');
                  }
                }
              },
            );
          },
        );
        addTearDown(client.dispose);

        final bytes = await client.synthesize(
          const NovelTtsRequest(text: '测试'),
        );
        expect(attempts, 2);
        expect(bytes, equals(Uint8List.fromList([9, 8, 7])));
        expect(logs, hasLength(1));
        expect(logs.single.$2['statusCode'], 1008);
        expect(logs.single.$2['attempt'], 1);
      },
    );

    test(
      'includes closeCode in error message when closeReason is absent',
      () async {
        final client = EdgeTtsClient(
          maxRetries: 1,
          retryBaseDelay: Duration.zero,
          connect: (uri, headers) async => _FakeWebSocket(
            onAdd: (socket, data) {
              if (data is String && data.contains('Path:ssml')) {
                socket.closeFromServer(code: 1006);
              }
            },
          ),
        );
        addTearDown(client.dispose);

        await expectLater(
          client.synthesize(const NovelTtsRequest(text: '测试')),
          throwsA(
            isA<EdgeTtsException>()
                .having((e) => e.statusCode, 'statusCode', 1006)
                .having((e) => e.message, 'message', contains('code 1006')),
          ),
        );
      },
    );

    test(
      'retries instead of returning partial audio when closed before turn.end',
      () async {
        var attempts = 0;
        final client = EdgeTtsClient(
          retryBaseDelay: Duration.zero,
          connect: (uri, headers) async {
            attempts++;
            final currentAttempt = attempts;
            return _FakeWebSocket(
              onAdd: (socket, data) {
                if (data is String && data.contains('Path:ssml')) {
                  if (currentAttempt == 1) {
                    // 仅收到部分音频帧即断连，未收到 Path:turn.end
                    socket.emit(_audioFrame([1, 2]));
                    socket.closeFromServer(code: 1006);
                  } else {
                    socket.emit(_audioFrame([1, 2, 3, 4]));
                    socket.emit('Path:turn.end\r\n');
                  }
                }
              },
            );
          },
        );
        addTearDown(client.dispose);

        final bytes = await client.synthesize(
          const NovelTtsRequest(text: '测试'),
        );
        expect(attempts, 2);
        expect(bytes, equals(Uint8List.fromList([1, 2, 3, 4])));
      },
    );

    test('serializes concurrent requests and reuses pooled socket', () async {
      var connectCalls = 0;
      var active = 0;
      var maxActive = 0;
      final client = EdgeTtsClient(
        retryBaseDelay: Duration.zero,
        connect: (uri, headers) async {
          connectCalls++;
          return _FakeWebSocket(
            onAdd: (socket, data) {
              if (data is String && data.contains('Path:ssml')) {
                active++;
                if (active > maxActive) maxActive = active;
                Future<void>.delayed(const Duration(milliseconds: 10), () {
                  active--;
                  socket.emit(_audioFrame([1, 2, 3]));
                  socket.emit('Path:turn.end\r\n');
                });
              }
            },
          );
        },
      );
      addTearDown(client.dispose);

      final results = await Future.wait([
        client.synthesize(const NovelTtsRequest(text: '第一句')),
        client.synthesize(const NovelTtsRequest(text: '第二句')),
        client.synthesize(const NovelTtsRequest(text: '第三句')),
      ]);
      expect(results.length, 3);
      expect(maxActive, 1);
      expect(connectCalls, 1);
    });

    test(
      'prioritizes foreground requests ahead of queued prefetch and honors cancelToken',
      () async {
        final order = <String>[];
        final firstGate = Completer<void>();
        final client = EdgeTtsClient(
          retryBaseDelay: Duration.zero,
          connect: (uri, headers) async => _FakeWebSocket(
            onAdd: (socket, data) {
              if (data is String && data.contains('Path:ssml')) {
                final match = RegExp(r'>([^<]+)</prosody>').firstMatch(data);
                final text = match?.group(1) ?? '';
                order.add(text);
                if (text == '进行中') {
                  unawaited(
                    firstGate.future.then((_) {
                      socket.emit(_audioFrame([1]));
                      socket.emit('Path:turn.end\r\n');
                    }),
                  );
                } else {
                  socket.emit(_audioFrame([2]));
                  socket.emit('Path:turn.end\r\n');
                }
              }
            },
          ),
        );
        addTearDown(client.dispose);

        final cancelToken = NovelTtsCancelToken();
        final inFlight = client.synthesize(
          const NovelTtsRequest(
            text: '进行中',
            priority: NovelTtsRequestPriority.prefetch,
          ),
        );
        final cancelledPrefetch = client.synthesize(
          NovelTtsRequest(
            text: '被取消预取',
            priority: NovelTtsRequestPriority.prefetch,
            cancelToken: cancelToken,
          ),
        );
        final keptPrefetch = client.synthesize(
          const NovelTtsRequest(
            text: '保留预取',
            priority: NovelTtsRequestPriority.prefetch,
          ),
        );
        final foreground = client.synthesize(
          const NovelTtsRequest(text: '前台插队'),
        );

        cancelToken.cancel();
        await expectLater(
          cancelledPrefetch,
          throwsA(
            isA<EdgeTtsException>().having(
              (e) => e.cancelled,
              'cancelled',
              true,
            ),
          ),
        );

        firstGate.complete();
        await Future.wait([inFlight, keptPrefetch, foreground]);
        expect(order, ['进行中', '前台插队', '保留预取']);
      },
    );

    test(
      'switches to fallback endpoint after repeated 1006 disconnects and uses separate prefetch retry budget',
      () async {
        final hosts = <String>[];
        final client = EdgeTtsClient(
          retryBaseDelay: Duration.zero,
          connect: (uri, headers) async {
            hosts.add(uri.host);
            return _FakeWebSocket(
              onAdd: (socket, data) {
                if (data is String && data.contains('Path:ssml')) {
                  socket.closeFromServer(code: 1006);
                }
              },
            );
          },
        );
        addTearDown(client.dispose);

        await expectLater(
          client.synthesize(
            const NovelTtsRequest(
              text: '后台预取',
              priority: NovelTtsRequestPriority.prefetch,
            ),
          ),
          throwsA(isA<EdgeTtsException>()),
        );
        // 后台默认 1 次首次 + 3 次重试 = 4 次，且从第 3 次尝试起切到备用端点
        expect(hosts.length, 4);
        expect(hosts, contains('speech.platform.bing.com'));
        expect(hosts, contains('api.msedgeservices.com'));
      },
    );
  });

  group('NovelTtsTextSplitter', () {
    test('filters blank lines and pure punctuation', () {
      expect(NovelTtsTextSplitter.split(''), isEmpty);
      expect(NovelTtsTextSplitter.split('   \t\n  '), isEmpty);
      expect(NovelTtsTextSplitter.split('——————'), isEmpty);
      expect(NovelTtsTextSplitter.split('……！？'), isEmpty);
    });

    test('splits long paragraph along sentence punctuation', () {
      const longText =
          '第一句很长的话在这里结束。第二句同样很长的话也在这里结束！'
          '第三句继续讲述故事的发展，包含一些逗号停顿，然后顺利收尾。';
      final chunks = NovelTtsTextSplitter.split(longText, maxLength: 32);
      expect(chunks.length, greaterThanOrEqualTo(2));
      for (final chunk in chunks) {
        expect(chunk.length, lessThanOrEqualTo(32));
        expect(chunk.trim(), isNotEmpty);
      }
      expect(chunks.join(), equals(longText));
    });

    test('isStandaloneDialogue matches only full-line dialogue quotes', () {
      expect(NovelTtsTextSplitter.isStandaloneDialogue('「你好。」'), isTrue);
      expect(NovelTtsTextSplitter.isStandaloneDialogue('  『我也很好』  '), isTrue);
      expect(
        NovelTtsTextSplitter.isStandaloneDialogue('「他刚才说『没问题』呢。」'),
        isTrue,
      );

      final allQuotes = NovelDialogueQuotes.defaults
          .withQuote(NovelDialogueQuote.curlyDouble, true)
          .withQuote(NovelDialogueQuote.straightDouble, true);
      expect(
        NovelTtsTextSplitter.isStandaloneDialogue('“早上好”', quotes: allQuotes),
        isTrue,
      );
      expect(
        NovelTtsTextSplitter.isStandaloneDialogue('"Hello"', quotes: allQuotes),
        isTrue,
      );

      // Quotes embedded in narration must be treated as narration.
      expect(NovelTtsTextSplitter.isStandaloneDialogue('她说：「你好。」'), isFalse);
      expect(NovelTtsTextSplitter.isStandaloneDialogue('「你好。」她说道。'), isFalse);
      expect(
        NovelTtsTextSplitter.isStandaloneDialogue('「第一句」中间有旁白「第二句」'),
        isFalse,
      );
      expect(NovelTtsTextSplitter.isStandaloneDialogue('「」'), isFalse);
      expect(NovelTtsTextSplitter.isStandaloneDialogue('这是一段普通旁白。'), isFalse);

      // Respects disabled quote pairs in NovelDialogueQuotes.
      expect(
        NovelTtsTextSplitter.isStandaloneDialogue(
          '「你好。」',
          quotes: NovelDialogueQuotes.defaults.withQuote(
            NovelDialogueQuote.corner,
            false,
          ),
        ),
        isFalse,
      );
      expect(
        NovelTtsTextSplitter.isStandaloneDialogue(
          '「你好。」',
          quotes: NovelDialogueQuotes.none,
        ),
        isFalse,
      );
    });
  });
}
