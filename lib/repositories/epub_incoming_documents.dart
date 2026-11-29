import 'dart:async';

import 'package:flutter/services.dart';

import 'epub_library.dart';

/// Drains transient OS documents on startup and on subsequent file-open events.
/// The native side owns URI permissions; Dart receives only a staged filename.
class EpubIncomingDocuments {
  EpubIncomingDocuments({
    required this.library,
    required this.onImported,
    required this.onOpened,
    required this.onError,
    this.channel = const MethodChannel('io.github.caolib.kira/epub_source'),
  });

  final EpubLibrary library;
  final void Function(EpubBook) onImported;
  final void Function(EpubBook) onOpened;
  final void Function(Object, StackTrace) onError;
  final MethodChannel channel;

  bool _active = false;
  bool _draining = false;
  bool _requested = false;

  Future<void> start() async {
    if (_active) return;
    _active = true;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'incomingAvailable') unawaited(_requestDrain());
    });
    await _requestDrain();
  }

  void dispose() {
    _active = false;
    channel.setMethodCallHandler(null);
  }

  Future<void> _requestDrain() async {
    _requested = true;
    if (_draining) return;
    _draining = true;
    try {
      while (_active && _requested) {
        _requested = false;
        final count = await channel.invokeMethod<int>('incomingCount') ?? 0;
        EpubBook? latest;
        for (var index = 0; _active && index < count; index++) {
          var requestedStage = false;
          try {
            final book = await library.importStaged((path, limit) {
              if (!_active) return Future.value();
              requestedStage = true;
              return channel.invokeMethod<String>('stageIncoming', {
                'path': path,
                'limit': limit,
              });
            });
            if (_active && book != null) {
              onImported(book);
              latest = book;
            }
          } catch (error, stack) {
            if (_active) onError(error, stack);
            // An app storage failure before staging leaves the native queue intact.
            if (!requestedStage) break;
          }
        }
        if (_active && latest != null) onOpened(latest);
      }
    } catch (error, stack) {
      if (_active) onError(error, stack);
    } finally {
      _draining = false;
    }
  }
}
