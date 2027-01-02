import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_auto_sync_config.dart';
import 'package:kira/backup/backup_schedule.dart';
import 'package:kira/backup/webdav_config.dart';
import 'package:kira/pages/backup/webdav_panel.dart';
import 'package:kira/theme/app_radius.dart';
import 'package:kira/theme/ink_theme.dart';

import '../test_helpers.dart';

Widget _app(Widget child) => wrapWithApp(SingleChildScrollView(child: child));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

final _config = WebDavConfig(serverUrl: 'https://dav.example/dav/');

const _first = WebDavBackupEntry(name: 'first.kirabak');
const _second = WebDavBackupEntry(name: 'second.json');

WebDavPanel _panel({
  Key? key,
  bool enabled = true,
  bool interactive = true,
  WebDavConfig? config,
  List<WebDavBackupEntry> entries = const [],
  BackupSchedule schedule = const BackupSchedule(),
  BackupAutoSyncConfig autoSync = const BackupAutoSyncConfig(),
  BackupAutoSyncStatus? lastAutoSyncStatus,
  Widget? encryptionControls,
  String? error,
  bool listed = false,
  ValueChanged<bool>? onToggle,
  VoidCallback? onConfigure,
  Future<void> Function()? onRefresh,
  ValueChanged<WebDavBackupEntry>? onRestore,
  ValueChanged<WebDavBackupEntry>? onDelete,
  Future<void> Function(List<WebDavBackupEntry>)? onDeleteSelected,
  int retentionLimit = 0,
  ValueChanged<int>? onRetentionChanged,
  ValueChanged<BackupAutoSyncConfig>? onAutoSyncChanged,
}) => WebDavPanel(
  key: key,
  config: config,
  entries: entries,
  enabled: enabled,
  interactive: interactive,
  canUpload: true,
  listed: listed,
  schedule: schedule,
  autoSync: autoSync,
  lastAutoSyncStatus: lastAutoSyncStatus,
  encryptionControls: encryptionControls,
  autoSyncReady: true,
  scheduleReady: true,
  error: error,
  onToggle: onToggle ?? (_) {},
  onConfigure: onConfigure ?? () {},
  onTest: () {},
  onUpload: () {},
  onRefresh: onRefresh ?? () async {},
  onRestore: onRestore ?? (_) {},
  onDelete: onDelete ?? (_) {},
  onDeleteSelected: onDeleteSelected ?? (_) async {},
  retentionLimit: retentionLimit,
  onRetentionChanged: onRetentionChanged ?? (_) {},
  onScheduleChanged: (_) {},
  onAutoSyncChanged: onAutoSyncChanged ?? (_) {},
);

