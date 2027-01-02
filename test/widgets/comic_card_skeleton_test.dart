import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/comic_card_skeleton.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  for (final ink in [false, true]) {
    testWidgets('${ink ? '墨线' : '默认'}漫画骨架随减动效停帧、恢复，布局不跳动', (tester) async {
      final reduced = ValueNotifier(true);
      addTearDown(reduced.dispose);
      await tester.pumpWidget(
        wrapWithApp(
          ValueListenableBuilder(
            valueListenable: reduced,
            builder: (context, value, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: value),
              child: child!,
            ),
            child: const SizedBox(
              width: 120,
              height: 200,
              child: ComicCardSkeleton(),
            ),
          ),
          theme: ink ? InkTheme.apply(ThemeData.dark()) : ThemeData.light(),
        ),
      );
      final card = find.byType(ComicCardSkeleton);
      final blocks = find.descendant(
        of: card,
        matching: find.byType(Container),
      );
      double opacity() => tester
          .widget<Opacity>(
            find.descendant(of: card, matching: find.byType(Opacity)),
          )
          .opacity;
      await tester.pumpAndSettle();
      final staticOpacity = opacity();
      expect(staticOpacity, greaterThan(0));
      expect(tester.getSize(blocks.first), const Size(120, 168));
      final cover = tester.widget<Container>(blocks.first).decoration;
      expect(
        cover,
        isA<BoxDecoration>().having(
          (d) => d.borderRadius,
          '封面圆角',
          ink ? BorderRadius.zero : BorderRadius.circular(12),
        ),
      );
      expect(tester.getSize(blocks.at(1)), const Size(120, 12));
      expect(tester.getSize(blocks.last), const Size(60, 10));
      expect(tester.binding.hasScheduledFrame, isFalse);

      reduced.value = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      expect(opacity(), lessThan(staticOpacity));
      expect(tester.binding.hasScheduledFrame, isTrue);
      expect(tester.getSize(blocks.first), const Size(120, 168));

      reduced.value = true;
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      expect(opacity(), staticOpacity);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  }
}
