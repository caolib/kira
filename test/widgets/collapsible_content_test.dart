import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/widgets/collapsible_content.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets(
    'reduced motion stops an in-flight fold without remounting content',
    (tester) async {
      var expanded = false;
      var reduced = false;
      late StateSetter rebuild;
      final controller = TextEditingController(text: '保留内容');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        wrapWithApp(
          StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: reduced),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: CollapsibleContent(
                    expanded: expanded,
                    child: SizedBox(
                      height: 100,
                      child: TextField(controller: controller),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
      final fieldElement = tester.element(find.byType(TextField));
      expect(find.byType(TextField).hitTestable(), findsNothing);
      rebuild(() => expanded = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      final partial = tester.getSize(find.byType(CollapsibleContent)).height;
      expect(partial, greaterThan(0));
      expect(partial, lessThan(100));
      rebuild(() => reduced = true);
      await tester.pump();
      expect(tester.getSize(find.byType(CollapsibleContent)).height, 100);
      expect(tester.element(find.byType(TextField)), same(fieldElement));
      expect(controller.text, '保留内容');
      rebuild(() => expanded = false);
      await tester.pump();
      expect(tester.getSize(find.byType(CollapsibleContent)).height, 0);
      expect(find.byType(TextField).hitTestable(), findsNothing);
      expect(tester.element(find.byType(TextField)), same(fieldElement));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('sliver 收起移除占位、焦点和操作，重新展开保留内容状态', (tester) async {
    var expanded = true;
    late StateSetter rebuild;
    final controller = TextEditingController(text: '保留内容');
    final focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      wrapWithApp(
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return CustomScrollView(
              slivers: [
                CollapsibleContent.sliver(
                  expanded: expanded,
                  child: SliverToBoxAdapter(
                    child: SizedBox(
                      height: 100,
                      child: TextField(
                        controller: controller,
                        focusNode: focus,
                      ),
                    ),
                  ),
                ),
                const SliverToBoxAdapter(child: Text('下一分区')),
              ],
            );
          },
        ),
      ),
    );
    final field = find.byType(TextField, skipOffstage: false);
    final element = tester.element(field);
    final before = tester.getTopLeft(find.text('下一分区')).dy;
    focus.requestFocus();
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    rebuild(() => expanded = false);
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isFalse);
    expect(field.hitTestable(), findsNothing);
    expect(tester.getTopLeft(find.text('下一分区')).dy, before - 100);
    expect(tester.element(field), same(element));
    rebuild(() => expanded = true);
    await tester.pumpAndSettle();
    expect(field.hitTestable(), findsOneWidget);
    expect(tester.element(field), same(element));
    expect(controller.text, '保留内容');
    expect(tester.takeException(), isNull);
  });

  testWidgets('sliver 模式保持网格惰性构建，不为折叠测量全部卡片', (tester) async {
    var built = 0;
    await tester.pumpWidget(
      wrapWithApp(
        CustomScrollView(
          slivers: [
            CollapsibleContent.sliver(
              expanded: true,
              child: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisExtent: 180,
                ),
                itemCount: 1000,
                itemBuilder: (_, index) {
                  built++;
                  return Text('卡片 $index');
                },
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(built, greaterThan(0));
    expect(built, lessThan(50));
    expect(tester.takeException(), isNull);
  });
}