/// 定时备份也是 SwitchListTile，总开关按标题定位。
final _masterSwitch = find.ancestor(
  of: find.text('WebDAV'),
  matching: find.byType(SwitchListTile),
);

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('总开关关闭时只留下开关本身', (tester) async {
    bool? toggled;
    await tester.pumpWidget(
      _app(
        _panel(
          enabled: false,
          config: _config,
          entries: [const WebDavBackupEntry(name: 'kira.kirabak')],
          onToggle: (value) => toggled = value,
        ),
      ),
    );

    expect(find.text('连接设置'), findsNothing);
    expect(find.text('定时备份'), findsNothing);
    expect(find.text('测试'), findsNothing);
    expect(find.text('kira.kirabak'), findsNothing);
    // 关闭时不再展示额外提示文案。
    expect(find.textContaining('已关闭'), findsNothing);
    expect(find.textContaining('开启后'), findsNothing);

    expect(tester.widget<SwitchListTile>(_masterSwitch).value, isFalse);
    await tester.tap(_masterSwitch);
    expect(toggled, isTrue);
  });

  testWidgets('总开关开启后显示全部配置与远端列表', (tester) async {
    await tester.pumpWidget(
      _app(
        _panel(
          config: _config,
          schedule: const BackupSchedule(enabled: true),
          entries: [const WebDavBackupEntry(name: 'kira.kirabak')],
        ),
      ),
    );

    expect(tester.widget<SwitchListTile>(_masterSwitch).value, isTrue);
    expect(find.text('连接设置'), findsOneWidget);
    expect(find.text('https://dav.example/dav/'), findsOneWidget);
    expect(find.text('定时备份'), findsOneWidget);
    expect(find.text('测试'), findsOneWidget);
    expect(find.text('上传'), findsOneWidget);
    expect(find.text('刷新'), findsNothing);
    expect(find.text('kira.kirabak'), findsOneWidget);
  });

  for (final ink in [false, true]) {
    testWidgets('远端列表滚动区域沿用分组外框的圆角（漫绘：$ink）', (tester) async {
      await tester.pumpWidget(
        wrapWithApp(
          SingleChildScrollView(
            child: _panel(config: _config, entries: [_first, _second]),
          ),
          theme: ink ? InkTheme.apply(ThemeData.dark()) : ThemeData.light(),
        ),
      );
      final clip = find.ancestor(
        of: find.text(_first.name),
        matching: find.byType(ClipRRect),
      );
      expect(
        tester.widget<ClipRRect>(clip).borderRadius,
        ink ? BorderRadius.zero : AppRadius.lgR,
      );
    });
  }

  final longList = List.generate(12, (i) => WebDavBackupEntry(name: '$i.json'));
  final viewport = find.descendant(
    of: find.byType(RefreshIndicator),
    matching: find.byType(SingleChildScrollView),
  );
  Future<ScrollController> mountScrollable(
    WidgetTester tester,
    List<WebDavBackupEntry> entries, {
    required ThemeData theme,
  }) async {
    final page = ScrollController();
    addTearDown(page.dispose);
    await tester.pumpWidget(
      wrapWithApp(
        ListView(
          controller: page,
          children: [
            _panel(config: _config, entries: entries, listed: true),
            const SizedBox(height: 800),
          ],
        ),
        theme: theme,
      ),
    );
    return page;
  }

  for (final ink in [false, true]) {
    testWidgets('远端列表中途不带动页面，触底后同一次拖动继续滚动页面（漫绘：$ink）', (tester) async {
      final theme = ink ? InkTheme.apply(ThemeData.dark()) : ThemeData.light();
      final page = await mountScrollable(tester, longList, theme: theme);
      final list = tester.widget<SingleChildScrollView>(viewport).controller!;
      final gesture = await tester.startGesture(tester.getCenter(viewport));
      await gesture.moveBy(const Offset(0, -30));
      await gesture.moveBy(const Offset(0, -90));
      await tester.pump();
      expect(list.offset, greaterThan(0));
      expect(list.position.extentAfter, greaterThan(0));
      expect(page.offset, 0);
      if (ink) {
        final frame = find.ancestor(
          of: viewport,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is DecoratedBox &&
                widget.position == DecorationPosition.foreground &&
                widget.decoration is ShapeDecoration &&
                (widget.decoration as ShapeDecoration).shape ==
                    theme.cardTheme.shape,
          ),
        );
        expect(tester.getRect(frame), tester.getRect(viewport));
      }
      await gesture.moveBy(Offset(0, -list.position.extentAfter - 32));
      await tester.pump();
      expect(list.position.extentAfter, 0);
      expect(page.offset, closeTo(32, 0.01));
      await gesture.moveBy(const Offset(0, -40));
      await tester.pump();
      expect(page.offset, closeTo(72, 0.01));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('松手后远端列表因惯性触底，剩余速度交给页面', (tester) async {
    final page = await mountScrollable(
      tester,
      longList,
      theme: ThemeData.light(),
    );
    final list = tester.widget<SingleChildScrollView>(viewport).controller!;
    list.jumpTo(list.position.maxScrollExtent - 160);
    await tester.pump();
    await tester.fling(viewport, const Offset(0, -90), 1600);
    expect(list.position.extentAfter, greaterThan(0));
    expect(page.offset, 0);
    await tester.pumpAndSettle();
    expect(list.position.extentAfter, 0);
    expect(page.offset, greaterThan(60));
  });

  testWidgets('Windows 滚轮优先滚动列表，触底后滚动页面', (tester) async {
    final page = await mountScrollable(
      tester,
      longList,
      theme: ThemeData(platform: TargetPlatform.windows),
    );
    final list = tester.widget<SingleChildScrollView>(viewport).controller!;
    Future<void> wheel() async {
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: tester.getCenter(viewport),
          scrollDelta: const Offset(0, 60),
        ),
      );
      await tester.pump();
    }

    await wheel();
    expect(list.offset, 60);
    expect(page.offset, 0);
    list.jumpTo(list.position.maxScrollExtent);
    await tester.pump();
    await wheel();
    expect(page.offset, 60);
  });

  for (final entries in [
    <WebDavBackupEntry>[],
    [_first],
    longList,
  ]) {
    testWidgets('远端列表 ${entries.length} 项触底后上滑，松手后页面仍可惯性滚动', (tester) async {
      final page = await mountScrollable(
        tester,
        entries,
        theme: ThemeData.light(),
      );
      final list = tester.widget<SingleChildScrollView>(viewport).controller!;
      list.jumpTo(list.position.maxScrollExtent);
      await tester.pump();
      await tester.fling(viewport, const Offset(0, -90), 1000);
      final offset = page.offset;
      expect(offset, greaterThan(0));
      await tester.pumpAndSettle();
      expect(page.offset, greaterThan(offset));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('自动同步状态时间显示为相对时间', (tester) async {
    await tester.pumpWidget(
      _app(
        _panel(
          config: _config,
          lastAutoSyncStatus: BackupAutoSyncStatus(
            at: DateTime.now().subtract(const Duration(minutes: 5)),
            outcome: BackupAutoSyncOutcome.upToDate,
          ),
        ),
      ),
    );

    expect(find.text('上次检查：5分钟前（已是最新）'), findsOneWidget);
  });

  testWidgets('备份文件加密随 WebDAV 设置区一起展示', (tester) async {
    await tester.pumpWidget(
      _app(_panel(config: _config, encryptionControls: const Text('加密设置占位'))),
    );

    final settingsDy = tester.getTopLeft(find.text('WebDAV 设置')).dy;
    final encryptionDy = tester.getTopLeft(find.text('加密设置占位')).dy;
    expect(settingsDy, lessThan(encryptionDy));
  });

  testWidgets('未配置服务器时连接设置行给出提示', (tester) async {
    await tester.pumpWidget(_app(_panel()));

    expect(find.text('连接设置'), findsOneWidget);
    expect(find.text('未设置服务器'), findsOneWidget);
  });

  testWidgets('备份进行中锁住总开关', (tester) async {
    await tester.pumpWidget(_app(_panel(interactive: false, config: _config)));

    expect(tester.widget<SwitchListTile>(_masterSwitch).onChanged, isNull);
    expect(
      tester
          .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, '定时备份'))
          .onChanged,
      isNull,
    );
  });

  testWidgets('未配置服务器时联网操作保持禁用', (tester) async {
    await tester.pumpWidget(_app(_panel()));

    final test = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, '测试'),
    );
    final upload = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '上传'),
    );
    expect(test.onPressed, isNull);
    expect(upload.onPressed, isNull);
  });

  testWidgets('多选可勾选、全选、取消全选或退出，未勾选时不能删除', (tester) async {
    var deletes = 0;
    await tester.pumpWidget(
      _app(
        _panel(
          config: _config,
          entries: const [_first, _second],
          onDeleteSelected: (_) async {
            deletes++;
          },
        ),
      ),
    );
    await _tap(tester, find.text('多选'));
    final delete = find.widgetWithText(TextButton, '删除');
    expect(tester.widget<TextButton>(delete).onPressed, isNull);
    expect(find.text('已选 0 份'), findsOneWidget);
    await _tap(tester, find.text(_first.name));
    expect(find.text('已选 1 份'), findsOneWidget);
    await _tap(tester, find.text('全选'));
    expect(find.text('已选 2 份'), findsOneWidget);
    await _tap(tester, find.text('取消全选'));
    expect(tester.widget<TextButton>(delete).onPressed, isNull);
    await _tap(tester, find.text(_second.name));
    await _tap(tester, find.text('取消'));
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(deletes, 0);
    await _tap(tester, find.text('多选'));
    expect(find.text('已选 0 份'), findsOneWidget);
  });

  testWidgets('取消批删时保留原选择；部分删除后只保留失败项供重试', (tester) async {
    final entries = [_first, _second];
    final calls = <List<WebDavBackupEntry>>[];
    final confirmation = Completer<void>();
    Widget app() => _app(
      _panel(
        config: _config,
        entries: entries,
        onDeleteSelected: (files) async {
          calls.add(files);
          if (calls.length == 1) await confirmation.future;
        },
      ),
    );
    await tester.pumpWidget(app());
    await _tap(tester, find.text('多选'));
    await _tap(tester, find.text('全选'));
    await _tap(tester, find.text('删除'));
    final delete = find.widgetWithText(TextButton, '删除');
    expect(tester.widget<TextButton>(delete).onPressed, isNull);
    expect(calls.single, [_first, _second]);
    // 父页取消确认：没有修改 entries，也不应丢失多选状态。
    confirmation.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(delete).onPressed, isNotNull);
    expect(find.text('已选 2 份'), findsOneWidget);

    await _tap(tester, delete);
    // 复用父列表、更新同名条目元数据，模拟部分成功后父页发出新快照。
    const remaining = WebDavBackupEntry(name: 'second.json', size: 42);
    entries
      ..remove(_first)
      ..[0] = remaining;
    await tester.pumpWidget(app());
    expect(find.text('已选 1 份'), findsOneWidget);
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isTrue,
    );
    await _tap(tester, delete);
    expect(calls.last, [remaining]);
    entries.clear();
    await tester.pumpWidget(app());
    expect(find.text('多选'), findsNothing);
    expect(find.byType(CheckboxListTile), findsNothing);
  });

  testWidgets('下拉刷新即清除勾选，更换配置后同名文件不会被选中', (tester) async {
    var refreshes = 0;
    final otherConfig = WebDavConfig(serverUrl: 'https://other.example/dav/');
    Widget app(WebDavConfig config) => _app(
      _panel(
        key: ValueKey(config.root),
        config: config,
        entries: const [_first],
        onRefresh: () async {
          refreshes++;
        },
      ),
    );
    await tester.pumpWidget(app(_config));
    await _tap(tester, find.text('多选'));
    await _tap(tester, find.text('全选'));
    await tester.fling(find.text(_first.name), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();
    expect(refreshes, 1);
    await _tap(tester, find.text('多选'));
    expect(find.text('已选 0 份'), findsOneWidget);
    await _tap(tester, find.text(_first.name));
    await tester.pumpWidget(app(otherConfig));
    await _tap(tester, find.text('多选'));
    expect(find.text('已选 0 份'), findsOneWidget);
  });

  testWidgets('远端列表为空时也能下拉刷新', (tester) async {
    var refreshes = 0;
    await tester.pumpWidget(
      _app(
        _panel(
          config: _config,
          listed: true,
          onRefresh: () async {
            refreshes++;
          },
        ),
      ),
    );
    expect(find.text('暂无备份'), findsOneWidget);
    await tester.fling(find.text('暂无备份'), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();
    expect(refreshes, 1);
  });

  testWidgets('普通模式保留原有单项恢复与删除菜单', (tester) async {
    WebDavBackupEntry? restored;
    WebDavBackupEntry? deleted;
    await tester.pumpWidget(
      _app(
        _panel(
          config: _config,
          entries: const [_first],
          onRestore: (entry) => restored = entry,
          onDelete: (entry) => deleted = entry,
        ),
      ),
    );
    final menu = find.byType(PopupMenuButton<String>);
    await _tap(tester, menu);
    await _tap(tester, find.text('恢复'));
    expect(restored, _first);
    expect(deleted, isNull);
    await _tap(tester, menu);
    await _tap(tester, find.text('删除'));
    expect(deleted, _first);
  });

  testWidgets('数量上限默认不限，验证任意整数输入，支持取消和恢复不限', (tester) async {
    final changes = <int>[];
    Widget app() => _app(
      StatefulBuilder(
        builder: (context, setState) => _panel(
          config: _config,
          retentionLimit: changes.lastOrNull ?? 0,
          onRetentionChanged: (value) => setState(() => changes.add(value)),
        ),
      ),
    );
    await tester.pumpWidget(app());
    final tile = find.widgetWithText(ListTile, '备份数量上限');
    final unlimited = find.widgetWithText(SwitchListTile, '不限');
    final save = find.widgetWithText(FilledButton, '保存');
    final field = find.byType(TextFormField);
    expect(find.text('不限'), findsOneWidget);
    await _tap(tester, tile);
    expect(find.text('上传成功后，若超过上限，自动删除最旧的远端备份。'), findsOneWidget);
    await _tap(tester, unlimited);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    for (final invalid in ['-2', '1.5', '0x10', 'invalid']) {
      await tester.enterText(field, invalid);
      await tester.pump();
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      expect(find.text('请输入正整数'), findsOneWidget);
    }
    await tester.enterText(field, '12345');
    await tester.pump();
    await _tap(tester, save);
    expect(changes, [12345]);
    expect(find.text('12345 份'), findsOneWidget);
    await _tap(tester, tile);
    await _tap(tester, unlimited);
    await _tap(tester, find.text('取消'));
    expect(changes, [12345]);
    await _tap(tester, tile);
    await _tap(tester, unlimited);
    await _tap(tester, save);
    expect(changes, [12345, 0]);
    expect(find.text('不限'), findsOneWidget);
  });

  testWidgets('输入 0 同样可恢复为不限，忙碌时不允许编辑上限', (tester) async {
    int? changed;
    Widget app({required bool interactive}) => _app(
      _panel(
        config: _config,
        interactive: interactive,
        retentionLimit: 13,
        onRetentionChanged: (value) => changed = value,
      ),
    );
    final tile = find.widgetWithText(ListTile, '备份数量上限');
    await tester.pumpWidget(app(interactive: false));
    expect(tester.widget<ListTile>(tile).enabled, isFalse);
    await _tap(tester, tile);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.pumpWidget(app(interactive: true));
    await _tap(tester, tile);
    await tester.enterText(find.byType(TextFormField), '0');
    await tester.pump();
    await _tap(tester, find.widgetWithText(FilledButton, '保存'));
    expect(changed, 0);
  });
}
