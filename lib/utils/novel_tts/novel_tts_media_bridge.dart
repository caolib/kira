import 'dart:io' show Platform;

import 'package:flutter/services.dart';

enum NovelTtsMediaAction { play, pause, toggle, next, previous, stop, noisy }

/// Android 媒体通知栏与耳机线控桥接；非 Android 平台静默降级为 no-op。
class NovelTtsMediaBridge {
  NovelTtsMediaBridge({bool? supported})
    : _supported = supported ?? Platform.isAndroid;

  static const _channel = MethodChannel(
    'io.github.caolib.kira/novel_tts_media',
  );

  final bool _supported;
  void Function(NovelTtsMediaAction action)? _onAction;
  bool _attached = false;

  void attach(void Function(NovelTtsMediaAction action) onAction) {
    _onAction = onAction;
    if (!_supported || _attached) return;
    _attached = true;
    _channel.setMethodCallHandler(_handleCall);
  }

  void detach() {
    _onAction = null;
    if (!_attached) return;
    _attached = false;
    _channel.setMethodCallHandler(null);
  }

  Future<void> update({
    required String title,
    required String subtitle,
    required bool playing,
  }) async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>('update', {
        'title': title,
        'subtitle': subtitle,
        'playing': playing,
      });
    } on MissingPluginException {
      // 测试环境或不支持的平台静默忽略。
    } catch (_) {}
  }

  Future<void> stop() async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // 忽略。
    } catch (_) {}
  }

  Future<void> _handleCall(MethodCall call) async {
    if (call.method != 'action') return;
    final name = call.arguments as String?;
    final action = switch (name) {
      'play' => NovelTtsMediaAction.play,
      'pause' => NovelTtsMediaAction.pause,
      'toggle' => NovelTtsMediaAction.toggle,
      'next' => NovelTtsMediaAction.next,
      'previous' => NovelTtsMediaAction.previous,
      'stop' => NovelTtsMediaAction.stop,
      'noisy' => NovelTtsMediaAction.noisy,
      _ => null,
    };
    if (action != null) {
      _onAction?.call(action);
    }
  }
}
