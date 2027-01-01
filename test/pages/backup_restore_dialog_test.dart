import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_category.dart';
import 'package:kira/backup/backup_document.dart';
import 'package:kira/pages/backup/backup_restore_dialog.dart';
import 'package:kira/theme/ink_theme.dart';

import '../backup/backup_test_support.dart';
import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('漫绘恢复提示用琥珀色，未选择分类时确认不再显示朱红', (tester) async {
    final theme = InkTheme.apply(ThemeData.light());
    final ink = theme.extension<InkTheme>()!;
    final document = BackupDocument(
      categories: {BackupCategory.settings},
      preferences: const {},
      skippedCount: 2,
    );
    await tester.pumpWidget(
      wrapWithApp(BackupRestoreDialog(document: document), theme: theme),
    );
    for (final message in ['将覆盖所选内容', '已跳过 2 项']) {
      expect(
        tester.widget<Text>(find.textContaining(message)).style?.color,
        ink.warning,
      );
    }
    final restore = find.widgetWithText(FilledButton, '恢复');
    expect(
      tester.widget<FilledButton>(restore).style?.backgroundColor?.resolve({}),
      ink.danger,
    );
    await tester.tap(find.text('全选'));
    await tester.pumpAndSettle();
    final disabled = tester.widget<FilledButton>(restore);
    expect(disabled.onPressed, isNull);
    expect(
      disabled.style?.backgroundColor?.resolve({WidgetState.disabled}),
      isNull,
    );
  });

  testWidgets('every category stored in the file starts selected', (
    tester,
  ) async {
    final document = backupDocument({
      'banner_visible': true,
      'theme_color': '紫色',
      'user_token': 'token',
      'reading_history_a': '{"chapterUuid":"a"}',
    });
    Set<BackupCategory>? restored;
    await tester.pumpWidget(
      wrapWithApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              restored = await showDialog<Set<BackupCategory>>(
                context: context,
                builder: (_) => BackupRestoreDialog(document: document),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final rows = tester
        .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
        .toList();
    // The「全选」row sits above one row per stored category.
    expect(rows.length, document.categories.length + 1);
    expect(rows.every((row) => row.value == true), isTrue);
    expect(find.text('全选'), findsOneWidget);
    // Counts and sizes are measured for every row, not just the selection.
    expect(
      find.textContaining(' 项 · '),
      findsNWidgets(document.categories.length),
    );

    //「全选」clears every row at once, which leaves nothing to restore.
    await tester.tap(find.text('全选'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
          .every((row) => row.value == false),
      isTrue,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.text('全选'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('恢复'));
    await tester.pumpAndSettle();
    expect(restored, document.categories);
  });
}
