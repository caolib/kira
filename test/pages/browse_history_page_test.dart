import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/user/user_api.dart';
import 'package:kira/models/comic.dart' hide Theme;
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/browse_history_page.dart';
import 'package:kira/theme/app_radius.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/reading_history.dart';
import 'package:kira/widgets/comic_card_surface.dart';
import 'package:kira/widgets/load_more_footer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

typedef _Page = ({List<BrowseHistoryItem> list, int total});

_Page _page(List<String> names, int total) => (
  list: [
    for (final (index, name) in names.indexed)
      BrowseHistoryItem(
        id: index + 1,
        comic: Comic(name: name, pathWord: name, cover: ''),
      ),
  ],
  total: total,
);

class _HistoryApi extends Fake implements UserApi {
  final offsets = <int>[];
  late Future<_Page> Function(int offset) respond;

  @override
  Future<_Page> getBrowseHistory({int limit = 20, int offset = 0}) {
    offsets.add(offset);
    return respond(offset);
  }

  int clearCalls = 0;

  @override
  Future<void> clearBrowseHistory() async {
    clearCalls++;
  }

  @override
  void clearAuthState() {}
}

class _Client extends Fake implements ApiClient {
  _Client(this.user);

  @override
  final UserApi user;
}

Future<void> _login(String id) => UserManager().saveLogin(
  token: 'tok-$id',
  userId: id,
  username: id,
  nickname: id,
  avatar: '',
  loginSource: 'hotmanga',
  fillOnlyIfEmpty: false,
);

