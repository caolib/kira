import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/settings_search_bar.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  for (final brightness in Brightness.values) {
    testWidgets('设置搜索入口在 $brightness 墨线下保留四角，切回默认恢复胶囊', (tester) async {
      final base = ThemeData(brightness: brightness);
      final entry = SettingsSearchEntryBar(onTap: () {});
      final bar = find.byType(SearchBar);
      final clip = find
          .ancestor(of: bar, matching: find.byType(Material))
          .first;

      await tester.pumpWidget(wrapWithApp(entry, theme: InkTheme.apply(base)));
      final rect = Offset.zero & tester.getSize(bar);
      final path = tester.widget<Material>(clip).shape!.getOuterPath(rect);
      for (final corner in [
        rect.topLeft,
        rect.topRight,
        rect.bottomLeft,
        rect.bottomRight,
      ]) {
        expect(path.contains(Offset.lerp(corner, rect.center, 0.01)!), isTrue);
      }

      await tester.pumpWidget(wrapWithApp(entry, theme: base));
      await tester.pumpAndSettle();
      expect(tester.widget<Material>(clip).shape, isA<StadiumBorder>());
    });
  }
}
