import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/widgets/app_expansion_arrow.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('折叠箭头跟随分组初始状态和后续切换，减少动画时立即旋转', (tester) async {
    await tester.pumpWidget(
      wrapWithApp(
        const ExpansionTile(
          initiallyExpanded: true,
          title: Text('分组'),
          trailing: AppExpansionArrow(),
          children: [Text('内容')],
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
      ),
    );
    AnimatedRotation arrow() => tester.widget<AnimatedRotation>(
      find.ancestor(
        of: find.byIcon(AppGlyph.expand),
        matching: find.byType(AnimatedRotation),
      ),
    );
    expect(arrow().turns, 0.5);
    expect(arrow().duration, Duration.zero);
    await tester.tap(find.text('分组'));
    await tester.pumpAndSettle();
    expect(arrow().turns, 0);
    expect(find.text('内容'), findsNothing);
  });
}
