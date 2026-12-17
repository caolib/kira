import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/general_page.dart';
import 'package:kira/pages/profile_page.dart';
import 'package:kira/pages/settings_search_page.dart';
import 'package:kira/providers/settings_search_provider.dart';
import 'package:kira/routing/dismiss_keyboard_observer.dart';
import 'package:kira/settings/general_setting_entries.dart';
import 'package:kira/settings/setting_search_entry.dart';
import 'package:kira/settings/setting_search_index.dart';
import 'package:kira/widgets/setting_search_target.dart';
import 'package:kira/widgets/settings_search_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

Future<GoRouter> _pumpSearch(
  WidgetTester tester, {
  List<SettingSearchEntry>? entries,
  Locale locale = const Locale('zh'),
}) async {
  final router = GoRouter(
    initialLocation: '/settings-search',
    observers: [DismissKeyboardObserver()],
    routes: [
      GoRoute(
        path: '/settings-search',
        builder: (_, _) => const SettingsSearchPage(),
      ),
      GoRoute(
        path: '/general',
        name: 'general',
        builder: (_, state) => SettingSearchScope(
          targetId: state.uri.queryParameters['setting'],
          child: const GeneralPage(),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    wrapWithApp(
      ProviderScope(
        overrides: [
          settingsSearchIndexProvider.overrideWithValue(
            SettingSearchIndex(entries ?? generalSettingEntries()),
          ),
        ],
        child: Router.withConfig(config: router),
      ),
      wrapInScaffold: false,
      locale: locale,
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

Future<void> _typeQuery(WidgetTester tester, String text) async {
  await tester.enterText(
    find.descendant(
      of: find.byKey(const ValueKey('settings-search-field')),
      matching: find.byType(TextField),
    ),
    text,
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    await UserManager().init();
  });
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets(
    'query navigates to exact setting without changing it and survives back',
    (tester) async {
      final router = await _pumpSearch(tester);
      final originalLocale = UserManager().locale;
      await _typeQuery(tester, '繁體');
      final result = find.byKey(
        const ValueKey('settings-search-result-general.languageTitle'),
      );
      expect(result, findsOneWidget);
      await tester.tap(result);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('setting-highlight-general.languageTitle')),
        findsOneWidget,
      );
      expect(UserManager().locale, originalLocale);
      expect(tester.testTextInput.isVisible, isFalse);
      router.pop();
      await tester.pumpAndSettle();
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.controller.text, '繁體');
      expect(field.focusNode.hasFocus, isFalse);
      expect(result, findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('unmet prerequisites reveal enabling control, never toggle it', (
    tester,
  ) async {
    final initialNovel = UserManager().showNovel;
    final entries = [
      SettingSearchEntry(
        id: 'general.languageTitle',
        route: 'general',
        title: (_) => '测试条件设置',
        category: (_) => '通用',
        prerequisite: () async => SettingSearchPrerequisite(
          targetId: 'general.novelTitle',
          reason: (_) => '轻小说开关',
        ),
      ),
    ];
    await _pumpSearch(tester, entries: entries);
    await _typeQuery(tester, '测试');
    expect(find.textContaining('需先调整：轻小说开关'), findsOneWidget);
    await tester.tap(
      find.byKey(
        const ValueKey('settings-search-result-general.languageTitle'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('setting-highlight-general.novelTitle')),
      findsOneWidget,
    );
    expect(UserManager().showNovel, initialNovel);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('activation rechecks prerequisite after cached result', (
    tester,
  ) async {
    var blocked = true;
    var calls = 0;
    await _pumpSearch(
      tester,
      entries: [
        SettingSearchEntry(
          id: 'general.languageTitle',
          route: 'general',
          title: (_) => '测试配置',
          category: (_) => '通用',
          prerequisite: () async {
            calls++;
            return blocked
                ? SettingSearchPrerequisite(
                    targetId: 'general.novelTitle',
                    reason: (_) => '轻小说开关',
                  )
                : null;
          },
        ),
      ],
    );
    await _typeQuery(tester, '测试');
    expect(calls, 1);
    blocked = false;
    await tester.tap(
      find.byKey(
        const ValueKey('settings-search-result-general.languageTitle'),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(
      find.byKey(const ValueKey('setting-highlight-general.languageTitle')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'offscreen reset setting opens without triggering destructive action',
    (tester) async {
      await _pumpSearch(tester);
      await _typeQuery(tester, '重置应用');
      await tester.tap(
        find.byKey(
          const ValueKey('settings-search-result-general.resetAppTitle'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('setting-highlight-general.resetAppTitle')),
        findsOneWidget,
      );
      expect(find.text('重置应用'), findsOneWidget);
      expect(find.text('确认重置应用'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'profile search entry pushes search page and hides keyboard on back',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/profile',
        observers: [DismissKeyboardObserver()],
        routes: [
          GoRoute(path: '/profile', builder: (_, _) => const ProfilePage()),
          GoRoute(
            path: '/settings-search',
            name: 'settings_search',
            builder: (_, _) => const SettingsSearchPage(),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        wrapWithApp(
          ProviderScope(
            overrides: [
              settingsSearchIndexProvider.overrideWithValue(
                SettingSearchIndex(generalSettingEntries()),
              ),
            ],
            child: Router.withConfig(config: router),
          ),
          wrapInScaffold: false,
        ),
      );
      await tester.pumpAndSettle();
      final entry = find.descendant(
        of: find.byType(ProfilePage),
        matching: find.byType(SearchBar),
      );
      expect(entry, findsOneWidget);
      Finder heroIn(Type page) => find.descendant(
        of: find.byType(page),
        matching: find.byWidgetPredicate(
          (widget) => widget is Hero && widget.tag == settingsSearchBarHeroTag,
        ),
      );
      expect(heroIn(ProfilePage), findsOneWidget);
      await tester.tap(entry, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsSearchPage), findsOneWidget);
      expect(heroIn(SettingsSearchPage), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(SettingsSearchPage), findsNothing);
      final field = tester.widget<EditableText>(
        find.descendant(
          of: find.byType(ProfilePage),
          matching: find.byType(EditableText),
        ),
      );
      expect(field.focusNode.hasFocus, isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('empty state and Traditional UI work at large text size', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pumpSearch(
      tester,
      locale: const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    );
    expect(find.text('搜尋設定名稱或關鍵字'), findsOneWidget);
    await _typeQuery(tester, 'not-a-setting');
    expect(find.text('沒有符合的設定'), findsOneWidget);
    await tester.tap(find.byTooltip('清空'));
    await tester.pumpAndSettle();
    expect(find.text('沒有符合的設定'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
