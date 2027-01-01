import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_codec.dart';
import 'package:kira/backup/backup_controller.dart';
import 'package:kira/backup/backup_schedule.dart';
import 'package:kira/backup/backup_scheduler.dart';
import 'package:kira/backup/backup_settings.dart';
import 'package:kira/backup/webdav_config.dart';
import 'package:kira/pages/backup/webdav_panel.dart';
import 'package:kira/pages/backup_page.dart';
import 'package:kira/providers/backup_providers.dart';
import 'package:kira/utils/settings_backup.dart';

import '../backup/backup_test_support.dart';
import '../test_helpers.dart';

class _MemoryRemote extends BackupController {
  final entries = [
    for (final name in ['a', 'b', 'c'])
      WebDavBackupEntry(name: '$name.kirabak'),
  ];
  final deleted = <String>[];
  int lists = 0;
  CancelToken? listCancel;
  Completer<List<WebDavBackupEntry>>? pendingList;

  _MemoryRemote(MemoryBackupPreferences prefs)
    : super(
        service: SettingsBackupService(
          preferences: prefs,
          journal: MemoryBackupJournal(),
          runtime: TestBackupRuntime(),
        ),
        codec: BackupCodec(),
      );

  @override
  Future<List<WebDavBackupEntry>> list(
    WebDavConfig config,
    WebDavCredentials credentials, {
    CancelToken? cancel,
  }) async {
    lists++;
    listCancel = cancel;
    if (pendingList case final completer?) return completer.future;
    return entries.toList();
  }

  @override
  Future<void> deleteMany(
    WebDavConfig config,
    WebDavCredentials credentials,
    List<WebDavBackupEntry> entries, {
    required void Function(WebDavBackupEntry) onDeleted,
  }) async {
    for (final entry in entries) {
      deleted.add(entry.name);
      this.entries.remove(entry);
      onDeleted(entry);
    }
  }
}

