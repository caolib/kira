import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/manga/manga_api.dart';
import 'package:kira/api/user/user_api.dart';
import 'package:kira/l10n/app_localizations.dart';
import 'package:kira/models/comic_comment.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/chapter_comments_sheet.dart'
    show CommentFontScaler, CommentSettingsPanel;
import 'package:kira/pages/comic_comments_sheet.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/app_sheet.dart';
import 'package:kira/widgets/comment_skeleton.dart';
import 'package:kira/widgets/ink_focus_lines.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

ComicComment _comment(
  int id, {
  String content = '第一条评论',
  String? userId,
  String? userName,
  int replyCount = 0,
  int? parentId,
  String? parentUserId,
  String? parentUserName,
  String createAt = '2026-05-03 12:00:00',
}) => ComicComment(
  id: id,
  createAt: createAt,
  userId: userId ?? 'reader-$id',
  userName: userName ?? '读者$id',
  userAvatar: '',
  comment: content,
  replyCount: replyCount,
  parentId: parentId,
  parentUserId: parentUserId,
  parentUserName: parentUserName,
);

typedef _CommentPage = ({List<ComicComment> list, int total});

class _ComicCommentsApi extends Fake implements MangaApi {
  List<ComicComment> comments = [_comment(1)];
  int? total;
  final replies = <int, List<ComicComment>>{};
  final getRequests = <({String replyId, int offset})>[];
  final posts = <({String content, int? replyId})>[];
  Completer<_CommentPage>? pendingReplies;

  @override
  Future<_CommentPage> getComicComments(
    String comicId, {
    String replyId = '',
    int limit = 10,
    int offset = 0,
  }) async {
    getRequests.add((replyId: replyId, offset: offset));
    if (replyId.isNotEmpty) {
      if (pendingReplies != null) return pendingReplies!.future;
      final items = replies[int.parse(replyId)] ?? [];
      return (list: items, total: items.length);
    }
    return (
      list: comments.skip(offset).take(limit).toList(),
      total: total ?? comments.length,
    );
  }

  @override
  Future<void> postComicComment(
    String comicId,
    String content, {
    int? replyId,
  }) async {
    posts.add((content: content, replyId: replyId));
    if (replyId == null) return;
    var rootId = replyId;
    for (final entry in replies.entries) {
      if (entry.value.any((reply) => reply.id == replyId)) {
        rootId = entry.key;
        break;
      }
    }
    replies
        .putIfAbsent(rootId, () => [])
        .add(
          _comment(
            100 + posts.length,
            content: content,
            userName: '当前用户',
            parentId: replyId,
          ),
        );
  }
}

class _UserApi extends Fake implements UserApi {
  @override
  void clearAuthState() {}
}

class _Client extends Fake implements ApiClient {
  _Client(this.manga);

  @override
  final MangaApi manga;

  @override
  final UserApi user = _UserApi();
}

