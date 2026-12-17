import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/widgets/setting_search_target.dart';

import '../test_helpers.dart';

Widget _settings({String? targetId}) => SettingSearchScope(
  targetId: targetId,
  child: SettingsListView(
    children: [
      for (var i = 0; i < 40; i++)
        SettingAnchor(
          id: 'setting-$i',
          child: SizedBox(height: 64, child: Text('Setting $i')),
        ),
    ],
  ),
);

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('ordinary visits retain lazy construction', (tester) async {
    await tester.pumpWidget(wrapWithApp(_settings()));
    expect(find.text('Setting 39'), findsNothing);
    expect(find.byType(ListView), findsOneWidget);
  });

  testWidgets('offscreen target is built, revealed and highlighted once', (
    tester,
  ) async {
    await tester.pumpWidget(wrapWithApp(_settings(targetId: 'setting-37')));
    await tester.pump();
    final target = find.byKey(const ValueKey('setting-highlight-setting-37'));
    expect(target, findsOneWidget);
    final rect = tester.getRect(target);
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(tester.view.physicalSize.height));
    await tester.pump(const Duration(seconds: 3));
    expect(target, findsNothing);
    await tester.pump();
    expect(target, findsNothing);
  });

  testWidgets(
    'reduced motion still reveals a target without a scrolling animation',
    (tester) async {
      await tester.pumpWidget(
        wrapWithApp(
          _settings(targetId: 'setting-39'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
        ),
      );
      await tester.pump();
      final target = find.byKey(const ValueKey('setting-highlight-setting-39'));
      expect(target, findsOneWidget);
      expect(
        tester.getRect(target).bottom,
        lessThanOrEqualTo(tester.view.physicalSize.height),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 4));
      expect(tester.takeException(), isNull);
    },
  );
}
