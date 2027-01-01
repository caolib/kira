import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/ai_settings.dart';
import 'package:kira/utils/app_logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account_storage_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final settings = AiSettings();
  const basic = AiSettings.presetBasicId;
  const zhipu = AiSettings.builtInZhipuProviderId;
  const custom = {'id': 'custom', 'name': '简短', 'prompt': ' 简要总结 '};
  late AccountPreferencesPlatform platform;
  late SharedPreferences prefs;
  late Directory logRoot;
  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUpAll(() async {
    logRoot = await Directory.systemTemp.createTemp('ai_settings_test_');
    messenger.setMockMethodCallHandler(pathChannel, (_) async => logRoot.path);
    final initial = AccountPreferencesPlatform()..install();
    initial.values['flutter.app_logging_enabled'] = true;
    await AppLogger.instance.init();
    initial.dispose();
  });

  tearDownAll(() async {
    await AppLogger.instance.readEntries();
    messenger.setMockMethodCallHandler(pathChannel, null);
    await logRoot.delete(recursive: true);
  });

  setUp(() async {
    platform = AccountPreferencesPlatform()..install();
    prefs = await SharedPreferences.getInstance();
  });

  tearDown(() => platform.dispose());

  Future<void> reopen() async {
    SharedPreferences.resetStatic();
    prefs = await SharedPreferences.getInstance();
  }

  test('提示词逐项恢复，保留内置修改和活动项，损坏不妨碍提供商迁移', () async {
    final raw = jsonEncode([
      {'id': basic, 'name': '默认', 'prompt': '自定义基础', 'isBuiltIn': true},
      {'id': 'bad', 'name': 42, 'prompt': '错误'},
      {'id': 'warm', 'name': '温和风格', 'prompt': '旧版'},
      null,
      {...custom, 'isBuiltIn': 'false'},
      custom,
    ]);
    await prefs.setString('zhipu_prompt_presets', raw);
    await prefs.setString('zhipu_active_preset', 'custom');
    await prefs.setBool('zhipu_spoiler_analysis', true);
    await prefs.setString('zhipu_model', 'legacy');

    await settings.reloadFromPrefs();
    expect(settings.presets.map((p) => p.id), [basic, 'custom']);
    expect(settings.presets.first.prompt, '自定义基础');
    expect(settings.activePresetId, 'custom');
    expect(
      settings.summaryPrompt,
      '简要总结\n\n${AiSettings.spoilerAnalysisPromptAppendix}',
    );
    await reopen();
    expect(prefs.getString('zhipu_prompt_presets'), raw);
    expect(prefs.getString('zhipu_active_preset'), 'custom');
    expect(prefs.getString('ai_providers'), contains('legacy'));
  });

  test('提供商逐项恢复，保留活动模型，不回写原文或旧版连接字段', () async {
    final raw = jsonEncode([
      {'id': 'first'},
      {'id': 'bad', 'name': 1},
      {'id': 'bad-key', 'apiKey': true},
      {
        'id': 'bad-models',
        'models': ['m', 2],
      },
      {'id': '  '},
      'invalid',
      {
        'id': 'last',
        'apiKey': 'selected-key',
        'apiFormat': 'responses',
        'baseUrl': 'https://selected.invalid/v1',
        'model': 'm',
        'models': ['m', 'n'],
      },
    ]);
    await prefs.setString('ai_providers', raw);
    await prefs.setString('ai_active_provider', 'last');
    await prefs.setString('zhipu_api_key', 'legacy-key');
    await prefs.setString('zhipu_prompt_presets', jsonEncode([custom]));

    await settings.reloadFromPrefs();
    expect(settings.providers.map((p) => p.id), [zhipu, 'first', 'last']);
    expect(settings.activeProviderId, 'last');
    expect(settings.apiKey, 'selected-key');
    expect(settings.apiFormat, OpenAiApiFormat.responses);
    expect(settings.baseUrl, 'https://selected.invalid/v1');
    expect(settings.model, 'm');
    expect(settings.customModels, ['m', 'n']);
    await reopen();
    expect(prefs.getString('ai_providers'), raw);
    expect(prefs.getString('zhipu_api_key'), 'legacy-key');
    expect(prefs.containsKey('zhipu_custom_models'), isFalse);
    expect(prefs.getString('zhipu_prompt_presets'), contains(basic));
  });

  test('损坏的活动项仅在内存回退，显式编辑后仍可保存并重新加载', () async {
    await prefs.setString(
      'ai_providers',
      jsonEncode([
        {'id': zhipu, 'enabled': false},
        {'id': 'bad', 'enabled': 1},
        {'id': 'usable'},
      ]),
    );
    await prefs.setString('ai_active_provider', 'bad');
    await prefs.setString(
      'zhipu_prompt_presets',
      jsonEncode([
        {...custom, 'id': 'bad', 'prompt': null},
        custom,
      ]),
    );
    await prefs.setString('zhipu_active_preset', 'bad');
    platform.operations.clear();

    await settings.reloadFromPrefs();
    expect(settings.activeProviderId, 'usable');
    expect(settings.activePresetId, basic);
    expect(settings.summaryPrompt, AiSettings.defaultPromptBasic);
    expect(platform.operations, isEmpty);

    await settings.setModel('updated');
    await settings.setActivePreset('custom');
    await settings.updatePreset('custom', prompt: '已修改');
    await reopen();
    await settings.reloadFromPrefs(persistMigrations: false);
    expect(settings.activeProviderId, 'usable');
    expect(settings.model, 'updated');
    expect(settings.activePresetId, 'custom');
    expect(settings.summaryPrompt, '已修改');
  });

  for (final raw in ['', '[{"id":', '{}', '[null, 1]', 12]) {
    test('整组不可读时使用默认项，不改写原记录和活动项：$raw', () async {
      for (final key in ['ai_providers', 'zhipu_prompt_presets']) {
        if (raw is int) {
          await prefs.setInt(key, raw);
        } else if (raw is String) {
          await prefs.setString(key, raw);
        }
      }
      await prefs.setString('ai_active_provider', 'unavailable');
      await prefs.setString('zhipu_active_preset', 'unavailable');
      platform.operations.clear();

      await settings.reloadFromPrefs();
      expect(settings.providers.single.id, zhipu);
      expect(settings.presets.single.id, basic);
      expect(settings.activeProviderId, zhipu);
      expect(settings.activePresetId, basic);
      expect(platform.operations, isEmpty);
      await reopen();
      expect(prefs.get('ai_providers'), raw);
      expect(prefs.get('zhipu_prompt_presets'), raw);
    });
  }

  test('重复和空白 ID 不挤掉首条有效配置，也不自动清洗原记录', () async {
    await prefs.setString(
      'ai_providers',
      jsonEncode([
        {'id': 'first', 'model': 'original'},
        {'id': 'first', 'model': 'duplicate'},
      ]),
    );
    await prefs.setString(
      'zhipu_prompt_presets',
      jsonEncode([
        {...custom, 'id': ' '},
        custom,
      ]),
    );
    platform.operations.clear();

    await settings.reloadFromPrefs();
    expect(settings.providers.map((p) => p.id), [zhipu, 'first']);
    expect(settings.providers.last.model, 'original');
    expect(
      settings.presets.map((p) => p.id),
      unorderedEquals([basic, 'custom']),
    );
    expect(platform.operations, isEmpty);
  });

  test('活动 ID 类型损坏时仍能读出列表，但不回写活动 ID', () async {
    await prefs.setString('ai_providers', '[{"id":"minimal"}]');
    await prefs.setString('zhipu_prompt_presets', jsonEncode([custom]));
    await prefs.setInt('ai_active_provider', 0);
    await prefs.setBool('zhipu_active_preset', false);
    platform.operations.clear();

    await settings.reloadFromPrefs();
    expect(settings.providers.last.id, 'minimal');
    expect(settings.presets.any((p) => p.id == 'custom'), isTrue);
    expect(settings.activeProviderId, zhipu);
    expect(settings.activePresetId, basic);
    expect(platform.operations, isEmpty);
  });

  test('损坏记录的告警不包含密钥、提示词或原始 JSON', () async {
    await AppLogger.instance.clear();
    await prefs.setString(
      'ai_providers',
      '[{"id":"provider","apiKey":"private-marker',
    );
    await prefs.setString(
      'zhipu_prompt_presets',
      jsonEncode([
        {...custom, 'prompt': 'private-text', 'isBuiltIn': 'invalid'},
      ]),
    );

    await settings.reloadFromPrefs();
    final entries = await AppLogger.instance.readEntries();
    expect(entries, hasLength(2));
    for (final entry in entries) {
      expect(entry.level, AppLogLevel.warning);
      expect(entry.stackTrace, isNotEmpty);
      expect(entry.toPlainText(), isNot(contains('private-')));
    }
  });

  test('有效迁移遵守只读重载，正常重载保存内置项和回退选择', () async {
    await prefs.setString(
      'ai_providers',
      jsonEncode([
        {'id': 'disabled', 'enabled': false},
        {'id': 'minimal'},
      ]),
    );
    await prefs.setString('ai_active_provider', 'disabled');
    await prefs.setString(
      'zhipu_prompt_presets',
      jsonEncode([
        {'id': 'spoiler', 'name': '旧版', 'prompt': '旧版', 'isBuiltIn': true},
        custom,
      ]),
    );
    await prefs.setString('zhipu_active_preset', 'spoiler');
    platform.operations.clear();

    await settings.reloadFromPrefs(persistMigrations: false);
    expect(settings.activeProviderId, zhipu);
    expect(settings.activePresetId, basic);
    expect(platform.operations, isEmpty);

    await settings.reloadFromPrefs();
    await reopen();
    expect(prefs.getString('ai_active_provider'), zhipu);
    expect(prefs.getString('zhipu_active_preset'), basic);
    expect(prefs.getString('ai_providers'), contains(zhipu));
    expect(prefs.getString('ai_providers'), contains('minimal'));
    expect(prefs.getString('zhipu_prompt_presets'), isNot(contains('spoiler')));
    expect(prefs.getString('zhipu_prompt_presets'), contains('custom'));
  });

  test('显式编辑写入异常后，重建偏好仍能从原记录恢复有效项', () async {
    final raw = jsonEncode([custom, null]);
    await prefs.setString('zhipu_prompt_presets', raw);
    await settings.reloadFromPrefs();
    platform.failKey = 'zhipu_prompt_presets';
    platform.failValue = jsonEncode([
      for (final p in settings.presets)
        (p.id == 'custom' ? p.copyWith(prompt: '修改') : p).toJson(),
    ]);
    platform.throwOnFailure = true;
    await expectLater(
      settings.updatePreset('custom', prompt: '修改'),
      throwsA(isA<PlatformException>()),
    );

    await reopen();
    expect(prefs.getString('zhipu_prompt_presets'), raw);
    await settings.reloadFromPrefs();
    expect(
      settings.presets.singleWhere((p) => p.id == 'custom').prompt,
      custom['prompt'],
    );
  });
}
