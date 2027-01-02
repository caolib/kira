import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/network_settings.dart';
import '../../utils/app_logger.dart';
import '../../utils/app_storage.dart';
import '../network_defaults.dart';

part 'hot_node_trials.dart';

class _Health {
  int? probeMs;
  double? responseMs;
  int failures = 0;
  DateTime? retryAt;
  bool apiFailure = false;
  int revision = 0;
  int lastFailureRevision = 0;

  bool cooling(DateTime now) => retryAt?.isAfter(now) ?? false;

  void fail(DateTime now, {required bool api}) {
    apiFailure |= api;
    responseMs = null;
    final seconds = switch (++failures) {
      1 => 30,
      2 => 60,
      _ => 300,
    };
    retryAt = now.add(Duration(seconds: seconds));
  }

  void recover() {
    failures = 0;
    retryAt = null;
    apiFailure = false;
  }
}

typedef HotAttempt = ({
  String host,
  int revision,
  int selection,
  int environment,
  HotReadKind? kind,
  double? baseline,
});

/// 热辣请求、登录预览与测速共用。用户指定的节点始终只读；备用只存在内存中。
class HotNodeSelector extends ChangeNotifier {
  HotNodeSelector(this.settings, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const cacheKey = 'hot_api_last_host';
  final NetworkSettings settings;
  final DateTime Function() _now;
  final _health = {for (final host in hotApiHosts) host: _Health()};
  String _primary = defaultHotApiHost;
  String? _published;
  int _environment = 0;
  int get environment => _environment;
  bool _needsProbe = true;
  bool _used = false;
  VoidCallback? onDemand;
  AppPersistentCache? _cache;
  String? _saved;
  static const _window = Duration(minutes: 5);
  final _trends = <HotReadKind, _ReadTrend>{};
  HotAttempt? _trial;
  DateTime? _protectedUntil;
  DateTime? _lastProbe;
  DateTime? _lastProbeRequest;
  bool _established = false;
  late int _selection = settings.selectionRevision;

  /// 只在启动时读取本机缓存；测试构造的独立传输层不会访问磁盘。
  Future<void> restore({AppPersistentCache? cache}) async {
    _cache = cache ?? AppStorage.cache;
    final generation = _environment;
    try {
      final host = await _cache!.getAs<String>(cacheKey);
      if (generation != _environment ||
          _used ||
          host == null ||
          !hotApiHosts.contains(host)) {
        return;
      }
      _primary = host;
      _saved = host;
      _established = true;
      _needsProbe = false;
      refresh();
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'network.node_cache',
        ),
      );
    }
  }

  Future<void> _save(String? host) async {
    final cache = _cache;
    if (cache == null || _saved == host) return;
    _saved = host;
    try {
      if (host == null) {
        await cache.remove(cacheKey);
      } else {
        await cache.put(cacheKey, host, ttl: const Duration(days: 1));
      }
    } catch (error, stack) {
      if (_saved == host) _saved = null;
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'network.node_cache',
        ),
      );
    }
  }

  void resetEnvironment() {
    _environment++;
    _clearTrends();
    _lastProbe = null;
    _lastProbeRequest = null;
    _established = false;
    _needsProbe = true;
    _used = false;
    for (final host in hotApiHosts) {
      _health[host] = _Health();
    }
    unawaited(_save(null));
    refresh();
  }

  String? get _fixed => settings.selectionMode == NetworkSelectionMode.fixedNode
      ? settings.fixedNodeHost
      : null;

  String get current {
    final fixed = _fixed;
    final now = _now();
    if (fixed != null && _health[fixed]?.cooling(now) == false) return fixed;
    if (!_health[_primary]!.cooling(now)) return _primary;
    // 一度全部不可用后，可能有其他节点先结束冷却。
    return _available(now).firstOrNull ?? _primary;
  }

  void _clearTrends() {
    _trends.clear();
    _trial = null;
    _protectedUntil = null;
  }

  void refresh() {
    if (_selection != settings.selectionRevision) {
      _selection = settings.selectionRevision;
      _clearTrends();
    }
    final host = current;
    if (_published == host) return;
    _published = host;
    notifyListeners();
  }

  /// 早于 Provider 初始化启动的下载也能在测速器就绪后补测。
  void probeIfNeeded() {
    if (!_used || !_needsProbe || onDemand == null) return;
    _needsProbe = false;
    _lastProbeRequest = _now();
    onDemand!();
  }

  String _prepareRequest() {
    _used = true;
    probeIfNeeded();
    refresh();
    return current;
  }

  List<String> requestHosts({bool includeCooling = false}) {
    final first = _prepareRequest();
    final now = _now();
    final rest = hotApiHosts.where((h) => h != first && h != _primary).toList()
      ..sort(_compare);
    // 固定节点失败时，本次重试和后续请求应使用同一个备用节点。
    if (first != _primary) rest.insert(0, _primary);
    final ready = rest.where((h) => !_health[h]!.cooling(now));
    return [
      first,
      ...ready,
      if (includeCooling || (ready.isEmpty && _health[first]!.cooling(now)))
        ...rest.where((h) => _health[h]!.cooling(now)),
    ];
  }

  // 同类数据才比较耗时，未知节点排在已验证的备选之后。
  int _compare(String a, String b) {
    final left = _health[a]!;
    final right = _health[b]!;
    final byFailures = left.failures.compareTo(right.failures);
    if (byFailures != 0) return byFailures;
    final byResponse = (left.responseMs ?? double.infinity).compareTo(
      right.responseMs ?? double.infinity,
    );
    if (byResponse != 0) return byResponse;
    final byProbe = (left.probeMs ?? double.infinity).compareTo(
      right.probeMs ?? double.infinity,
    );
    return byProbe != 0
        ? byProbe
        : hotApiHosts.indexOf(a).compareTo(hotApiHosts.indexOf(b));
  }

  List<String> _available(DateTime now) =>
      hotApiHosts.where((h) => !_health[h]!.cooling(now)).toList()
        ..sort(_compare);

  void _select({bool probed = false}) {
    final now = _now();
    final active = _health[_primary]!;
    if (active.cooling(now)) {
      _clearTrends();
      _primary = _available(now).firstOrNull ?? _primary;
    } else if (probed && !_established) {
      // 没有成功记录时允许连通测速初选。之后即使握手快很多也不能单独换主。
      final best = _candidates(now).firstOrNull;
      if (best != null &&
          (active.probeMs == null ||
              _clearlyFaster(active.probeMs!, _health[best]!.probeMs!))) {
        _primary = best;
      }
      _established = _health[_primary]!.probeMs != null;
    }
    refresh();
  }

  List<String> _candidates(DateTime now) {
    final hosts =
        hotApiHosts.where((host) {
          final state = _health[host]!;
          return host != _primary &&
              !state.cooling(now) &&
              state.probeMs != null;
        }).toList()..sort((a, b) {
          final left = _health[a]!;
          final right = _health[b]!;
          final stability = left.failures.compareTo(right.failures);
          return stability != 0
              ? stability
              : left.probeMs!.compareTo(right.probeMs!);
        });
    return hosts.take(2).toList();
  }

  HotAttempt begin(String host, {HotReadKind? kind, double? baseline}) => (
    host: host,
    revision: _health[host]!.revision,
    selection: settings.selectionRevision,
    environment: _environment,
    kind: kind,
    baseline: baseline,
  );

  /// 仅首次普通读取有资格试探；不改变 current，也不让并发读取成批涌向候选。
  HotAttempt beginRead(HotReadKind kind) {
    final host = _prepareRequest();
    if (_fixed != null || host != _primary) return begin(host);
    final now = _now();
    final trend = _trends[kind];
    if (trend != null && now.difference(trend.lastRead) >= _window) {
      _trends.remove(kind);
    } else if (trend != null &&
        trend.ready(now) &&
        _trial == null &&
        !(_protectedUntil?.isAfter(now) ?? false)) {
      final last = _lastProbe;
      if (last != null && now.difference(last) < _window) {
        final candidate = trend.pick(_candidates(now));
        if (candidate != null) {
          return _trial = begin(candidate, kind: kind, baseline: trend.average);
        }
      } else if (_lastProbeRequest == null ||
          now.difference(_lastProbeRequest!) >= _window) {
        _needsProbe = true;
        probeIfNeeded();
      }
    }
    return begin(host, kind: kind);
  }

  void finish(HotAttempt attempt) {
    if (attempt == _trial) _trial = null;
  }

  bool _sameContext(HotAttempt attempt) =>
      attempt.environment == _environment &&
      attempt.selection == settings.selectionRevision;

  bool _valid(HotAttempt attempt) =>
      _sameContext(attempt) &&
      attempt.revision == _health[attempt.host]!.revision;

  void failed(HotAttempt attempt, {required bool api}) {
    if (!_valid(attempt)) return;
    final state = _health[attempt.host]!;
    state.lastFailureRevision = ++state.revision;
    // 探测可能先于同一轮请求失败，不能因此连续退避两次。
    if (!state.cooling(_now())) {
      state.fail(_now(), api: api);
    } else {
      state.apiFailure |= api;
    }
    for (final trend in _trends.values) {
      trend.reject(attempt.host, _now());
    }
    finish(attempt);
    if (_saved == attempt.host) unawaited(_save(null));
    _select();
  }

  void succeeded(HotAttempt attempt, int elapsedMs) {
    final state = _health[attempt.host]!;
    // 同一节点并发的成功样本应各自计入对应接口，但故障前的旧响应不能解除冷却。
    if (!_sameContext(attempt) ||
        attempt.revision < state.lastFailureRevision) {
      return;
    }
    state.revision++;
    state.recover();
    state.responseMs = _smooth(state.responseMs, elapsedMs);
    _select();
    if (_fixed != null) return;
    final kind = attempt.kind;
    final now = _now();
    if (kind != null && attempt.baseline != null && _trial == attempt) {
      finish(attempt);
      final trend = _trends[kind];
      if (trend != null &&
          now.difference(trend.lastRead) < _window &&
          trend.compare(attempt.host, attempt.baseline!, elapsedMs, now)) {
        _primary = attempt.host;
        _clearTrends();
        _protectedUntil = now.add(_window);
        refresh();
      }
    } else if (kind != null &&
        attempt.host == _primary &&
        attempt.baseline == null) {
      (_trends[kind] ??= _ReadTrend(now)).record(elapsedMs, now);
    }
    if (current == attempt.host) {
      _established = true;
      unawaited(_save(current));
    }
  }

  void applyProbes(
    Map<String, int?> results, {
    required Map<String, HotAttempt> started,
  }) {
    final now = _now();
    _lastProbe = now;
    _needsProbe = false;
    for (final host in hotApiHosts) {
      if (!results.containsKey(host)) continue;
      final state = _health[host]!;
      final latency = results[host];
      // 测速期间完成的真实请求更可信；仅保留有效连通耗时用于同类比较。
      if (!_valid(started[host]!)) {
        if (latency != null) state.probeMs = latency;
        continue;
      }
      state.probeMs = latency;
      if (latency == null) {
        if (!state.cooling(now)) state.fail(now, api: false);
        if (_saved == host) unawaited(_save(null));
      } else if (!state.apiFailure) {
        state.recover();
      }
    }
    _select(probed: true);
  }
}
