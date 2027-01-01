import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/novel/novel_api.dart';
import 'package:kira/l10n/app_localizations.dart';
import 'package:kira/models/novel.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/novel_search_tab.dart';
import 'package:kira/providers/novel_providers.dart';
import 'package:kira/theme/app_spacing.dart';
import 'package:kira/widgets/back_to_top_button.dart';
import 'package:kira/widgets/branch_bottom_slack.dart';
import 'package:kira/widgets/nav_bar_inset.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';
import 'search_page_test_support.dart';

class _NovelApi extends Fake implements NovelApi {
  @override
  Future<List<NovelTag>> getThemes() async => const [];

  @override
  Future<NovelPage<NovelBook>> getBooks({
    String theme = '',
    String author = '',
    String ordering = '-popular',
    int limit = 18,
    int offset = 0,
  }) async => const NovelPage(list: [], total: 0, limit: 18, offset: 0);

  @override
  Future<NovelPage<NovelBook>> searchBooks({
    required String keyword,
    int limit = 18,
    int offset = 0,
  }) async => NovelPage(
    list: List.generate(
      18,
      (i) => NovelBook(pathWord: 'book-$i', name: '作品$i'),
    ),
    total: 18,
    limit: limit,
    offset: offset,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(installSearchImageCache);
  setUp(() async {
    SharedPreferences.setMockInitialValues({'app_logging_enabled': false});
    setupSecureCredentialStoreForTest();
    await UserManager().init();
  });
  tearDown(teardownSecureCredentialStoreForTest);

  for (final novel in [false, true]) {
    testWidgets('${novel ? '小说' : '漫画'}搜索栏固定，留白和回顶避开底栏，删光输入仍能清除结果', (
      tester,
    ) async {
      const inset = 64.0;
      final rig = SearchTestRig();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [novelApiProvider.overrideWithValue(_NovelApi())],
          child: wrapWithApp(
            NavBarInset(
              bottom: inset,
              child: novel ? const Scaffold(body: NovelSearchTab()) : rig.page,
            ),
            wrapInScaffold: false,
          ),
        ),
      );
      await pumpSearchFrames(tester);
      final bar = find.byType(SearchBar);
      final l10n = AppLocalizations.of(tester.element(bar))!;
      final clear = find.byTooltip(l10n.searchClearTooltip);
      expect(
        tester.widget<SearchBar>(bar).hintText,
        novel ? l10n.novelSearchHint : l10n.searchHint(l10n.comicLabel),
      );
      expect(clear, findsNothing);
      if (novel) {
        await tester.enterText(find.byType(TextField), '关键词');
        await tester.testTextInput.receiveAction(TextInputAction.done);
      } else {
        await tester.tap(find.text('测试热搜'));
        rig.manga.searches.single.succeed(List.generate(18, (i) => '作品$i'));
      }
      await pumpSearchFrames(tester);
      expect(
        tester.widget<SearchBar>(bar).controller!.text,
        novel ? '关键词' : '测试热搜',
      );
      final top = find.byType(BackToTopButton);
      final view = find.byType(CustomScrollView);
      final scroll = tester.widget<CustomScrollView>(view).controller!;
      final bounds = tester.getRect(bar);
      expect(top, findsNothing);
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pump();
      expect(tester.getRect(bar), bounds);
      expect(tester.getSize(find.byType(BranchBottomSlack)).height, inset + 72);
      expect(
        tester.getBottomRight(top),
        tester.getBottomRight(view) -
            const Offset(AppSpacing.lg, inset + AppSpacing.lg),
      );
      await tester.tap(top);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(scroll.offset, 0);
      expect(top, findsNothing);

      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      expect(find.text('作品0'), findsOneWidget);
      await tester.tap(clear);
      await pumpSearchFrames(tester);
      expect(find.text('作品0'), findsNothing);
      expect(clear, findsNothing);
      expect(tester.widget<SearchBar>(bar).focusNode!.hasFocus, isTrue);
    });
  }
}
