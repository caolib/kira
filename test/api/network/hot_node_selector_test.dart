import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/network/hot_node_selector.dart';
import 'package:kira/api/network_defaults.dart';
import 'package:kira/models/network_settings.dart';
import 'package:kira/utils/app_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _BrokenCache extends AppPersistentCache {
  @override
  Future<T?> getAs<T>(String key) async => throw StateError('read failed');

  @override
  Future<void> put(String key, dynamic data, {Duration? ttl}) async =>
      throw StateError('write failed');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final settings = NetworkSettings();
  final a = defaultHotApiHost;
  final b = hotApiHosts.first;
  late DateTime clock;
  late HotNodeSelector nodes;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await settings.initFromPrefs(await SharedPreferences.getInstance());
    clock = DateTime(2027);
    nodes = HotNodeSelector(settings, now: () => clock);
  });

  void probe(Map<String, int?> values) => nodes.applyProbes(
    values,
    started: {for (final host in hotApiHosts) host: nodes.begin(host)},
  );

  const detail = HotReadKind.detail;
  const chapter = HotReadKind.chapter;

  void read(String host, int ms, {HotReadKind kind = detail}) {
    final attempt = nodes.beginRead(kind);
    expect(attempt.host, host);
    nodes.succeeded(attempt, ms);
  }

  void slowPair([String? host]) {
    read(host ?? a, 1500);
    read(host ?? a, 1500);
  }

  void promote() {
    probe({a: 100, b: 150});
    for (final ms in [1050, 1200, 950]) {
      slowPair();
      expect(nodes.current, a);
      read(b, ms);
    }
    expect(nodes.current, b);
  }

  test('无记录时初选也须同时快至少 30% 和 150 ms；已稳定后握手再快也不换主', () {
    expect(hotApiHosts.toSet(), hasLength(6));
    for (final (primary, backup, expected) in [
      (300, 180, a),
      (1500, 1100, a),
      (500, 350, b),
    ]) {
      nodes.resetEnvironment();
      probe({a: primary, b: backup});
      expect(nodes.current, expected);
    }
    probe({a: 5, b: 900});
    expect(nodes.current, b);
  });

  test('健康时不试探；单次慢请求不会改变主节点，握手不能覆盖真实表现', () {
    read(a, 200);
    probe({a: 1000, b: 10});
    for (var i = 0; i < 8; i++) {
      read(a, 600);
    }
    read(a, 4000);
    for (var i = 0; i < 8; i++) {
      read(a, 200);
    }
    expect(nodes.current, a);
  });

  test('只对相同接口采样，不同接口的胜场不混用，三次中两次达标才切换', () {
    probe({a: 80, b: 150});
    slowPair();
    read(b, 1050);
    read(a, 1500, kind: chapter);
    read(a, 1500, kind: chapter);
    read(b, 300, kind: chapter);
    slowPair();
    read(b, 1050);
    expect(nodes.current, a);
    slowPair();
    read(b, 1100);
    expect(nodes.current, b);
  });

  test('小幅改善不切换，第一候选未达标后验证第二候选', () {
    final c = hotApiHosts.last;
    probe({a: 100, b: 110, c: 140});
    for (var i = 0; i < 3; i++) {
      slowPair();
      read(b, 1100);
      expect(nodes.current, a);
    }
    for (var i = 0; i < 3; i++) {
      slowPair();
      read(c, 900);
    }
    expect(nodes.current, c);
  });

  test('600～1000 ms 降低试探频率，超过 2000 ms 加快试探', () {
    probe({a: 80, b: 100});
    for (var i = 0; i < 4; i++) {
      read(a, 800);
    }
    read(b, 700);
    read(a, 2500, kind: chapter);
    read(a, 2500, kind: chapter);
    read(b, 1400, kind: chapter);
    read(a, 2500, kind: chapter);
    read(b, 1400, kind: chapter);
    expect(nodes.current, a);
  });

  test('切换后保护 5 分钟，保护期内收集样本但不再分流', () {
    promote();
    clock = clock.add(const Duration(minutes: 4, seconds: 59));
    probe({a: 10, b: 700});
    for (var i = 0; i < 6; i++) {
      read(b, 1500);
    }
    clock = clock.add(const Duration(seconds: 1));
    read(a, 400);
    expect(nodes.current, b);
  });

  test('保护期间发生故障不等 5 分钟，立即切换', () {
    promote();
    nodes.failed(nodes.begin(b), api: true);
    expect(nodes.current, a);
  });

  test('并发的快速详情不会掩盖慢章节，故障前的旧响应也不能解除冷却', () {
    probe({a: 80, b: 100});
    for (var i = 0; i < 2; i++) {
      final slow = nodes.beginRead(chapter);
      read(a, 80);
      nodes.succeeded(slow, 1500);
    }
    read(b, 700, kind: chapter);
    final pending = nodes.beginRead(detail);
    nodes.failed(nodes.begin(a), api: true);
    nodes.succeeded(pending, 50);
    expect(nodes.requestHosts(), isNot(contains(a)));
    expect(nodes.current, b);
  });

  test('只有一次试探可在途，失败后仍用主节点并排除故障候选', () {
    probe({a: 80, b: 100});
    slowPair();
    final trial = nodes.beginRead(detail);
    expect(trial.host, b);
    expect(nodes.current, a);
    slowPair();
    nodes.failed(trial, api: false);
    slowPair();
    expect(nodes.requestHosts(), isNot(contains(b)));
    expect(nodes.current, a);
  });

  test('优先固定时无论速度如何都不拿其他节点试探', () async {
    await settings.setFixedNodeHost(a);
    await settings.setSelectionMode(NetworkSelectionMode.fixedNode);
    probe({a: 900, b: 100});
    for (var i = 0; i < 12; i++) {
      read(a, 3000);
    }
    expect(nodes.current, a);
  });

  test('连通记录过期后按需复测，不用旧候选且不重复发起', () {
    probe({a: 80, b: 100});
    var calls = 0;
    nodes.onDemand = () => calls++;
    clock = clock.add(const Duration(minutes: 6));
    slowPair();
    slowPair();
    expect(calls, 1);
    probe({a: 1000, b: 100});
    read(b, 200);
    expect(nodes.current, a);
  });

  test('环境变化清空正在进行的比较，旧结果不能促成切换', () {
    probe({a: 80, b: 100});
    for (var i = 0; i < 2; i++) {
      slowPair();
      read(b, 300);
    }
    slowPair();
    final old = nodes.beginRead(detail);
    nodes.resetEnvironment();
    nodes.succeeded(old, 200);
    expect(nodes.current, a);
    read(a, 900);
  });

  test('并发失败只冷却一次，持续 5xx 不会被 TLS 成功提前解除', () async {
    await settings.setFixedNodeHost(b);
    await settings.setSelectionMode(NetworkSelectionMode.fixedNode);
    for (final seconds in [30, 60, 300, 300]) {
      final attempt = nodes.begin(b);
      nodes.failed(attempt, api: true);
      nodes.failed(attempt, api: true);
      probe({a: 200, b: 10});
      expect(nodes.requestHosts(), isNot(contains(b)));
      expect(nodes.requestHosts(includeCooling: true).last, b);
      clock = clock.add(Duration(seconds: seconds - 1));
      expect(nodes.current, a);
      clock = clock.add(const Duration(seconds: 1));
      expect(nodes.current, b);
    }
    nodes.succeeded(nodes.begin(b), 300);
    nodes.failed(nodes.begin(b), api: false);
    expect(nodes.current, a);
    probe({a: 50, b: 500});
    expect(nodes.current, b);
    expect(settings.fixedNodeHost, b);
  });

  test('并发探测超时不应遮蔽正在进行的真实请求成功', () async {
    await settings.setFixedNodeHost(b);
    await settings.setSelectionMode(NetworkSelectionMode.fixedNode);
    final request = nodes.begin(b);
    probe({a: 60, b: null});
    expect(nodes.current, a);
    nodes.succeeded(request, 90);
    expect(nodes.current, b);
  });

  test('全部超时时不锁死，也不把其他域名加入候选', () {
    probe({for (final host in hotApiHosts) host: null, 'foreign.test': 1});
    expect(nodes.current, a);
    expect(nodes.requestHosts(), unorderedEquals(hotApiHosts));
  });

  test('环境、偏好发生变化后忽略之前发出的请求结果', () async {
    final oldNetwork = nodes.begin(a);
    nodes.resetEnvironment();
    nodes.failed(oldNetwork, api: true);
    expect(nodes.current, a);
    final oldChoice = nodes.begin(a);
    await settings.setFixedNodeHost(a);
    await settings.setSelectionMode(NetworkSelectionMode.fixedNode);
    nodes.failed(oldChoice, api: false);
    expect(nodes.current, a);
  });

  test('只缓存成功的自动主节点；重新创建后复用，清除缓存后回到默认', () async {
    await nodes.restore();
    probe({a: 500, b: 100});
    expect(await AppStorage.cache.get(HotNodeSelector.cacheKey), isNull);
    nodes.succeeded(nodes.begin(b), 60);
    await Future<void>.delayed(Duration.zero);
    final next = HotNodeSelector(settings);
    await next.restore();
    var calls = 0;
    next.onDemand = () => calls++;
    expect(next.requestHosts().first, b);
    expect(calls, 0);
    await settings.setFixedNodeHost(a);
    await settings.setSelectionMode(NetworkSelectionMode.fixedNode);
    next.succeeded(next.begin(a), 50);
    expect(await AppStorage.cache.get(HotNodeSelector.cacheKey), b);
    await settings.setSelectionMode(NetworkSelectionMode.automatic);
    await AppStorage.cache.remove(HotNodeSelector.cacheKey);
    final clean = HotNodeSelector(settings);
    await clean.restore();
    expect(clean.current, a);
  });

  test('外部域名、过期缓存和缓存读写异常都不阻塞选点', () async {
    await AppStorage.cache.put(HotNodeSelector.cacheKey, 'foreign.test');
    await nodes.restore();
    expect(nodes.current, a);
    await AppStorage.cache.put(
      HotNodeSelector.cacheKey,
      b,
      ttl: const Duration(seconds: -1),
    );
    await nodes.restore();
    expect(nodes.current, a);
    await nodes.restore(cache: _BrokenCache());
    nodes.succeeded(nodes.begin(a), 20);
    await Future<void>.delayed(Duration.zero);
    expect(nodes.requestHosts().first, a);
  });
}
