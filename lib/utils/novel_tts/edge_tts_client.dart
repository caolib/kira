import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'edge_tts_drm.dart';
import 'novel_tts_voice.dart';

/// 语音合成请求优先级：前台当前句/试听优先于后台预取。
enum NovelTtsRequestPriority { foreground, prefetch }

/// 用于取消尚未发送或正在退避等待中的语音合成请求。
class NovelTtsCancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = <void Function()>[];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final snapshot = List<void Function()>.of(_listeners);
    _listeners.clear();
    for (final listener in snapshot) {
      listener();
    }
  }

  void addListener(void Function() listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }
}

/// 语音合成请求参数。
class NovelTtsRequest {
  const NovelTtsRequest({
    required this.text,
    this.voice = NovelTtsVoice.defaultId,
    this.rate = 1.0,
    this.pitchHz = 0,
    this.priority = NovelTtsRequestPriority.foreground,
    this.cancelToken,
  });

  final String text;
  final String voice;

  /// 语速倍率（0.5 ~ 2.0，默认 1.0）。
  final double rate;

  /// 音调偏移（-50 ~ +50 Hz，默认 0）。
  final int pitchHz;

  /// 调度优先级。
  final NovelTtsRequestPriority priority;

  /// 可选取消令牌，用于丢弃过期预取任务。
  final NovelTtsCancelToken? cancelToken;
}

/// 统一的 TTS 合成抽象，便于后续扩展离线/自定义 HTTP 引擎。
abstract interface class NovelTtsSynthesizer {
  Future<Uint8List> synthesize(NovelTtsRequest request);
  void dispose();
}

class EdgeTtsException implements Exception {
  const EdgeTtsException(
    this.message, {
    this.statusCode,
    this.cause,
    this.retryable = false,
    this.cancelled = false,
  });

  final String message;
  final int? statusCode;
  final Object? cause;
  final bool retryable;
  final bool cancelled;

  @override
  String toString() => message;
}

typedef EdgeWebSocketConnector =
    Future<WebSocket> Function(Uri uri, Map<String, dynamic> headers);

typedef EdgeClockProbe = Future<DateTime?> Function();

typedef EdgeTtsLogCallback =
    void Function(String message, Map<String, Object?> context);

class _QueuedSynthesis {
  _QueuedSynthesis(this.request, this.completer);

  final NovelTtsRequest request;
  final Completer<Uint8List> completer;
  void Function()? cancelListener;
}

/// 微软 Edge Read Aloud 在线神经语音客户端（纯 Dart WebSocket）。
class EdgeTtsClient implements NovelTtsSynthesizer {
  EdgeTtsClient({
    EdgeWebSocketConnector? connect,
    EdgeClockProbe? probeServerTime,
    DateTime Function()? now,
    Duration timeout = const Duration(seconds: 10),
    int maxRetries = 4,
    int prefetchMaxRetries = 3,
    Duration? retryBaseDelay,
    EdgeTtsLogCallback? onLog,
  }) : _customConnect = connect,
       _probeServerTime = probeServerTime ?? _defaultProbeServerTime,
       _now = now ?? (() => DateTime.now().toUtc()),
       _timeout = timeout,
       _maxRetries = maxRetries,
       _prefetchMaxRetries = prefetchMaxRetries,
       _retryBaseDelay = retryBaseDelay,
       _onLog = onLog;

  static const _foregroundBackoffSchedule = <Duration>[
    Duration(milliseconds: 300),
    Duration(milliseconds: 600),
    Duration(milliseconds: 1200),
    Duration(milliseconds: 2000),
  ];
  static const _prefetchBackoffSchedule = <Duration>[
    Duration(milliseconds: 500),
    Duration(milliseconds: 1000),
    Duration(milliseconds: 2000),
  ];

  static const trustedClientToken =
      '6A5AA1D4EAFF4E9F'
      'B37E23D68491D6F4';
  static const chromiumFullVersion = '143.0.3650.75';
  static const secMsGecVersion = '2-$chromiumFullVersion';
  static const _outputFormat = 'audio-24khz-48kbitrate-mono-mp3';
  static const _wssBase =
      'wss://speech.platform.bing.com/consumer/speech/synthesize/readaloud/edge/v1';
  static const _fallbackWssBase =
      'wss://api.msedgeservices.com/tts/cognitiveservices/websocket/v1';

