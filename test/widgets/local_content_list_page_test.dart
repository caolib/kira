import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/app_radius.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/download_manager.dart';
import 'package:kira/utils/folder_opener.dart';
import 'package:kira/widgets/local_content_list_page.dart';

import '../test_helpers.dart';

class _FakeManager extends ChangeNotifier {
  _FakeManager({this.customPath, this.rootPath});

  String? customPath;
  String? rootPath;
  List<LocalContentEntry> items = const [];

  void updateItems(List<String> ids) {
    items = [
      for (final id in ids)
        ComicLocalContentEntry(
          LocalComicEntry(
            info: LocalComicInfo.fallback(id),
            downloadedCount: 1,
          ),
        ),
    ];
    notifyListeners();
  }

  void updatePaths({String? customPath, String? rootPath}) {
    this.customPath = customPath;
    this.rootPath = rootPath;
    notifyListeners();
  }
}

Widget _buildPage(
  _FakeManager manager, {
  ThemeData? theme,
  Future<void> Function(Set<String>)? delete,
}) {
  return wrapWithApp(
    Scaffold(
      body: LocalContentListPage(
        embedded: true,
        title: '本地漫画',
        emptyTitle: '空',
        emptySubtitle: '无内容',
        downloadFolderName: 'comic_downloads',
        downloadFolderPath: () => manager.rootPath,
        customDownloadFolderPath: () => manager.customPath,
        deleteDialogTitle: '删除',
        deleteDialogContent: (n) => '删除 $n 项',
        deleteToastPrefix: '已删除',
        deleteToastSuffix: '项',
        heroTagPrefix: 'test_local',
        gridAspectRatio: 0.6,
        unitLabel: '章',
        downloadManager: manager,
        initDownloads: () async {},
        getLocalItems: () => manager.items,
        deleteLocalItems: delete ?? (_) async {},
        onOpenDetail: (_, _) {},
        trailingAction: const FloatingActionButton(
          heroTag: 'test_settings',
          onPressed: null,
          child: Icon(Icons.tune),
        ),
      ),
    ),
    theme: theme,
  );
}

