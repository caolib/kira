import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kira/l10n/app_localizations.dart';
import 'package:kira/models/copy_account_store.dart';
import 'package:kira/models/novel.dart';
import 'package:kira/models/novel_reader_rich.dart';
import 'package:kira/models/novel_reading_progress.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/about_page.dart' show AboutPage;
import 'package:kira/pages/profile_page.dart';
import 'package:kira/providers/epub_providers.dart';
import 'package:kira/repositories/epub_library.dart';
import 'package:kira/routing/app_router.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/app_update.dart';
import 'package:kira/utils/novel_reading_store.dart';
import 'package:kira/utils/reading_history.dart';
import 'package:kira/utils/remote_notice_service.dart';
import 'package:kira/widgets/account_avatar.dart';
import 'package:kira/widgets/setting_tile_group.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

Widget _buildTestApp(Widget child) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  Future<void> pumpProfilePage(
    WidgetTester tester, {
    ThemeData? theme,
    double textScale = 1,
    String nickname = 'Alice',
    bool withRoutes = false,
    NovelVolumeDetail? epubIndex,
    Map<String, EpubBookGroup> epubGroups = const {},
  }) async {
    RemoteNoticeService.unreadActiveCount.value = 0;
    SharedPreferences.setMockInitialValues({
      'user_token': 'current-token',
      'user_user_id': '1',
      'user_username': 'alice',
      'user_nickname': nickname,
      'user_avatar': '',
      'saved_username': 'alice',
      'saved_password': 'alice-pass',
      'saved_credentials': jsonEncode([
        {
          'username': 'alice',
          'password': 'alice-pass',
          'token': 'current-token',
          'user_id': '1',
          'nickname': nickname,
          'avatar': '',
        },
        {
          'username': 'bob',
          'password': 'bob-pass',
          'token': 'bob-token',
          'user_id': '2',
          'nickname': 'Bob',
          'avatar': '',
        },
      ]),
    });
    await UserManager().init();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          epubHistoryIndexProvider.overrideWith((ref, id) async => epubIndex),
          epubGroupsByBookProvider.overrideWithValue(epubGroups),
        ],
        child: wrapWithApp(
          withRoutes ? _routedProfile(tester) : const ProfilePage(),
          wrapInScaffold: false,
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final brightness in Brightness.values) {
    testWidgets('墨线 $brightness 账号独立，分镜保留插画、分隔、通知和双栏', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1040, 720);
      addTearDown(tester.view.reset);
      final theme = InkTheme.apply(ThemeData(brightness: brightness));
      final ink = theme.extension<InkTheme>()!;
      await pumpProfilePage(tester, theme: theme);
      final account = find.byKey(const ValueKey('profile-account-entry'));
      expect(
        find.descendant(of: account, matching: find.text('Alice')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: account, matching: find.byType(AccountAvatar)),
        findsOneWidget,
      );
      expect(
        find.ancestor(of: account, matching: find.byType(SettingTileGroup)),
        findsNothing,
      );
      expect(
        tester
            .widget<InkWell>(
              find.descendant(of: account, matching: find.byType(InkWell)),
            )
            .onTap,
        isNotNull,
      );
      expect(find.byType(SvgPicture), findsNWidgets(4));
      for (final label in ['01', '02', '03', '漫绘', '偏好设置', '阅读与数据', '消息与关于']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(
        tester.getCenter(find.text('01')).dy,
        closeTo(tester.getCenter(find.text('偏好设置')).dy, 1),
      );
      expect(
        tester.getBottomLeft(find.text('01')).dy,
        lessThan(tester.getTopLeft(find.text('通用')).dy),
      );
      expect(tester.widget<Text>(find.text('01')).style?.color, ink.onSolid);
      expect(tester.widget<Text>(find.text('漫绘')).style?.color, ink.ink);
      final groups = find.byType(SettingTileGroup);
      expect(groups, findsNWidgets(3));
      for (final group in tester.widgetList<SettingTileGroup>(groups)) {
        expect(group.showFrame, isFalse);
        final dividers = find.descendant(
          of: find.byWidget(group),
          matching: find.byType(Divider),
        );
        expect(dividers, findsNWidgets(group.children.length - 1));
        for (final divider in tester.widgetList<Divider>(dividers)) {
          expect(divider.color, isNot(ink.paper));
          expect(divider.thickness, 1);
        }
      }
      final data = find.ancestor(of: find.text('下载中心'), matching: groups);
      for (final title in ['阅读统计', '备份与同步']) {
        expect(
          find.descendant(of: data, matching: find.text(title)),
          findsOneWidget,
        );
      }
      expect(
        tester.getTopLeft(find.text('下载中心')).dx,
        greaterThan(tester.getTopLeft(find.text('通用')).dx),
      );
      expect(
        tester.getTopLeft(find.text('关于')).dx,
        tester.getTopLeft(find.text('通用')).dx,
      );
      final dot = find.descendant(
        of: find.widgetWithText(ListTile, '通知中心'),
        matching: find.byWidgetPredicate((widget) {
          final d = widget is Container ? widget.decoration : null;
          return d is BoxDecoration &&
              d.shape == BoxShape.circle &&
              d.color == ink.danger;
        }),
      );
      expect(dot, findsNothing);
      RemoteNoticeService.unreadActiveCount.value = 1;
      await tester.pump();
      expect(dot, findsOneWidget);
      RemoteNoticeService.unreadActiveCount.value = 0;
      await tester.pump();
      expect(dot, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('墨线窄屏大字截断长昵称后仍能打开账号和通知中心', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 730);
    addTearDown(tester.view.reset);
    const nickname = '正在读很长很长一部漫画的读者 Alice';
    await pumpProfilePage(
      tester,
      theme: InkTheme.apply(ThemeData.light()),
      textScale: 2.5,
      nickname: nickname,
      withRoutes: true,
    );
    final label = find.text(nickname);
    expect(
      tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
      isTrue,
    );
    expect(tester.widget<Text>(label).overflow, TextOverflow.ellipsis);
    final account = await _openAndReturn(tester, label);
    expect(account.name, AppRoutes.accountCenter);
    final notices = await _openAndReturn(tester, find.text('通知中心'));
    expect(notices.name, AppRoutes.noticeCenter);
    expect(find.text('通知中心').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('墨线 320 大字让续读进度换行，仍能滚到关于', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 730);
    addTearDown(tester.view.reset);
    await pumpProfilePage(
      tester,
      theme: InkTheme.apply(ThemeData.dark()),
      textScale: 2.5,
      withRoutes: true,
    );
    await UserManager().logout();
    await tester.pumpAndSettle();
    expect(
      tester.renderObject<RenderParagraph>(find.text('未登录')).didExceedMaxLines,
      isFalse,
    );
    await ReadingHistory.save(
      pathWord: 'ink-comic',
      comicName: '长夜尽头',
      group: 'main',
      chapterUuid: 'ch1',
      chapterName: '第一话 星星的轨迹',
      chapterListPage: 3,
      page: 122,
      totalPage: 302,
    );
    await ReadingHistory.flush();
    await NovelReadingStore().saveProgress(
      NovelReadingProgress(
        pathWord: 'ink-novel',
        name: '测试轻小说',
        cover: '',
        volumeId: 'vol1',
        volumeName: '第一卷',
        chapterName: '第四章',
        entryIndex: 3,
        paragraphIndex: 12,
        updatedAt: DateTime.now(),
        progress: .42,
      ),
    );
    await tester.pumpAndSettle();
    for (final (title, name, value) in [
      ('继续阅读漫画', '长夜尽头', '122/302'),
      ('继续阅读轻小说', '测试轻小说', '42%'),
    ]) {
      final tile = find.widgetWithText(ListTile, title);
      final progress = find.descendant(of: tile, matching: find.text(value));
      final label = find.descendant(
        of: tile,
        matching: find.textContaining(name),
      );
      expect(
        tester.getBottomLeft(label).dy,
        lessThanOrEqualTo(tester.getTopLeft(progress).dy),
      );
      expect(
        tester.renderObject<RenderParagraph>(progress).didExceedMaxLines,
        isFalse,
      );
      expect(
        tester.getBottomRight(progress).dx,
        lessThan(tester.getBottomRight(tile).dx),
      );
    }
    final comic = await _openAndReturn(tester, find.text('继续阅读漫画'));
    expect(comic.name, AppRoutes.reader);
    expect(comic.pathParameters, {
      'pathWord': 'ink-comic',
      'chapterUuid': 'ch1',
    });
    final reader = comic.extra! as ReaderExtra;
    expect(reader.group, 'main');
    expect(reader.chapterListPage, 3);
    expect(reader.initialPage, 122);
    expect(reader.noCatalogBelow, isTrue);
    final novel = await _openAndReturn(tester, find.text('继续阅读轻小说'));
    expect(novel.name, AppRoutes.novelReader);
    expect(novel.pathParameters, {'pathWord': 'ink-novel', 'volumeId': 'vol1'});
    final resume = novel.extra! as NovelReaderExtra;
    expect(resume.entryIndex, 3);
    expect(resume.resume, isTrue);
    expect(resume.noDetailBelow, isTrue);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.text('关于').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account entry shows nickname and avatar', (tester) async {
    await pumpProfilePage(tester);
    final tile = tester.widget<ListTile>(
      find.byKey(const ValueKey('profile-account-entry')),
    );
    expect(find.byType(AccountAvatar), findsOneWidget);
    expect(tester.widget<AccountAvatar>(find.byType(AccountAvatar)).radius, 12);
    expect(find.byIcon(Icons.manage_accounts_rounded), findsNothing);
    expect(find.byType(CircleAvatar), findsOneWidget);
    expect(tile.subtitle, isNull);
    expect(tile.trailing, isNull);
    expect(tile.onTap, isNotNull);
    expect(find.text('账号中心'), findsNothing);
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('alice'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Alice')).dy,
      lessThan(tester.getTopLeft(find.text('通用')).dy),
    );
  });

  testWidgets('manual novel selection does not replace the profile identity', (
    tester,
  ) async {
    await pumpProfilePage(tester);
    await UserManager().copyAccount.saveSession(
      const CopyAccountSession(
        token: 'independent-copy-token',
        userId: 'copy-id',
        username: 'copy-user',
        avatar: 'user/cover/copy.png',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AccountAvatar), findsOneWidget);
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('alice'), findsNothing);
    expect(find.text('copy-user'), findsNothing);
    await UserManager().logout();
    await tester.pumpAndSettle();
    expect(find.text('未登录'), findsOneWidget);
    expect(find.text('copy-user'), findsNothing);
  });

  testWidgets('a token-only comic account is shown as logged in', (
    tester,
  ) async {
    await pumpProfilePage(tester);
    // 漫画未登录时，令牌登录才会接管主账号并成为「我的」页显示的身份。
    await UserManager().logout();
    await UserManager().authenticateAndLogin(
      source: 'copy',
      authenticate: () async => {'token': 'token-only-profile'},
    );
    await tester.pumpAndSettle();
    expect(find.text('已登录（未获取资料）'), findsOneWidget);
    expect(find.text('未登录'), findsNothing);
    expect(find.text('token-only-profile'), findsNothing);
  });

  testWidgets('a new comic login does not replace the profile identity', (
    tester,
  ) async {
    await pumpProfilePage(tester);
    await UserManager().authenticateAndLogin(
      source: 'copy',
      authenticate: () async => {'token': 'token-only-profile'},
    );
    await tester.pumpAndSettle();
    // 已有漫画账号 alice 时，登录只入库，不接管「我的」页身份。
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('已登录（未获取资料）'), findsNothing);
  });

  testWidgets('profile page shows general settings entry', (tester) async {
    await pumpProfilePage(tester);

    expect(find.text('通用'), findsOneWidget);
  });

  testWidgets('wide screen puts the data card in the right column', (
    tester,
  ) async {
    // 900 逻辑宽触发宽屏双列:左列账号/通用 + 关于,右列数据卡(下载中心…)。
    tester.view.devicePixelRatio = 3.0;
    tester.view.physicalSize = const Size(900 * 3, 1000 * 3);
    addTearDown(tester.view.reset);

    await pumpProfilePage(tester);

    final download = tester.getTopLeft(find.text('下载中心'));
    final general = tester.getTopLeft(find.text('通用'));
    final about = tester.getTopLeft(find.text('关于'));

    expect(download.dx, greaterThan(general.dx));
    expect(about.dx, general.dx);
    expect(about.dy, greaterThan(general.dy));
  });

  testWidgets('notice center follows AI configuration and keeps its red dot', (
    tester,
  ) async {
    // 单列分组：通用/网络 → 下载/记录 → 统计/AI/通知/关于。
    // 显式使用600逻辑宽，避免默认800宽触发双列布局。
    tester.view.devicePixelRatio = 3.0;
    tester.view.physicalSize = const Size(600 * 3, 1000 * 3);
    addTearDown(tester.view.reset);

    await pumpProfilePage(tester);

    expect(
      MediaQuery.sizeOf(tester.element(find.byType(ProfilePage))).width,
      600,
    );
    final networkTop = tester.getTopLeft(find.byIcon(AppGlyph.network)).dy;
    final backupTop = tester.getTopLeft(find.text('备份与同步')).dy;
    final noticeTop = tester.getTopLeft(find.text('通知中心')).dy;
    final downloadTop = tester.getTopLeft(find.text('下载中心')).dy;
    final statsTop = tester.getTopLeft(find.text('阅读统计')).dy;

    expect(downloadTop, greaterThan(networkTop));
    expect(downloadTop, lessThan(statsTop));
    expect(statsTop, lessThan(backupTop));
    expect(noticeTop, greaterThan(backupTop));
    expect(noticeTop, lessThan(tester.getTopLeft(find.text('关于')).dy));
  });

  testWidgets('notice red dot uses notice icon color', (tester) async {
    await pumpProfilePage(tester);

    RemoteNoticeService.unreadActiveCount.value = 1;
    await tester.pump();

    expect(
      find.byWidgetPredicate((widget) {
        final decoration = widget is Container ? widget.decoration : null;
        return widget is Container &&
            decoration is BoxDecoration &&
            decoration.color == const Color(0xFFEB6F92);
      }),
      findsOneWidget,
    );
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      'update and notice badges remain available on $platform',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        await UserManager().init();
        final oldUpdateBadge = AppUpdateService.hasUnseenUpdate.value;
        final oldNoticeCount = RemoteNoticeService.unreadActiveCount.value;
        addTearDown(() {
          AppUpdateService.hasUnseenUpdate.value = oldUpdateBadge;
          RemoteNoticeService.unreadActiveCount.value = oldNoticeCount;
        });
        AppUpdateService.hasUnseenUpdate.value = true;
        RemoteNoticeService.unreadActiveCount.value = 1;
        await tester.pumpWidget(
          wrapWithApp(const ProfilePage(), wrapInScaffold: false),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.widgetWithText(ListTile, '关于'),
            matching: find.byType(Positioned),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.widgetWithText(ListTile, '通知中心'),
            matching: find.byType(Positioned),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(wrapWithApp(const SizedBox.shrink()));
      },
      variant: TargetPlatformVariant({platform}),
    );
  }

  testWidgets('about page shows error log entry', (tester) async {
    SharedPreferences.setMockInitialValues({'app_logging_enabled': true});
    PackageInfo.setMockInitialValues(
      appName: 'Kira',
      packageName: 'com.example.kira',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    await UserManager().init();
    // This test only checks the log entry. Suppress AboutPage's automatic
    // network update check without running a real HTTP client.
    final previousUpdateState = AppUpdateService.state.value;
    AppUpdateService.state.value = const AppUpdateState.checking();
    addTearDown(() => AppUpdateService.state.value = previousUpdateState);

    await tester.pumpWidget(_buildTestApp(const AboutPage()));
    // AboutPage 的更新检查指示器常驻动画会让 pumpAndSettle 永不结束，
    // 用固定 pump 等首帧与异步初始化完成。
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('日志'), findsOneWidget);
    expect(find.byIcon(AppGlyph.bugReportOutlined), findsOneWidget);
  });

  testWidgets('继续阅读漫画：名称可截断，页/总页进度留在副标题里', (tester) async {
    _useNarrowScreen(tester);
    await pumpProfilePage(tester);
    await ReadingHistory.save(
      pathWord: 'comic-long',
      comicName: '夏日回忆',
      chapterUuid: 'chapter-12',
      chapterName: '第12话 这是一个特别特别长的章节标题用来把副标题整行都塞满',
      page: 12,
      totalPage: 30,
    );
    await ReadingHistory.flush();
    await tester.pumpAndSettle();

    final tile = find.widgetWithText(ListTile, '继续阅读漫画');
    expect(tile, findsOneWidget);
    final progress = find.descendant(of: tile, matching: find.text('12/30'));
    expect(progress, findsOneWidget);
    expect(
      find.descendant(of: tile, matching: find.text('第 12 页')),
      findsNothing,
    );

    _expectNameTruncatedButProgressIntact(
      tester,
      tile: tile,
      progress: progress,
      namePrefix: '夏日回忆 ·',
    );
  });

  testWidgets('继续阅读漫画：没有总页数的老记录退回「第 N 页」', (tester) async {
    _useNarrowScreen(tester);
    await pumpProfilePage(tester);
    await ReadingHistory.save(
      pathWord: 'comic-legacy',
      comicName: '旧记录',
      chapterUuid: 'chapter-3',
      chapterName: '第3话',
      page: 3,
    );
    await ReadingHistory.flush();
    await tester.pumpAndSettle();

    final tile = find.widgetWithText(ListTile, '继续阅读漫画');
    expect(
      find.descendant(of: tile, matching: find.text('第 3 页')),
      findsOneWidget,
    );
  });

  testWidgets('继续阅读轻小说：名称可截断，卷内整数百分比不被挤掉', (tester) async {
    _useNarrowScreen(tester);
    await pumpProfilePage(tester);
    await NovelReadingStore().saveProgress(
      NovelReadingProgress(
        pathWord: 'novel-long',
        name: '特别特别长的书名用来把副标题整行都占满',
        cover: '',
        volumeId: 'vol-1',
        volumeName: '第一卷',
        chapterName: '第一章 标题同样长到会把整行塞满',
        updatedAt: DateTime.now(),
        progress: 0.4237,
      ),
    );
    await tester.pumpAndSettle();

    final tile = find.widgetWithText(ListTile, '继续阅读轻小说');
    expect(tile, findsOneWidget);
    final progress = find.descendant(of: tile, matching: find.text('42%'));
    expect(progress, findsOneWidget);
    const subtitle = '特别特别长的书名用来把副标题整行都占满 · 第一卷 · 第一章 标题同样长到会把整行塞满';
    expect(tester.widget<ListTile>(tile).subtitle, isA<Row>());
    final name = find.descendant(of: tile, matching: find.text(subtitle));
    expect(tester.widget<Text>(name).maxLines, 1);
    _expectNameTruncatedButProgressIntact(
      tester,
      tile: tile,
      progress: progress,
      namePrefix: subtitle,
    );

    // 未读到卷末不得四舍五入成 100%。
    await NovelReadingStore().saveProgress(
      NovelReadingProgress(
        pathWord: 'novel-long',
        name: '特别特别长的书名用来把副标题整行都占满',
        cover: '',
        volumeId: 'vol-1',
        volumeName: '第一卷',
        chapterName: '第一章 标题同样长到会把整行塞满',
        updatedAt: DateTime.now().add(const Duration(minutes: 1)),
        progress: 0.9999,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: tile, matching: find.text('99%')),
      findsOneWidget,
    );
  });

  for (final (grouped, hasIndex, location) in [
    (false, true, '第二章'),
    (false, false, ''),
    (true, true, '第 2 卷 · 第二章'),
    (true, false, '第 2 卷'),
  ]) {
    testWidgets('继续阅读 EPUB：按本地记录显示位置并去重（$grouped，$hasIndex）', (tester) async {
      _useNarrowScreen(tester);
      const volumeTitle = '示例作品 2';
      final bookId = 'epub-${'1' * 64}';
      final index = NovelVolumeDetail(
        book: NovelBook(pathWord: bookId, name: volumeTitle),
        volume: const NovelVolume(
          id: EpubLibrary.volumeId,
          name: volumeTitle,
          contents: [NovelContentEntry(name: volumeTitle, contentType: 1)],
        ),
        toc: const [
          NovelReaderTocItem(
            title: '第一章',
            target: NovelReaderTarget(entryIndex: 0, paragraphIndex: 2),
          ),
          NovelReaderTocItem(
            title: '$volumeTitle：第二章',
            target: NovelReaderTarget(entryIndex: 0, paragraphIndex: 10),
          ),
        ],
      );
      await pumpProfilePage(
        tester,
        epubIndex: hasIndex ? index : null,
        epubGroups: {
          if (grouped)
            bookId: EpubBookGroup(
              key: 'series',
              title: '示例作品',
              books: [
                EpubBook(id: bookId, title: volumeTitle),
                EpubBook(id: 'epub-${'2' * 64}', title: '示例作品 3'),
              ],
            ),
        },
      );
      await NovelReadingStore().saveProgress(
        NovelReadingProgress(
          pathWord: bookId,
          name: volumeTitle,
          cover: '',
          volumeId: EpubLibrary.volumeId,
          volumeName: volumeTitle,
          chapterName: volumeTitle,
          paragraphIndex: 12,
          progress: 0.42,
          updatedAt: DateTime.now(),
        ),
      );
      await tester.pumpAndSettle();

      final tile = find.widgetWithText(ListTile, '继续阅读轻小说');
      expect(tester.widget<ListTile>(tile).subtitle, isA<Row>());
      final labels = find.descendant(of: tile, matching: find.byType(Text));
      final book = grouped ? '示例作品' : volumeTitle;
      expect(tester.widgetList<Text>(labels).map((text) => text.data), [
        '继续阅读轻小说',
        location.isEmpty ? book : '$book · $location',
        '42%',
      ]);
    });
  }
}