void main() {
  late ApiClient originalApi;
  late _ComicCommentsApi api;

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    await UserManager().init();
    originalApi = ApiClient();
    api = _ComicCommentsApi();
    ApiClient.setTestInstance(_Client(api));
  });

  tearDown(() {
    ApiClient.setTestInstance(originalApi);
    teardownSecureCredentialStoreForTest();
  });

  Finder buttonFor(IconData icon) => find.ancestor(
    of: find.byIcon(icon),
    matching: find.byWidgetPredicate((widget) => widget is FilledButton),
  );

  Finder card(int id) => find.byKey(ValueKey('comic-comment-$id'));
  Finder member(int id) => find.byKey(ValueKey('comic-merged-member-$id'));

  Future<void> login() => UserManager().saveLogin(
    token: '10019',
    userId: 'widget-test-user',
    username: 'widget-test-user',
    nickname: '当前用户',
    avatar: '',
    loginSource: 'hotmanga',
  );

  Future<void> pumpSheet(
    WidgetTester tester, {
    double textScale = 1,
    Size size = const Size(400, 800),
    ThemeData? theme,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      wrapWithApp(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: TextScaler.linear(textScale),
            ),
            child: const ComicCommentsSheet(
              comicId: 'comic-test',
              comicName: '测试漫画',
            ),
          ),
        ),
        theme: theme,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> submitReply(WidgetTester tester, String content) async {
    await tester.enterText(find.byType(TextField), content);
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '回复'));
    await tester.pump();
  }

  for (final ink in [false, true]) {
    testWidgets('${ink ? '漫绘' : '默认'}作品评论的面板和合并成员裁剪跟随主题', (tester) async {
      api.comments = [_comment(1), _comment(2)];
      final base = ThemeData.dark();
      final theme = ink ? InkTheme.apply(base) : base;
      await pumpSheet(tester, theme: theme);
      final panel = tester
          .element(find.byType(AppSheetHeader))
          .findAncestorWidgetOfExactType<DecoratedBox>()!;
      final frame = panel.decoration as BoxDecoration;
      final cs = theme.colorScheme;
      expect(
        frame.borderRadius,
        ink ? BorderRadius.zero : AppSheet.borderRadius,
      );
      expect(frame.color, ink ? cs.surface : AppSheet.backgroundColor(cs));

      await tester.tap(card(1));
      await tester.pumpAndSettle();
      final tile = member(1);
      final surface = tester
          .element(tile)
          .findAncestorWidgetOfExactType<Material>()!;
      final radius = ink ? BorderRadius.zero : BorderRadius.circular(10);
      expect(surface.borderRadius, radius);
      expect(tester.widget<InkWell>(tile).borderRadius, radius);
    });
  }

  for (final count in [9, 10]) {
    testWidgets('漫绘漫画 $count 人合并评论：仅热评出现集中线，仍可查看成员', (tester) async {
      api.comments = List.generate(count, (i) => _comment(i + 1));
      await pumpSheet(
        tester,
        theme: InkTheme.apply(ThemeData.light()),
        textScale: 2,
        size: const Size(375, 800),
      );
      final focus = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is InkFocusLines,
      );
      expect(focus, count == 10 ? findsOneWidget : findsNothing);
      await tester.tap(card(1));
      await tester.pumpAndSettle();
      expect(member(1), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('有回复的同文主评论独立显示，同用户同文去重不吞掉回复', (tester) async {
    api.comments = [
      _comment(1, content: '相同评论', userId: 'same-user'),
      _comment(2, content: '相同评论'),
      _comment(3, content: '相同评论', userId: 'same-user', replyCount: 1),
    ];
    api.replies[3] = [_comment(31, content: '已有回复', parentId: 3)];
    await pumpSheet(tester);

    expect(card(1), findsOneWidget);
    expect(card(3), findsOneWidget);
    expect(find.text('相同评论'), findsNWidgets(2));
    expect(find.text('展开 1 条回复'), findsOneWidget);
    await tester.tap(find.text('展开 1 条回复'));
    await tester.pumpAndSettle();
    expect(find.text('已有回复'), findsOneWidget);
    expect(api.getRequests.last.replyId, '3');
    expect(tester.takeException(), isNull);
  });

  testWidgets('漫画合并成员时间范围沿用主题字重，倒序展示不改变原评论顺序', (tester) async {
    api.comments = [
      _comment(1, createAt: '2001-01-01 00:00:00'),
      _comment(2, createAt: '时间缺失'),
      _comment(3, createAt: '2099-01-01 00:00:00'),
    ];
    await pumpSheet(
      tester,
      size: const Size(600, 800),
      theme: ThemeData(
        textTheme: const TextTheme(
          labelSmall: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
    final l10n = AppLocalizations.of(tester.element(card(1)))!;
    await tester.tap(card(1));
    await tester.pumpAndSettle();
    final range = find.text('时间缺失 ~ ${l10n.relativeTimeJustNow}');
    expect(tester.widget<Text>(range).style?.fontWeight, FontWeight.w700);
    double left(int id) => tester.getRect(member(id)).left;
    expect(left(3), lessThan(left(1)));
    expect(left(1), lessThan(left(2)));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(card(1), findsOneWidget);
    expect(member(3), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(api.posts, isEmpty);
  });

  testWidgets('合并成员点按关闭列表并回复原评论，成功后立即独立且展开回复', (tester) async {
    await login();
    api.comments = [
      _comment(1, content: '相同评论', userName: '读者甲'),
      _comment(2, content: '相同评论', userName: '读者乙'),
      _comment(3, content: '相同评论', userName: '读者丙'),
    ];
    await pumpSheet(tester);
    expect(find.text('相同评论'), findsOneWidget);
    await tester.tap(card(1));
    await tester.pumpAndSettle();
    expect(find.byType(AppSheet), findsOneWidget);
    for (final id in [1, 2, 3]) {
      final ink = tester.widget<InkWell>(member(id));
      expect(ink.onTap, isNotNull);
      expect(ink.onLongPress, isNotNull);
      expect(tester.getSize(member(id)).height, greaterThanOrEqualTo(48));
    }
    await tester.tap(member(2));
    await tester.pumpAndSettle();
    expect(member(2), findsNothing);
    expect(find.byType(AppSheet), findsNothing);
    expect(find.text('回复 读者乙'), findsOneWidget);
    final preview = tester.widget<Text>(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('相同评论'),
      ),
    );
    expect(preview.maxLines, 3);
    expect(preview.overflow, TextOverflow.ellipsis);
    expect(
      tester.widget<TextField>(find.byType(TextField)).decoration?.hintText,
      '回复 读者乙…',
    );

    final pending = Completer<_CommentPage>();
    api.pendingReplies = pending;
    await submitReply(tester, '选中成员的回复');
    await tester.pump(const Duration(milliseconds: 400));
    expect(api.posts.single, (content: '选中成员的回复', replyId: 2));
    expect(card(2), findsOneWidget);
    expect(card(1), findsOneWidget);
    expect(find.text('相同评论'), findsNWidgets(2));
    expect(find.text('收起回复'), findsOneWidget);
    expect(api.getRequests.last.replyId, '2');
    pending.complete((list: api.replies[2]!, total: 1));
    api.pendingReplies = null;
    await tester.pumpAndSettle();
    expect(find.text('选中成员的回复'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(AppSheet), findsNothing);

    await tester.tap(find.text('收起回复'));
    await tester.pumpAndSettle();
    expect(find.text('展开 1 条回复'), findsOneWidget);
    await tester.tap(find.text('展开 1 条回复'));
    await tester.pumpAndSettle();
    expect(find.text('选中成员的回复'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('成员长按保留复制、+1和屏蔽，且不会打开回复框', (tester) async {
    api.comments = [
      _comment(1, content: '相同评论', userName: '读者甲'),
      _comment(2, content: '相同评论', userName: '读者乙'),
    ];
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pumpSheet(tester);
    await tester.tap(card(1));
    await tester.pumpAndSettle();
    await tester.longPress(member(2));
    await tester.pumpAndSettle();
    expect(find.text('复制'), findsOneWidget);
    expect(find.text('+1'), findsOneWidget);
    expect(find.text('屏蔽用户'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(api.posts, isEmpty);
    await tester.tap(find.text('复制'));
    await tester.pumpAndSettle();
    expect(copied, '相同评论');
    expect(member(2), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('作品屏蔽同时过滤主评论和已展开回复，勾选免提醒后再次屏蔽不弹窗', (tester) async {
    api.comments = [
      _comment(1, replyCount: 2),
      _comment(2, content: '待屏蔽评论', userName: ' 乙 '),
    ];
    api.replies[1] = [
      _comment(11, content: '乙的回复', userId: 'reader-2', parentId: 1),
      _comment(12, content: '其他回复', parentId: 1),
    ];
    await pumpSheet(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ComicCommentsSheet)),
    )!;
    await tester.tap(find.text('展开 2 条回复'));
    await tester.pumpAndSettle();
    expect(find.text('乙的回复'), findsOneWidget);

    Future<void> block(Finder target) async {
      await tester.longPress(target);
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.chapterCommentsBlockUser));
      await tester.pumpAndSettle();
    }

    await block(card(2));
    expect(find.text(l10n.comicCommentBlockNamedConfirm('乙')), findsOneWidget);
    await tester.tap(find.text(l10n.chapterCommentsNoRemindAgain));
    await tester.pump();
    await tester.tap(find.text(l10n.chapterCommentsBlock));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('comment_block_no_remind'), isTrue);
    expect(prefs.getStringList('comment_blocked_users'), ['reader-2|乙']);
    expect(card(2), findsNothing);
    expect(find.text('乙的回复'), findsNothing);
    expect(find.text('其他回复'), findsOneWidget);

    await block(find.text('其他回复'));
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('其他回复'), findsNothing);
    expect(card(1), findsOneWidget);
    expect(UserManager().commentBlockedUsers, ['reader-2|乙', 'reader-12|读者12']);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets('漫画设置沿用紧凑字号基准，显示项逐次通知，关面板才过滤主评论与回复', (tester) async {
    api.comments = [_comment(1, replyCount: 1), _comment(2, content: '隐藏主评论')];
    api.replies[1] = [_comment(11, content: '隐藏回复')];
    final theme = ThemeData.light();
    await pumpSheet(
      tester,
      theme: theme.copyWith(
        textTheme: theme.textTheme.copyWith(
          bodyMedium: const TextStyle(fontSize: 20),
          bodyLarge: const TextStyle(fontSize: 24),
        ),
      ),
    );
    await tester.tap(find.text('展开 1 条回复'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('评论设置'));
    await tester.pumpAndSettle();
    final sheet = tester.widget<AppSheet>(find.byType(AppSheet));
    expect(sheet.avoidKeyboard, isTrue);
    expect(sheet.child, isA<ExcludeSemantics>());
    final panel = tester.widget<CommentSettingsPanel>(
      find.byType(CommentSettingsPanel),
    );
    expect(panel.isChapterComments, isFalse);
    expect(panel.showFilteringSettings, isTrue);
    expect(find.byType(SegmentedButton<bool>), findsNothing);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 20);

    final user = UserManager();
    var notifications = 0;
    void onChanged() => notifications++;
    user.addListener(onChanged);
    addTearDown(() => user.removeListener(onChanged));
    panel.onShowAvatarChanged(false);
    panel.onShowUserNameChanged(false);
    panel.onShowCommentTimeChanged(false);
    tester.widget<Slider>(find.byType(Slider)).onChanged!(25);
    await tester.pumpAndSettle();
    expect(notifications, 4);
    expect(user.commentShowAvatar, isFalse);
    expect(user.commentShowUserName, isFalse);
    expect(user.commentShowTime, isFalse);
    expect(
      tester.widget<CommentFontScaler>(find.byType(CommentFontScaler)).scale,
      1.25,
    );

    await user.setCommentBlockwords(['隐藏']);
    await tester.pumpAndSettle();
    expect(find.text('隐藏主评论'), findsOneWidget);
    expect(find.text('隐藏回复'), findsOneWidget);
    Navigator.of(tester.element(find.byType(CommentSettingsPanel))).pop();
    await tester.pumpAndSettle();
    expect(find.text('隐藏主评论'), findsNothing);
    expect(find.text('隐藏回复'), findsNothing);
    expect(find.text('暂无可显示的回复'), findsOneWidget);
    expect(api.getRequests, [
      (replyId: '', offset: 0),
      (replyId: '1', offset: 0),
    ]);
  });

  testWidgets('漫画回复加载失败显示原原因，追加失败保留内容并按原偏移重试', (tester) async {
    api.comments = [_comment(1, replyCount: 4)];
    await pumpSheet(tester);
    final first = api.pendingReplies = Completer<_CommentPage>();
    await tester.tap(find.text('展开 4 条回复'));
    await tester.pump();
    expect(find.byType(CommentReplySkeleton), findsNWidgets(3));
    first.completeError(StateError('首次失败'));
    await tester.pumpAndSettle();
    expect(find.text('回复加载失败：Bad state: 首次失败'), findsOneWidget);
    api.pendingReplies = null;
    api.replies[1] = [_comment(11, content: '首条回复')];
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    final more = api.pendingReplies = Completer<_CommentPage>();
    await tester.tap(find.text('加载更多回复 (1/4)'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    more.completeError(StateError('追加失败'));
    await tester.pumpAndSettle();
    expect(find.text('首条回复'), findsOneWidget);
    api.pendingReplies = null;
    api.replies[1] = [_comment(12, content: '第二条回复')];
    await tester.tap(find.text('重试加载更多回复'));
    await tester.pumpAndSettle();
    expect(find.text('第二条回复'), findsOneWidget);
    expect(find.text('加载更多回复 (2/4)'), findsOneWidget);
    expect(api.getRequests.skip(1).map((r) => r.offset), [0, 0, 1, 1]);
  });

  testWidgets('漫画回复按 ID 优先、名字回退隐藏楼主目标，分隔线与回复同缩进，长文点击仅展开', (tester) async {
    await login();
    await UserManager().setCommentShowAvatar(false);
    const longText = '第一行\n第二行\n第三行\n第四行';
    api.comments = [_comment(1, userName: '楼主', replyCount: 3)];
    api.replies[1] = [
      _comment(
        11,
        content: '同 ID',
        parentUserId: ' reader-1 ',
        parentUserName: '旧名',
      ),
      _comment(12, content: '无 ID', parentUserName: ' 楼主 '),
      _comment(
        13,
        content: longText,
        parentUserId: 'other',
        parentUserName: ' 楼主 ',
      ),
    ];
    await pumpSheet(tester);
    await tester.tap(find.text('展开 3 条回复'));
    await tester.pumpAndSettle();
    expect(find.byIcon(AppGlyph.arrowRightAltRounded), findsOneWidget);
    expect(find.text('旧名'), findsNothing);
    expect(find.text('楼主'), findsNWidgets(2));
    final divider = find.descendant(
      of: card(1),
      matching: find.byType(Divider),
    );
    final left = tester.getTopLeft(find.text('第一条评论')).dx;
    expect(tester.getTopLeft(find.text('同 ID')).dx, left + 12);
    expect(tester.getTopLeft(divider.first).dx, left + 12);
    expect(tester.widget<Text>(find.text(longText)).maxLines, 3);
    await tester.tap(find.text('展开全文'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text(longText)).maxLines, isNull);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('楼中楼发送目标是回复ID，但计数与重新加载属于根评论', (tester) async {
    await login();
    api.comments = [_comment(1, content: '根评论', userName: '楼主', replyCount: 1)];
    api.replies[1] = [
      _comment(11, content: '已有回复', userName: '层主', parentId: 1),
    ];
    await pumpSheet(tester);
    await tester.tap(find.text('展开 1 条回复'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('已有回复'));
    await tester.pumpAndSettle();
    expect(find.text('回复 层主'), findsOneWidget);
    await submitReply(tester, '楼中楼的新回复');
    await tester.pumpAndSettle();
    expect(api.posts.single.replyId, 11);
    expect(
      api.getRequests.where((request) => request.replyId == '11'),
      isEmpty,
    );
    expect(api.getRequests.last.replyId, '1');
    expect(find.text('楼中楼的新回复'), findsOneWidget);
    await tester.tap(find.text('收起回复'));
    await tester.pumpAndSettle();
    expect(find.text('展开 2 条回复'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('漫画游客回复和 +1 都先提示登录，登录后 +1 才校验长度', (tester) async {
    api.comments = [_comment(1, content: '太短')];
    await pumpSheet(tester);
    final l10n = AppLocalizations.of(tester.element(card(1)))!;
    Future<void> expectError(String message) async {
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(api.posts, isEmpty);
      expect(api.getRequests, hasLength(1));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }

    await tester.tap(card(1));
    await expectError(l10n.chapterCommentsLoginRequiredToPost);
    for (final loggedIn in [false, true]) {
      if (loggedIn) await login();
      await tester.longPress(card(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+1'));
      await expectError(
        loggedIn
            ? l10n.chapterCommentsPlusOneLengthInvalid
            : l10n.chapterCommentsLoginRequiredToPost,
      );
    }
  });

  testWidgets('主评论刷新返回旧计数时，已知回复不重新并入同文评论', (tester) async {
    await login();
    api.comments = [
      _comment(1, content: '相同评论'),
      _comment(2, content: '相同评论'),
      _comment(3, content: '相同评论'),
    ];
    await pumpSheet(tester);
    await tester.tap(card(1));
    await tester.pumpAndSettle();
    await tester.tap(member(2));
    await tester.pumpAndSettle();
    await submitReply(tester, '已知存在的回复');
    await tester.pumpAndSettle();
    expect(card(2), findsOneWidget);

    api.comments = [...api.comments, _comment(4, content: '分页新评论')];
    api.total = 4;
    await tester.longPress(card(1));
    await tester.pumpAndSettle();
    expect(find.text('屏蔽用户'), findsNothing);
    await tester.tap(find.text('+1'));
    await tester.pumpAndSettle();
    expect(api.posts.last.replyId, isNull);
    expect(api.getRequests.last.replyId, '');
    expect(card(2), findsOneWidget);
    expect(find.text('已知存在的回复'), findsOneWidget);
    expect(find.text('分页新评论'), findsOneWidget);
    expect(find.text('相同评论'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('回复后主列表和回复列表都短暂返回旧计数，仍保留独立线程', (tester) async {
    await login();
    api.comments = [
      _comment(1, content: '相同评论'),
      _comment(2, content: '相同评论'),
      _comment(3, content: '相同评论'),
    ];
    await pumpSheet(tester);
    await tester.tap(card(1));
    await tester.pumpAndSettle();
    await tester.tap(member(2));
    await tester.pumpAndSettle();
    await submitReply(tester, '已确认提交的新回复');
    await tester.pumpAndSettle();
    api.replies[2] = [];
    await tester.tap(find.text('收起回复'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('展开 1 条回复'));
    await tester.pumpAndSettle();
    await tester.longPress(card(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+1'));
    await tester.pumpAndSettle();
    expect(card(2), findsOneWidget);
    expect(find.text('相同评论'), findsNWidgets(2));
    expect(find.text('收起回复'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄屏大字体的长名称成员卡片保留触区且不溢出', (tester) async {
    api.comments = [
      _comment(1, content: '相同评论', userName: '很长很长很长很长很长的成员名称'),
      _comment(2, content: '相同评论', userName: '另一位读者'),
    ];
    await pumpSheet(tester, textScale: 2, size: const Size(320, 800));
    await tester.tap(card(1));
    await tester.pumpAndSettle();
    expect(tester.getSize(member(1)).height, greaterThanOrEqualTo(48));
    expect(
      tester.getSize(member(1)).width,
      lessThanOrEqualTo((320 - 32) * 0.8),
    );
    expect(tester.takeException(), isNull);
  });

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('漫绘 $brightness 作品评论的回顶和关闭按钮具备操作提示且保留点击区域', (tester) async {
      final theme = InkTheme.apply(ThemeData(brightness: brightness));
      await tester.pumpWidget(
        wrapWithApp(
          const ComicCommentsSheet(comicId: 'comic-test', comicName: '测试漫画'),
          theme: theme,
        ),
      );
      await tester.pumpAndSettle();

      for (final (icon, hint) in [
        (AppGlyph.ascending, '回到顶部'),
        (AppGlyph.expand, '关闭'),
      ]) {
        final button = buttonFor(icon);
        expect(
          find.ancestor(of: button, matching: find.byTooltip(hint)),
          findsOneWidget,
        );
        expect(tester.getSize(button), const Size.square(52));
        expect(button.hitTestable(), findsOneWidget);
      }
    });

    testWidgets('作品评论在 $brightness 下评论用主色、辅助按钮用次色并保留布局', (tester) async {
      await tester.pumpWidget(
        wrapWithApp(
          Theme(
            data: ThemeData(brightness: brightness),
            child: const ComicCommentsSheet(
              comicId: 'comic-test',
              comicName: '测试漫画',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final post = buttonFor(AppGlyph.commentOutlined);
      final top = buttonFor(AppGlyph.ascending);
      final close = buttonFor(AppGlyph.expand);
      final cs = Theme.of(tester.element(post)).colorScheme;
      final postStyle = tester.widget<FilledButton>(post).style!;
      expect(postStyle.backgroundColor!.resolve({}), cs.primary);
      expect(postStyle.foregroundColor!.resolve({}), cs.onPrimary);
      for (final button in [top, close]) {
        final style = tester.widget<FilledButton>(button).style!;
        expect(style.backgroundColor!.resolve({}), cs.secondaryContainer);
        expect(style.foregroundColor!.resolve({}), cs.onSecondaryContainer);
        expect(style.elevation!.resolve({}), 6);
        expect(tester.getSize(button), const Size.square(52));
      }
      expect(postStyle.elevation!.resolve({}), 6);
      expect(tester.getSize(post).height, 52);
      final postRect = tester.getRect(post);
      final topRect = tester.getRect(top);
      final closeRect = tester.getRect(close);
      expect(postRect.right + 8, closeTo(topRect.left, 0.01));
      expect(topRect.left, closeTo(closeRect.left, 0.01));
      expect(topRect.bottom + 8, closeTo(closeRect.top, 0.01));
      expect(postRect.bottom, closeTo(closeRect.bottom, 0.01));

      final nameRect = tester.getRect(find.text('测试漫画'));
      final countRect = tester.getRect(
        find.byKey(const ValueKey('comic-comments-count')),
      );
      expect(countRect.left, greaterThan(nameRect.right));
      expect(countRect.center.dy, closeTo(nameRect.center.dy, 1));
      final rowRect = tester.getRect(
        find.byKey(const ValueKey('comic-comments-subtitle')),
      );
      expect(countRect.right, closeTo(rowRect.right, 0.01));

      final materials = find.descendant(
        of: find.byType(ComicCommentsSheet),
        matching: find.byType(Material),
      );
      expect(find.ancestor(of: post, matching: materials), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
