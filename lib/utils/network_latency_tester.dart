import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../api/network/hot_node_selector.dart';
import '../api/network/network_api.dart';
import '../api/network_defaults.dart';
import '../models/network_proxy_types.dart';
import '../models/network_settings.dart';
import 'app_logger.dart';
import 'network_proxy.dart';

/// 同一网络环境下，真实请求按需探测、手动测速与定时任务共用一次连接测试。
class NetworkLatencyTester extends ChangeNotifier {
  final NetworkApi api;
  final NetworkSettings settings;
  late final HotNodeSelector nodes = api.nodes;
  final _running = <Future<void>>{};
  Future<void>? _inFlight;
  bool _hasIndependentRequest = false;
  bool _disposed = false;
  bool _suspended = false;
  final Map<String, int?> _latencies = {};
  final Set<String> _pending = {};
  StreamSubscription<List<ConnectivityResult>>? _connectivity;
  Set<ConnectivityResult>? _network;
  late Object _proxy;

  NetworkLatencyTester({required this.api, required this.settings}) {
    _proxy = _effectiveProxy;
    settings.addListener(_settingsChanged);
    NetworkProxy.systemChanges.addListener(_settingsChanged);
    nodes.onDemand = _onDemand;
    nodes.probeIfNeeded();
  }

  bool get busy => _inFlight != null;
  Map<String, int?> get latencies => _latencies;
  Set<String> get pendingHosts => _pending;

  Object get _effectiveProxy => switch (settings.proxyMode) {
    NetworkProxyMode.direct => settings.proxyMode,
    NetworkProxyMode.system => (
      settings.proxyMode,
      NetworkProxy.systemProxy?.findProxyRule,
    ),
    NetworkProxyMode.manual => (
      settings.proxyMode,
      settings.proxyType,
      settings.proxyHost,
      settings.proxyPort,
    ),
  };

  void watchConnectivity({Stream<List<ConnectivityResult>>? changes}) {
    if (_connectivity != null) return;
    _connectivity = (changes ?? Connectivity().onConnectivityChanged).listen((
      value,
    ) {
      final next = value.toSet();
      final previous = _network;
      _network = next;
      if (previous != null && !setEquals(previous, next)) _reset();
    }, onError: _connectivityError);
    if (changes == null) unawaited(_readInitialNetwork());
  }

  // 不依赖平台在订阅时主动推送初值，也不让迟到的查询覆盖更新的事件。
  Future<void> _readInitialNetwork() async {
    try {
      final initial = await Connectivity().checkConnectivity();
      if (!_disposed) _network ??= initial.toSet();
    } catch (error, stack) {
      _connectivityError(error, stack);
    }
  }

  void _connectivityError(Object error, StackTrace stack) {
    unawaited(
      AppLogger.instance.recordWarning(
        error,
        stackTrace: stack,
        source: 'network.connectivity',
      ),
    );
  }

  void _settingsChanged() {
    final proxy = _effectiveProxy;
    if (_proxy != proxy) {
      _proxy = proxy;
      _reset();
    } else {
      nodes.refresh();
    }
  }

  void _reset() {
    _inFlight = null;
    _latencies.clear();
    _pending.clear();
    nodes.resetEnvironment();
    notifyListeners();
  }

  void _onDemand() {
    unawaited(
      testAndSelect().catchError((Object error, StackTrace stack) {
        // 后台探测没有调用方展示错误，手动和定时测速由各自入口记录。
        return AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'network.on_demand',
        );
      }),
    );
  }

  Future<void> testAndSelect({bool Function()? shouldApply}) {
    if (_suspended || _disposed) return Future.value();
    if (_inFlight case final running?) {
      // 关闭定时开关只撤销定时任务，不撤销合并到这一轮的手动或按需测速。
      if (shouldApply == null) _hasIndependentRequest = true;
      return running;
    }
    _hasIndependentRequest = shouldApply == null;
    final environment = nodes.environment;
    final revision = settings.selectionRevision;
    final started = {for (final host in hotApiHosts) host: nodes.begin(host)};
    bool current() =>
        !_disposed && !_suspended && environment == nodes.environment;
    late final Future<void> task;
    task =
        Future<void>.microtask(() async {
          if (!current()) return;
          _latencies.clear();
          _pending.addAll(hotApiHosts);
          notifyListeners();
          final results = await api.testNodeLatency(
            onHostResult: (host, latency) {
              if (!current() || !_pending.remove(host)) return;
              _latencies[host] = latency;
              notifyListeners();
            },
          );
          if (!current()) return;
          _latencies.addAll(results);
          if (revision == settings.selectionRevision &&
              (_hasIndependentRequest || (shouldApply?.call() ?? true))) {
            nodes.applyProbes(results, started: started);
          }
        }).whenComplete(() {
          _running.remove(task);
          if (!identical(task, _inFlight)) return;
          _inFlight = null;
          _pending.clear();
          if (!_disposed) notifyListeners();
        });
    _running.add(task);
    return _inFlight = task;
  }

  Future<void> pauseForRestore() async {
    _suspended = true;
    nodes.onDemand = null;
    await Future.wait(_running.toList());
  }

  void resumeAfterRestore() {
    _suspended = false;
    _settingsChanged();
    nodes.onDemand = _onDemand;
    nodes.probeIfNeeded();
  }

  @override
  void dispose() {
    _disposed = true;
    if (nodes.onDemand == _onDemand) nodes.onDemand = null;
    settings.removeListener(_settingsChanged);
    NetworkProxy.systemChanges.removeListener(_settingsChanged);
    unawaited(_connectivity?.cancel());
    super.dispose();
  }
}