/// 只替换目的页，保留「我的」入口的命名路由、参数和返回流程。
Widget _routedProfile(WidgetTester tester) {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const ProfilePage()),
      for (final (name, path) in [
        (AppRoutes.accountCenter, '/accounts'),
        (AppRoutes.noticeCenter, '/notices'),
        (AppRoutes.reader, '/reader/:pathWord/:chapterUuid'),
        (AppRoutes.novelReader, '/novel-reader/:pathWord/:volumeId'),
      ])
        GoRoute(
          name: name,
          path: path,
          builder: (_, _) => const Scaffold(body: BackButton()),
        ),
    ],
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    router.dispose();
  });
  return Router.withConfig(config: router);
}

Future<GoRouterState> _openAndReturn(WidgetTester tester, Finder entry) async {
  await tester.ensureVisible(entry);
  await tester.pumpAndSettle();
  await tester.tap(entry);
  await tester.pumpAndSettle();
  final back = find.byType(BackButton);
  final state = GoRouterState.of(tester.element(back));
  await tester.tap(back);
  await tester.pumpAndSettle();
  expect(find.byType(ProfilePage), findsOneWidget);
  return state;
}

/// 360 逻辑宽：单列布局，且副标题宽度不足以放下长名称，能压出省略号。
void _useNarrowScreen(WidgetTester tester) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(360 * 3, 800 * 3);
  addTearDown(tester.view.reset);
}

/// 名称被省略号截断、进度保持完整的两条断言。
void _expectNameTruncatedButProgressIntact(
  WidgetTester tester, {
  required Finder tile,
  required Finder progress,
  required String namePrefix,
}) {
  final name = find.descendant(
    of: tile,
    matching: find.textContaining(namePrefix),
  );
  expect(name, findsOneWidget);
  expect(
    tester.renderObject<RenderParagraph>(name).size.width,
    lessThan(_intrinsicTextWidth(tester, name)),
    reason: '名称应被压缩，好给进度让位',
  );
  expect(
    tester.renderObject<RenderParagraph>(progress).size.width,
    moreOrLessEquals(_intrinsicTextWidth(tester, progress), epsilon: 0.5),
    reason: '进度不能被省略号截掉',
  );
}

/// 单行文本的固有宽度：与实际渲染宽度相等即说明没有被截断。
double _intrinsicTextWidth(WidgetTester tester, Finder finder) {
  final paragraph = tester.renderObject<RenderParagraph>(finder);
  return (TextPainter(
    text: paragraph.text,
    textDirection: TextDirection.ltr,
    textScaler: paragraph.textScaler,
    maxLines: 1,
  )..layout()).size.width;
}
