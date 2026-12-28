import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/manga/manga_api.dart';
import 'package:kira/models/api_ordering.dart';
import 'package:kira/models/comic.dart' hide Theme;
import 'package:kira/models/secure_credential_store.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/repositories/bookshelf_repository.dart';
import 'package:kira/utils/app_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

typedef _Page = ({List<BookshelfItem> list, int total});

ComicBookshelfData _data(String name) => ComicBookshelfData(
  items: [
    BookshelfItem(
      comic: Comic(name: name, pathWord: name, cover: ''),
      lastBrowseId: 'chapter-$name',
    ),
  ],
  total: 1,
  cacheTime: DateTime.now(),
);

class _Manga extends Fake implements MangaApi {
  final first = Completer<_Page>();
  int calls = 0;

  @override
  Future<_Page> getBookshelf({
    int limit = MangaApi.bookshelfPageSize,
    int offset = 0,
    String ordering = ApiOrdering.datetimeUpdated,
  }) async {
    if (++calls == 1) return first.future;
    return (list: _data('B').items, total: 1);
  }
}

class _CacheBackend extends InMemorySharedPreferencesStore {
  _CacheBackend() : super.empty();
  bool fail = false;

  @override
  Future<bool> setValue(String valueType, String key, Object value) {
    if (fail && key.contains('cache_bookshelf_comic_')) {
      throw StateError('cache write failed');
    }
    return super.setValue(valueType, key, value);
  }
}

Future<void> _login(String name, {String source = 'hotmanga', String? token}) =>
    UserManager().saveLogin(
      username: name,
      userId: 'id-$name',
      token: token ?? 'private-token-$name',
      loginSource: source,
      nickname: '相同昵称',
      avatar: '',
      fillOnlyIfEmpty: false,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Manga manga;
  late _CacheBackend backend;
  ComicBookshelfRepository repository() => ComicBookshelfRepository(api: manga);
  setUp(() async {
    final original = SharedPreferencesStorePlatform.instance;
    addTearDown(() {
      SharedPreferences.setMockInitialValues({});
      SharedPreferencesStorePlatform.instance = original;
      SecureCredentialStore.resetInstance();
    });
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesStorePlatform.instance = backend = _CacheBackend();
    SecureCredentialStore.resetInstance();
    manga = _Manga();
    await UserManager().init();
    await _login('A');
  });

  test('换号并重载持久化会话后不读前一账号的收藏和续读，原账号换令牌仍命中', () async {
    final repo = repository();
    await repo.saveToCache(_data('A'));
    await UserManager().logout();
    await _login('B');
    SecureCredentialStore.resetInstance();
    await UserManager().init();
    expect(UserManager().currentCredential?.username, 'B');
    expect(await repository().loadFromCache(), isNull);
    await repo.saveToCache(_data('B'));
    await _login('A', token: 'renewed-token');
    final cached = await repository().loadFromCache();
    expect(cached?.items.single.lastBrowseId, 'chapter-A');
    expect(manga.calls, 0);
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().where(
      (key) => key.startsWith('cache_'),
    )) {
      expect('$key ${prefs.get(key)}', isNot(contains('private-token')));
    }
  });

  test('忽略无归属旧缓存，按来源、排序分开，退出后不读写', () async {
    await AppStorage.cache.put('bookshelf_comic', _data('legacy').toJson());
    final repo = repository();
    expect(await repo.loadFromCache(), isNull);
    await repo.saveToCache(_data('hot'));
    repo.ordering = ApiOrdering.datetimeBrowse;
    expect(await repo.loadFromCache(), isNull);
    await repo.saveToCache(_data('browse'));
    repo.ordering = ApiOrdering.datetimeUpdated;
    expect((await repo.loadFromCache())?.items.single.comic.name, 'hot');
    await _login('A', source: 'copy');
    expect(await repo.loadFromCache(), isNull);
    await repo.saveToCache(_data('copy'));
    await UserManager().logout();
    expect(await repo.loadFromCache(), isNull);
    await repo.saveToCache(_data('guest'));
    await _login('A', source: 'copy');
    expect((await repo.loadFromCache())?.items.single.comic.name, 'copy');
  });

  test('写失败后重载仍是原账号旧缓存，其他账号不受影响', () async {
    final repo = repository();
    await repo.saveToCache(_data('A'));
    backend.fail = true;
    await expectLater(repo.saveToCache(_data('failed')), throwsStateError);
    await (await AppStorage.sharedPreferences()).reload();
    expect((await repository().loadFromCache())?.items.single.comic.name, 'A');
    backend.fail = false;
    await _login('B');
    expect(await repo.loadFromCache(), isNull);
    await repo.saveToCache(_data('B'));
    expect((await repository().loadFromCache())?.items.single.comic.name, 'B');
  });

  test('缓存内容中的账号、排序与分区不一致时拒绝读取', () async {
    final repo = repository();
    await repo.saveToCache(_data('A'));
    final original = await repo.loadFromCache();
    final key = repo.cacheKey!;
    for (final field in ['scope', 'ordering']) {
      await AppStorage.cache.put(key, {
        ...original!.toJson(),
        field: 'mismatch',
      });
      expect(await repo.loadFromCache(), isNull);
    }
    await _login('B');
    await repo.saveToCache(original!);
    expect(await repo.loadFromCache(), isNull);
  });

  test('同一身份合并刷新，切走又切回不能复活旧请求', () async {
    final repo = repository();
    final first = expectLater(repo.forceRefreshApi(), throwsStateError);
    final second = expectLater(repo.load(), throwsStateError);
    expect(manga.calls, 1);
    await _login('B');
    await _login('A');
    manga.first.complete((list: _data('late-A').items, total: 1));
    await Future.wait([first, second]);
    expect(await repo.loadFromCache(), isNull);
  });

  test('跨账号不合并进行中的刷新，迟到响应不能污染任一账号的缓存', () async {
    final repo = repository();
    final pending = repo.forceRefreshApi();
    expect(manga.calls, 1);
    await _login('B');
    final current = await repo.load().timeout(const Duration(seconds: 5));
    expect(current.items.single.comic.name, 'B');
    final retired = expectLater(pending, throwsStateError);
    manga.first.complete((list: _data('late-A').items, total: 1));
    await retired;
    expect((await repo.loadFromCache())?.items.single.comic.name, 'B');
    await _login('A');
    expect(await repo.loadFromCache(), isNull);
  });
}
