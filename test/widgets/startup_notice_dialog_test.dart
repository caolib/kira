import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/general_settings.dart';
import 'package:kira/models/remote_notice.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/widgets/notice_card.dart';
import 'package:kira/widgets/startup_notice_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../test_helpers.dart';

class _FailingNoticePreferences extends SharedPreferencesStorePlatform {
  final values = <String, Object>{'flutter.app_logging_enabled': false};
  bool failWrite = true;

  @override
  Future<Map<String, Object>> getAll() async => {...values};

  @override
  Future<bool> setValue(String type, String key, Object value) async {
    if (failWrite) throw StateError('磁盘写入失败');
    values[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    values.remove(key);
    return true;
  }

  @override
  Future<bool> clear() async {
    values.clear();
    return true;
  }
}

Widget _launcher({bool manual = false, bool preview = false}) => Builder(
  builder: (context) => TextButton(
    onPressed: () => unawaited(
      manual
          ? showStartupNotice(context, preview: preview)
          : showStartupNoticeIfNeeded(context),
    ),
    child: const Text('打开通知'),
  ),
);

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('打开通知'));
  await tester.pump();
  await tester.pump();
}

Future<void> _close(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(FilledButton, '我知道了'));
  await tester.pumpAndSettle();
}

void main() {
  const key = GeneralSettings.startupNoticeStateKey;
  final settings = GeneralSettings();

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({'app_logging_enabled': false});
    await settings.initFromPrefs(await SharedPreferences.getInstance());
  });
  tearDown(() {
    settings.resetPrefsCache();
    SharedPreferences.setMockInitialValues({});
    teardownSecureCredentialStoreForTest();
  });

  testWidgets('首次等待完整 15 秒，确认后不再自动显示，且没有勾选框', (tester) async {
    await tester.pumpWidget(wrapWithApp(_launcher()));
    await _open(tester);
    expect(find.text('重要通知'), findsOneWidget);
    expect(find.textContaining('不要在任何公开平台（抖音、B站等）宣传、推广本应用'), findsOneWidget);
    expect(find.text('我知道了（15 秒）'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.text('不再显示'), findsNothing);
    await tester.pump(const Duration(seconds: 14));
    expect(find.text('我知道了（1 秒）'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(key), isNull);
    await tester.pump(const Duration(seconds: 1));
    await _close(tester);
    expect(prefs.getString(key), 'read');
    await settings.initFromPrefs(prefs);
    await _open(tester);
    expect(find.byType(AlertDialog), findsNothing);
  });

  for (final state in ['read', 'hidden']) {
    testWidgets('主动重开已读公告不再次倒计时，也不改写原记录 $state', (tester) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, state);
      await settings.initFromPrefs(prefs);
      await tester.pumpWidget(wrapWithApp(_launcher(manual: true)));
      await _open(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('我知道了'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNothing);
      await tester.pump(const Duration(milliseconds: 200));
      await _close(tester);
      expect(prefs.getString(key), state);
      await tester.pumpWidget(wrapWithApp(_launcher()));
      await _open(tester);
      expect(find.byType(AlertDialog), findsNothing);
    });
  }

  for (final state in [null, 'read', 'hidden']) {
    testWidgets('调试预览每次强制 15 秒，不改变持久化状态 $state', (tester) async {
      final prefs = await SharedPreferences.getInstance();
      if (state != null) await prefs.setString(key, state);
      await settings.initFromPrefs(prefs);
      await tester.pumpWidget(
        wrapWithApp(_launcher(manual: true, preview: true)),
      );
      for (var i = 0; i < 2; i++) {
        await _open(tester);
        expect(find.text('我知道了（15 秒）'), findsOneWidget);
        expect(find.byType(CheckboxListTile), findsNothing);
        await tester.pump(const Duration(seconds: 14));
        expect(find.text('我知道了（1 秒）'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(prefs.getString(key), state);
        await tester.pump(const Duration(seconds: 1));
        await _close(tester);
        expect(prefs.getString(key), state);
        expect(settings.showStartupNotice, state == null);
        expect(settings.startupNoticeRead, state != null);
      }
    });
  }

  testWidgets('返回键、Esc、点击遮罩不能绕过首次阅读', (tester) async {
    await tester.pumpWidget(wrapWithApp(_launcher()));
    await _open(tester);
    await tester.pump(const Duration(seconds: 1));
    await tester.binding.handlePopRoute();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.tapAt(const Offset(5, 5));
    await tester.pump();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(settings.startupNoticeRead, isFalse);
    await tester.pump(const Duration(seconds: 14));
    await _close(tester);
  });

  testWidgets('切到后台暂停倒计时，返回前台继续剩余阅读时间', (tester) async {
    await tester.pumpWidget(wrapWithApp(_launcher()));
    await _open(tester);
    await tester.pump(const Duration(seconds: 5));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 15));
    expect(find.text('我知道了（10 秒）'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 9));
    expect(find.text('我知道了（1 秒）'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await _close(tester);
  });

  testWidgets('提前销毁取消计时，不记录已读，重建仍须等待 15 秒', (tester) async {
    await tester.pumpWidget(wrapWithApp(_launcher()));
    await _open(tester);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 15));
    expect(settings.startupNoticeRead, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(wrapWithApp(_launcher()));
    await _open(tester);
    expect(find.text('我知道了（15 秒）'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('保存失败显示实际原因并保留弹窗，重试成功才关闭', (tester) async {
    final backend = _FailingNoticePreferences();
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesStorePlatform.instance = backend;
    settings.resetPrefsCache();
    await settings.initFromPrefs(await SharedPreferences.getInstance());
    await tester.pumpWidget(wrapWithApp(_launcher()));
    await _open(tester);
    await tester.pump(const Duration(seconds: 15));
    await _close(tester);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('保存失败：Bad state: 磁盘写入失败'), findsOneWidget);
    expect(settings.startupNoticeRead, isFalse);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
    backend.failWrite = false;
    await _close(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(backend.values['flutter.$key'], 'read');
  });

  for (final size in [
    const Size(375, 667),
    const Size(667, 375),
    const Size(1280, 800),
  ]) {
    for (final brightness in Brightness.values) {
      testWidgets('$size / $brightness / 大字号与减少动画：布局不溢出', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          wrapWithApp(
            _launcher(),
            theme: ThemeData(brightness: brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2),
                disableAnimations: true,
              ),
              child: child!,
            ),
          ),
        );
        await _open(tester);
        final style = NoticeVisualStyle.forType(
          Theme.of(tester.element(find.byType(NoticeCard))).colorScheme,
          RemoteNoticeType.caution,
        );
        final card = tester.widget<Card>(find.byType(Card));
        final border = (card.shape! as RoundedRectangleBorder).side;
        expect(border.width, 2);
        expect(border.color, style.accent);
        expect(card.color, style.surface);
        expect(card.color!.a, 1);
        expect(
          find.byIcon(AppGlyph.reportGmailerrorredRounded),
          findsOneWidget,
        );
        expect(
          tester.widget<NoticeBody>(find.byType(NoticeBody)).type,
          RemoteNoticeType.caution,
        );
        await tester.pump(const Duration(seconds: 15));
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('我知道了'));
        await _close(tester);
      });
    }
  }

  testWidgets('繁体镜像显示对应标题与倒计时', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        _launcher(),
        locale: const Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hant',
        ),
      ),
    );
    await _open(tester);
    expect(find.text('重要通知'), findsOneWidget);
    expect(find.text('我知道了（15 秒）'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
