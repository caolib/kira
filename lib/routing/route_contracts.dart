import '../models/comic.dart' hide Theme;
import '../models/novel.dart';

/// Named route constants for type-safe navigation.
final class AppRoutes {
  AppRoutes._();

  // Shell tabs
  static const home = 'home';
  static const search = 'search';
  static const bookshelf = 'bookshelf';
  static const profile = 'profile';

  // Top-level pages
  static const comicDetail = 'comic_detail';
  static const reader = 'reader';
  static const novelHome = 'novel_home';
  static const novelDetail = 'novel_detail';
  static const novelFilter = 'novel_filter';
  static const novelReader = 'novel_reader';
  static const epubLibrary = 'epub_library';
  static const epubSeries = 'epub_series';
  static const novelBookshelf = 'novel_bookshelf';
  static const novelHistory = 'novel_history';
  static const recommend = 'recommend';
  static const ranking = 'ranking';
  static const copyMangaList = 'copy_manga_list';
  static const copyTopics = 'copy_topics';
  static const copyTopicDetail = 'copy_topic_detail';
  static const localComics = 'local_comics';
  static const localComicDetail = 'local_comic_detail';
  static const localNovels = 'local_novels';
  static const localNovelDetail = 'local_novel_detail';
  static const login = 'login';
  static const register = 'register';
  static const webviewLogin = 'webview_login';
  static const accountCenter = 'account_center';
  static const general = 'general';
  static const settingsSearch = 'settings_search';
  static const backup = 'backup';
  static const appearance = 'appearance';
  static const network = 'network';
  static const aiConfig = 'ai_config';
  static const downloadCenter = 'download_center';
  static const browseHistory = 'browse_history';
  static const bookmarks = 'bookmarks';
  static const noticeCenter = 'notice_center';
  static const about = 'about';
  static const disclaimer = 'disclaimer';
  static const appLog = 'app_log';
  static const license = 'license';
  static const packageLicense = 'package_license';
  static const fontLicense = 'font_license';
  static const cacheManagement = 'cache_management';
  static const stats = 'stats';
}

/// Extra data for `ComicDetailPage` route.
class ComicDetailExtra {
  final Comic? initialComic;
  final String? heroTagBase;
  final String? lastBrowseId;
  final String? lastBrowseName;

  const ComicDetailExtra({
    this.initialComic,
    this.heroTagBase,
    this.lastBrowseId,
    this.lastBrowseName,
  });
}

/// Extra data for `ReaderPage` route.
class ReaderExtra {
  final String? comicName;
  final String? group;
  final String chapterName;
  final int? chapterListPage;
  final int initialPage;

  /// 阅读器栈底没有本漫画目录页（章节列表）时为 true，「我的」继续阅读、
  /// 书签等直入入口使用。pop 落回的是来源列表页而非目录，
  /// 阅读器统一出口 `_exitToCatalog` 据此改为原地替换成漫画详情页。
  final bool noCatalogBelow;

  const ReaderExtra({
    this.comicName,
    this.group,
    required this.chapterName,
    this.chapterListPage,
    this.initialPage = 1,
    this.noCatalogBelow = false,
  });
}

/// Extra data for `NovelDetailPage` route.
class NovelDetailExtra {
  final NovelBook? initialBook;
  final String? heroTagBase;

  const NovelDetailExtra({this.initialBook, this.heroTagBase});
}

/// 卷内章节没有远端 UUID，使用目录原始索引定位。
class NovelReaderExtra {
  final String name;
  final String cover;
  final List<String> tags;
  final int entryIndex;
  final int initialParagraphIndex;
  final double initialParagraphAlignment;
  final bool resume;

  /// 本地入口先初始化下载目录，不限制后续卷的在线加载。
  final bool preferDownloads;

  /// 从书签进入：目标段落短暂高亮，提示书签指向的具体位置。
  final bool highlightParagraph;

  /// 栈底没有小说详情页（书架/历史/书签/继续阅读等直达入口）时置 true，
  /// 阅读页「总目录」退出会原地替换成详情页。
  final bool noDetailBelow;

  const NovelReaderExtra({
    this.name = '',
    this.cover = '',
    this.tags = const [],
    this.entryIndex = 0,
    this.initialParagraphIndex = 0,
    this.initialParagraphAlignment = 0,
    this.resume = false,
    this.preferDownloads = false,
    this.highlightParagraph = false,
    this.noDetailBelow = false,
  });
}

/// Extra data for `RankingPage` route.
class RankingExtra {
  final String? authorPathWord;
  final String? authorName;
  final String? themePathWord;
  final String? themeName;

  const RankingExtra({
    this.authorPathWord,
    this.authorName,
    this.themePathWord,
    this.themeName,
  });
}
