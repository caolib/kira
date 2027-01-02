import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/network/hot_node_selector.dart';
import 'package:kira/api/network/network_api.dart';
import 'package:kira/api/network_defaults.dart';
import 'package:kira/models/network_settings.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/providers/app_providers.dart';
import 'package:kira/utils/network_auto_test_scheduler.dart';
import 'package:kira/utils/network_latency_tester.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../test_helpers.dart';
import 'network_test_support.dart';

class _FakeApi implements NetworkApi {
  int calls = 0;
  Map<String, int?> results = {defaultHotApiHost: 500, hotApiHosts.first: 100};
  Completer<void>? pending;

  @override
  final nodes = HotNodeSelector(UserManager().network);

  @override
  Future<Map<String, int?>> testNodeLatency({
    void Function(String host, int? latency)? onHostResult,
  }) async {
    calls++;
    await pending?.future;
    final result = results;
    for (final entry in result.entries) {
      onHostResult?.call(entry.key, entry.value);
    }
    return result;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTimer implements Timer {
  final Duration delay;
  final void Function() callback;
  bool _active = true;

  _FakeTimer(this.delay, this.callback);

  void fire() {
    if (!_active) return;
    _active = false;
    callback();
  }

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => _active ? 0 : 1;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final settings = NetworkSettings();
  late _FakeApi api;
  late NetworkLatencyTester tester;
  late NetworkAutoTestScheduler scheduler;
  late DateTime clock;
  late List<_FakeTimer> timers;

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    await settings.initFromPrefs(await SharedPreferences.getInstance());
    clock = DateTime(2026, 10, 29, 12);
    api = _FakeApi();
    tester = NetworkLatencyTester(api: api, settings: settings);
    timers = [];
    scheduler = NetworkAutoTestScheduler(
      settings: settings,
      tester: tester,
      now: () => clock,
      timerFactory: (delay, callback) {
        final timer = _FakeTimer(delay, callback);
        timers.add(timer);
        return timer;
      },
    );
    scheduler.start();
  });

