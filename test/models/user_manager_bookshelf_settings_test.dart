import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/user_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final user = UserManager();

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    await user.init(persistMigrations: false);
  });

  tearDown(teardownSecureCredentialStoreForTest);

  test('默认值', () {
    expect(user.bookshelfManualRefresh, isFalse);
    expect(user.bookshelfRefreshPages, 1);
    expect(user.bookshelfCacheTtlMinutes, 30);
    expect(user.bookshelfCacheTtl, const Duration(minutes: 30));
  });

  test('写入后持久化、夹紧非法值并可从偏好恢复', () async {
    await user.setBookshelfManualRefresh(true);
    await user.setBookshelfRefreshPages(9);
    await user.setBookshelfCacheTtlMinutes(5);
    expect(user.bookshelfManualRefresh, isTrue);
    expect(user.bookshelfRefreshPages, 3);
    expect(user.bookshelfCacheTtlMinutes, 15);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('bookshelf_manual_refresh'), isTrue);
    expect(prefs.getInt('bookshelf_refresh_pages'), 3);
    expect(prefs.getInt('bookshelf_cache_ttl_minutes'), 15);

    await user.init(persistMigrations: false);
    expect(user.bookshelfManualRefresh, isTrue);
    expect(user.bookshelfRefreshPages, 3);
    expect(user.bookshelfCacheTtlMinutes, 15);
  });

  test('越界脏数据在加载时规范化且不改写原值', () async {
    SharedPreferences.setMockInitialValues({
      'bookshelf_refresh_pages': 0,
      'bookshelf_cache_ttl_minutes': 5,
    });
    await user.init(persistMigrations: false);
    expect(user.bookshelfRefreshPages, 1);
    expect(user.bookshelfCacheTtlMinutes, 15);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('bookshelf_refresh_pages'), 0);
    expect(prefs.getInt('bookshelf_cache_ttl_minutes'), 5);
  });

  test('相同值不重复通知', () async {
    var notifications = 0;
    void listener() => notifications++;
    user.addListener(listener);
    addTearDown(() => user.removeListener(listener));
    await user.setBookshelfManualRefresh(false);
    await user.setBookshelfRefreshPages(1);
    await user.setBookshelfCacheTtlMinutes(30);
    expect(notifications, 0);
    await user.setBookshelfRefreshPages(2);
    expect(notifications, 1);
  });
}