Future<void> _mount(WidgetTester tester, {ThemeData? theme}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: wrapWithApp(
        BrowseHistoryPage(loginPageBuilder: (_) => const SizedBox()),
        theme: theme,
        wrapInScaffold: false,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _refresh(WidgetTester tester) async {
  await tester.drag(find.byType(CustomScrollView), const Offset(0, 400));
  await tester.pumpAndSettle();
}

Future<void> _more(WidgetTester tester) async {
  await tester.tap(find.textContaining('加载更多（'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final original = ApiClient();
  late _HistoryApi api;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'nav_show_novel': false});
    setupSecureCredentialStoreForTest();
    api = _HistoryApi();
    ApiClient.setTestInstance(_Client(api));
    await UserManager().init();
    await _login('a');
  });
  tearDown(() {
    ApiClient.setTestInstance(original);
    teardownSecureCredentialStoreForTest();
  });

  for (final ink in [false, true]) {
    testWidgets('本地历史的左滑区域及封面与主题形状一致（漫绘：$ink）', (tester) async {
      SharedPreferences.setMockInitialValues({
        'nav_show_novel': false,
        'nav_browse_history_local': true,
      });
      await UserManager().theme.initFromPrefs(
        await SharedPreferences.getInstance(),
        persistMigrations: false,
      );
      await ReadingHistory.save(
        pathWord: 'sample',
        comicName: '样例',
        chapterUuid: '1',
        chapterName: '第一话',
      );
      await ReadingHistory.flush();
      await _mount(
        tester,
        theme: ink ? InkTheme.apply(ThemeData.light()) : ThemeData.light(),
      );
      final row = find.byKey(const ValueKey('comic_history_dismiss_sample'));
      final clip = find.ancestor(of: row, matching: find.byType(ClipRRect));
      expect(
        tester.widget<ClipRRect>(clip).borderRadius,
        ink ? BorderRadius.zero : AppRadius.lgR,
      );
      final cover = find.descendant(of: row, matching: find.byType(ClipRRect));
      if (ink) {
        expect(cover, findsNothing);
        expect(find.byType(ComicCardSurface), findsOneWidget);
      } else {
        expect(tester.widget<ClipRRect>(cover).borderRadius, AppRadius.mdR);
      }
    });
  }

  testWidgets('漫画历史下拉刷新失败保留首屏，加载更多从偏移 1 继续', (tester) async {
    api.respond = (offset) async {
      if (api.offsets.length == 2) throw StateError('刷新离线');
      return _page([offset == 0 ? '甲' : '乙'], 2);
    };
    await _mount(tester);
    await _refresh(tester);
    expect(find.textContaining('刷新离线'), findsOneWidget);
    expect(find.text('甲'), findsOneWidget);
    expect(find.text('共 2 条漫画浏览记录'), findsOneWidget);
    await _more(tester);
    expect(api.offsets, [0, 0, 1]);
    expect(find.text('甲'), findsOneWidget);
    expect(find.text('乙'), findsOneWidget);
    expect(find.byType(LoadMoreFooter), findsNothing);
  });

  testWidgets('漫画历史已有多页时刷新和分页失败均保留进度，重试刷新成功才替换', (tester) async {
    api.respond = (offset) async => switch (api.offsets.length) {
      3 => throw StateError('刷新离线'),
      4 => throw StateError('分页离线'),
      6 || 7 => _page(['新$offset'], 2),
      _ => _page(['旧$offset'], 4),
    };
    await _mount(tester);
    await _more(tester);
    await _refresh(tester);
    expect(find.text('旧0'), findsOneWidget);
    expect(find.text('旧1'), findsOneWidget);
    expect(find.textContaining('2/4'), findsOneWidget);
    await _more(tester);
    expect(find.textContaining('分页离线'), findsOneWidget);
    await _more(tester);
    expect(find.text('旧2'), findsOneWidget);
    expect(find.textContaining('分页离线'), findsNothing);

    await _refresh(tester);
    expect(find.textContaining('旧'), findsNothing);
    expect(find.text('新0'), findsOneWidget);
    expect(find.textContaining('1/2'), findsOneWidget);
    await _more(tester);
    expect(find.text('新1'), findsOneWidget);
    expect(api.offsets, [0, 1, 0, 2, 2, 0, 1]);
  });

  testWidgets('漫画历史页内和跨页按作品去重，全重复页也按原始条数前进', (tester) async {
    api.respond = (offset) async => switch (offset) {
      0 => _page(['甲', '甲'], 8),
      2 => _page(['甲', '乙'], 8),
      4 => _page(['乙'], 8),
      _ => _page(['丙'], 6),
    };
    await _mount(tester);
    expect(find.text('甲'), findsOneWidget);
    await _more(tester);
    await _more(tester);
    expect(find.text('甲'), findsOneWidget);
    expect(find.text('乙'), findsOneWidget);
    expect(find.textContaining('5/8'), findsOneWidget);
    await _more(tester);
    expect(api.offsets, [0, 2, 4, 5]);
    expect(find.text('丙'), findsOneWidget);
    expect(find.text('共 6 条漫画浏览记录'), findsOneWidget);
    expect(find.byType(LoadMoreFooter), findsNothing);
  });

  testWidgets('漫画历史遇到空分页停止请求，刷新失败不重新开放分页', (tester) async {
    api.respond = (offset) async {
      if (api.offsets.length == 3) throw StateError('刷新离线');
      return _page(offset == 0 ? ['甲'] : [], 10);
    };
    await _mount(tester);
    await _more(tester);
    expect(find.byType(LoadMoreFooter), findsNothing);
    await _refresh(tester);
    expect(find.text('甲'), findsOneWidget);
    expect(find.byType(LoadMoreFooter), findsNothing);
    expect(api.offsets, [0, 1, 0]);
  });

  testWidgets('漫画历史刷新成功后忽略迟到的旧分页', (tester) async {
    final pending = Completer<_Page>();
    api.respond = (offset) async {
      if (offset > 0) return pending.future;
      return _page([api.offsets.length == 1 ? '旧首屏' : '新首屏'], 2);
    };
    await _mount(tester);
    await tester.tap(find.textContaining('1/2'));
    await tester.pump();
    await tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    pending.complete(_page(['旧下一页'], 2));
    await tester.pumpAndSettle();
    expect(api.offsets, [0, 1, 0]);
    expect(find.text('新首屏'), findsOneWidget);
    expect(find.text('旧下一页'), findsNothing);
    expect(find.textContaining('1/2'), findsOneWidget);
  });

  testWidgets('漫画历史清空后迟到的分页不能恢复已清空的内容', (tester) async {
    final pending = Completer<_Page>();
    api.respond = (offset) async =>
        offset == 0 ? _page(['甲'], 2) : pending.future;
    await _mount(tester);
    await tester.tap(find.textContaining('1/2'));
    await tester.pump();
    await tester.tap(find.byTooltip('清空浏览记录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('清空'));
    await tester.pump();
    pending.complete(_page(['乙'], 2));
    await tester.pumpAndSettle();
    expect(api.offsets, [0, 1]);
    expect(api.clearCalls, 1);
    expect(find.text('还没有漫画浏览记录'), findsOneWidget);
    expect(find.text('乙'), findsNothing);
  });

  testWidgets('漫画历史清空确认期间切换账号，不发送跨账号清空请求', (tester) async {
    api.respond = (_) async =>
        _page([UserManager().token == 'tok-b' ? '乙' : '甲'], 1);
    await _mount(tester);
    await tester.tap(find.byTooltip('清空浏览记录'));
    await tester.pumpAndSettle();
    await _login('b');
    await tester.pumpAndSettle();
    await tester.tap(find.text('清空'));
    await tester.pumpAndSettle();
    expect(api.clearCalls, 0);
    expect(find.text('乙'), findsOneWidget);
  });

  testWidgets('漫画历史切换账号后首屏失败，不保留前一账号的列表或在途分页', (tester) async {
    final pending = Completer<_Page>();
    api.respond = (offset) async {
      if (offset > 0) return pending.future;
      if (UserManager().token == 'tok-b') throw StateError('新账号离线');
      return _page(['旧账号首屏'], 2);
    };
    await _mount(tester);
    await tester.tap(find.textContaining('1/2'));
    await tester.pump();
    await _login('b');
    expect(UserManager().token, 'tok-b');
    pending.complete(_page(['旧账号下一页'], 2));
    await tester.pumpAndSettle();
    expect(api.offsets, [0, 1, 0]);
    expect(find.textContaining('旧账号'), findsNothing);
    expect(find.textContaining('新账号离线'), findsOneWidget);
    expect(find.byType(LoadMoreFooter), findsNothing);
  });
}