  tearDown(() {
    scheduler.dispose();
    tester.dispose();
    teardownSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> enable({int hours = 1, Duration? elapsed}) async {
    await settings.setAutoTestEnabled(true);
    await settings.setAutoTestIntervalHours(hours);
    await settings.markAutoTest(clock.subtract(elapsed ?? Duration.zero));
  }

  test('预览不触发，首次使用按需探测一次，且不改定时排期', () async {
    expect(api.nodes.current, defaultHotApiHost);
    expect(api.calls, 0);
    api.nodes.requestHosts();
    api.nodes.requestHosts();
    await Future<void>.delayed(Duration.zero);
    expect(api.calls, 1);
    expect(api.nodes.current, hotApiHosts.first);
    api.nodes.requestHosts();
    await Future<void>.delayed(Duration.zero);
    expect(api.calls, 1);
    expect(settings.lastAutoTestAt, isNull);
    expect(timers, isEmpty);
  });

  test('网络类型和有效代理变化后按需重测，重复事件不重测', () async {
    final changes = StreamController<List<ConnectivityResult>>(sync: true);
    addTearDown(changes.close);
    tester.watchConnectivity(changes: changes.stream);
    changes.add([ConnectivityResult.wifi]);
    await tester.testAndSelect();
    changes.add([ConnectivityResult.wifi]);
    api.nodes.requestHosts();
    await Future<void>.delayed(Duration.zero);
    expect(api.calls, 1);
    changes.add([ConnectivityResult.mobile]);
    expect(tester.latencies, isEmpty);
    expect(api.calls, 1);
    api.nodes.requestHosts();
    await Future<void>.delayed(Duration.zero);
    expect(api.calls, 2);
    await settings.setProxyMode(NetworkProxyMode.direct);
    expect(api.calls, 2);
    api.nodes.requestHosts();
    await Future<void>.delayed(Duration.zero);
    expect(api.calls, 3);
  });

  test('代理切换时旧探测晚到，不污染新环境的结果', () async {
    final old = Completer<void>();
    api.pending = old;
    final first = tester.testAndSelect();
    await Future<void>.delayed(Duration.zero);
    await settings.setProxyMode(NetworkProxyMode.direct);
    api.pending = null;
    await tester.testAndSelect();
    expect(api.nodes.current, hotApiHosts.first);
    api.results = {hotApiHosts.first: null, defaultHotApiHost: 50};
    old.complete();
    await first;
    expect(tester.latencies[hotApiHosts.first], 100);
    expect(api.nodes.current, hotApiHosts.first);
    expect(api.calls, 2);
  });

  test('disabled by default does not arm timers or probe nodes', () async {
    await scheduler.checkNow();
    expect(timers, isEmpty);
    expect(api.calls, 0);
    expect(api.nodes.current, defaultHotApiHost);
  });

  test('enabling waits one interval instead of probing immediately', () async {
    await enable();
    await scheduler.checkNow();
    expect(api.calls, 0);
    expect(timers.last.delay, const Duration(hours: 1));
  });

  for (final hours in NetworkSettings.autoTestIntervalOptions) {
    test('runs only when the $hours-hour interval expires', () async {
      await enable(hours: hours);
      clock = clock
          .add(Duration(hours: hours))
          .subtract(const Duration(seconds: 1));
      await scheduler.checkNow();
      expect(api.calls, 0);
      expect(timers.last.delay, const Duration(seconds: 1));
      clock = clock.add(const Duration(seconds: 1));
      await scheduler.checkNow();
      expect(api.calls, 1);
      expect(api.nodes.current, hotApiHosts.first);
      expect(settings.lastAutoTestAt, clock);
      expect(timers.last.delay, Duration(hours: hours));
    });
  }

  test(
    'cold start or resume catches up once instead of replaying missed runs',
    () async {
      await enable(elapsed: const Duration(days: 2));
      await scheduler.checkNow();
      await scheduler.checkNow();
      expect(api.calls, 1);
      expect(api.nodes.current, hotApiHosts.first);
    },
  );

  test('timer callback probes even without a network page', () async {
    await enable();
    await scheduler.checkNow();
    clock = clock.add(const Duration(hours: 1));
    timers.last.fire();
    await scheduler.checkNow();
    expect(api.calls, 1);
  });

  test('changing interval and disabling update the armed timer', () async {
    await enable(hours: 24);
    await scheduler.checkNow();
    final oldTimer = timers.last;
    await settings.setAutoTestIntervalHours(3);
    expect(oldTimer.isActive, isFalse);
    await scheduler.checkNow();
    expect(timers.last.delay, const Duration(hours: 3));
    await settings.setAutoTestEnabled(false);
    expect(timers.last.isActive, isFalse);
    clock = clock.add(const Duration(days: 2));
    await scheduler.checkNow();
    expect(api.calls, 0);
  });

  test(
    'all timeouts preserve the current node and wait until the next interval',
    () async {
      api.results = {for (final host in hotApiHosts) host: null};
      await enable(elapsed: const Duration(hours: 2));
      await scheduler.checkNow();
      expect(api.nodes.current, defaultHotApiHost);
      expect(api.calls, 1);
      await scheduler.checkNow();
      expect(api.calls, 1);
    },
  );

  test(
    'fixed-node mode keeps a reachable preferred node even when slower',
    () async {
      await settings.setSelectionMode(NetworkSelectionMode.fixedNode);
      await settings.setFixedNodeHost(defaultHotApiHost);
      await enable(elapsed: const Duration(hours: 2));
      await scheduler.checkNow();
      expect(settings.fixedNodeHost, defaultHotApiHost);
      expect(settings.selectionMode, NetworkSelectionMode.fixedNode);
      expect(api.nodes.current, defaultHotApiHost);
    },
  );

  test(
    'manual and scheduled requests share the same in-flight probe',
    () async {
      api.pending = Completer<void>();
      await enable(elapsed: const Duration(hours: 2));
      final checking = scheduler.checkNow();
      await Future<void>.delayed(Duration.zero);
      final manual = tester.testAndSelect();
      expect(api.calls, 1);
      api.pending!.complete();
      await Future.wait([checking, manual]);
      expect(api.calls, 1);
    },
  );

  test('共享测速过程中关闭定时任务，手动测速仍然生效', () async {
    final pending = api.pending = Completer<void>();
    await enable(elapsed: const Duration(hours: 2));
    final checking = scheduler.checkNow();
    await Future<void>.delayed(Duration.zero);
    final manual = tester.testAndSelect();
    await settings.setAutoTestEnabled(false);
    pending.complete();
    await Future.wait([checking, manual]);
    expect(api.calls, 1);
    expect(api.nodes.current, hotApiHosts.first);
  });

  test('disabling mid-probe prevents switching', () async {
    api.pending = Completer<void>();
    await enable(elapsed: const Duration(hours: 2));
    final checking = scheduler.checkNow();
    await Future<void>.delayed(Duration.zero);
    await settings.setAutoTestEnabled(false);
    api.pending!.complete();
    await checking;
    expect(api.nodes.current, defaultHotApiHost);
    expect(timers.last.isActive, isFalse);
  });

  test(
    'mode changes invalidate an in-flight probe even after switching back',
    () async {
      api.pending = Completer<void>();
      await enable(elapsed: const Duration(hours: 2));
      final checking = scheduler.checkNow();
      await Future<void>.delayed(Duration.zero);
      await settings.setSelectionMode(NetworkSelectionMode.fixedNode);
      await settings.setSelectionMode(NetworkSelectionMode.automatic);
      api.pending!.complete();
      await checking;
      expect(api.nodes.current, defaultHotApiHost);
    },
  );

  test(
    'theme notifications during timestamp persistence do not skip a due probe',
    () async {
      scheduler.dispose();
      SharedPreferences.setMockInitialValues({});
      final backend = DelayedNetworkPreferences({
        'flutter.network_auto_test_enabled': true,
        'flutter.network_last_auto_test_at': DateTime.now()
            .subtract(const Duration(hours: 2))
            .millisecondsSinceEpoch,
      });
      SharedPreferencesStorePlatform.instance = backend;
      await UserManager().init();
      backend.writeGate = Completer<void>();
      final container = ProviderContainer(
        overrides: [networkApiProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);
      final subject = container.read(networkAutoTestSchedulerProvider)..start();
      final checking = subject.checkNow();
      await backend.writeStarted.future;
      final user = UserManager();
      await user.theme.setBannerVisible(!user.bannerVisible);
      backend.writeGate!.complete();
      await checking;
      expect(api.calls, 1);
      expect(api.nodes.current, hotApiHosts.first);
    },
  );

  test('manual selection made mid-probe is not overwritten', () async {
    api.pending = Completer<void>();
    final checking = tester.testAndSelect();
    await Future<void>.delayed(Duration.zero);
    await settings.setSelectionMode(NetworkSelectionMode.fixedNode);
    await settings.setFixedNodeHost(defaultHotApiHost);
    api.pending!.complete();
    await checking;
    expect(settings.fixedNodeHost, defaultHotApiHost);
  });

  test(
    'equal latency preserves the current node and excludes extra hosts',
    () async {
      api.results = {
        defaultHotApiHost: 200,
        hotApiHosts.first: 200,
        'copy.test': 1,
      };
      await tester.testAndSelect();
      expect(api.nodes.current, defaultHotApiHost);
    },
  );

  test(
    'backup pause drains probes and prevents selection until resumed',
    () async {
      api.pending = Completer<void>();
      await enable(elapsed: const Duration(hours: 2));
      final checking = scheduler.checkNow();
      await Future<void>.delayed(Duration.zero);
      final paused = NetworkAutoTestScheduler.pauseForRestore();
      api.pending!.complete();
      await Future.wait([checking, paused]);
      expect(api.nodes.current, defaultHotApiHost);
      clock = clock.add(const Duration(hours: 2));
      await scheduler.checkNow();
      expect(api.calls, 1);
      NetworkAutoTestScheduler.resumeAfterRestore();
      await scheduler.checkNow();
      expect(api.calls, 2);
      expect(api.nodes.current, hotApiHosts.first);
    },
  );

  test(
    'reload of configuration changes the schedule without restarting',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('network_auto_test_enabled', true);
      await prefs.setInt('network_auto_test_interval_hours', 6);
      await prefs.setInt(
        'network_last_auto_test_at',
        clock.millisecondsSinceEpoch,
      );
      await settings.initFromPrefs(prefs);
      scheduler.refreshSettings();
      await scheduler.checkNow();
      expect(timers.last.delay, const Duration(hours: 6));
    },
  );
}
