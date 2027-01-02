import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/network/hot_node_selector.dart';
import 'package:kira/api/network/network_api.dart';
import 'package:kira/api/network_defaults.dart';
import 'package:kira/l10n/app_localizations.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/network_page.dart';
import 'package:kira/providers/app_providers.dart' show networkApiProvider;
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/select_tile.dart';
import 'package:kira/widgets/setting_search_target.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

/// 只模拟两个节点测速成功，其余节点显示超时。
class _FakeNetworkApi implements NetworkApi {
  Completer<void>? routeProbe;
  Completer<void>? extraProbe;

  @override
  final nodes = HotNodeSelector(UserManager().network);

  @override
  List<String> getExtraApiHosts() => const ['copy-host.test'];

  @override
  String getExtraApiHostLabel(String host, AppLocalizations l10n) =>
      l10n.networkCopyApiHost;

  @override
  Future<Map<String, int?>> testNodeLatency({
    void Function(String host, int? latency)? onHostResult,
  }) async {
    if (routeProbe != null) await routeProbe!.future;
    final results = {
      for (final host in hotApiHosts)
        host: host == hotApiHosts.first
            ? 500
            : host == hotApiHosts.last
            ? 100
            : null,
    };
    results[defaultHotApiHost] = 800;
    for (final entry in results.entries) {
      onHostResult?.call(entry.key, entry.value);
    }
    return results;
  }

  @override
  Future<Map<String, int?>> testExtraApiLatency({
    void Function(String host, int? latency)? onHostResult,
  }) async {
    if (extraProbe != null) await extraProbe!.future;
    onHostResult?.call('copy-host.test', 200);
    return {'copy-host.test': 200};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeClient implements ApiClient {
  @override
  final NetworkApi network = _FakeNetworkApi();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late ApiClient originalApi;

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    await UserManager().init();
    originalApi = ApiClient();
    ApiClient.setTestInstance(_FakeClient());
  });

