import '../api/api_client.dart';
import '../models/cached_repository.dart';
import '../models/chapter.dart';
import '../models/comic.dart' hide Theme;
import '../utils/app_storage.dart';
import '../utils/json_helpers.dart';
import 'comic_chapter_pages.dart';

/// Wraps the comic detail data for cache storage.
class ComicDetailData {
  final Comic comic;
  final List<Chapter> chapters;
  final String selectedGroup;
  final int chapterPage;
  final int chapterTotal;
  final bool isCollected;
  // 详情和章节跨账号复用，只有收藏态需要校验主账号归属。
  final String? collectScope;

  const ComicDetailData({
    required this.comic,
    required this.chapters,
    required this.selectedGroup,
    required this.chapterPage,
    required this.chapterTotal,
    required this.isCollected,
    this.collectScope,
  });

  factory ComicDetailData.fromJson(Map<String, dynamic> json) =>
      ComicDetailData(
        comic: Comic.fromJson(jsonMap(json, 'comic') ?? {}),
        chapters: jsonList(
          json,
          'chapters',
        ).whereType<Map<String, dynamic>>().map(Chapter.fromJson).toList(),
        selectedGroup: jsonString(json, 'selectedGroup', fallback: 'default'),
        chapterPage: jsonInt(json, 'chapterPage'),
        chapterTotal: jsonInt(json, 'chapterTotal'),
        isCollected: jsonBool(json, 'isCollected'),
        collectScope: jsonString(json, 'collectScope').nullIfEmpty(),
      );

  Map<String, dynamic> toJson() => {'comic': comic.toJson(), ..._viewJson()};

  Map<String, dynamic> _viewJson() => {
    'chapters': chapters.map((c) => c.toJson()).toList(),
    'selectedGroup': selectedGroup,
    'chapterPage': chapterPage,
    'chapterTotal': chapterTotal,
    'isCollected': isCollected,
    'collectScope': collectScope,
  };
}

/// Cached repository for comic detail page.
///
/// Takes [pathWord] as a constructor parameter to build a per-comic cache key.
class ComicDetailRepository extends CachedRepository<ComicDetailData> {
  /// 只从详情接口成功返回时计时，翻页和收藏回写不续期。
  static const cacheTtl = Duration(hours: 6);

  ComicDetailRepository(this.pathWord)
    : super(
        cacheKey: 'comic_detail_$pathWord',
        ttl: cacheTtl,
        skipApiIfCacheFresh: true,
        deserialize: ComicDetailData.fromJson,
        serialize: (d) => d.toJson(),
      );

  final String pathWord;
  final _api = ApiClient();
  final _groups = <String, ComicChapterPages>{};

  ComicChapterPages chapters(String group) =>
      _groups.putIfAbsent(group, () => ComicChapterPages(pathWord, group));

  Future<void> saveView(ComicDetailData data) =>
      AppStorage.cache.updateFields(cacheKey, data._viewJson());

  @override
  Future<ComicDetailData> fetchFromApi() async {
    final comic = await _api.manga.getComicDetail(pathWord);
    final groups = comic.groups;
    if (groups != null) {
      for (final entry in groups.entries) {
        await chapters(entry.key).updateTotal(entry.value.count);
      }
    }
    return ComicDetailData(
      comic: comic,
      chapters: [],
      selectedGroup: 'default',
      chapterPage: 0,
      chapterTotal: 0,
      isCollected: false,
    );
  }
}
