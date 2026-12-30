import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/theme_settings.dart';
import 'package:kira/models/user_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../test_helpers.dart';

class _StylePreferences extends InMemorySharedPreferencesStore {
  _StylePreferences() : super.empty();

  bool reject = false;
  Object? error;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == 'flutter.interface_style') {
      if (error case final failure?) throw failure;
      if (reject) return false;
    }
    return super.setValue(valueType, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ThemeSettings settings;

  setUp(() async {
    settings = ThemeSettings();
    settings.resetPrefsCache();
  });

  group('interface style', () {
    setUp(() {
      setupSecureCredentialStoreForTest();
      SharedPreferences.setMockInitialValues({});
    });

    tearDown(() {
      teardownSecureCredentialStoreForTest();
      settings.resetPrefsCache();
      SharedPreferences.setMockInitialValues({});
    });

    test(
      'missing, unknown and malformed values fall back without rewriting',
      () async {
        for (final raw in [null, 'default', 'future', 'INK', 1]) {
          SharedPreferences.setMockInitialValues({'interface_style': ?raw});
          final prefs = await SharedPreferences.getInstance();
          await settings.initFromPrefs(prefs);
          expect(settings.interfaceStyle, InterfaceStyle.standard);
          expect(prefs.get('interface_style'), raw);
          await settings.setInterfaceStyle(InterfaceStyle.ink);
        }
      },
    );

    test(
      'stable strings and one notification per change through UserManager',
      () async {
        final user = UserManager();
        await user.init();
        await user.init();
        final prefs = await SharedPreferences.getInstance();
        final direct = <InterfaceStyle>[];
        final forwarded = <InterfaceStyle>[];
        void onTheme() => direct.add(settings.interfaceStyle);
        void onUser() => forwarded.add(user.theme.interfaceStyle);
        settings.addListener(onTheme);
        user.addListener(onUser);
        addTearDown(() {
          settings.removeListener(onTheme);
          user.removeListener(onUser);
        });

        await settings.setInterfaceStyle(InterfaceStyle.standard);
        expect(prefs.containsKey('interface_style'), isFalse);
        await Future.wait([
          settings.setInterfaceStyle(InterfaceStyle.ink),
          settings.setInterfaceStyle(InterfaceStyle.ink),
        ]);
        expect(prefs.getString('interface_style'), 'ink');
        expect(direct, [InterfaceStyle.ink]);
        expect(forwarded, direct);
        await settings.setInterfaceStyle(InterfaceStyle.standard);
        expect(prefs.getString('interface_style'), 'default');
        expect(direct, [InterfaceStyle.ink, InterfaceStyle.standard]);
        expect(forwarded, direct);
      },
    );

    test('rapid changes respect the last requested style', () async {
      final prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      await Future.wait([
        settings.setInterfaceStyle(InterfaceStyle.ink),
        settings.setInterfaceStyle(InterfaceStyle.standard),
      ]);
      expect(settings.interfaceStyle, InterfaceStyle.standard);
      expect(prefs.getString('interface_style'), 'default');
    });

    test(
      'rejected writes and exceptions preserve selection and allow retry',
      () async {
        final platform = _StylePreferences()..reject = true;
        SharedPreferencesStorePlatform.instance = platform;
        final prefs = await SharedPreferences.getInstance();
        await settings.initFromPrefs(prefs);
        var changes = 0;
        void listener() => changes++;
        settings.addListener(listener);
        addTearDown(() => settings.removeListener(listener));
        await expectLater(
          settings.setInterfaceStyle(InterfaceStyle.ink),
          throwsStateError,
        );
        expect(prefs.containsKey('interface_style'), isFalse);
        expect(settings.interfaceStyle, InterfaceStyle.standard);
        expect(changes, 0);

        platform.reject = false;
        await settings.setInterfaceStyle(InterfaceStyle.ink);
        final failure = StateError('disk unavailable');
        platform.error = failure;
        await expectLater(
          settings.setInterfaceStyle(InterfaceStyle.standard),
          throwsA(same(failure)),
        );
        expect(settings.interfaceStyle, InterfaceStyle.ink);
        expect(changes, 1);
        expect(prefs.getString('interface_style'), 'ink');
        await prefs.reload();
        expect(prefs.getString('interface_style'), 'ink');
        platform.error = null;
        await settings.setInterfaceStyle(InterfaceStyle.standard);
        expect(changes, 2);
      },
    );
  });

  test(
    'defaults to selectedOnly when no bottom-nav preference exists',
    () async {
      SharedPreferences.setMockInitialValues({});
      await settings.initFromPrefs(await SharedPreferences.getInstance());
      expect(settings.bottomNavLabelMode, BottomNavLabelMode.selectedOnly);
      expect(settings.bottomNavShowLabels, isTrue);
    },
  );

  test('migrates legacy true bool to selectedOnly mode', () async {
    SharedPreferences.setMockInitialValues({'bottom_nav_show_labels': true});
    await settings.initFromPrefs(await SharedPreferences.getInstance());
    expect(settings.bottomNavLabelMode, BottomNavLabelMode.selectedOnly);
    expect(settings.bottomNavShowLabels, isTrue);
  });

  test('migrates legacy false bool to hidden mode', () async {
    SharedPreferences.setMockInitialValues({'bottom_nav_show_labels': false});
    await settings.initFromPrefs(await SharedPreferences.getInstance());
    expect(settings.bottomNavLabelMode, BottomNavLabelMode.hidden);
    expect(settings.bottomNavShowLabels, isFalse);
  });

  test('prefers explicit label mode over legacy bool', () async {
    SharedPreferences.setMockInitialValues({
      'bottom_nav_show_labels': false,
      'bottom_nav_label_mode': BottomNavLabelMode.selectedOnly.name,
    });
    await settings.initFromPrefs(await SharedPreferences.getInstance());
    expect(settings.bottomNavLabelMode, BottomNavLabelMode.selectedOnly);
  });

  test('setBottomNavLabelMode writes mode and legacy bool', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await settings.initFromPrefs(prefs);
    // 「始终显示文字」只在非悬浮下可选（悬浮会把它降为选中项显示）。
    await settings.setFloatingNavEnabled(false);

    await settings.setBottomNavLabelMode(BottomNavLabelMode.hidden);
    expect(settings.bottomNavLabelMode, BottomNavLabelMode.hidden);
    expect(prefs.getString('bottom_nav_label_mode'), 'hidden');
    expect(prefs.getBool('bottom_nav_show_labels'), isFalse);

    await settings.setBottomNavLabelMode(BottomNavLabelMode.always);
    expect(settings.bottomNavLabelMode, BottomNavLabelMode.always);
    expect(prefs.getString('bottom_nav_label_mode'), 'always');
    expect(prefs.getBool('bottom_nav_show_labels'), isTrue);
  });

  test('nav swipe defaults to enabled and persists when toggled', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await settings.initFromPrefs(prefs);

    expect(settings.navSwipeEnabled, isTrue);

    await settings.setNavSwipeEnabled(false);
    expect(settings.navSwipeEnabled, isFalse);
    expect(prefs.getBool('nav_swipe_enabled'), isFalse);

    await settings.initFromPrefs(prefs);
    expect(settings.navSwipeEnabled, isFalse);
  });

  test('floating nav defaults to enabled and persists when toggled', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await settings.initFromPrefs(prefs);

    expect(settings.floatingNavEnabled, isTrue);

    await settings.setFloatingNavEnabled(false);
    expect(settings.floatingNavEnabled, isFalse);
    expect(prefs.getBool('nav_floating_enabled'), isFalse);

    await settings.initFromPrefs(prefs);
    expect(settings.floatingNavEnabled, isFalse);
  });

  test('开启悬浮会把「始终显示文字」降为选中项显示', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await settings.initFromPrefs(prefs);

    await settings.setFloatingNavEnabled(false);
    await settings.setBottomNavLabelMode(BottomNavLabelMode.always);
    expect(settings.bottomNavLabelMode, BottomNavLabelMode.always);

    await settings.setFloatingNavEnabled(true);
    expect(settings.bottomNavLabelMode, BottomNavLabelMode.selectedOnly);
    expect(prefs.getString('bottom_nav_label_mode'), 'selectedOnly');
  });

  test('悬浮开着时选「始终显示文字」会被降级', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await settings.initFromPrefs(prefs);

    expect(settings.floatingNavEnabled, isTrue);
    await settings.setBottomNavLabelMode(BottomNavLabelMode.always);
    expect(settings.bottomNavLabelMode, BottomNavLabelMode.selectedOnly);
  });

  test('旧数据同时存着悬浮与「始终显示文字」时按互斥规则加载', () async {
    SharedPreferences.setMockInitialValues({
      'nav_floating_enabled': true,
      'bottom_nav_label_mode': 'always',
    });
    final prefs = await SharedPreferences.getInstance();
    await settings.initFromPrefs(prefs);

    expect(settings.bottomNavLabelMode, BottomNavLabelMode.selectedOnly);
  });

  test('back exit confirm defaults to enabled and persists', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await settings.initFromPrefs(prefs);

    expect(settings.backExitConfirm, isTrue);

    await settings.setBackExitConfirm(false);
    expect(settings.backExitConfirm, isFalse);
    expect(prefs.getBool('back_exit_confirm'), isFalse);

    await settings.initFromPrefs(prefs);
    expect(settings.backExitConfirm, isFalse);
  });

  test('uses default appearance sizing preferences', () async {
    SharedPreferences.setMockInitialValues({});
    await settings.initFromPrefs(await SharedPreferences.getInstance());

    expect(settings.defaultFontSize, ThemeSettings.defaultAppFontSize);
    expect(settings.cardShadowElevation, 2.0);
  });

  test('keeps a saved zero card shadow elevation', () async {
    SharedPreferences.setMockInitialValues({'card_shadow_elevation': 0.0});
    await settings.initFromPrefs(await SharedPreferences.getInstance());

    expect(settings.cardShadowElevation, 0.0);
  });

  test('persists and clamps appearance sizing preferences', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await settings.initFromPrefs(prefs);

    await settings.setDefaultFontSize(16);
    await settings.setCardShadowElevation(2.5);

    expect(prefs.getDouble('default_font_size'), 16);
    expect(prefs.getDouble('card_shadow_elevation'), 2.5);

    await settings.setDefaultFontSize(100);
    await settings.setCardShadowElevation(100);

    expect(settings.defaultFontSize, ThemeSettings.maxDefaultFontSize);
    expect(settings.cardShadowElevation, ThemeSettings.maxCardShadowElevation);
    await settings.setCardShadowElevation(-1);
    expect(settings.cardShadowElevation, ThemeSettings.minCardShadowElevation);
  });

  test('reduce motion defaults off and persists when toggled', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await settings.initFromPrefs(prefs);

    expect(settings.reduceMotion, isFalse);

    await settings.setReduceMotion(true);
    expect(settings.reduceMotion, isTrue);
    expect(prefs.getBool('reduce_motion'), isTrue);

    await settings.initFromPrefs(prefs);
    expect(settings.reduceMotion, isTrue);
  });

  test(
    'loads a clamped card shadow elevation and notifies on change',
    () async {
      SharedPreferences.setMockInitialValues({'card_shadow_elevation': 99.0});
      await settings.initFromPrefs(await SharedPreferences.getInstance());

      expect(
        settings.cardShadowElevation,
        ThemeSettings.maxCardShadowElevation,
      );

      var notifications = 0;
      void listener() => notifications++;
      settings.addListener(listener);

      await settings.setCardShadowElevation(1.5);

      expect(settings.cardShadowElevation, 1.5);
      expect(notifications, 1);
      settings.removeListener(listener);
    },
  );
}
