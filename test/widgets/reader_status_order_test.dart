import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/reader_settings.dart';
import 'package:kira/widgets/reader_status_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account_storage_test_support.dart';
import '../test_helpers.dart';

void main() {
  const key = 'reader_status_overlay_order';
  const first = ['network', 'time', 'battery', 'page', 'fps'];
  const second = ['network', 'battery', 'time', 'page', 'fps'];
  late AccountPreferencesPlatform platform;
  late ReaderSettings reader;
  late List<List<String>> changes;

  setUp(() async {
    setupSecureCredentialStoreForTest();
    platform = AccountPreferencesPlatform()..install();
    reader = ReaderSettings();
    await reader.initFromPrefs(await SharedPreferences.getInstance());
    changes = [];
  });

  tearDown(() {
    ReaderSettings.resetForTest();
    platform.dispose();
    teardownSecureCredentialStoreForTest();
  });

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        SingleChildScrollView(
          child: ReaderStatusSettingsSection(
            onChanged: () => changes.add(reader.statusOverlayOrder),
          ),
        ),
      ),
    );
    await tester.tap(
      find.byKey(const ValueKey('reader-status-details-toggle')),
    );
    await tester.pumpAndSettle();
  }

  void reorder(WidgetTester tester, int from, int to) {
    tester
        .widget<ReorderableListView>(find.byType(ReorderableListView))
        .onReorderItem!(from, to);
  }

  double top(WidgetTester tester, String id) =>
      tester.getTopLeft(find.byKey(ValueKey(id))).dy;

  testWidgets('状态栏排序失败提示实际原因并回到原顺序，再次拖动可保存', (tester) async {
    await mount(tester);
    platform
      ..failKey = key
      ..failValue = first
      ..throwOnFailure = true;
    reorder(tester, 0, 1);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('injected'), findsOneWidget);
    expect(changes, isEmpty);
    expect(top(tester, 'time'), lessThan(top(tester, 'network')));

    reorder(tester, 0, 1);
    await tester.pumpAndSettle();
    expect(changes, [first]);
    expect(platform.values['flutter.$key'], first);
    expect(top(tester, 'time'), greaterThan(top(tester, 'network')));
  });

  for (final fail in [false, true]) {
    testWidgets('关闭设置后完成排序写入不再更新组件，保存失败：$fail', (tester) async {
      await mount(tester);
      final release = Completer<void>();
      platform.beforeWrite = (_, _) => release.future;
      if (fail) {
        platform
          ..failKey = key
          ..failValue = first;
      }
      reorder(tester, 0, 1);
      await tester.pumpWidget(wrapWithApp(const SizedBox.shrink()));
      release.complete();
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
      expect(
        reader.statusOverlayOrder,
        fail ? ReaderSettings.defaultStatusOverlayOrder : first,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('连续拖动基于当前预览，先完成的写入不覆盖后续顺序', (tester) async {
    await mount(tester);
    final a = Completer<void>();
    final b = Completer<void>();
    platform.beforeWrite = (_, _) => a.isCompleted ? b.future : a.future;
    reorder(tester, 0, 1);
    await tester.pump();
    reorder(tester, 1, 2);
    await tester.pump();
    expect(reader.statusOverlayOrder, ReaderSettings.defaultStatusOverlayOrder);
    expect(changes, isEmpty);
    expect(top(tester, 'time'), greaterThan(top(tester, 'battery')));

    a.complete();
    await tester.pumpAndSettle();
    expect(changes, [first]);
    expect(top(tester, 'time'), greaterThan(top(tester, 'battery')));
    b.complete();
    await tester.pumpAndSettle();
    expect(changes, [first, second]);
    expect(platform.values['flutter.$key'], second);
    expect(top(tester, 'time'), greaterThan(top(tester, 'battery')));
  });
}
