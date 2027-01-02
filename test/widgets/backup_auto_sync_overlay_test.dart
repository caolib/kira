import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_auto_sync.dart';
import 'package:kira/main.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/providers/backup_providers.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/backup_auto_sync_overlay.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

class _AutoSync extends Fake
    with ChangeNotifier
    implements BackupAutoSyncService {
  @override
  bool syncing = false;

  void setSyncing(bool value) {
    syncing = value;
    notifyListeners();
  }
}

class _AppAutoSync extends _AutoSync {
  final _events = <void Function(BackupAutoSyncEvent)>[];

  @override
  Future<void> checkNow({bool force = false}) async {}

  @override
  void addEventListener(void Function(BackupAutoSyncEvent) listener) =>
      _events.add(listener);

  @override
  void removeEventListener(void Function(BackupAutoSyncEvent) listener) =>
      _events.remove(listener);

  void finish(BackupAutoSyncEvent event) {
    for (final listener in List.of(_events)) {
      listener(event);
    }
    setSyncing(false);
  }
}

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  for (final event in [
    BackupAutoSyncEvent(
      kind: BackupAutoSyncEventKind.restored,
      backupTime: DateTime(2027, 1, 2, 12),
    ),
    BackupAutoSyncEvent(
      kind: BackupAutoSyncEventKind.failed,
      error: StateError('test-sync-failed'),
    ),
  ]) {
    testWidgets('真实应用在 ${event.kind.name} 后关闭浮条并保留结果消息', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await UserManager().init();
      tester.binding.platformDispatcher.defaultRouteNameTestValue = '/general';
      addTearDown(
        tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
      );
      final service = _AppAutoSync();
      addTearDown(service.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [backupAutoSyncProvider.overrideWithValue(service)],
          child: const KiraApp(),
        ),
      );
      await tester.pumpAndSettle();
      final status = find.text('正在自动同步…');
      service.setSyncing(true);
      await tester.pump();
      expect(status, findsOneWidget);
      service.finish(event);
      await tester.pumpAndSettle();
      expect(status, findsNothing);
      final snack = find.byType(SnackBar);
      expect(snack, findsOneWidget);
      expect(
        find.descendant(
          of: snack,
          matching: find.textContaining(
            event.kind == BackupAutoSyncEventKind.restored ? '已自动同步' : '自动同步失败',
          ),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  for (final ink in [false, true]) {
    testWidgets('自动同步浮条常驻、允许点击下层页面、结束即消失（漫绘：$ink）', (tester) async {
      final service = _AutoSync();
      addTearDown(service.dispose);
      var taps = 0;
      await tester.pumpWidget(
        wrapWithApp(
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
            child: const SizedBox.expand(),
          ),
          theme: ink ? InkTheme.apply(ThemeData.dark()) : ThemeData.light(),
          builder: (_, child) =>
              BackupAutoSyncOverlay(service: service, child: child!),
        ),
      );
      final status = find.text('正在自动同步…');
      expect(status, findsNothing);
      service.setSyncing(true);
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));
      expect(status, findsOneWidget);
      await tester.tapAt(tester.getCenter(status));
      expect(taps, 1);
      service.setSyncing(false);
      await tester.pump();
      expect(status, findsNothing);
    });
  }
}
