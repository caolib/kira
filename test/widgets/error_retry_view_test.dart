import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/widgets/error_retry_view.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  // ── ErrorRetryView ────────────────────────────────────────────────────

  group('ErrorRetryView', () {
    Widget buildSubject({
      VoidCallback? onRetry,
      String? message,
      String? retryLabel,
    }) {
      return wrapWithApp(
        ErrorRetryView(
          message: message ?? '加载失败',
          retryLabel: retryLabel ?? '重试',
          onRetry: onRetry ?? () {},
        ),
      );
    }

    testWidgets('renders icon, message, and retry button', (tester) async {
      await tester.pumpWidget(buildSubject());

      expect(find.byIcon(AppGlyph.cloudOff), findsOneWidget);
      expect(find.text('加载失败'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
    });

    testWidgets('tapping retry button calls callback', (tester) async {
      var pressed = false;
      await tester.pumpWidget(buildSubject(onRetry: () => pressed = true));

      await tester.tap(find.text('重试'));
      expect(pressed, true);
    });

    testWidgets('renders custom icon', (tester) async {
      await tester.pumpWidget(
        wrapWithApp(
          ErrorRetryView(icon: AppGlyph.errorOutline, onRetry: () {}),
        ),
      );

      expect(find.byIcon(AppGlyph.errorOutline), findsOneWidget);
      expect(find.byIcon(AppGlyph.cloudOff), findsNothing);
    });

    testWidgets('renders custom message', (tester) async {
      await tester.pumpWidget(buildSubject(message: '网络错误'));

      expect(find.text('网络错误'), findsOneWidget);
      expect(find.text('加载失败'), findsNothing);
    });

    testWidgets('renders custom retry label', (tester) async {
      await tester.pumpWidget(buildSubject(retryLabel: 'Retry'));

      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('重试'), findsNothing);
    });
  });

  // ── SliverErrorRetryView ─────────────────────────────────────────────

  group('SliverErrorRetryView', () {
    Widget buildSliverSubject({VoidCallback? onRetry}) {
      return wrapWithApp(
        CustomScrollView(
          slivers: [SliverErrorRetryView(onRetry: onRetry ?? () {})],
        ),
      );
    }

    testWidgets('renders inside CustomScrollView', (tester) async {
      await tester.pumpWidget(buildSliverSubject());

      expect(find.byIcon(AppGlyph.cloudOff), findsOneWidget);
      expect(find.text('加载失败'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
    });

    testWidgets('tapping retry button calls callback', (tester) async {
      var pressed = false;
      await tester.pumpWidget(
        buildSliverSubject(onRetry: () => pressed = true),
      );

      await tester.tap(find.text('重试'));
      expect(pressed, true);
    });
  });
}
