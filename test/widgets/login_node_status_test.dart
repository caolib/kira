import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/network_defaults.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/login_page.dart' show CopyLoginChannel;
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/app_status_colors.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/login_node_status.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    setupSecureCredentialStoreForTest();
    LoginNodeStatusCard.hotHostOverride = () => 'mapi.login.test';
    LoginNodeStatusCard.probeOverride = (hosts, {onHostResult}) async {
      final results = <String, int?>{for (final host in hosts) host: 120};
      for (final entry in results.entries) {
        onHostResult?.call(entry.key, entry.value);
      }
      return results;
    };
  });

  tearDown(() {
    teardownSecureCredentialStoreForTest();
    LoginNodeStatusCard.probeOverride = null;
    LoginNodeStatusCard.hotHostOverride = null;
  });

  testWidgets('hot source shows one route node without copy row', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await UserManager().init();

    await tester.pumpWidget(
      wrapWithApp(const LoginNodeStatusCard(useCopyLogin: false)),
    );
    await tester.pumpAndSettle();

    expect(find.text('拷贝链接'), findsNothing);
    expect(find.text('mapi.login.test'), findsOneWidget);
    expect(find.text('节点 1'), findsNothing);
    expect(find.text('120 ms'), findsOneWidget);
    expect(find.text('超时'), findsNothing);
    expect(find.text('当前延迟较大，建议开启代理'), findsNothing);
  });

  testWidgets('热辣节点故障切换时状态卡跟随首选域名及其延迟', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final user = UserManager();
    await user.init();
    await user.setFixedNodeHost(hotApiHosts.first);
    await user.setNetworkSelectionMode(NetworkSelectionMode.fixedNode);
    LoginNodeStatusCard.hotHostOverride = null;
    LoginNodeStatusCard.probeOverride = (hosts, {onHostResult}) async {
      final results = {
        for (final host in hosts) host: host == hotApiHosts.first ? 80 : 260,
      };
      results.forEach((host, ms) => onHostResult?.call(host, ms));
      return results;
    };
    final nodes = ApiClient().network.nodes;
    addTearDown(nodes.resetEnvironment);
    await tester.pumpWidget(
      wrapWithApp(const LoginNodeStatusCard(useCopyLogin: false)),
    );
    await tester.pumpAndSettle();
    expect(find.text('80 ms'), findsOneWidget);
    nodes.failed(nodes.begin(hotApiHosts.first), api: true);
    await tester.pumpAndSettle();
    expect(find.text(hotApiHosts.first), findsNothing);
    expect(find.text(nodes.current), findsOneWidget);
    expect(find.text('260 ms'), findsOneWidget);
    expect(find.text('80 ms'), findsNothing);
  });

  testWidgets('copy source shows only the copy login host', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await UserManager().init();

    await tester.pumpWidget(
      wrapWithApp(const LoginNodeStatusCard(useCopyLogin: true)),
    );
    await tester.pumpAndSettle();

    expect(find.text(UserManager().copyLoginHost), findsOneWidget);
    expect(find.text('拷贝链接'), findsNothing);
    expect(find.text('mapi.login.test'), findsNothing);
    expect(find.text('120 ms'), findsOneWidget);
  });

  testWidgets('copy app channel shows and probes the COPY API host', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final user = UserManager();
    await user.init();
    // Set through the real store setter so this test is isolated from the
    // SharedPreferences singleton retained by earlier widget tests.
    const apiHost = 'api.copy.test';
    const loginHost = 'login.copy.test';
    await user.setCopyApiHost(apiHost);
    await user.setCopyLoginHost(loginHost);
    const latencies = {apiHost: 237, loginHost: 481, 'mapi.login.test': 120};
    final probedHosts = <String>[];
    LoginNodeStatusCard.probeOverride = (hosts, {onHostResult}) async {
      probedHosts.addAll(hosts);
      final results = {for (final host in hosts) host: latencies[host]};
      for (final entry in results.entries) {
        onHostResult?.call(entry.key, entry.value);
      }
      return results;
    };

    await tester.pumpWidget(
      wrapWithApp(
        const LoginNodeStatusCard(
          useCopyLogin: true,
          copyChannel: CopyLoginChannel.app,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(probedHosts, containsAll(latencies.keys));
    expect(find.text(apiHost), findsOneWidget);
    expect(find.text('拷贝 API 链接'), findsNothing);
    expect(find.text('237 ms'), findsOneWidget);
    expect(find.text(loginHost), findsNothing);
    expect(find.text('481 ms'), findsNothing);
    expect(find.text('120 ms'), findsNothing);

    await tester.pumpWidget(
      wrapWithApp(
        const LoginNodeStatusCard(
          useCopyLogin: true,
          copyChannel: CopyLoginChannel.webApi,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(loginHost), findsOneWidget);
    expect(find.text('481 ms'), findsOneWidget);
    expect(find.text(apiHost), findsNothing);
    expect(find.text('237 ms'), findsNothing);
  });

  testWidgets('shows timeout value on the host row when host is unreachable', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await UserManager().init();
    LoginNodeStatusCard.probeOverride = (hosts, {onHostResult}) async {
      final results = <String, int?>{for (final host in hosts) host: null};
      for (final entry in results.entries) {
        onHostResult?.call(entry.key, entry.value);
      }
      return results;
    };

    await tester.pumpWidget(
      wrapWithApp(const LoginNodeStatusCard(useCopyLogin: false)),
    );
    await tester.pumpAndSettle();

    // 右侧延迟值已显示「超时」，不再重复出现整行提示。
    expect(find.text('超时'), findsOneWidget);
    expect(find.text('超时，无法连接'), findsNothing);
  });

  testWidgets('refresh button re-runs the probe', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await UserManager().init();
    var calls = 0;
    LoginNodeStatusCard.probeOverride = (hosts, {onHostResult}) async {
      calls++;
      final results = <String, int?>{for (final host in hosts) host: 100};
      for (final entry in results.entries) {
        onHostResult?.call(entry.key, entry.value);
      }
      return results;
    };

    await tester.pumpWidget(
      wrapWithApp(const LoginNodeStatusCard(useCopyLogin: false)),
    );
    await tester.pumpAndSettle();
    expect(calls, 1);

    await tester.tap(find.byIcon(AppGlyph.refresh));
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(find.text('100 ms'), findsOneWidget);
  });

  /// 探测返回指定延迟。
  void probeWith(int? latency) {
    LoginNodeStatusCard.probeOverride = (hosts, {onHostResult}) async {
      final results = <String, int?>{for (final host in hosts) host: latency};
      for (final entry in results.entries) {
        onHostResult?.call(entry.key, entry.value);
      }
      return results;
    };
  }

  Future<void> pumpCard(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await UserManager().init();
    await tester.pumpWidget(
      wrapWithApp(const LoginNodeStatusCard(useCopyLogin: false)),
    );
    await tester.pumpAndSettle();
  }

  for (final latency in [100, 1000, 3500, null]) {
    testWidgets('漫绘节点延迟 $latency 保留状态色，图标只保留刷新', (tester) async {
      probeWith(latency);
      SharedPreferences.setMockInitialValues({});
      await UserManager().init();
      await tester.pumpWidget(
        wrapWithApp(
          const LoginNodeStatusCard(useCopyLogin: false),
          theme: InkTheme.apply(ThemeData.dark()),
        ),
      );
      await tester.pumpAndSettle();
      final card = find.byType(LoginNodeStatusCard);
      final ink = InkTheme.maybeOf(tester.element(card))!;
      final color = switch (latency) {
        100 => ink.success,
        1000 => ink.warning,
        _ => ink.danger,
      };
      final icons = find.descendant(of: card, matching: find.byType(Icon));
      expect(tester.widget<Icon>(icons).icon, AppGlyph.refresh);
      expect(
        tester
            .widget<Text>(find.text(latency == null ? '超时' : '$latency ms'))
            .style
            ?.color,
        color,
      );
      final container = tester.widget<Container>(
        find.descendant(of: card, matching: find.byType(Container)).first,
      );
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.borderRadius, BorderRadius.zero);
      expect(decoration.border!.top.color, ink.border);
      expect(decoration.boxShadow!.single.blurRadius, 0);
      expect(decoration.boxShadow!.single.offset, const Offset(3, 3));
    });
  }

  for (final (latency, color, outlined) in [
    (120, AppStatusColors.success, false),
    (1500, AppStatusColors.warning, false),
    (3500, AppStatusColors.danger, true),
    (null, AppStatusColors.danger, true),
  ]) {
    final value = latency == null ? '超时' : '$latency ms';
    testWidgets('$value：保留延迟色和描边，图标只保留右侧刷新', (tester) async {
      probeWith(latency);
      await pumpCard(tester);
      final card = find.byType(LoginNodeStatusCard);
      final cs = Theme.of(tester.element(card)).colorScheme;
      expect(tester.widget<Text>(find.text(value)).style?.color, color(cs));
      final containers = tester.widgetList<Container>(
        find.descendant(of: card, matching: find.byType(Container)),
      );
      final decoration = containers.first.decoration! as BoxDecoration;
      expect(decoration.border != null, outlined);
      final decorations = containers
          .map((c) => c.decoration)
          .whereType<BoxDecoration>();
      expect(decorations.any((d) => d.shape == BoxShape.circle), isFalse);
      final icons = find.descendant(of: card, matching: find.byType(Icon));
      expect(tester.widget<Icon>(icons).icon, AppGlyph.refresh);
    });
  }
}
