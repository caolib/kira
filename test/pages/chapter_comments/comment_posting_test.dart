import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/manga/manga_api.dart';
import 'package:kira/models/chapter_comment.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/chapter_comments_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../test_helpers.dart';

class _PostingApi extends Fake implements MangaApi {
  final posts = <(String, String)>[];
  final refreshes = <(String, int)>[];
  Completer<void>? pending;

  @override
  Future<void> postChapterComment(String chapterId, String content) {
    posts.add((chapterId, content));
    return pending?.future ?? Future<void>.value();
  }

  @override
  Future<({List<ChapterComment> list, int total})> getChapterComments(
    String chapterId, {
    int limit = 30,
    int offset = 0,
  }) async {
    refreshes.add((chapterId, offset));
    return (list: <ChapterComment>[], total: 0);
  }
}

class _Client extends Fake implements ApiClient {
  _Client(this.manga);

  @override
  final MangaApi manga;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ApiClient originalApi;
  late _PostingApi api;

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    originalApi = ApiClient();
    await UserManager().init();
    await UserManager().saveLogin(
      token: '10017',
      userId: 'reader',
      username: 'reader',
      nickname: '读者',
      avatar: '',
      loginSource: 'hotmanga',
    );
    api = _PostingApi();
    ApiClient.setTestInstance(_Client(api));
  });

  tearDown(() {
    ApiClient.setTestInstance(originalApi);
    teardownSecureCredentialStoreForTest();
  });

  Future<void> pumpSheet(
    WidgetTester tester, {
    List<ChapterComment> comments = const [],
  }) async {
    await tester.pumpWidget(
      wrapWithApp(
        ChapterCommentsSheet(
          chapterUuid: 'chapter-1',
          chapterName: '第 1 话',
          initialComments: comments,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openDialog(WidgetTester tester) async {
    await pumpSheet(tester);
    await tester.tap(find.byKey(const ValueKey('chapter_comment_action')));
    await tester.pumpAndSettle();
  }

  final field = find.byType(TextField);
  final submit = find.descendant(
    of: find.byType(AlertDialog),
    matching: find.byType(FilledButton),
  );
  final cancel = find.widgetWithText(TextButton, '取消');

  testWidgets('章节 +1 按码位校验，两字不提交，三字去空白后发送并刷新首屏', (tester) async {
    await pumpSheet(
      tester,
      comments: [
        ChapterComment.fromJson({'id': 1, 'comment': '😀好'}),
        ChapterComment.fromJson({'id': 2, 'comment': '  😀好呀  '}),
      ],
    );
    Future<void> plusOne(String text) async {
      await tester.longPress(find.text(text));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+1'));
      await tester.pumpAndSettle();
    }

    await plusOne('😀好');
    expect(find.text('评论字数需在 3-200 之间，无法 +1'), findsOneWidget);
    expect(api.posts, isEmpty);
    expect(api.refreshes, isEmpty);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await plusOne('  😀好呀  ');
    expect(api.posts.single, ('chapter-1', '😀好呀'));
    expect(api.refreshes.single, ('chapter-1', 0));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets('章节发表按去空白后的码位数启用，限制输入长度，取消不提交', (tester) async {
    await openDialog(tester);
    expect(tester.widget<TextField>(field).decoration?.hintText, '吐槽一下');
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    for (final (text, valid) in [
      ('  😀好  ', false),
      ('  😀好呀  ', true),
      ('e\u0301' * 101, false), // 101 个字素簇，但有 202 个码位。
      ('好' * 201, true),
    ]) {
      await tester.enterText(field, text);
      await tester.pump();
      expect(tester.widget<FilledButton>(submit).onPressed != null, valid);
    }
    final controller = tester.widget<TextField>(field).controller!;
    expect(controller.text, '好' * 200);
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(() => controller.addListener(() {}), throwsFlutterError);
    expect(api.posts, isEmpty);
  });

  testWidgets('提交期间禁用表单，失败保留草稿和脱敏日志，编辑清错，成功后才刷新首屏', (tester) async {
    await openDialog(tester);
    final pending = api.pending = Completer<void>();
    await tester.enterText(field, '  我的草稿  ');
    await tester.pump();
    await tester.tap(submit);
    await tester.pump();
    expect(api.posts.single, ('chapter-1', '我的草稿'));
    expect(tester.widget<TextField>(field).enabled, isFalse);
    expect(tester.widget<TextButton>(cancel).onPressed, isNull);
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    pending.completeError(
      DioException(
        requestOptions: RequestOptions(
          path: 'https://example.invalid/roasts',
          method: 'POST',
          data: {'comment': '我的草稿'},
        ),
        error: '暂时无法发表',
      ),
    );
    await tester.pumpAndSettle();
    expect(api.refreshes, isEmpty);
    final input = tester.widget<TextField>(field);
    expect(input.enabled, isTrue);
    expect(input.controller!.text, '  我的草稿  ');
    expect(input.decoration?.errorText, '暂时无法发表');
    final log = tester.widget<SelectableText>(find.byType(SelectableText)).data;
    expect(log, contains('requestFields: comment'));
    expect(log, isNot(contains('我的草稿')));
    expect(find.text('复制日志'), findsOneWidget);

    api.pending = null;
    await tester.enterText(field, '修改后的评论');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).decoration?.errorText, isNull);
    expect(find.byType(SelectableText), findsNothing);
    await tester.tap(submit);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    expect(api.posts.last, ('chapter-1', '修改后的评论'));
    expect(api.refreshes.single, ('chapter-1', 0));
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });
}
