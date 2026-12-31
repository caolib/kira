import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/bookshelf_filter_button.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);
  for (final enabled in [false, true]) {
    testWidgets('墨线 $enabled 筛选菜单形状与勾选后保持打开', (tester) async {
      final theme = enabled
          ? InkTheme.apply(ThemeData.light())
          : ThemeData.light();
      bool? unread;
      await tester.pumpWidget(
        wrapWithApp(
          Center(
            child: BookshelfFilterButton(
              showUpdateOnly: true,
              showUnread: false,
              onUnreadChanged: (value) => unread = value,
              onUpdateOnlyChanged: (_) {},
              onOpenRefreshSettings: () {},
            ),
          ),
          theme: theme,
        ),
      );
      final menu = tester.widget<MenuAnchor>(find.byType(MenuAnchor)).style!;
      expect(menu.elevation!.resolve({}), enabled ? 0 : 3);
      final shape = menu.shape!.resolve({})! as RoundedRectangleBorder;
      expect(shape.borderRadius == BorderRadius.zero, enabled);
      expect(menu.side?.resolve({})?.width, enabled ? 2 : null);
      await tester.tap(find.byType(ActionChip));
      await tester.pumpAndSettle();
      expect(find.byIcon(AppGlyph.filter), findsOneWidget);
      expect(find.byIcon(AppGlyph.checked), findsOneWidget);
      await tester.tap(find.byIcon(AppGlyph.unchecked));
      await tester.pumpAndSettle();
      expect(unread, isTrue);
      expect(find.byType(MenuItemButton), findsNWidgets(3));
    });
  }
}
