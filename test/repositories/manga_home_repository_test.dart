import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/manga/manga_api.dart';
import 'package:kira/models/api_ordering.dart';
import 'package:kira/models/comic.dart' hide Theme;
import 'package:kira/repositories/manga_home_repository.dart';
import 'package:kira/utils/app_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../test_helpers.dart';

class _FakeMangaApi extends Fake implements MangaApi {
  CopyMangaHome home = const CopyMangaHome();
  Object? error;
  int calls = 0;
  int? rankingLimit;
  String? rankingOrdering;
  final hotHome = MangaHome(
    recommendations: [Comic(name: '推荐作品', pathWord: 'recommend', cover: '')],
  );
  final ranking = [
    for (var i = 0; i < 21; i++)
      Comic(name: '排行作品$i', pathWord: 'ranking-$i', cover: ''),
  ];

  @override
  Future<MangaHome> getMangaHome() async => hotHome;

  @override
  Future<({List<Comic> list, int total})> getComicList({
    String ordering = ApiOrdering.popular,
    int limit = 21,
    int offset = 0,
    String? theme,
    String? author,
  }) async {
    rankingLimit = limit;
    rankingOrdering = ordering;
    return (list: ranking.take(limit).toList(), total: ranking.length);
  }

  @override
  Future<CopyMangaHome> getCopyMangaHome() async {
    calls++;
    if (error != null) throw error!;
    return home;
  }
}

class _FakeApiClient extends Fake implements ApiClient {
  _FakeApiClient(this.manga);

  @override
  final MangaApi manga;
}

class _FailingCachePreferences extends InMemorySharedPreferencesStore {
  _FailingCachePreferences(this.error) : super.empty();

  final Object error;
  bool failWrite = true;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (failWrite && key == 'flutter.cache_manga_home_v2') throw error;
    return super.setValue(valueType, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ApiClient originalApi;
  late _FakeMangaApi manga;
  late MangaHomeRepository repository;

  setUp(() {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    originalApi = ApiClient();
    manga = _FakeMangaApi();
    ApiClient.setTestInstance(_FakeApiClient(manga));
    repository = MangaHomeRepository();
  });

  tearDown(() {
    ApiClient.setTestInstance(originalApi);
    teardownSecureCredentialStoreForTest();
  });

  test('HOT 首页请求完整排行并跨仓库重建保留新缓存', () async {
    final data = await repository.loadA();

    expect(manga.rankingLimit, 21);
    expect(manga.rankingOrdering, ApiOrdering.datetimeUpdated);
    expect(data.ranking, hasLength(21));
    expect(data.home.recommendations, hasLength(1));
    final rebuilt = MangaHomeRepository();
    final cached = await rebuilt.loadAFromCache();
    expect(cached!.ranking, hasLength(21));
    expect(cached.ranking.last.pathWord, 'ranking-20');
    expect(cached.home.recommendations.single.pathWord, 'recommend');
  });

  test('HOT 新缓存不沿用仅含六条排行的旧缓存，不影响 COPY 缓存', () async {
    await AppStorage.cache.put(
      'manga_home_v1',
      MangaHomeData(
        home: manga.hotHome,
        ranking: manga.ranking.take(6).toList(),
      ).toJson(),
      ttl: const Duration(hours: 1),
    );
    manga.home = CopyMangaHome(
      recComics: [Comic(name: '拷贝作品', pathWord: 'copy', cover: '')],
    );
    await repository.loadB();

    final rebuilt = MangaHomeRepository();
    expect(rebuilt.cacheKeyA, 'manga_home_v2');
    expect(await rebuilt.loadAFromCache(), isNull);
    expect(
      (await rebuilt.loadBFromCache())!.home.recComics.single.pathWord,
      'copy',
    );
    await rebuilt.loadA();
    expect(
      (await MangaHomeRepository().loadAFromCache())!.ranking,
      hasLength(21),
    );
  });

  test('HOT 扩展缓存写入失败保留原始错误，重载后可重试', () async {
    final originalBackend = SharedPreferencesStorePlatform.instance;
    addTearDown(() {
      SharedPreferences.setMockInitialValues({});
      SharedPreferencesStorePlatform.instance = originalBackend;
    });
    final error = StateError('缓存写入失败');
    final backend = _FailingCachePreferences(error);
    SharedPreferencesStorePlatform.instance = backend;

    await expectLater(repository.loadA(), throwsA(same(error)));
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(await MangaHomeRepository().loadAFromCache(), isNull);

    backend.failWrite = false;
    await repository.loadA();
    await prefs.reload();
    expect(
      (await MangaHomeRepository().loadAFromCache())!.ranking,
      hasLength(21),
    );
  });

  test('空响应抛出异常，不写入首页缓存', () async {
    await expectLater(
      repository.loadB(),
      throwsA(isA<EmptyCopyMangaHomeException>()),
    );
    expect(await AppStorage.cache.get(repository.cacheKeyB), isNull);
    expect(manga.calls, 1);
  });

  test('空响应保留正常缓存，重建仓库和重试后仍可读取', () async {
    manga.home = CopyMangaHome(
      recComics: [Comic(name: '旧作品', pathWord: 'old', cover: '')],
    );
    await repository.loadB();
    final cached = await AppStorage.cache.get(repository.cacheKeyB);
    manga.home = const CopyMangaHome();

    await expectLater(
      repository.loadB(),
      throwsA(isA<EmptyCopyMangaHomeException>()),
    );
    expect(await AppStorage.cache.get(repository.cacheKeyB), cached);
    final rebuilt = MangaHomeRepository();
    expect((await rebuilt.loadBFromCache())!.home.recComics.single.name, '旧作品');

    manga.home = CopyMangaHome(
      recComics: [Comic(name: '新作品', pathWord: 'new', cover: '')],
    );
    await rebuilt.loadB();
    expect((await rebuilt.loadBFromCache())!.home.recComics.single.name, '新作品');
    expect(manga.calls, 3);
  });

  test('忽略旧版保存的全空首页缓存', () async {
    await AppStorage.cache.put(
      repository.cacheKeyB,
      const CopyMangaHomeData(home: CopyMangaHome()).toJson(),
      ttl: const Duration(hours: 1),
    );

    expect(await repository.loadBFromCache(), isNull);
  });

  test('保留原始请求异常与正常缓存', () async {
    manga.home = CopyMangaHome(
      recComics: [Comic(name: '缓存作品', pathWord: 'cached', cover: '')],
    );
    await repository.loadB();
    final error = StateError('服务器暂时不可用');
    manga.error = error;

    await expectLater(repository.loadB(), throwsA(same(error)));
    expect(
      (await repository.loadBFromCache())!.home.recComics.single.name,
      '缓存作品',
    );
  });
}
