import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/main.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/utils/kira_links.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> clipboardCalls;
  late String clipboardText;

  setUp(() {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    clipboardCalls = [];
    clipboardText = '普通文本';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method.startsWith('Clipboard.')) {
            clipboardCalls.add(call.method);
          }
          if (call.method == 'Clipboard.hasStrings') {
            return {'value': true};
          }
          if (call.method == 'Clipboard.getData') {
            return {'text': clipboardText};
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    teardownSecureCredentialStoreForTest();
  });

  Future<void> launchApp(WidgetTester tester) async {
    // 直接启动通用设置页，避免无关首页数据加载。
    tester.binding.platformDispatcher.defaultRouteNameTestValue = '/general';
    addTearDown(
      tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
    );
    await UserManager().init();
    await tester.pumpWidget(const ProviderScope(child: KiraApp()));
    await tester.pumpAndSettle();
  }

  Future<void> resumeApp(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  testWidgets('默认启动和回前台均不访问剪贴板', (tester) async {
    await launchApp(tester);
    expect(clipboardCalls, isEmpty);
    await resumeApp(tester);
    expect(clipboardCalls, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('分享链接提示使用 Tabler 关闭按钮，关闭后不跳转', (tester) async {
    SharedPreferences.setMockInitialValues({
      'auto_check_clipboard_shared_links': true,
    });
    clipboardText = '《测试漫画》kira://open/comic/test-book';
    await launchApp(tester);
    final snack = find.byType(SnackBar);
    expect(
      find.descendant(of: snack, matching: find.byType(SnackBarAction)),
      findsOneWidget,
    );
    final close = find.descendant(
      of: snack,
      matching: find.byIcon(AppGlyph.close),
    );
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(snack, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('启动跳过已分享链接，回前台按会话记录去重并识别下一条', (tester) async {
    SharedPreferences.setMockInitialValues({
      'auto_check_clipboard_shared_links': true,
    });
    await SharedLinkRecord.markHandled('mine');
    clipboardText = KiraLinks.comicDetail('mine');
    await launchApp(tester);
    final snack = find.byType(SnackBar);
    expect(snack, findsNothing);

    // 另一条分享覆盖持久化记录，但剪贴板没变，本次会话仍不重复提示。
    await SharedLinkRecord.markHandled('other');
    await resumeApp(tester);
    expect(snack, findsNothing);
    expect(await SharedLinkRecord.read(), 'other');

    clipboardText = KiraLinks.comicDetail('next');
    await resumeApp(tester);
    expect(snack, findsOneWidget);
    expect(await SharedLinkRecord.read(), 'next');
    expect(tester.takeException(), isNull);
    tester.binding.platformDispatcher.clearDefaultRouteNameTestValue();
    await tester.pumpWidget(wrapWithApp(const SizedBox.shrink()));
  });

  testWidgets('开启后启动读取，关闭后回前台停止读取', (tester) async {
    SharedPreferences.setMockInitialValues({
      'auto_check_clipboard_shared_links': true,
    });
    await launchApp(tester);
    expect(clipboardCalls, contains('Clipboard.getData'));

    clipboardCalls.clear();
    await resumeApp(tester);
    expect(clipboardCalls, contains('Clipboard.getData'));

    await UserManager().general.setAutoCheckClipboardSharedLinks(false);
    clipboardCalls.clear();
    await resumeApp(tester);
    expect(clipboardCalls, isEmpty);

    await UserManager().general.setAutoCheckClipboardSharedLinks(true);
    await resumeApp(tester);
    expect(clipboardCalls, contains('Clipboard.getData'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
