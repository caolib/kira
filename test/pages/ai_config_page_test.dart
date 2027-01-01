import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/ai_api.dart';
import 'package:kira/pages/ai_config_page.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/widgets/setting_search_target.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

class _OfflineNetwork extends HttpOverrides {
  final requests = <Uri>[];

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _OfflineClient(requests);
}

class _OfflineClient extends Fake implements HttpClient {
  _OfflineClient(this.requests);

  final List<Uri> requests;

  @override
  Duration idleTimeout = Duration.zero;

  @override
  Duration? connectionTimeout;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    requests.add(url);
    throw const SocketException('models offline');
  }

  @override
  void close({bool force = false}) {}
}

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openPage(WidgetTester tester, {String? target}) async {
  await tester.binding.setSurfaceSize(const Size(900, 1100));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    wrapWithApp(
      SettingSearchScope(targetId: target, child: const AiConfigPage()),
      wrapInScaffold: false,
    ),
  );
  await tester.pumpAndSettle();
  if (target == null) await _tap(tester, find.byTooltip('接口配置'));
}

Future<void> _addModel(WidgetTester tester, String model) async {
  await _tap(tester, find.widgetWithText(ActionChip, '新增'));
  await tester.enterText(_field('模型 ID'), model);
  await _tap(tester, find.widgetWithText(FilledButton, '新增'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _OfflineNetwork network;
  late HttpOverrides? previousNetwork;
  final settings = AiSettings();
  final save = find.widgetWithText(FilledButton, '保存');
  final fetch = find.widgetWithText(ActionChip, '获取模型');

  setUp(() async {
    setupSecureCredentialStoreForTest();
    previousNetwork = HttpOverrides.current;
    network = _OfflineNetwork();
    HttpOverrides.global = network;
    SharedPreferences.setMockInitialValues({
      'zhipu_base_url': 'https://models.invalid/v1',
      'zhipu_api_key': '10195',
    });
    await settings.reloadFromPrefs();
  });

  tearDown(() {
    HttpOverrides.global = previousNetwork;
    teardownSecureCredentialStoreForTest();
  });

  testWidgets('聊天思考过程有答复时可折叠，无答复时始终展开且不单独滚动', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'ai_chat_sessions',
      jsonEncode([
        {
          'id': 'chat',
          'title': '测试会话',
          'messages': [
            {'role': 'user', 'content': '提问', 'reasoningContent': '不展示'},
            {
              'role': 'assistant',
              'content': '答复',
              'reasoningContent': ' 已完成思考 ',
            },
            {'role': 'assistant', 'content': '', 'reasoningContent': '继续思考'},
          ],
        },
      ]),
    );
    await tester.pumpWidget(
      wrapWithApp(const AiConfigPage(), wrapInScaffold: false),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('会话历史'));
    await tester.tap(find.text('测试会话'));
    // 空答复会持续显示进度圈，仅等待历史弹层退场。
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final titles = find.text('思考过程');
    expect(titles, findsNWidgets(2));
    expect(find.text('已完成思考'), findsNothing);
    expect(find.text('继续思考'), findsOneWidget);
    final pending = find.ancestor(
      of: titles.last,
      matching: find.byType(InkWell),
    );
    expect(tester.widget<InkWell>(pending).onTap, isNull);
    await tester.tap(titles.first);
    await tester.pump();
    final completed = find.text('已完成思考');
    expect(completed, findsOneWidget);
    expect(
      find.ancestor(
        of: completed,
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );
    await tester.tap(titles.first);
    await tester.pump();
    expect(completed, findsNothing);
    expect(find.text('继续思考'), findsOneWidget);
    expect(network.requests, isEmpty);
  });

  testWidgets('从搜索直达活动供应商密钥，获取失败保留草稿，取消不写入', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    final original = prefs.getString('ai_providers');
    await _openPage(tester, target: 'ai.apiKey');
    expect(find.text('编辑供应商'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('setting-highlight-ai.apiKey')),
      findsOneWidget,
    );
    expect(find.text('获取智谱 API 密钥'), findsOneWidget);
    final key = _field('API Key');
    expect(tester.widget<TextField>(key).obscureText, isTrue);
    await _tap(
      tester,
      find.descendant(of: key, matching: find.byType(IconButton)),
    );
    expect(tester.widget<TextField>(key).obscureText, isFalse);
    await tester.enterText(key, 'changed-key');
    await _tap(tester, fetch);
    expect(network.requests, [Uri.parse('https://models.invalid/v1/models')]);
    expect(find.textContaining('获取模型失败：'), findsOneWidget);
    expect(find.textContaining('models offline'), findsOneWidget);
    expect(tester.widget<TextField>(key).controller!.text, 'changed-key');
    await _tap(tester, find.text('取消'));
    expect(find.byType(AlertDialog), findsNothing);
    expect(settings.activeProvider.apiKey, '10195');
    expect(prefs.getString('ai_providers'), original);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('新增自定义供应商：模型控制保存，地址和密钥只控制获取，去重并选中最后添加的模型', (tester) async {
    await _openPage(tester);
    await _tap(tester, find.text('新增'));
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(tester.widget<ActionChip>(fetch).onPressed, isNull);
    await tester.enterText(_field('自定义名称'), '  测试服务  ');
    await tester.enterText(_field('Base URL'), '  https://custom.invalid/v1  ');
    await tester.pump();
    expect(tester.widget<ActionChip>(fetch).onPressed, isNull);
    const apiKey = '10012';
    await tester.enterText(_field('API Key'), '  $apiKey  ');
    await tester.pump();
    expect(tester.widget<ActionChip>(fetch).onPressed, isNotNull);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await _tap(tester, find.text('chat'));
    await _tap(tester, find.text('responses').last);
    await _addModel(tester, ' alpha ');
    await _addModel(tester, 'beta');
    await _addModel(tester, 'alpha');
    expect(find.byType(InputChip), findsNWidgets(2));
    expect(settings.providers, hasLength(1));
    var notifications = 0;
    void onChange() => notifications++;
    settings.addListener(onChange);
    addTearDown(() => settings.removeListener(onChange));
    await _tap(tester, save);
    expect(notifications, 1);
    expect(find.text('供应商已保存'), findsOneWidget);
    final added = settings.providers.last;
    expect(added.id, startsWith('custom_'));
    expect(added.name, '测试服务');
    expect(added.baseUrl, 'https://custom.invalid/v1');
    expect(added.apiKey, apiKey);
    expect(added.apiFormat, OpenAiApiFormat.responses);
    expect(added.models, ['alpha', 'beta']);
    expect(added.model, 'alpha');
    expect(added.enabled, isTrue);
    expect(added.isBuiltIn, isFalse);
    expect(settings.activeProviderId, AiSettings.builtInZhipuProviderId);
    expect(network.requests, isEmpty);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets('切换预设重置地址和模型但保留密钥，切回自定义清除预设名', (tester) async {
    await _openPage(tester);
    await _tap(tester, find.text('新增'));
    await tester.enterText(_field('API Key'), 'draft-key');
    Future<void> preset(String name) async {
      await _tap(tester, find.byType(DropdownButtonFormField<String>).first);
      await _tap(tester, find.text(name).last);
    }

    await preset('智谱清言');
    expect(_field('自定义名称'), findsNothing);
    expect(
      tester.widget<TextField>(_field('Base URL')).controller!.text,
      AiSettings.defaultBaseUrl,
    );
    expect(
      find.byType(InputChip),
      findsNWidgets(AiSettings.availableModels.length),
    );
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    await preset('Agnes');
    expect(find.text('获取 Agnes API 密钥'), findsOneWidget);
    expect(
      tester.widget<TextField>(_field('Base URL')).controller!.text,
      'https://apihub.agnes-ai.com/v1',
    );
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await preset('自定义供应商');
    expect(tester.widget<TextField>(_field('自定义名称')).controller!.text, isEmpty);
    expect(
      tester.widget<TextField>(_field('Base URL')).controller!.text,
      isEmpty,
    );
    expect(
      tester.widget<TextField>(_field('API Key')).controller!.text,
      'draft-key',
    );
    await _tap(tester, find.text('取消'));
    expect(settings.providers, hasLength(1));
    expect(network.requests, isEmpty);
  });

  testWidgets('编辑停用供应商：清空后禁用保存，删除默认模型回退首项，空名称沿用原名', (tester) async {
    const provider = AiProviderConfig(
      id: 'offline',
      name: '原名',
      baseUrl: 'https://custom.invalid/v1',
      apiKey: '10140',
      apiFormat: OpenAiApiFormat.responses,
      model: 'old',
      models: ['old'],
      enabled: false,
    );
    await settings.upsertProvider(provider);
    await _openPage(tester);
    await _tap(tester, find.byTooltip('编辑').last);
    await tester.enterText(_field('自定义名称'), '  ');
    await tester.enterText(_field('API Key'), '  ');
    await _tap(tester, find.widgetWithText(ActionChip, '清空'));
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await _addModel(tester, 'first');
    await _addModel(tester, 'second');
    await _tap(
      tester,
      find.descendant(
        of: find.widgetWithText(InputChip, 'second'),
        matching: find.byIcon(AppGlyph.close),
      ),
    );
    await _tap(tester, save);
    expect(settings.providers, hasLength(2));
    expect(
      settings.providers.last.toJson(),
      provider
          .copyWith(apiKey: null, model: 'first', models: ['first'])
          .toJson(),
    );
    expect(network.requests, isEmpty);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });
}
