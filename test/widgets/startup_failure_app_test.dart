import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/widgets/app_loading_indicator.dart';
import 'package:kira/widgets/startup_failure_app.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('shows the failure summary and a retry button', (tester) async {
    await tester.pumpWidget(
      StartupFailureApp(
        error: StateError('PlatformException(PlatformException, boom)'),
        onRetry: () async {},
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('启动失败'), findsOneWidget);
    expect(
      find.textContaining('PlatformException(PlatformException, boom)'),
      findsOneWidget,
    );
    expect(find.text('重试'), findsOneWidget);
  });

  testWidgets('retry runs the callback and keeps the page when it fails', (
    tester,
  ) async {
    final retry = Completer<void>();
    await tester.pumpWidget(
      wrapWithApp(
        StartupFailureApp(
          error: Exception('boom'),
          onRetry: () => retry.future,
        ),
        wrapInScaffold: false,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(find.byType(AppLoadingIndicator), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('重试'), findsNothing);

    retry.completeError(Exception('still failing'));
    await tester.pumpAndSettle();
    expect(find.text('重试'), findsOneWidget);
    expect(find.byType(AppLoadingIndicator), findsNothing);
  });

  testWidgets('summary is truncated to a single readable line', (tester) async {
    final longError = 'x' * 600;
    await tester.pumpWidget(
      StartupFailureApp(error: StateError(longError), onRetry: () async {}),
    );
    await tester.pumpAndSettle();

    final shown = tester
        .widgetList<SelectableText>(find.byType(SelectableText))
        .single
        .data!;
    expect(shown.length, lessThanOrEqualTo(301));
    expect(shown.endsWith('…'), isTrue);
  });
}