Future<void> _scrollTo(
  WidgetTester tester,
  Finder target, {
  double dy = 300,
}) async {
  await tester.scrollUntilVisible(
    target,
    dy,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('默认打开 WebDAV 且备份内容置顶；本地页签导出与导入也在内容之上', (tester) async {
    final prefs = MemoryBackupPreferences();
    final settings = BackupSettings(preferences: prefs);
    await settings.saveConnection(
      WebDavConfig(serverUrl: 'https://example.invalid'),
      const WebDavCredentials(username: '', password: ''),
    );
    final remote = _MemoryRemote(prefs);
    addTearDown(remote.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupSettingsProvider.overrideWithValue(settings),
          backupControllerProvider.overrideWithValue(remote),
        ],
        child: wrapWithApp(const BackupPage(), wrapInScaffold: false),
      ),
    );
    await tester.pumpAndSettle();

    // 默认在 WebDAV 页签：备份内容在上，自动拉取一次列表，上传在远端列表之上。
    final panelFinder = find.byType(WebDavPanel, skipOffstage: false);
    expect(panelFinder, findsOneWidget);
    expect(remote.lists, 1);
    final contentDy = tester.getTopLeft(find.text('备份内容')).dy;
    final panelDy = tester.getTopLeft(panelFinder).dy;
    final uploadDy = tester.getTopLeft(find.text('上传', skipOffstage: false)).dy;
    final listItemDy = tester
        .getTopLeft(find.text('a.kirabak', skipOffstage: false))
        .dy;
    expect(contentDy, lessThan(panelDy));
    expect(uploadDy, lessThan(listItemDy));
    // 加密设置并入 WebDAV 设置区，不在备份内容下方重复出现。
    expect(
      find.descendant(
        of: panelFinder,
        matching: find.text('备份文件加密', skipOffstage: false),
        skipOffstage: false,
      ),
      findsOneWidget,
    );

    // 切到本地文件页签：导出与导入按钮置顶在备份内容之上。
    await tester.tap(find.text('本地文件'));
    await tester.pumpAndSettle();
    final exportDy = tester.getTopLeft(find.text('导出')).dy;
    final importDy = tester.getTopLeft(find.text('导入')).dy;
    final localContentDy = tester.getTopLeft(find.text('备份内容')).dy;
    expect(exportDy, lessThan(localContentDy));
    expect(importDy, lessThan(localContentDy));
    expect(find.text('备份文件加密'), findsOneWidget);
  });

  testWidgets('WebDAV 关闭时 WebDAV 页只保留总开关，其他内容与提示都不显示', (tester) async {
    final prefs = MemoryBackupPreferences();
    final settings = BackupSettings(preferences: prefs);
    await settings.saveConnection(
      WebDavConfig(serverUrl: 'https://example.invalid'),
      const WebDavCredentials(username: '', password: ''),
    );
    await settings.saveEnabled(false);
    final remote = _MemoryRemote(prefs);
    addTearDown(remote.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupSettingsProvider.overrideWithValue(settings),
          backupControllerProvider.overrideWithValue(remote),
        ],
        child: wrapWithApp(const BackupPage(), wrapInScaffold: false),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SwitchListTile), findsOneWidget);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
    expect(find.text('备份内容'), findsNothing);
    expect(find.text('备份文件加密'), findsNothing);
    expect(find.text('上传'), findsNothing);
    expect(find.textContaining('已关闭'), findsNothing);
    expect(find.textContaining('开启后可配置'), findsNothing);
    expect(remote.lists, 0);

    // 本地文件页签仍保留本地备份内容与加密设置。
    await tester.tap(find.text('本地文件'));
    await tester.pumpAndSettle();
    expect(find.text('备份内容'), findsOneWidget);
    expect(find.text('导出'), findsOneWidget);
    expect(find.text('导入'), findsOneWidget);
    expect(find.text('备份文件加密'), findsOneWidget);
  });

  testWidgets('自动同步最近配置变化开关与预设/自定义时间窗口可持久化', (tester) async {
    final prefs = MemoryBackupPreferences();
    final settings = BackupSettings(preferences: prefs);
    await settings.saveConnection(
      WebDavConfig(serverUrl: 'https://example.invalid'),
      const WebDavCredentials(username: '', password: ''),
    );
    final remote = _MemoryRemote(prefs);
    addTearDown(remote.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupSettingsProvider.overrideWithValue(settings),
          backupControllerProvider.overrideWithValue(remote),
        ],
        child: wrapWithApp(const BackupPage(), wrapInScaffold: false),
      ),
    );
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text('自动同步最近配置变化'));
    await tester.tap(find.text('自动同步最近配置变化'));
    await tester.pumpAndSettle();

    expect((await settings.load()).autoSync.enabled, isTrue);
    expect((await settings.load()).autoSync.windowMinutes, 30);
    expect((await settings.load()).deviceId, isNotNull);

    await _scrollTo(tester, find.text('同步时间窗口'));
    expect(find.text('最近 30 分钟'), findsOneWidget);
    await tester.tap(find.text('同步时间窗口'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '45');
    await tester.pump();
    await tester.tap(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('保存')),
    );
    await tester.pumpAndSettle();

    expect((await settings.load()).autoSync.windowMinutes, 45);
    expect(find.text('最近 45 分钟'), findsOneWidget);
  });

  testWidgets('保存上限不删文件，批量删除确认后才处理选中的远端备份', (tester) async {
    final prefs = MemoryBackupPreferences();
    final settings = BackupSettings(preferences: prefs);
    await settings.saveConnection(
      WebDavConfig(serverUrl: 'https://example.invalid'),
      const WebDavCredentials(username: '', password: ''),
    );
    final remote = _MemoryRemote(prefs);
    addTearDown(remote.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupSettingsProvider.overrideWithValue(settings),
          backupControllerProvider.overrideWithValue(remote),
        ],
        child: wrapWithApp(const BackupPage(), wrapInScaffold: false),
      ),
    );
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.byType(WebDavPanel));
    WebDavPanel panel() => tester.widget<WebDavPanel>(find.byType(WebDavPanel));
    expect(panel().retentionLimit, 0);
    panel().onRetentionChanged(1);
    await tester.pumpAndSettle();
    expect((await settings.load()).retentionLimit, 1);
    expect(remote.deleted, isEmpty);
    expect(remote.lists, 1);
    expect(panel().entries, hasLength(3));

    final selected = [panel().entries.first, panel().entries.last];
    for (final confirm in [false, true]) {
      final result = panel().onDeleteSelected(selected);
      await tester.pumpAndSettle();
      expect(find.textContaining('2 份远端备份'), findsOneWidget);
      expect(remote.deleted, isEmpty);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(confirm ? '删除' : '取消'),
        ),
      );
      await tester.pumpAndSettle();
      await result;
    }
    expect(remote.deleted, ['a.kirabak', 'c.kirabak']);
    expect(panel().entries.single.name, 'b.kirabak');
  });

  testWidgets('取消勾选应用设置后退出重进仍保持取消，写失败时回滚界面', (tester) async {
    final prefs = MemoryBackupPreferences();
    final settings = BackupSettings(preferences: prefs);
    await settings.saveEnabled(true);
    final remote = _MemoryRemote(prefs);
    final scheduler = BackupScheduler(settings: settings, controller: remote);
    addTearDown(() {
      scheduler.dispose();
      remote.dispose();
    });

    Widget buildPage(Key key) => ProviderScope(
      overrides: [
        backupSettingsProvider.overrideWithValue(settings),
        backupControllerProvider.overrideWithValue(remote),
        backupSchedulerProvider.overrideWithValue(scheduler),
      ],
      child: wrapWithApp(BackupPage(key: key), wrapInScaffold: false),
    );

    await tester.pumpWidget(buildPage(const ValueKey('first')));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('应用设置'));

    CheckboxListTile settingsTile() => tester.widget<CheckboxListTile>(
      find.ancestor(
        of: find.text('应用设置'),
        matching: find.byType(CheckboxListTile),
      ),
    );

    expect(settingsTile().value, isTrue);
    await tester.tap(find.text('应用设置'));
    await tester.pumpAndSettle();
    expect(settingsTile().value, isFalse);
    expect(
      (await settings.load()).selectedCategories,
      isNot(contains(BackupCategory.settings)),
    );

    // 模拟退出页面再重新进入。
    await tester.pumpWidget(buildPage(const ValueKey('second')));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('应用设置'));
    expect(settingsTile().value, isFalse);

    // 写盘失败时回滚 UI 状态。
    prefs.failAllWrites = true;
    await tester.tap(find.text('应用设置'));
    await tester.pumpAndSettle();
    expect(settingsTile().value, isFalse);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('空勾选禁止开启定时，已开启时清空勾选保留开关并显示跳过提示', (tester) async {
    final prefs = MemoryBackupPreferences();
    final settings = BackupSettings(preferences: prefs);
    await settings.saveConnection(
      WebDavConfig(serverUrl: 'https://example.invalid'),
      const WebDavCredentials(username: '', password: ''),
    );
    await settings.saveEncryption(
      encrypted: false,
      remember: false,
      password: '',
    );
    await settings.saveSelectedCategories({});
    final remote = _MemoryRemote(prefs);
    final scheduler = BackupScheduler(settings: settings, controller: remote);
    addTearDown(() {
      scheduler.dispose();
      remote.dispose();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupSettingsProvider.overrideWithValue(settings),
          backupControllerProvider.overrideWithValue(remote),
          backupSchedulerProvider.overrideWithValue(scheduler),
        ],
        child: wrapWithApp(const BackupPage(), wrapInScaffold: false),
      ),
    );
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('定时备份'));

    // 空勾选时无法开启定时，并显示原因提示。
    expect(find.text('请先至少选择一项备份内容'), findsWidgets);
    SwitchListTile scheduleSwitch() => tester.widget<SwitchListTile>(
      find.ancestor(
        of: find.text('定时备份'),
        matching: find.byType(SwitchListTile),
      ),
    );
    expect(scheduleSwitch().onChanged, isNull);

    // 勾选非敏感项后可开启定时。
    await _scrollTo(tester, find.text('阅读历史'), dy: -300);
    await tester.tap(find.text('阅读历史'));
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text('定时备份'));
    expect(scheduleSwitch().onChanged, isNotNull);
    await tester.tap(find.text('定时备份'));
    await tester.pumpAndSettle();
    expect(scheduleSwitch().value, isTrue);

    // 已开启定时时取消最后一个勾选：保留开关开启，并提示跳过。
    await _scrollTo(tester, find.text('阅读历史'), dy: -300);
    await tester.tap(find.text('阅读历史'));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('定时备份'));
    expect(scheduleSwitch().value, isTrue);
    expect(find.text('未选择备份内容，定时备份将跳过直到重新选择'), findsOneWidget);
  });

  testWidgets('未加密定时备份含敏感项需确认，取消撤回操作，确认后本机持久化', (tester) async {
    final prefs = MemoryBackupPreferences();
    final settings = BackupSettings(preferences: prefs);
    await settings.saveConnection(
      WebDavConfig(serverUrl: 'https://example.invalid'),
      const WebDavCredentials(username: '', password: ''),
    );
    await settings.saveEncryption(
      encrypted: false,
      remember: false,
      password: '',
    );
    await settings.saveSelectedCategories({BackupCategory.readingHistory});
    await settings.saveSchedule(const BackupSchedule(enabled: true));
    final remote = _MemoryRemote(prefs);
    final scheduler = BackupScheduler(settings: settings, controller: remote);
    addTearDown(() {
      scheduler.dispose();
      remote.dispose();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupSettingsProvider.overrideWithValue(settings),
          backupControllerProvider.overrideWithValue(remote),
          backupSchedulerProvider.overrideWithValue(scheduler),
        ],
        child: wrapWithApp(const BackupPage(), wrapInScaffold: false),
      ),
    );
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('账号信息'));

    CheckboxListTile accountTile() => tester.widget<CheckboxListTile>(
      find.ancestor(
        of: find.text('账号信息'),
        matching: find.byType(CheckboxListTile),
      ),
    );

    // 勾选敏感项弹出风险确认，点取消撤回勾选。
    await tester.tap(find.text('账号信息'));
    await tester.pumpAndSettle();
    expect(find.text('允许定时明文备份敏感信息？'), findsOneWidget);
    await tester.tap(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('取消')),
    );
    await tester.pumpAndSettle();
    expect(accountTile().value, isFalse);
    expect((await settings.load()).autoAllowUnencryptedSensitive, isFalse);

    // 再次勾选并点确认：持久化确认状态并保存勾选。
    await tester.tap(find.text('账号信息'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('仍然继续'),
      ),
    );
    await tester.pumpAndSettle();
    expect(accountTile().value, isTrue);
    expect((await settings.load()).autoAllowUnencryptedSensitive, isTrue);
    expect(
      (await settings.load()).selectedCategories,
      contains(BackupCategory.account),
    );

    // 之后勾选另一个敏感项不再重复弹窗。
    await _scrollTo(tester, find.text('AI 配置'));
    await tester.tap(find.text('AI 配置'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(
      (await settings.load()).selectedCategories,
      contains(BackupCategory.aiConnection),
    );
  });

  testWidgets('升级前未确认的未加密定时用户显示可点击提示并可直接确认', (tester) async {
    final prefs = MemoryBackupPreferences();
    final settings = BackupSettings(preferences: prefs);
    await settings.saveConnection(
      WebDavConfig(serverUrl: 'https://example.invalid'),
      const WebDavCredentials(username: '', password: ''),
    );
    await settings.saveEncryption(
      encrypted: false,
      remember: false,
      password: '',
    );
    await settings.saveSchedule(const BackupSchedule(enabled: true));
    final remote = _MemoryRemote(prefs);
    final scheduler = BackupScheduler(settings: settings, controller: remote);
    addTearDown(() {
      scheduler.dispose();
      remote.dispose();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupSettingsProvider.overrideWithValue(settings),
          backupControllerProvider.overrideWithValue(remote),
          backupSchedulerProvider.overrideWithValue(scheduler),
        ],
        child: wrapWithApp(const BackupPage(), wrapInScaffold: false),
      ),
    );
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('未加密定时备份当前会跳过敏感项，点击确认允许'));

    expect(find.text('未加密定时备份当前会跳过敏感项，点击确认允许'), findsOneWidget);
    await tester.tap(find.text('未加密定时备份当前会跳过敏感项，点击确认允许'));
    await tester.pumpAndSettle();
    expect(find.text('允许定时明文备份敏感信息？'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('仍然继续'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('未加密定时备份当前会跳过敏感项，点击确认允许'), findsNothing);
    expect((await settings.load()).autoAllowUnencryptedSensitive, isTrue);
    scheduler.suspend();
  });

  testWidgets('切回 WebDAV 不重复拉取，关停再启用后旧列表不能抢先结束新请求', (tester) async {
    final prefs = MemoryBackupPreferences();
    final settings = BackupSettings(preferences: prefs);
    await settings.saveConnection(
      WebDavConfig(serverUrl: 'https://example.invalid'),
      const WebDavCredentials(username: '', password: ''),
    );
    final first = Completer<List<WebDavBackupEntry>>();
    final remote = _MemoryRemote(prefs)..pendingList = first;
    addTearDown(remote.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupSettingsProvider.overrideWithValue(settings),
          backupControllerProvider.overrideWithValue(remote),
        ],
        child: wrapWithApp(const BackupPage(), wrapInScaffold: false),
      ),
    );
    await tester.pump();
    await tester.pump();
    WebDavPanel panel() => tester.widget<WebDavPanel>(
      find.byType(WebDavPanel, skipOffstage: false),
    );
    final firstCancel = remote.listCancel!;
    expect(remote.lists, 1);
    await tester.tap(find.text('本地文件'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('WebDAV'));
    await tester.pump();
    expect(remote.lists, 1);
    expect(firstCancel.isCancelled, isFalse);

    panel().onToggle!(false);
    await tester.pumpAndSettle();
    expect(firstCancel.isCancelled, isTrue);
    final second = Completer<List<WebDavBackupEntry>>();
    remote.pendingList = second;
    panel().onToggle!(true);
    await tester.pump();
    await tester.pump();
    expect(remote.lists, 2);

    first.complete([remote.entries.first]);
    await tester.pump();
    expect(panel().listing, isTrue);
    expect(panel().entries, isEmpty);
    expect(panel().error, isNull);
    second.complete([remote.entries.last]);
    await tester.pumpAndSettle();
    expect(panel().listing, isFalse);
    expect(panel().entries.single.name, 'c.kirabak');
    expect(remote.lists, 2);
  });

  testWidgets('WebDAV 拉取列表期间仅列表区加载，整页控件保持可操作', (tester) async {
    final prefs = MemoryBackupPreferences();
    final settings = BackupSettings(preferences: prefs);
    await settings.saveConnection(
      WebDavConfig(serverUrl: 'https://example.invalid'),
      const WebDavCredentials(username: '', password: ''),
    );
    final remote = _MemoryRemote(prefs)
      ..pendingList = Completer<List<WebDavBackupEntry>>();
    final scheduler = BackupScheduler(settings: settings, controller: remote);
    addTearDown(() {
      scheduler.dispose();
      remote.dispose();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backupSettingsProvider.overrideWithValue(settings),
          backupControllerProvider.overrideWithValue(remote),
          backupSchedulerProvider.overrideWithValue(scheduler),
        ],
        child: wrapWithApp(const BackupPage(), wrapInScaffold: false),
      ),
    );
    await tester.pump();
    await tester.pump();

    // 不显示整页底部进度栏，且允许返回上一页。
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(tester.widget<PopScope>(find.byType(PopScope)).canPop, isTrue);

    // 列表加载期间 WebDAV 面板仍可操作并显示加载提示。
    await tester.scrollUntilVisible(
      find.byType(WebDavPanel, skipOffstage: false),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    final panel = tester.widget<WebDavPanel>(find.byType(WebDavPanel));
    expect(panel.interactive, isTrue);
    expect(panel.listing, isTrue);
    expect(find.text('正在读取备份列表…'), findsOneWidget);
    expect(find.text('刷新'), findsNothing);
    expect(
      tester
          .widget<OutlinedButton>(
            find.ancestor(
              of: find.text('测试'),
              matching: find.byType(OutlinedButton),
            ),
          )
          .onPressed,
      isNotNull,
    );

    // 列表加载期间备份分类勾选仍可直接操作。
    await tester.scrollUntilVisible(
      find.text('应用设置'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    CheckboxListTile settingsTile() => tester.widget<CheckboxListTile>(
      find.ancestor(
        of: find.text('应用设置'),
        matching: find.byType(CheckboxListTile),
      ),
    );
    expect(settingsTile().onChanged, isNotNull);
    await tester.tap(find.text('应用设置'));
    await tester.pump();
    expect(settingsTile().value, isFalse);

    // 列表请求完成后确认正常展示远端文件。
    remote.pendingList!.complete(remote.entries.toList());
    remote.pendingList = null;
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.byType(WebDavPanel));
    expect(find.text('正在读取备份列表…'), findsNothing);
    expect(
      tester.widget<WebDavPanel>(find.byType(WebDavPanel)).entries,
      hasLength(3),
    );
  });
}