void main() {
  setUp(setupSecureCredentialStoreForTest);

  tearDown(() {
    FolderOpener.debugDesktopRunner = null;
    FolderOpener.debugAndroidOpener = null;
    FolderOpener.debugClipboardWriter = null;
    FolderOpener.debugDirectoryEnsurer = null;
    teardownSecureCredentialStoreForTest();
  });

  for (final ink in [false, true]) {
    testWidgets('下载卡片的选择描边、水波和封面统一裁剪（漫绘：$ink）', (tester) async {
      final manager = _FakeManager()..updateItems(['a']);
      await tester.pumpWidget(
        _buildPage(
          manager,
          theme: ink ? InkTheme.apply(ThemeData.dark()) : ThemeData.light(),
        ),
      );
      await tester.pumpAndSettle();
      final cover = find.byIcon(AppGlyph.brokenCover);
      await tester.longPress(cover);
      await tester.pumpAndSettle();
      final expected = ink ? BorderRadius.zero : AppRadius.lgR;
      final clip = find.ancestor(of: cover, matching: find.byType(ClipRRect));
      expect(tester.widget<ClipRRect>(clip).borderRadius, expected);
      final target = find.ancestor(of: cover, matching: find.byType(InkWell));
      final tap = tester.widget<InkWell>(target);
      expect(tap.borderRadius, expected);
      expect(
        tap.child,
        isA<DecoratedBox>().having(
          (box) => box.decoration,
          '选中描边',
          isA<BoxDecoration>().having(
            (box) => box.borderRadius,
            '圆角',
            expected,
          ),
        ),
      );
    });
  }

  testWidgets('确认弹窗前固定删除快照，列表通知和重复提交不改变本批对象', (tester) async {
    final manager = _FakeManager()..updateItems(['a', 'b']);
    final pending = Completer<void>();
    final calls = <Set<String>>[];
    await tester.pumpWidget(
      _buildPage(
        manager,
        delete: (ids) async {
          calls.add(ids);
          await pending.future;
          manager.updateItems(['c']);
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.byIcon(AppGlyph.brokenCover).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('全选'));
    await tester.pumpAndSettle();
    final deleteButton = find.widgetWithIcon(IconButton, AppGlyph.delete);
    final submit = tester.widget<IconButton>(deleteButton).onPressed!;
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();
    expect(find.text('删除 2 项'), findsOneWidget);
    manager.updateItems(['b', 'c']);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();
    expect(calls.single, {'a', 'b'});
    expect(tester.widget<IconButton>(deleteButton).onPressed, isNull);
    submit();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    pending.complete();
    await tester.pumpAndSettle();
    expect(calls, [
      {'a', 'b'},
    ]);
    expect(find.byIcon(AppGlyph.brokenCover), findsOneWidget);
    expect(find.byTooltip('删除'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets('取消删除不提交且保留选择，再次打开可确认', (tester) async {
    final manager = _FakeManager()..updateItems(['a']);
    var calls = 0;
    await tester.pumpWidget(
      _buildPage(
        manager,
        delete: (_) async {
          calls++;
          manager.updateItems([]);
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.byIcon(AppGlyph.brokenCover));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(find.text('已选 1 部'), findsOneWidget);
    await tester.tap(find.byTooltip('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('空'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'Android 默认目录隐藏打开下载位置按钮，切到外部目录后显示',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      final manager = _FakeManager(
        rootPath:
            '/data/user/0/io.github.caolib.kira/app_flutter/comic_downloads',
      );

      await tester.pumpWidget(_buildPage(manager));
      await tester.pumpAndSettle();

      expect(find.text('打开下载位置'), findsNothing);
      expect(find.byIcon(Icons.tune), findsOneWidget);

      manager.updatePaths(
        customPath: '/storage/emulated/0/Download/kira',
        rootPath: '/storage/emulated/0/Download/kira',
      );
      await tester.pumpAndSettle();

      expect(find.text('打开下载位置'), findsOneWidget);

      // 重置回内部默认目录后按钮消失。
      manager.updatePaths(
        rootPath:
            '/data/user/0/io.github.caolib.kira/app_flutter/comic_downloads',
      );
      await tester.pumpAndSettle();

      expect(find.text('打开下载位置'), findsNothing);
    },
  );

  testWidgets(
    'Android 外部目录点击打开失败时降级复制路径并提示，不崩溃',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      const externalPath = '/storage/emulated/0/Download/kira';
      String? copied;
      FolderOpener.debugDirectoryEnsurer = (_) async {};
      FolderOpener.debugAndroidOpener = (_) async => false;
      FolderOpener.debugClipboardWriter = (text) async => copied = text;

      final manager = _FakeManager(
        customPath: externalPath,
        rootPath: externalPath,
      );

      await tester.pumpWidget(_buildPage(manager));
      await tester.pumpAndSettle();

      await tester.tap(find.text('打开下载位置'));
      await tester.pump();

      expect(copied, externalPath);
      expect(find.text('无法直接打开文件夹，已复制路径：$externalPath'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // 推进时钟让 Toast 定时器自然结束。
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Android 自定义目录回退到应用私有目录时不显示打开按钮',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      final manager = _FakeManager(
        customPath: '/storage/emulated/0/Download/kira',
        rootPath:
            '/data/user/0/io.github.caolib.kira/app_flutter/comic_downloads',
      );

      await tester.pumpWidget(_buildPage(manager));
      await tester.pumpAndSettle();

      expect(find.text('打开下载位置'), findsNothing);
    },
  );

  testWidgets(
    'Windows 默认目录始终显示打开下载位置按钮',
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (tester) async {
      final manager = _FakeManager();

      await tester.pumpWidget(_buildPage(manager));
      await tester.pumpAndSettle();

      expect(find.text('打开下载位置'), findsOneWidget);
    },
  );

  testWidgets(
    'iOS 不显示打开下载位置按钮',
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    (tester) async {
      final manager = _FakeManager(
        customPath: '/storage/emulated/0/Download/kira',
        rootPath: '/storage/emulated/0/Download/kira',
      );

      await tester.pumpWidget(_buildPage(manager));
      await tester.pumpAndSettle();

      expect(find.text('打开下载位置'), findsNothing);
    },
  );
}