  static const _idleCloseDuration = Duration(seconds: 20);

  final EdgeWebSocketConnector? _customConnect;
  final EdgeClockProbe _probeServerTime;
  final DateTime Function() _now;
  final Duration _timeout;
  final int _maxRetries;
  final int _prefetchMaxRetries;
  final Duration? _retryBaseDelay;
  final EdgeTtsLogCallback? _onLog;
  final Random _random = Random();

  HttpClient? _httpClient;
  WebSocket? _pooledSocket;
  StreamSubscription<dynamic>? _pooledSub;
  String? _pooledConnectionId;
  bool _pooledUseFallback = false;
  int _pooledRequests = 0;
  Timer? _idleTimer;

  BytesBuilder? _inFlightAudio;
  Completer<Uint8List>? _inFlightCompleter;

  final List<_QueuedSynthesis> _foregroundQueue = <_QueuedSynthesis>[];
  final List<_QueuedSynthesis> _prefetchQueue = <_QueuedSynthesis>[];
  bool _processingQueue = false;
  double _clockSkewSeconds = 0;
  bool _disposed = false;

  Future<WebSocket> _openSocket(Uri uri, Map<String, dynamic> headers) async {
    final custom = _customConnect;
    if (custom != null) {
      return custom(uri, headers);
    }
    // 清空 dart:io 默认的 "Dart/3.x" User-Agent，避免触发微软 WAF 403，
    // 并复用 HttpClient 避免高频合成时泄漏底层连接池。
    final client = _httpClient ??= (HttpClient()..userAgent = null);
    return WebSocket.connect(
      uri.toString(),
      headers: headers,
      compression: CompressionOptions.compressionOff,
      customClient: client,
    );
  }

  static Future<DateTime?> _defaultProbeServerTime() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.headUrl(
        Uri.parse('https://speech.platform.bing.com/'),
      );
      final response = await request.close();
      await response.drain<void>();
      final dateHeader = response.headers.value(HttpHeaders.dateHeader);
      if (dateHeader == null || dateHeader.isEmpty) return null;
      return HttpDate.parse(dateHeader).toUtc();
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// 计算微软 Edge TTS 所需的 Sec-MS-GEC v2 令牌（`<16 hex>-<64 hex>`）。
  static String generateSecMsGec(
    DateTime utcNow, {
    double clockSkewSeconds = 0,
  }) => EdgeTtsDrm.generateSecMsGecV2(
    utcNow,
    trustedClientToken: trustedClientToken,
    clockSkewSeconds: clockSkewSeconds,
  );

  static String formatRate(double rate) {
    final clamped = rate.clamp(0.5, 2.0);
    final percent = ((clamped - 1.0) * 100).round();
    return '${percent >= 0 ? '+' : ''}$percent%';
  }

  static String formatPitch(int pitchHz) {
    final clamped = pitchHz.clamp(-50, 50);
    return '${clamped >= 0 ? '+' : ''}${clamped}Hz';
  }

