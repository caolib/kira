import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/ai_settings.dart';
import 'package:kira/widgets/comment_settings_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _showPresets(WidgetTester tester) async {
  await tester.pumpWidget(
    wrapWithApp(
      CommentSettingsPanel(
        useCompactLayout: true,
        showUserAvatar: true,
        showUserName: true,
        showCommentTime: true,
        commentFontScale: 1,
        commentPreload: true,
        commentInitialPages: 2,
        showFilteringSettings: false,
        onLayoutChanged: (_) {},
        onShowAvatarChanged: (_) {},
        onShowUserNameChanged: (_) {},
        onShowCommentTimeChanged: (_) {},
        onFontScaleChanged: (_) {},
        onPreloadChanged: (_) {},
        onInitialPagesChanged: (_) {},
      ),
    ),
  );
  await _tap(tester, find.text('AI 总结'));
}

Finder get _fields => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.byType(TextField),
);

void _expectForm(WidgetTester tester, {PromptPreset? preset}) {
  final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
  expect(dialog.scrollable, preset != null);
  final fields = tester.widgetList<TextField>(_fields).toList();
  expect(fields.map((field) => field.decoration?.labelText), ['名称', '提示词']);
  expect(fields.first.controller!.text, preset?.name ?? '');
  expect(fields.first.maxLines, 1);
  expect(fields.last.controller!.text, preset?.prompt ?? '');
  expect(fields.last.minLines, 6);
  expect(fields.last.maxLines, 8);
  expect(fields.last.textAlignVertical, TextAlignVertical.top);
}

void main() {
  late AiSettings settings;
  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    settings = AiSettings();
    await settings.reloadFromPrefs(persistMigrations: false);
    await settings.setApiKey('10196');
    await settings.setSummaryEnabled(true);
  });
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('新增提示词要求两项非空，去掉首尾空白并在选中落盘后通知一次', (tester) async {
    await _showPresets(tester);
    final prefs = await SharedPreferences.getInstance();
    final changes = <String?>[];
    void changed() => changes.add(prefs.getString('zhipu_active_preset'));
    settings.addListener(changed);
    addTearDown(() => settings.removeListener(changed));

    await _tap(tester, find.text('添加提示词'));
    _expectForm(tester);
    await tester.enterText(_fields.first, '  ');
    await tester.enterText(_fields.last, '内容');
    await _tap(tester, find.text('添加'));
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.enterText(_fields.first, '  自定义  ');
    await tester.enterText(_fields.last, '  ');
    await _tap(tester, find.text('添加'));
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(changes, isEmpty);

    await tester.enterText(_fields.last, '  第一行\n第二行  ');
    await _tap(tester, find.text('添加'));
    expect(find.byType(AlertDialog), findsNothing);
    expect(changes, [settings.activePresetId]);
    await settings.reloadFromPrefs(persistMigrations: false);
    expect(settings.activePreset!.name, '自定义');
    expect(settings.activePreset!.prompt, '第一行\n第二行');
  });

  testWidgets('编辑自定义提示词允许留空，删除当前预设后回到内置项', (tester) async {
    await settings.addPreset('自定义', '原文');
    final preset = settings.activePreset!;
    await _showPresets(tester);
    await _tap(tester, find.byTooltip('编辑').last);
    expect(find.text('编辑提示词'), findsOneWidget);
    expect(find.text('重置'), findsNothing);
    _expectForm(tester, preset: preset);
    await tester.enterText(_fields.first, '  改名  ');
    await tester.enterText(_fields.last, '  ');
    await _tap(tester, find.text('保存'));
    expect(settings.activePresetId, preset.id);
    expect(settings.activePreset!.name, '改名');
    expect(settings.activePreset!.prompt, isEmpty);

    await _tap(tester, find.byTooltip('编辑').last);
    await _tap(tester, find.text('删除'));
    await settings.reloadFromPrefs(persistMigrations: false);
    expect(settings.activePresetId, AiSettings.presetBasicId);
    expect(settings.presets.any((p) => p.id == preset.id), isFalse);
  });

  testWidgets('内置提示词不可删除，重置仅回填表单，取消不改原值、保存才生效', (tester) async {
    final original = AiSettings.builtInPresets.first;
    await settings.updatePreset(original.id, name: '改名', prompt: '改文');
    final modified = settings.activePreset!;
    await _showPresets(tester);
    await _tap(tester, find.byTooltip('编辑'));
    expect(find.text('编辑内置提示词'), findsOneWidget);
    expect(find.text('删除'), findsNothing);
    _expectForm(tester, preset: modified);
    await _tap(tester, find.text('重置'));
    _expectForm(tester, preset: original);
    expect(settings.activePreset, same(modified));
    await _tap(tester, find.text('取消'));
    expect(settings.activePreset, same(modified));

    await _tap(tester, find.byTooltip('编辑'));
    await _tap(tester, find.text('重置'));
    await _tap(tester, find.text('保存'));
    await settings.reloadFromPrefs(persistMigrations: false);
    expect(settings.isPresetModified(original.id), isFalse);
  });
}