  tearDown(() {
    ApiClient.setTestInstance(originalApi);
    teardownSecureCredentialStoreForTest();
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: wrapWithApp(const NetworkPage(), wrapInScaffold: false),
      ),
    );
    // 呼吸灯是无限循环动画，不能用 pumpAndSettle；固定 pump 两帧让
    // post-frame 自动测速完成，「其他」块随之出现。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  void setScreen(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('墨线网络页切换减少动画时停止并恢复呼吸灯', (tester) async {
    final reduced = ValueNotifier(true);
    addTearDown(reduced.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: wrapWithApp(
          const NetworkPage(),
          wrapInScaffold: false,
          theme: InkTheme.apply(ThemeData.light()),
          builder: (context, child) => ValueListenableBuilder<bool>(
            valueListenable: reduced,
            child: child,
            builder: (context, value, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: value),
              child: child!,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
    reduced.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.binding.hasScheduledFrame, isTrue);
    reduced.value = true;
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  Future<void> pumpNodesFromSearch(WidgetTester tester, NetworkApi api) async {
    setScreen(tester, const Size(900, 1200));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [networkApiProvider.overrideWithValue(api)],
        child: wrapWithApp(
          const SettingSearchScope(
            targetId: 'network.networkNodesSectionTitle',
            child: NetworkPage(),
          ),
          wrapInScaffold: false,
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('搜索进入时仅热辣节点显示破折号，其他节点独立显示测速进度和结果', (tester) async {
    final probe = Completer<void>();
    await pumpNodesFromSearch(tester, _FakeNetworkApi()..extraProbe = probe);
    final extraRow = find.widgetWithText(Row, 'copy-host.test').first;
    Finder inExtra(Finder child) =>
        find.descendant(of: extraRow, matching: child);
    expect(find.text('—'), findsWidgets);
    expect(inExtra(find.text('—')), findsNothing);
    final timeout = inExtra(find.text('超时'));
    expect(
      tester.widget<Text>(timeout).style?.color,
      Theme.of(tester.element(extraRow)).colorScheme.onSurfaceVariant,
    );

    await tester.tap(find.text('测速'));
    await tester.pump();
    await tester.pump();
    expect(inExtra(find.byType(CircularProgressIndicator)), findsOneWidget);
    expect(timeout, findsNothing);
    probe.complete();
    await tester.pump();
    await tester.pump();
    expect(inExtra(find.text('200 ms')), findsOneWidget);
    expect(inExtra(find.byType(CircularProgressIndicator)), findsNothing);
  });

  for (final size in const [Size(560, 1600), Size(900, 1200)]) {
    testWidgets('固定节点模式可选池内节点，其他固定 host 仍仅供展示（${size.width}）', (tester) async {
      setScreen(tester, size);
      final user = UserManager();
      await user.setNetworkSelectionMode(NetworkSelectionMode.fixedNode);
      await pumpPage(tester);
      final host = hotApiHosts.first;
      expect(user.fixedNodeHost, isNot(host));
      await tester.tap(find.text(host));
      await tester.pump();
      expect(user.fixedNodeHost, host);
      if (size.width == 560) {
        expect(
          tester.getCenter(find.text('500 ms')).dy,
          closeTo(tester.getCenter(find.text(host)).dy, 1),
        );
      }
      await tester.tap(find.text('copy-host.test'));
      await tester.pump();
      expect(user.fixedNodeHost, host);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('双倍字号下域名与延迟保持单行，长按可查看完整域名', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final user = UserManager();
    await user.setNetworkSelectionMode(NetworkSelectionMode.fixedNode);
    final probe = Completer<void>();
    await pumpNodesFromSearch(tester, _FakeNetworkApi()..routeProbe = probe);
    final host = hotApiHosts.first;
    final chip = find.widgetWithText(InkWell, host).first;
    Finder inChip(Finder child) => find.descendant(of: chip, matching: child);
    expect(inChip(find.text('—')), findsOneWidget);
    expect(tester.widget<InkWell>(chip).onTap, isNotNull);

    await tester.ensureVisible(find.text('测速'));
    await tester.tap(find.text('测速'));
    await tester.pump();
    await tester.pump();
    expect(inChip(find.byType(CircularProgressIndicator)), findsOneWidget);
    expect(tester.widget<InkWell>(chip).onTap, isNull);

    probe.complete();
    await tester.pump();
    await tester.pump();
    expect(user.fixedNodeHost, isNot(host));
    await tester.ensureVisible(chip);
    await tester.tap(find.text(host));
    await tester.pump();
    expect(user.fixedNodeHost, host);
    expect(inChip(find.byIcon(AppGlyph.check)), findsOneWidget);
    final delay = inChip(find.text('500 ms'));
    final label = tester.widget<Text>(find.text(host));
    expect(label.maxLines, 1);
    expect(label.overflow, TextOverflow.ellipsis);
    expect(
      tester.renderObject<RenderParagraph>(delay).didExceedMaxLines,
      isFalse,
    );
    expect(
      tester.getCenter(delay).dy,
      closeTo(tester.getCenter(find.text(host)).dy, 1),
    );
    expect(inChip(find.byTooltip(host)), findsOneWidget);
    await tester.longPress(find.text(host));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text(host), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('小屏优先固定：勾选保留，高亮和健康度跟随备用节点', (tester) async {
    setScreen(tester, const Size(375, 1100));
    final user = UserManager();
    await user.setFixedNodeHost(hotApiHosts.first);
    await user.setNetworkSelectionMode(NetworkSelectionMode.fixedNode);
    await pumpPage(tester);
    final nodes = ApiClient().network.nodes;
    final fixed = find.widgetWithText(InkWell, hotApiHosts.first).first;
    expect(find.text('当前节点延迟 500 ms，状态良好'), findsOneWidget);
    nodes.failed(nodes.begin(hotApiHosts.first), api: true);
    await tester.pump();
    expect(user.fixedNodeHost, hotApiHosts.first);
    expect(
      find.descendant(of: fixed, matching: find.byIcon(AppGlyph.check)),
      findsOneWidget,
    );
    expect(find.text('使用中'), findsNothing);
    final backup = find.widgetWithText(Ink, nodes.current).first;
    final decoration = tester.widget<Ink>(backup).decoration;
    expect(
      decoration,
      isA<BoxDecoration>().having((d) => d.color, '高亮底色', isNotNull),
    );
    expect(find.text('当前节点延迟 100 ms，状态良好'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('第一次切换到优先固定时默认选中当前实际节点', (tester) async {
    setScreen(tester, const Size(900, 1200));
    await pumpPage(tester);
    final current = ApiClient().network.nodes.current;
    await tester.tap(find.text('自动选择'));
    await tester.pump();
    await tester.tap(find.text('优先固定'));
    await tester.pump();
    expect(UserManager().fixedNodeHost, current);
    expect(UserManager().networkSelectionMode, NetworkSelectionMode.fixedNode);
  });

  testWidgets('speed tests choose the best node without a success toast', (
    tester,
  ) async {
    await pumpPage(tester);
    expect(ApiClient().network.nodes.current, hotApiHosts.last);
    expect(find.text('线路 1'), findsNothing);
    expect(find.text('线路 2'), findsNothing);
    expect(find.text('自动选择'), findsOneWidget);
    expect(find.text('使用中'), findsNothing);
    expect(find.textContaining('测速后已'), findsNothing);
    expect(find.textContaining('建议开启代理'), findsNothing);
    await tester.tap(find.text('测速'));
    await tester.pump();
    expect(find.textContaining('测速后已'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide screen puts the node pool and other hosts side by side', (
    tester,
  ) async {
    setScreen(tester, const Size(900, 700));
    await pumpPage(tester);

    final first = tester.getTopLeft(find.text(hotApiHosts.first));
    final other = tester.getTopLeft(find.text('其他'));
    expect(first.dx, lessThan(other.dx));
    expect((first.dy - other.dy).abs(), lessThan(32));
    expect(tester.takeException(), isNull);
  });

  testWidgets('auto-test switch reveals all four intervals below the cards', (
    tester,
  ) async {
    setScreen(tester, const Size(900, 1200));
    await pumpPage(tester);
    expect(UserManager().network.autoTestEnabled, isFalse);
    expect(find.text('测速间隔'), findsNothing);
    await tester.tap(find.text('定时测速'));
    await tester.pump();
    expect(UserManager().network.autoTestEnabled, isTrue);
    expect(find.text('测速间隔'), findsOneWidget);
    expect(find.text('1h'), findsOneWidget);
    await tester.tap(find.byType(SelectTile<int>));
    await tester.pump();
    for (final hours in [1, 3, 6, 24]) {
      expect(find.text('${hours}h'), findsWidgets);
    }
    await tester.tap(find.text('6h'));
    await tester.pump();
    expect(UserManager().network.autoTestIntervalHours, 6);
    expect(find.text('6h'), findsOneWidget);
    await tester.tap(find.text('定时测速'));
    await tester.pump();
    expect(find.text('测速间隔'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow screen keeps the cards stacked vertically', (
    tester,
  ) async {
    setScreen(tester, const Size(400, 900));
    await pumpPage(tester);

    final last = tester.getTopLeft(find.text(hotApiHosts.last));
    final other = tester.getTopLeft(find.text('其他'));
    expect(other.dy, greaterThan(last.dy));
    expect(tester.getTopLeft(find.text('定时测速')).dy, greaterThan(other.dy));
    expect(tester.takeException(), isNull);
  });
}
