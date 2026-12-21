import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/widgets/windows_update_prompt.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('About installs immediately without a second confirmation', (
    tester,
  ) async {
    const host = ValueKey('host');
    await tester.pumpWidget(wrapWithApp(const SizedBox(key: host)));
    final result = await confirmWindowsUpdate(
      tester.element(find.byKey(host)),
      isAboutCurrent: true,
    );
    expect(result, isTrue);
    expect(find.byType(AlertDialog), findsNothing);
  });
  for (final installNow in [false, true]) {
    testWidgets(
      'outside About asks and returns the chosen result ($installNow)',
      (tester) async {
        const host = ValueKey('host');
        await tester.pumpWidget(wrapWithApp(const SizedBox(key: host)));
        final result = confirmWindowsUpdate(
          tester.element(find.byKey(host)),
          isAboutCurrent: false,
        );
        await tester.pumpAndSettle();
        expect(find.text('更新已就绪'), findsOneWidget);
        await tester.tap(find.text(installNow ? '立即安装' : '稍后再说'));
        await tester.pumpAndSettle();
        expect(await result, installNow);
      },
    );
  }
  testWidgets('background About does not silently close the app', (
    tester,
  ) async {
    const host = ValueKey('host');
    await tester.pumpWidget(wrapWithApp(const SizedBox(key: host)));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    final result = confirmWindowsUpdate(
      tester.element(find.byKey(host)),
      isAboutCurrent: true,
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('稍后再说'));
    await tester.pumpAndSettle();
    expect(await result, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });
}
