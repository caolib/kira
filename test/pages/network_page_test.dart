import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/api_transport.dart' show routes;
import 'package:kira/api/network/network_api.dart';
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

/// 每条线路只模拟首个节点测速成功，其余节点显示超时。
class _FakeNetworkApi implements NetworkApi {
  Completer<void>? routeProbe;
  Completer<void>? extraProbe;

  @override
  List<String> getRouteHosts(int routeIndex) => [routes[routeIndex].first];

  @override
  List<String> getExtraApiHosts() => const ['copy-host.test'];

  @override
  String getExtraApiHostLabel(String host, AppLocalizations l10n) =>
      l10n.networkCopyApiHost;

  @override
  Future<Map<String, int?>> testRouteLatency(
    int routeIndex, {
    void Function(String host, int? latency)? onHostResult,
  }) async {
    if (routeProbe != null) await routeProbe!.future;
    final host = getRouteHosts(routeIndex).single;
    final latency = routeIndex == 0 ? 500 : 100;
    onHostResult?.call(host, latency);
    return {host: latency};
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

  testWidgets('搜索进入时仅线路节点显示破折号，其他节点独立显示测速进度和结果', (tester) async {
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
    testWidgets('固定节点模式可选线路内节点，其他固定 host 仍仅供展示（${size.width}）', (tester) async {
      setScreen(tester, size);
      final user = UserManager();
      await user.setNetworkSelectionMode(NetworkSelectionMode.fixedNode);
      await pumpPage(tester);
      final host = routes.first.first;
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

  testWidgets('宽屏双倍字号下固定节点完整显示主机名、测速状态和选中标记', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final user = UserManager();
    await user.setNetworkSelectionMode(NetworkSelectionMode.fixedNode);
    final probe = Completer<void>();
    await pumpNodesFromSearch(tester, _FakeNetworkApi()..routeProbe = probe);
    final host = routes.first.first;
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
    for (final text in [find.text(host), delay]) {
      expect(
        tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
        isFalse,
      );
    }
    expect(
      tester.getTopLeft(delay).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.text(host)).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('speed tests switch routes without a success toast', (
    tester,
  ) async {
    await pumpPage(tester);
    expect(UserManager().apiRoute, 1);
    expect(find.textContaining('测速后已'), findsNothing);
    expect(find.textContaining('建议开启代理'), findsNothing);
    await tester.tap(find.text('测速'));
    await tester.pump();
    expect(find.textContaining('测速后已'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide screen puts route cards and the extra group on one row', (
    tester,
  ) async {
    setScreen(tester, const Size(900, 700));
    await pumpPage(tester);

    final route1 = tester.getTopLeft(find.text('线路 1'));
    final route2 = tester.getTopLeft(find.text('线路 2'));
    final other = tester.getTopLeft(find.text('其他'));

    // 标题字号不同会带来 1px 基线差，同一行按「垂直位置接近」判断。
    expect(route2.dy, closeTo(route1.dy, 2));
    expect(other.dy, closeTo(route1.dy, 2));
    expect(route1.dx, lessThan(route2.dx));
    expect(route2.dx, lessThan(other.dx));
    expect(tester.takeException(), isNull);
  });

  testWidgets('auto-test switch reveals all four intervals below the cards', (
    tester,
  ) async {
    setScreen(tester, const Size(900, 900));
    await pumpPage(tester);
    expect(UserManager().network.autoTestEnabled, isFalse);
    expect(find.text('测速间隔'), findsNothing);
    await tester.tap(find.text('定时测速并切换线路'));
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
    await tester.tap(find.text('定时测速并切换线路'));
    await tester.pump();
    expect(find.text('测速间隔'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow screen keeps the cards stacked vertically', (
    tester,
  ) async {
    setScreen(tester, const Size(400, 900));
    await pumpPage(tester);

    final route1 = tester.getTopLeft(find.text('线路 1'));
    final route2 = tester.getTopLeft(find.text('线路 2'));
    final other = tester.getTopLeft(find.text('其他'));

    expect(route2.dy, greaterThan(route1.dy));
    expect(other.dy, greaterThan(route2.dy));
    expect(tester.getTopLeft(find.text('定时测速并切换线路')).dy, greaterThan(other.dy));
    expect(tester.takeException(), isNull);
  });
}