  // XML 1.0 不允许的控制字符（保留 \t 0x09、\n 0x0A、\r 0x0D），
  // 混入原文会导致 Edge TTS 服务端直接以 1007 断开连接。
  static final RegExp _invalidXmlControlChars = RegExp(
    r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]',
  );

  static String escapeXml(String text) => text
      .replaceAll(_invalidXmlControlChars, '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static String buildSsml(NovelTtsRequest request) {
    final voice = NovelTtsVoice.resolve(request.voice);
    final rate = formatRate(request.rate);
    final pitch = formatPitch(request.pitchHz);
    final escaped = escapeXml(request.text);
    return "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' "
        "xml:lang='en-US'>"
        "<voice name='${voice.ssmlName}'>"
        "<prosody pitch='$pitch' rate='$rate' volume='+0%'>$escaped</prosody>"
        '</voice></speak>';
  }

  /// 从 Edge TTS 二进制消息帧中提取音频字节；非音频帧返回 null。
  static Uint8List? extractAudioChunk(Uint8List frame) {
    if (frame.length < 2) return null;
    final headerLen = (frame[0] << 8) | frame[1];
    final bodyOffset = 2 + headerLen;
    if (bodyOffset > frame.length) return null;
    final header = ascii.decode(
      frame.sublist(2, bodyOffset),
      allowInvalid: true,
    );
    if (!header.contains('Path:audio')) return null;
    return Uint8List.sublistView(frame, bodyOffset);
  }

  Uri _buildUri(String connectionId, {bool useFallback = false}) {
    final gec = generateSecMsGec(_now(), clockSkewSeconds: _clockSkewSeconds);
    if (useFallback) {
      return Uri.parse(_fallbackWssBase).replace(
        queryParameters: {
          'Ocp-Apim-Subscription-Key': trustedClientToken,
          'Sec-MS-GEC': gec,
          'Sec-MS-GEC-Version': secMsGecVersion,
          'ConnectionId': connectionId,
        },
      );
    }
    return Uri.parse(_wssBase).replace(
      queryParameters: {
        'TrustedClientToken': trustedClientToken,
        'Sec-MS-GEC': gec,
        'Sec-MS-GEC-Version': secMsGecVersion,
        'ConnectionId': connectionId,
      },
    );
  }

  Map<String, dynamic> _buildHeaders() => {
    'Pragma': 'no-cache',
    'Cache-Control': 'no-cache',
    'Origin': 'chrome-extension://jdiccldimpdaibmpdkjnbmckianbfold',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0',
    'Accept-Encoding': 'gzip, deflate, br, zstd',
    'Accept-Language': 'en-US,en;q=0.9',
    'Cookie': 'muid=${_randomHex32().toUpperCase()};',
  };

  String _randomHex32() {
    final buffer = StringBuffer();
    for (var i = 0; i < 32; i++) {
      buffer.write(_random.nextInt(16).toRadixString(16));
    }
    return buffer.toString();
  }

  String _timestamp() {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final utc = _now().toUtc();
    String p2(int v) => v.toString().padLeft(2, '0');
    return '${weekdays[utc.weekday - 1]} ${months[utc.month - 1]} '
        '${p2(utc.day)} ${utc.year} '
        '${p2(utc.hour)}:${p2(utc.minute)}:${p2(utc.second)} '
        'GMT+0000 (Coordinated Universal Time)';
  }

  @override
  Future<Uint8List> synthesize(NovelTtsRequest request) {
    if (_disposed) {
      return Future<Uint8List>.error(const EdgeTtsException('TTS 客户端已关闭'));
    }
    if (request.cancelToken?.isCancelled ?? false) {
      return Future<Uint8List>.error(
        const EdgeTtsException('语音合成已取消', cancelled: true),
      );
    }
    if (request.text.trim().isEmpty) {
      return Future<Uint8List>.value(Uint8List(0));
    }
    // Edge Read Aloud 对并发 WebSocket 极易以 1006 强断连接，
    // 按优先级串行化请求：前台播放始终插队到后台预取之前，且过期预取可直接移出队列。
    final completer = Completer<Uint8List>();
    final entry = _QueuedSynthesis(request, completer);
    final queue = request.priority == NovelTtsRequestPriority.foreground
        ? _foregroundQueue
        : _prefetchQueue;
    queue.add(entry);

    final token = request.cancelToken;
    if (token != null) {
      void onCancel() {
        if (queue.remove(entry) && !completer.isCompleted) {
          completer.completeError(
            const EdgeTtsException('语音合成已取消', cancelled: true),
          );
        }
      }

      entry.cancelListener = onCancel;
      token.addListener(onCancel);
    }

    if (!_processingQueue) {
      _processingQueue = true;
      unawaited(_drainQueue());
    }
    return completer.future;
  }

  Future<void> _drainQueue() async {
    try {
      while (!_disposed) {
        final _QueuedSynthesis? entry;
        if (_foregroundQueue.isNotEmpty) {
          entry = _foregroundQueue.removeAt(0);
        } else if (_prefetchQueue.isNotEmpty) {
          entry = _prefetchQueue.removeAt(0);
        } else {
          break;
        }

        final listener = entry.cancelListener;
        if (listener != null) {
          entry.request.cancelToken?.removeListener(listener);
          entry.cancelListener = null;
        }
        if (entry.completer.isCompleted) continue;
        if (entry.request.cancelToken?.isCancelled ?? false) {
          entry.completer.completeError(
            const EdgeTtsException('语音合成已取消', cancelled: true),
          );
          continue;
        }

        try {
          final bytes = await _synthesizeWithRetry(entry.request);
          if (!entry.completer.isCompleted) {
            entry.completer.complete(bytes);
          }
        } catch (error, stackTrace) {
          if (!entry.completer.isCompleted) {
            entry.completer.completeError(error, stackTrace);
          }
        }
      }
    } finally {
      _processingQueue = false;
      if (!_disposed &&
          (_foregroundQueue.isNotEmpty || _prefetchQueue.isNotEmpty)) {
        _processingQueue = true;
        unawaited(_drainQueue());
      }
    }
  }

  Duration _retryDelayFor(NovelTtsRequestPriority priority, int attempt) {
    final customBase = _retryBaseDelay;
    if (customBase != null) {
      return customBase * (1 << attempt);
    }
    final schedule = priority == NovelTtsRequestPriority.foreground
        ? _foregroundBackoffSchedule
        : _prefetchBackoffSchedule;
    final index = attempt.clamp(0, schedule.length - 1);
    return schedule[index];
  }

  Future<void> _delayWithCancel(
    Duration delay,
    NovelTtsCancelToken? token,
  ) async {
    if (delay <= Duration.zero) return;
    if (token == null) {
      await Future<void>.delayed(delay);
      return;
    }
    if (token.isCancelled) {
      throw const EdgeTtsException('语音合成已取消', cancelled: true);
    }
    final completer = Completer<void>();
    Timer? timer;
    void onCancel() {
      timer?.cancel();
      if (!completer.isCompleted) {
        completer.completeError(
          const EdgeTtsException('语音合成已取消', cancelled: true),
        );
      }
    }

    token.addListener(onCancel);
    timer = Timer(delay, () {
      token.removeListener(onCancel);
      if (!completer.isCompleted) {
        completer.complete();
      }
    });
    await completer.future;
  }

  Future<Uint8List> _synthesizeWithRetry(NovelTtsRequest request) async {
    final maxRetries = request.priority == NovelTtsRequestPriority.foreground
        ? _maxRetries
        : _prefetchMaxRetries;
    final token = request.cancelToken;
    var useFallback = false;
    var calibratedClock = false;

    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      if (_disposed) {
        throw const EdgeTtsException('TTS 客户端已关闭');
      }
      if (token?.isCancelled ?? false) {
        throw const EdgeTtsException('语音合成已取消', cancelled: true);
      }
      try {
        return await _synthesizeOnce(request, useFallback: useFallback);
      } on EdgeTtsException catch (error) {
        if (_disposed) rethrow;
        if (token?.isCancelled ?? false) {
          throw const EdgeTtsException('语音合成已取消', cancelled: true);
        }
        // dart:io WebSocket 拒绝升级时固定报 "was not upgraded to websocket"，
        // 系统时钟偏差会导致 Sec-MS-GEC 403，校准一次后再切换备用端点重试。
        if (error.statusCode == HttpStatus.forbidden && !calibratedClock) {
          calibratedClock = true;
          _onLog?.call('Edge TTS 收到 403，校准时钟并切换备用端点重试', {
            'attempt': attempt + 1,
            'maxRetries': maxRetries,
            'priority': request.priority.name,
            'error': error.message,
          });
          final serverTime = await _probeServerTime();
          if (serverTime != null && !_disposed) {
            _clockSkewSeconds =
                serverTime.difference(_now().toUtc()).inMilliseconds / 1000.0;
          }
          useFallback = true;
          continue;
        }
        if (!error.retryable || attempt >= maxRetries) {
          _onLog?.call('Edge TTS 合成失败并停止重试', {
            'attempt': attempt + 1,
            'maxRetries': maxRetries,
            'priority': request.priority.name,
            'retryable': error.retryable,
            'statusCode': error.statusCode,
            'useFallback': useFallback,
            'error': error.message,
          });
          rethrow;
        }
        // 主端点连续断连/超时时交替尝试备用端点，降低单端点限流导致的反复 1006。
        if (attempt >= 1) {
          useFallback = !useFallback;
        }
        final delay = _retryDelayFor(request.priority, attempt);
        _onLog?.call('Edge TTS 合成失败，准备重试', {
          'attempt': attempt + 1,
          'maxRetries': maxRetries,
          'priority': request.priority.name,
          'statusCode': error.statusCode,
          'useFallback': useFallback,
          'delayMs': delay.inMilliseconds,
          'error': error.message,
        });
        await _delayWithCancel(delay, token);
      }
    }
    throw const EdgeTtsException('语音连接意外断开');
  }

  Future<WebSocket> _ensurePooledSocket({required bool useFallback}) async {
    _idleTimer?.cancel();
    _idleTimer = null;

    final existing = _pooledSocket;
    if (existing != null &&
        existing.readyState == WebSocket.open &&
        _pooledUseFallback == useFallback) {
      return existing;
    }

    await _closePooledSocket();
    final connectionId = _randomHex32();
    final uri = _buildUri(connectionId, useFallback: useFallback);
    WebSocket socket;
    try {
      socket = await _openSocket(uri, _buildHeaders()).timeout(_timeout);
    } on TimeoutException catch (error) {
      throw EdgeTtsException('语音服务连接超时', cause: error, retryable: true);
    } on WebSocketException catch (error) {
      final upgradeRejected =
          error.message.contains('403') ||
          error.message.contains('was not upgraded to websocket');
      throw EdgeTtsException(
        upgradeRejected ? '语音服务鉴权或握手被拒绝' : '语音服务连接失败：${error.message}',
        statusCode: upgradeRejected ? HttpStatus.forbidden : null,
        cause: error,
        retryable: !upgradeRejected,
      );
    } on SocketException catch (error) {
      throw EdgeTtsException(
        '网络连接失败：${error.message}',
        cause: error,
        retryable: true,
      );
    } catch (error) {
      throw EdgeTtsException('语音服务连接失败：$error', cause: error, retryable: true);
    }

    if (_disposed) {
      await socket.close();
      throw const EdgeTtsException('TTS 客户端已关闭');
    }

    _pooledSocket = socket;
    _pooledConnectionId = connectionId;
    _pooledUseFallback = useFallback;
    _pooledRequests = 0;

    _pooledSub = socket.listen(
      _onSocketMessage,
      onError: _onSocketError,
      onDone: () => _onSocketDone(socket),
      cancelOnError: true,
    );

    final ts = _timestamp();
    final configPayload = jsonEncode({
      'context': {
        'synthesis': {
          'audio': {
            'metadataoptions': {
              'sentenceBoundaryEnabled': 'false',
              'wordBoundaryEnabled': 'false',
            },
            'outputFormat': _outputFormat,
          },
        },
      },
    });
    socket.add(
      'X-Timestamp:$ts\r\n'
      'Content-Type:application/json; charset=utf-8\r\n'
      'Path:speech.config\r\n\r\n'
      '$configPayload\r\n',
    );
    return socket;
  }

  void _onSocketMessage(dynamic message) {
    final completer = _inFlightCompleter;
    final audio = _inFlightAudio;
    if (completer == null || completer.isCompleted || audio == null) return;

    if (message is String) {
      if (message.contains('Path:turn.end')) {
        final bytes = audio.takeBytes();
        if (bytes.isEmpty) {
          completer.completeError(
            const EdgeTtsException('未收到语音音频数据', retryable: true),
          );
        } else {
          completer.complete(bytes);
        }
      }
      return;
    }
    if (message is List<int>) {
      final bytes = message is Uint8List
          ? message
          : Uint8List.fromList(message);
      final chunk = extractAudioChunk(bytes);
      if (chunk != null && chunk.isNotEmpty) {
        audio.add(chunk);
      }
    }
  }

  void _onSocketError(Object error) {
    final completer = _inFlightCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.completeError(
        EdgeTtsException('语音接收失败：$error', cause: error, retryable: true),
      );
    }
    unawaited(_closePooledSocket());
  }

  void _onSocketDone(WebSocket socket) {
    final completer = _inFlightCompleter;
    if (identical(_pooledSocket, socket)) {
      _pooledSocket = null;
      _pooledSub = null;
      _pooledConnectionId = null;
      _pooledRequests = 0;
      _idleTimer?.cancel();
      _idleTimer = null;
    }
    // 只有收到 Path:turn.end 才算整段合成完整；未收到前连接关闭即使已有部分音频帧，
    // 也是被截断的残缺数据，必须按断连报错并走重试，避免将残缺音频标记为已就绪。
    if (completer != null && !completer.isCompleted) {
      final closeCode = socket.closeCode;
      final closeReason = socket.closeReason;
      // 1007 表示报文数据本身非法（如非法 SSML/音色），重发无意义；
      // 1008（Policy Violation）在 Edge 限流或连接复用超时时也可能出现，允许新建连接重试。
      final isClientProtocolError = closeCode == 1007;
      final String detail;
      if (closeReason != null && closeReason.isNotEmpty) {
        detail = '语音连接意外断开（$closeReason）';
      } else if (closeCode != null) {
        detail = '语音连接意外断开（code $closeCode）';
      } else {
        detail = '语音连接意外断开';
      }
      completer.completeError(
        EdgeTtsException(
          detail,
          statusCode: closeCode,
          retryable: !isClientProtocolError,
        ),
      );
    }
  }

  void _scheduleIdleClose() {
    _idleTimer?.cancel();
    if (_disposed || _pooledSocket == null) return;
    _idleTimer = Timer(_idleCloseDuration, () {
      if (_inFlightCompleter == null) {
        unawaited(_closePooledSocket());
      }
    });
  }

  Future<void> _closePooledSocket() async {
    _idleTimer?.cancel();
    _idleTimer = null;
    final sub = _pooledSub;
    final socket = _pooledSocket;
    _pooledSub = null;
    _pooledSocket = null;
    _pooledConnectionId = null;
    _pooledRequests = 0;
    try {
      await sub?.cancel();
    } catch (_) {}
    try {
      await socket?.close();
    } catch (_) {}
  }

  Future<Uint8List> _synthesizeOnce(
    NovelTtsRequest request, {
    bool useFallback = false,
  }) async {
    final socket = await _ensurePooledSocket(useFallback: useFallback);
    final requestId = _pooledRequests == 0 && _pooledConnectionId != null
        ? _pooledConnectionId!
        : _randomHex32();
    _pooledRequests++;

    final audio = BytesBuilder(copy: false);
    final completer = Completer<Uint8List>();
    _inFlightAudio = audio;
    _inFlightCompleter = completer;

    try {
      final ts = _timestamp();
      final ssml = buildSsml(request);
      socket.add(
        'X-RequestId:$requestId\r\n'
        'Content-Type:application/ssml+xml\r\n'
        'X-Timestamp:${ts}Z\r\n'
        'Path:ssml\r\n\r\n'
        '$ssml',
      );

      final bytes = await completer.future.timeout(
        _timeout,
        onTimeout: () =>
            throw const EdgeTtsException('语音合成超时', retryable: true),
      );
      _scheduleIdleClose();
      return bytes;
    } catch (_) {
      await _closePooledSocket();
      rethrow;
    } finally {
      if (identical(_inFlightCompleter, completer)) {
        _inFlightCompleter = null;
        _inFlightAudio = null;
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final queue in [_foregroundQueue, _prefetchQueue]) {
      for (final entry in queue) {
        final listener = entry.cancelListener;
        if (listener != null) {
          entry.request.cancelToken?.removeListener(listener);
          entry.cancelListener = null;
        }
        if (!entry.completer.isCompleted) {
          entry.completer.completeError(const EdgeTtsException('TTS 客户端已关闭'));
        }
      }
      queue.clear();
    }
    final completer = _inFlightCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.completeError(const EdgeTtsException('TTS 客户端已关闭'));
    }
    _inFlightCompleter = null;
    _inFlightAudio = null;
    unawaited(_closePooledSocket());
    _httpClient?.close(force: true);
    _httpClient = null;
  }
}
