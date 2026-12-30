import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/l10n/app_localizations_zh.dart';
import 'package:kira/models/theme_settings.dart';
import 'package:kira/settings/feature_setting_entries.dart';
import 'package:kira/settings/general_setting_entries.dart';
import 'package:kira/settings/main_setting_entries.dart';
import 'package:kira/settings/setting_search_entry.dart';
import 'package:kira/settings/setting_search_index.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('both scripts and ink aliases lead to the interface style control', () {
    final index = SettingSearchIndex(mainSettingEntries());
    for (final query in [
      '界面风格',
      '介面風格',
      '墨线分镜',
      '墨線分鏡',
      '漫画风',
      '漫畫風',
      '墨水屏',
      '墨水螢幕',
      'e-ink',
    ]) {
      final match = index.search(query).first.entry;
      expect(match.id, 'appearance.appearanceInterfaceStyle', reason: query);
      expect(match.route, 'appearance');
      expect(match.prerequisite, isNull);
    }
  });

  test(
    'ink takes priority over dynamic colors only for hidden settings',
    () async {
      final theme = ThemeSettings();
      SharedPreferences.setMockInitialValues({'use_dynamic_color': true});
      await theme.initFromPrefs(await SharedPreferences.getInstance());
      final entries = {
        for (final entry in mainSettingEntries()) entry.id: entry,
      };
      Future<SettingSearchPrerequisite?> prerequisite(String key) async =>
          entries['appearance.appearance$key']!.prerequisite?.call();
      const manual = ['ThemeStyle', 'ThemeColor'];
      const other = ['DynamicColor', 'AmoledDark', 'CardShadowSize'];
      await theme.setInterfaceStyle(InterfaceStyle.ink);
      for (final name in [...manual, ...other]) {
        final required = await prerequisite(name);
        expect(
          required?.targetId,
          'appearance.appearanceInterfaceStyle',
          reason: name,
        );
        expect(required?.reason(AppLocalizationsZh()), '界面风格');
        expect(required?.reason(AppLocalizationsZhHant()), '介面風格');
      }
      for (final name in [
        'ThemeMode',
        'DarkCoverBrightness',
        'ReduceMotion',
        'AppFont',
        'TextScale',
      ]) {
        expect(await prerequisite(name), isNull, reason: name);
      }

      await theme.setInterfaceStyle(InterfaceStyle.standard);
      for (final name in manual) {
        expect(
          (await prerequisite(name))?.targetId,
          'appearance.appearanceDynamicColor',
        );
      }
      for (final name in other) {
        expect(await prerequisite(name), isNull);
      }
      final original = debugDefaultTargetPlatformOverride;
      addTearDown(() => debugDefaultTargetPlatformOverride = original);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(entries['appearance.appearanceDynamicColor']!.supported, isFalse);
      for (final name in manual) {
        expect(await prerequisite(name), isNull);
      }
      debugDefaultTargetPlatformOverride = original;
      await theme.setUseDynamicColor(false);
      for (final name in manual) {
        expect(await prerequisite(name), isNull);
      }
    },
  );

  test('empty queries do not list every preference', () {
    final index = SettingSearchIndex(generalSettingEntries());
    expect(index.search(''), isEmpty);
    expect(index.search(' \t　'), isEmpty);
  });

  test('both scripts and aliases find the same stable destination', () {
    final index = SettingSearchIndex(generalSettingEntries());
    for (final query in ['语言', '語言', '繁体', '繁體', ' LANGUAGE ', 'ＬＡＮＧＵＡＧＥ']) {
      expect(index.search(query).first.entry.id, 'general.languageTitle');
    }
    expect(
      index.search('剪貼簿').first.entry.id,
      'general.autoCheckClipboardSharedLinksTitle',
    );
  });

  test(
    'names rank above aliases and descriptions with stable tie ordering',
    () {
      final index = SettingSearchIndex([
        SettingSearchEntry(
          id: 'description',
          route: 'general',
          title: (_) => '其他配置',
          category: (_) => '通用',
          description: (_) => '夜间模式',
        ),
        SettingSearchEntry(
          id: 'alias',
          route: 'general',
          title: (_) => '暗色模式',
          category: (_) => '外观',
          aliases: const ['夜间模式'],
        ),
        SettingSearchEntry(
          id: 'exact',
          route: 'general',
          title: (_) => '夜间模式',
          category: (_) => '外观',
        ),
        SettingSearchEntry(
          id: 'partial1',
          route: 'general',
          title: (_) => '夜间模式配色',
          category: (_) => '外观',
        ),
        SettingSearchEntry(
          id: 'partial2',
          route: 'general',
          title: (_) => '夜间模式亮度',
          category: (_) => '外观',
        ),
      ]);
      expect(index.search('夜间模式').map((m) => m.entry.id), [
        'exact',
        'partial1',
        'partial2',
        'alias',
        'description',
      ]);
      expect(index.search('外观 暗色').single.entry.id, 'alias');
      expect(index.search('外观 不存在'), isEmpty);
    },
  );

  test(
    'platform availability is rechecked without reading prerequisite values',
    () {
      var supported = false;
      var prerequisiteCalls = 0;
      final index = SettingSearchIndex([
        SettingSearchEntry(
          id: 'conditional',
          route: 'general',
          title: (_) => '条件配置',
          category: (_) => '通用',
          isSupported: () => supported,
          prerequisite: () async {
            prerequisiteCalls++;
            return SettingSearchPrerequisite(
              targetId: 'parent',
              reason: (_) => '前置功能',
            );
          },
        ),
      ]);
      expect(index.search('配置'), isEmpty);
      supported = true;
      expect(index.search('配置').single.entry.id, 'conditional');
      expect(prerequisiteCalls, 0);
    },
  );

  test('search has no access to preference or credential values', () {
    final index = SettingSearchIndex(generalSettingEntries());
    expect(index.search('private-user@example.invalid'), isEmpty);
    expect(index.search('private-token-12345'), isEmpty);
  });

  test(
    'combined catalog keeps unique ids and finds global feature settings',
    () {
      final entries = [
        ...generalSettingEntries(),
        ...mainSettingEntries(),
        ...featureSettingEntries(),
      ];
      final ids = entries.map((entry) => entry.id).toList();
      expect(ids.toSet().length, ids.length);
      final index = SettingSearchIndex(entries);
      expect(
        index.search('自动同步').map((match) => match.entry.id),
        contains('backup.backupAutoSyncTitle'),
      );
      expect(
        index.search('供應商').map((match) => match.entry.id),
        contains('ai.aiConfigProvidersTitle'),
      );
      expect(
        index.search('日志').map((match) => match.entry.id),
        contains('log.appLogLevel'),
      );
    },
  );
}
