import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/widgets/shimmer_skeleton.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  // ── ShimmerBox ────────────────────────────────────────────────────────

  group('ShimmerBox', () {
    testWidgets('renders with specified width and height', (tester) async {
      await tester.pumpWidget(
        wrapWithApp(const ShimmerBox(width: 100, height: 20)),
      );

      // Verify the ShimmerBox renders and its Container has the right size
      final shimmerBox = tester.widget<ShimmerBox>(find.byType(ShimmerBox));
      expect(shimmerBox.width, 100);
      expect(shimmerBox.height, 20);
    });

    testWidgets('renders with default height when width is null', (
      tester,
    ) async {
      await tester.pumpWidget(wrapWithApp(const ShimmerBox()));

      expect(find.byType(ShimmerBox), findsOneWidget);
    });
  });

  // ── ShimmerShell ─────────────────────────────────────────────────────

  group('ShimmerShell', () {
    testWidgets('builds with a child without error', (tester) async {
      await tester.pumpWidget(
        wrapWithApp(const ShimmerShell(child: Text('Loading'))),
      );

      expect(find.text('Loading'), findsOneWidget);
      expect(find.byType(ShimmerShell), findsOneWidget);
    });
  });

  void expectFirstCover(WidgetTester tester, {required double metaWidth}) {
    final shell = find.byType(ShimmerShell).first;
    final cover = find.descendant(of: shell, matching: find.byType(Card));
    final lines = find.descendant(of: shell, matching: find.byType(ShimmerBox));
    final size = tester.getSize(shell);
    expect(tester.getSize(cover), Size(size.width, size.height - 32));
    expect(lines, findsNWidgets(2));
    final title = tester.getRect(lines.first);
    expect(title.size, Size(size.width, 12));
    expect(title.topLeft, tester.getBottomLeft(cover) + const Offset(0, 6));
    final meta = tester.getRect(lines.last);
    expect(meta.size, Size(metaWidth, 10));
    expect(meta.topLeft, title.bottomLeft + const Offset(0, 4));
  }

  // ── ComicCoverSkeletonGrid ────────────────────────────────────────────

  group('ComicCoverSkeletonGrid', () {
    testWidgets('renders specified count of items', (tester) async {
      await tester.pumpWidget(
        wrapWithApp(
          const CustomScrollView(slivers: [ComicCoverSkeletonGrid()]),
        ),
      );

      // Each skeleton item contains a Card widget
      expect(find.byType(Card), findsNWidgets(6));
    });

    testWidgets('renders with custom count', (tester) async {
      await tester.pumpWidget(
        wrapWithApp(
          const CustomScrollView(slivers: [ComicCoverSkeletonGrid(count: 3)]),
        ),
      );

      expect(find.byType(Card), findsNWidgets(3));
      expectFirstCover(tester, metaWidth: 60);
    });
  });

  // ── ComicRowSkeletonList ──────────────────────────────────────────────

  group('ComicRowSkeletonList', () {
    testWidgets('builds without error inside CustomScrollView', (tester) async {
      await tester.pumpWidget(
        wrapWithApp(const CustomScrollView(slivers: [ComicRowSkeletonList()])),
      );

      expect(find.byType(ComicRowSkeletonList), findsOneWidget);
    });

    testWidgets('renders specified count of skeleton cards', (tester) async {
      await tester.pumpWidget(
        wrapWithApp(
          const CustomScrollView(slivers: [ComicRowSkeletonList(count: 3)]),
        ),
      );

      // Each row item contains a Card
      expect(find.byType(Card), findsNWidgets(3));
      expectFirstCover(tester, metaWidth: 50);
    });
  });
}
