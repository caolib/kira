import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/copy_account_store.dart';
import 'package:kira/models/user_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(teardownSecureCredentialStoreForTest);

  test('each successful init notifies the facade exactly once', () async {
    final user = UserManager();
    await user.init();

    var notifications = 0;
    void onChanged() => notifications++;
    user.addListener(onChanged);
    addTearDown(() => user.removeListener(onChanged));

    await user.init();
    expect(notifications, 1);

    await user.init();
    expect(notifications, 2);
  });

  test('ordinary setter and direct COPY listeners still notify once', () async {
    final user = UserManager();
    await user.init();

    var facadeNotifications = 0;
    void onFacadeChanged() => facadeNotifications++;
    user.addListener(onFacadeChanged);
    addTearDown(() => user.removeListener(onFacadeChanged));

    await user.setBookshelfManualRefresh(true);
    expect(facadeNotifications, 1);

    var copyNotifications = 0;
    void onCopyChanged() => copyNotifications++;
    user.copyAccount.addListener(onCopyChanged);
    addTearDown(() => user.copyAccount.removeListener(onCopyChanged));

    await user.copyAccount.saveSession(
      const CopyAccountSession(token: '12345', userId: 'copy-id'),
    );
    expect(copyNotifications, 1);
    expect(facadeNotifications, 2);
  });
}
