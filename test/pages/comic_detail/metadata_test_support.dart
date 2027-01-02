import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kira/models/comic.dart' as model;
import 'package:kira/routing/app_router.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/widgets/comic_info_chips.dart';

model.Comic taggedComic(String pathWord, {required Object region}) =>
    model.Comic(
      name: '测试漫画',
      pathWord: pathWord,
      cover: '',
      popular: 8765,
      datetimeUpdated: '2024-02-14',
      authors: [
        model.Author(name: ' ', pathWord: 'hidden'),
        model.Author(name: ' 画手 ', pathWord: ' artist '),
        model.Author(name: '无路径作者', pathWord: '  '),
      ],
      status: const {'display': '连载中'},
      region: {'display': region},
      themes: [
        model.Theme(name: ' ', pathWord: ' fantasy '),
        model.Theme(name: '无路径主题', pathWord: ''),
      ],
    );

GoRoute get rankingTestRoute => GoRoute(
  path: '/ranking',
  name: AppRoutes.ranking,
  builder: (_, _) => const Scaffold(body: Text('作品列表')),
);

Future<void> checkComicTags(WidgetTester tester, GoRouter router) async {
  final heat = find.byIcon(AppGlyph.heat);
  final updated = find.byIcon(AppGlyph.updated);
  expect(tester.getCenter(heat).dy, tester.getCenter(updated).dy);
  expect(
    tester.getTopRight(find.text('8765')).dx,
    lessThan(tester.getTopLeft(updated).dx),
  );
  expect(find.byType(AuthorChip), findsNWidgets(2));
  expect(find.byType(ThemeChip), findsNWidgets(2));
  expect(
    tester.widgetList<InfoChip>(find.byType(InfoChip)).map((w) => w.label),
    ['连载中', '123'],
  );
  for (final (tag, expected) in [
    (find.text(' 画手 '), ('artist', '画手', null, null)),
    (find.byType(ThemeChip).first, (null, null, 'fantasy', 'fantasy')),
  ]) {
    await tester.tap(tag);
    await tester.pumpAndSettle();
    final state = GoRouterState.of(tester.element(find.text('作品列表')));
    final extra = state.extra as RankingExtra;
    expect((
      extra.authorPathWord,
      extra.authorName,
      extra.themePathWord,
      extra.themeName,
    ), expected);
    router.pop();
    await tester.pumpAndSettle();
  }
  for (final kind in ['作者', '主题']) {
    await tester.tap(find.text('无路径$kind'));
    await tester.pumpAndSettle();
    final message = find.text('当前$kind暂时无法查看作品');
    expect(message, findsOneWidget);
    expect(find.byIcon(AppGlyph.errorOutline), findsOneWidget);
    expect(find.text('作品列表'), findsNothing);
    await tester.tap(message);
    await tester.pumpAndSettle();
  }
}
