import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/manga/manga_api.dart';
import 'package:kira/backup/backup_category.dart';
import 'package:kira/models/chapter.dart';
import 'package:kira/repositories/comic_chapter_pages.dart';
import 'package:kira/utils/app_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../test_helpers.dart';

class _Manga extends Fake implements MangaApi {
  int count = 250;
  int? replaced;
  String title = '原名';
  final offsets = <int>[];

  @override
  Future<({List<Chapter> list, int total})> getChapterList(
    String pathWord, {
    String group = 'default',
    int limit = 100,
    int offset = 0,
  }) async {
    offsets.add(offset);
    return (
      list: [
        for (var i = offset; i < count && i < offset + limit; i++)
          Chapter(
            uuid: i == replaced ? 'new' : '$group-$i',
            index: i,
            name: '$title$i',
            next: i + 1 < count ? '$group-${i + 1}' : null,
          ),
      ],
      total: count,
    );
  }
}

class _Client extends Fake implements ApiClient {
  @override
  final _Manga manga = _Manga();
}

class _FailedWrite extends InMemorySharedPreferencesStore {
  _FailedWrite() : super.empty();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key.contains('cache_comic_chapters_')) throw StateError('写入失败');
    return super.setValue(valueType, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ApiClient original;
  late _Manga manga;
  ComicChapterPages open([String group = 'main']) =>
      ComicChapterPages('book', group);
  bool current() => true;

  setUp(() {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    original = ApiClient();
    final client = _Client();
    manga = client.manga;
    ApiClient.setTestInstance(client);
  });

  tearDown(() {
    ApiClient.setTestInstance(original);
    teardownSecureCredentialStoreForTest();
  });

  test('250 话的历史页跨实例复用，正常追加后旧页使用最新总数，末页只在本次停留复用', () async {
    final pages = open();
    for (final page in [0, 1, 2, 0, 2]) {
      await pages.load(page, isCurrent: current);
    }
    expect(manga.offsets, [0, 100, 200]);
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where(
      (k) => k.startsWith('cache_comic_chapters_'),
    );
    expect(keys, isNotEmpty);
    for (final key in keys) {
      expect(BackupSchema.categoryOf(key), isNull);
      expect(
        prefs.getString(key),
        isNot(contains(AppPersistentCache.expiresAtKey)),
      );
    }
    await prefs.reload();
    manga.count = 251;
    final reopened = open();
    expect(
      (await reopened.load(1, isCurrent: current))!.list.first.uuid,
      'main-100',
    );
    expect((await reopened.load(2, isCurrent: current))!.list, hasLength(51));
    expect((await reopened.load(0, isCurrent: current))!.total, 251);
    expect((await open().load(1, isCurrent: current))!.total, 251);
    expect(manga.offsets, [0, 100, 200, 200]);
  });

  for (final count in [250, 300]) {
    test('$count 话的旧末页不会直接转成历史页，301 话时补齐和更新跨页 next', () async {
      manga.count = count;
      final pages = open();
      final old = await pages.load(2, isCurrent: current);
      expect(old!.list.last.next, isNull);
      await open().load(2, isCurrent: current);
      manga.count = 301;
      await pages.updateTotal(301);
      final updated = await pages.load(2, isCurrent: current);
      expect(updated!.list, hasLength(100));
      expect(updated.list.last.next, 'main-300');
      await open().load(2, isCurrent: current);
      await open().load(3, isCurrent: current);
      expect(manga.offsets, [200, 200, 200, 300]);
    });
  }

  test('总数减少同时作废内存和持久页，不影响其他分组', () async {
    final pages = open();
    await pages.load(0, isCurrent: current);
    await pages.load(1, isCurrent: current);
    await open('main/extra').load(0, isCurrent: current);
    manga.count = 220;
    await pages.updateTotal(220);
    await pages.load(0, isCurrent: current);
    await open().load(1, isCurrent: current);
    await open('main/extra').load(0, isCurrent: current);
    expect(manga.offsets, [0, 100, 0, 0, 100]);
  });

  test('手动刷新只改名时保留其他页，末页 UUID 顺序变化时作废其他页', () async {
    final pages = open();
    await pages.load(0, isCurrent: current);
    await pages.load(1, isCurrent: current);
    await pages.load(2, isCurrent: current);
    manga.title = '新名';
    await pages.load(0, isCurrent: current, forceRefresh: true);
    final next = open();
    expect((await next.load(0, isCurrent: current))!.list.first.name, '新名0');
    expect((await next.load(1, isCurrent: current))!.list.first.name, '原名100');
    manga.replaced = 222;
    await next.load(2, isCurrent: current);
    await next.load(1, isCurrent: current);
    await open().load(0, isCurrent: current);
    expect(manga.offsets, [0, 100, 200, 0, 200, 100, 0]);
  });

  test('写入失败仍显示本次结果，重载偏好后从网络重取', () async {
    final backend = SharedPreferencesStorePlatform.instance;
    addTearDown(() {
      SharedPreferences.setMockInitialValues({});
      SharedPreferencesStorePlatform.instance = backend;
    });
    SharedPreferencesStorePlatform.instance = _FailedWrite();
    final result = await open().load(0, isCurrent: current);
    expect(result!.list, hasLength(100));
    await (await SharedPreferences.getInstance()).reload();
    await open().load(0, isCurrent: current);
    expect(manga.offsets, [0, 0]);
  });
}
