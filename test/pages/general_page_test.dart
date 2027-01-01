import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/general_page.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/ink_settings.dart';
import 'package:kira/widgets/select_tile.dart';
import 'package:kira/widgets/setting_action_tile.dart';
import 'package:kira/widgets/setting_search_target.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({
      'user_token': 'token',
      'saved_username': 'alice',
      'saved_password': 'secret',
      'auto_login': true,
    });
  });

  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('漫绘通用页开关可用键盘、拖动和整行点击，语义跟随状态', (tester) async {
    final user = UserManager();
    await user.init();
    await tester.pumpWidget(
      wrapWithApp(
        const GeneralPage(),
        theme: InkTheme.apply(ThemeData.light()),
        wrapInScaffold: false,
      ),
    );
    await tester.pumpAndSettle();
    final tile = find.widgetWithText(ListTile, '显示Banner');
    final toggle = find.descendant(of: tile, matching: find.byType(Switch));
    expect(tester.getSize(tile).height, greaterThanOrEqualTo(48));
    expect(
      tester.getSemantics(toggle),
      isSemantics(
        label: '显示Banner',
        hasToggledState: true,
        isToggled: true,
        hasTapAction: true,
      ),
    );
    final icon = tester.widget<Switch>(toggle).thumbIcon!;
    expect(icon.resolve({WidgetState.selected})?.icon, AppGlyph.check);
    expect(icon.resolve({}), isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(user.bannerVisible, isFalse);
    expect(
      tester.getSemantics(toggle),
      isSemantics(hasToggledState: true, isToggled: false),
    );
    await tester.drag(toggle, const Offset(44, 0));
    await tester.pumpAndSettle();
    expect(user.bannerVisible, isTrue);
    await tester.tap(find.text('显示Banner'));
    await tester.pumpAndSettle();
    expect(user.bannerVisible, isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 1024.0]) {
    testWidgets('漫绘深色通用页保留语言、缓存、AI 和重置确认，宽度 $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 840);
      addTearDown(tester.view.reset);
      final user = UserManager();
      await user.init();
      await tester.pumpWidget(
        wrapWithApp(
          const SettingSearchScope(
            targetId: 'general.languageTitle',
            child: GeneralPage(),
          ),
          theme: InkTheme.apply(ThemeData.dark()),
          wrapInScaffold: false,
          builder: (context, child) => MediaQuery.withClampedTextScaling(
            minScaleFactor: width == 320 ? 2.5 : 1,
            child: child!,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find
            .byKey(const ValueKey('setting-highlight-general.languageTitle'))
            .hitTestable(),
        findsOneWidget,
      );
      expect(find.text('使用习惯'), findsOneWidget);
      expect(find.text('工具'), findsOneWidget);
      expect(find.text('缓存管理'), findsOneWidget);
      expect(find.text('AI配置'), findsOneWidget);
      if (width > 900) {
        expect(
          tester.getCenter(find.text('工具')).dx,
          greaterThan(tester.getCenter(find.text('使用习惯')).dx),
        );
      }
      await tester.tap(find.byType(SelectTile<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('简体中文').last);
      await tester.pumpAndSettle();
      expect(user.locale, 'zh');
      final warning = find.widgetWithText(InkSettingsWarning, '重置应用');
      await tester.ensureVisible(warning);
      await tester.pumpAndSettle();
      final ink = InkTheme.maybeOf(tester.element(warning))!;
      final reset = tester.widget<ListTile>(
        find.widgetWithText(ListTile, '重置应用'),
      );
      expect(reset.textColor, ink.danger);
      expect(
        tester.widget<Icon>(find.byIcon(AppGlyph.reset)).color,
        ink.danger,
      );
      await tester.tap(warning);
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.textContaining('且无法撤销')).style?.color,
        ink.warning,
      );
      final confirm = find.widgetWithText(FilledButton, '确认重置');
      final button = tester.widget<FilledButton>(confirm);
      expect(button.onPressed, isNull);
      expect(
        button.style?.backgroundColor?.resolve({WidgetState.disabled}),
        isNull,
      );
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), '重置');
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '重置应用');
      await tester.pumpAndSettle();
      final enabled = tester.widget<FilledButton>(confirm);
      expect(enabled.onPressed, isNotNull);
      expect(enabled.style?.backgroundColor?.resolve({}), ink.danger);
      expect(enabled.style?.foregroundColor?.resolve({}), ink.paper);
      expect(confirm.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('Banner 开关与子 store 双向同步并即时刷新', (tester) async {
    final user = UserManager();
    await user.init();
    await tester.pumpWidget(
      wrapWithApp(const GeneralPage(), wrapInScaffold: false),
    );
    await tester.pumpAndSettle();
    final tile = find.widgetWithText(SwitchListTile, '显示Banner');
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(user.bannerVisible, isFalse);
    expect(user.theme.bannerVisible, isFalse);
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('banner_visible'), isFalse);

    await user.theme.setBannerVisible(true);
    await tester.pumpAndSettle();
    expect(user.bannerVisible, isTrue);
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);
    expect(prefs.getBool('banner_visible'), isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('剪贴板分享链接开关默认关闭、即时同步并持久化', (tester) async {
    final user = UserManager();
    await user.init();
    await tester.pumpWidget(
      wrapWithApp(const GeneralPage(), wrapInScaffold: false),
    );
    await tester.pumpAndSettle();
    final tile = find.widgetWithText(SwitchListTile, '自动识别剪贴板分享链接');
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(user.general.autoCheckClipboardSharedLinks, isTrue);
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('auto_check_clipboard_shared_links'), isTrue);

    await user.init();
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);

    await user.general.setAutoCheckClipboardSharedLinks(false);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
    expect(prefs.getBool('auto_check_clipboard_shared_links'), isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('reset app requires exact confirmation text', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await UserManager().init();

    await tester.pumpWidget(
      wrapWithApp(const GeneralPage(), wrapInScaffold: false),
    );
    await tester.pumpAndSettle();

    final resetTile = find.text('重置应用').first;
    await tester.scrollUntilVisible(resetTile, 100);
    expect(
      tester.widget<ListTile>(find.widgetWithText(ListTile, '重置应用')).textColor,
      isNull,
    );
    await tester.tap(resetTile);
    await tester.pumpAndSettle();

    FilledButton button() =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, '确认重置'));

    expect(button().onPressed, isNull);

    await tester.enterText(find.byType(TextField).last, '重置');
    await tester.pump();
    expect(button().onPressed, isNull);

    await tester.enterText(find.byType(TextField).last, '重置应用');
    await tester.pump();
    expect(button().onPressed, isNotNull);
    expect(button().style, isNull);
  });

  // 备份与同步入口已迁至「我的」页，与「AI 配置」互换位置。
  testWidgets(
    'general page links to AI config instead of legacy export tiles',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await UserManager().init();

      await tester.pumpWidget(
        wrapWithApp(const GeneralPage(), wrapInScaffold: false),
      );
      await tester.pumpAndSettle();

      expect(
        find.ancestor(of: find.text('导出设置'), matching: find.byType(ListTile)),
        findsNothing,
      );
      expect(
        find.ancestor(of: find.text('导入设置'), matching: find.byType(ListTile)),
        findsNothing,
      );
      expect(find.byType(SettingActionTile), findsNothing);
      expect(find.text('AI配置'), findsOneWidget);
      expect(find.text('备份与同步'), findsNothing);
    },
  );

  testWidgets('wide screen puts AI config and reset in the right column', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await UserManager().init();

    await tester.pumpWidget(
      wrapWithApp(const GeneralPage(), wrapInScaffold: false),
    );
    await tester.pumpAndSettle();

    final settings = tester.getTopLeft(find.text('显示Banner'));
    final aiConfig = tester.getTopLeft(find.text('AI配置'));
    final reset = tester.getTopLeft(find.text('重置应用'));

    // 左列设置组,右列 AI 配置在上、重置在下。
    expect(aiConfig.dx, greaterThan(settings.dx));
    expect(reset.dx, aiConfig.dx);
    expect(reset.dy, greaterThan(aiConfig.dy));
  });
}
