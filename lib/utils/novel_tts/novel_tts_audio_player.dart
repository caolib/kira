import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

/// 音频播放抽象，便于控制器单元测试注入假播放器。
abstract interface class NovelTtsAudioPlayer {
  Stream<void> get onComplete;
  Stream<Duration> get onPositionChanged;
  Future<void> playBytes(Uint8List bytes, {Duration? position});
  Future<Duration?> getCurrentPosition();
  Future<Duration?> getDuration();

  /// 提前预加载下一段音频，减少段间切换的解码与缓冲停顿。
  Future<void> prepareNext(Uint8List bytes);
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> dispose();
}

/// 基于 audioplayers 的双实例乒乓预加载播放器（Android/iOS/Windows/macOS/Linux）。
///
/// 播放当前段时，利用空闲实例在后台提前完成下一段的 `setSource` + `prepare`，
/// 切段时直接切换实例并 `resume`，消除单实例冷加载带来的段间停顿。
class AudioplayersNovelTtsPlayer implements NovelTtsAudioPlayer {
  AudioplayersNovelTtsPlayer() : _players = [AudioPlayer(), AudioPlayer()] {
    for (var i = 0; i < _players.length; i++) {
      _configureAudioContext(_players[i]);
      final index = i;
      _completeSubs.add(
        _players[i].onPlayerComplete.listen((_) {
          if (!_disposed && _activeIndex == index) {
            _completeController.add(null);
          }
        }),
      );
      _positionSubs.add(
        _players[i].onPositionChanged.listen((position) {
          if (!_disposed && _activeIndex == index) {
            _positionController.add(position);
          }
        }),
      );
    }
  }

  final List<AudioPlayer> _players;
  final List<StreamSubscription<void>> _completeSubs = [];
  final List<StreamSubscription<Duration>> _positionSubs = [];
  final StreamController<void> _completeController =
      StreamController<void>.broadcast();
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();

  int _activeIndex = 0;
  bool _disposed = false;

  Uint8List? _preparedBytes;
  int _prepareToken = 0;
  bool _preparedReady = false;
  Future<void>? _prepareFuture;

  AudioPlayer get _activePlayer => _players[_activeIndex];
  int get _standbyIndex => 1 - _activeIndex;
  AudioPlayer get _standbyPlayer => _players[_standbyIndex];

  void _configureAudioContext(AudioPlayer player) {
    unawaited(
      player
          .setAudioContext(
            AudioContext(
              android: const AudioContextAndroid(
                stayAwake: true,
                contentType: AndroidContentType.speech,
              ),
              iOS: AudioContextIOS(),
            ),
          )
          .catchError((_) {}),
    );
  }

  void _invalidatePrepared() {
    _prepareToken++;
    _preparedBytes = null;
    _preparedReady = false;
    _prepareFuture = null;
  }

  @override
  Stream<void> get onComplete => _completeController.stream;

  @override
  Stream<Duration> get onPositionChanged => _positionController.stream;

  @override
  Future<void> prepareNext(Uint8List bytes) async {
    if (_disposed || bytes.isEmpty) return;
    if (identical(bytes, _preparedBytes)) return;

    final token = ++_prepareToken;
    _preparedBytes = bytes;
    _preparedReady = false;
    final standby = _standbyPlayer;

    final future = standby
        .setSource(BytesSource(bytes, mimeType: 'audio/mpeg'))
        .then((_) {
          if (!_disposed && token == _prepareToken) {
            _preparedReady = true;
          }
        })
        .catchError((Object _) {
          if (!_disposed && token == _prepareToken) {
            _preparedBytes = null;
            _preparedReady = false;
            _prepareFuture = null;
          }
        });
    _prepareFuture = future;
    await future;
  }

  @override
  Future<void> playBytes(Uint8List bytes, {Duration? position}) async {
    if (_disposed) return;

    if (position == null && identical(bytes, _preparedBytes)) {
      final token = _prepareToken;
      final pending = _prepareFuture;
      if (!_preparedReady && pending != null) {
        await pending;
      }
      if (_disposed || token != _prepareToken) return;
      if (identical(bytes, _preparedBytes) && _preparedReady) {
        final previous = _activePlayer;
        _activeIndex = _standbyIndex;
        _invalidatePrepared();
        await _activePlayer.resume();
        if (previous.state == PlayerState.playing ||
            previous.state == PlayerState.paused) {
          unawaited(previous.stop().catchError((_) {}));
        }
        return;
      }
    }

    _invalidatePrepared();
    await _activePlayer.play(
      BytesSource(bytes, mimeType: 'audio/mpeg'),
      position: position,
    );
  }

  @override
  Future<Duration?> getCurrentPosition() => _activePlayer.getCurrentPosition();

  @override
  Future<Duration?> getDuration() => _activePlayer.getDuration();

  @override
  Future<void> pause() => _activePlayer.pause();

  @override
  Future<void> resume() => _activePlayer.resume();

  @override
  Future<void> stop() async {
    _invalidatePrepared();
    await Future.wait([
      for (final player in _players) player.stop().catchError((_) {}),
    ]);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _invalidatePrepared();
    for (final sub in _completeSubs) {
      await sub.cancel();
    }
    _completeSubs.clear();
    for (final sub in _positionSubs) {
      await sub.cancel();
    }
    _positionSubs.clear();
    await _completeController.close();
    await _positionController.close();
    await Future.wait([
      for (final player in _players) player.dispose().catchError((_) {}),
    ]);
  }
}
