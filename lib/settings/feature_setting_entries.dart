import '../api/ai_settings.dart';
import '../l10n/app_localizations.dart';
import '../models/reader_settings.dart';
import '../utils/app_platform.dart';
import 'setting_search_entry.dart';

/// Only stable setting metadata and deliberate management entrances are indexed.
List<SettingSearchEntry> featureSettingEntries() {
  SettingSearchEntry entry(
    String domain,
    String key,
    SettingSearchText title,
    SettingSearchText category, {
    SettingSearchText? description,
    List<String> aliases = const [],
    bool Function()? isSupported,
    SettingSearchPrerequisite? Function()? prerequisite,
  }) => SettingSearchEntry(
    id: '$domain.$key',
    route: switch (domain) {
      'account' => 'account_center',
      'ai' => 'ai_config',
      'cache' => 'cache_management',
      'about' => 'about',
      'download' => 'download_center',
      'stats' => 'stats',
      'notice' => 'notice_center',
      'log' => 'app_log',
      _ => throw ArgumentError.value(domain),
    },
    title: title,
    category: category,
    description: description,
    aliases: aliases,
    isSupported: isSupported,
    prerequisite: prerequisite,
  );

  String account(AppLocalizations l10n) => l10n.accountCenterTitle;
  String ai(AppLocalizations l10n) => l10n.aiConfigProvidersTitle;
  String cache(AppLocalizations l10n) => l10n.cacheManagementTitle;
  String about(AppLocalizations l10n) => l10n.aboutTitle;
  String comicDownloads(AppLocalizations l10n) => l10n.comicDownloadSection;
  String novelDownloads(AppLocalizations l10n) => l10n.novelDownloadSection;
  String stats(AppLocalizations l10n) => l10n.statsTitle;
  String comicStats(AppLocalizations l10n) =>
      '${l10n.statsTitle} · ${l10n.comicTabLabel}';
  String novelStats(AppLocalizations l10n) =>
      '${l10n.statsTitle} · ${l10n.novelTitle}';
  String notice(AppLocalizations l10n) => l10n.noticeCenterTitle;
  String log(AppLocalizations l10n) => l10n.errorLogTitle;

  SettingSearchPrerequisite? needsStats() =>
      ReaderSettings().readingStatsEnabled
      ? null
      : SettingSearchPrerequisite(
          targetId: 'stats.statsDisableButton',
          reason: (l10n) => l10n.statsEnableTitle,
        );
  SettingSearchPrerequisite? needsProvider() {
    final settings = AiSettings();
    if (settings.providers.isEmpty) {
      return SettingSearchPrerequisite(
        targetId: 'ai.aiConfigAddProvider',
        reason: (l10n) => l10n.aiConfigAddProvider,
      );
    }
    if (!settings.providers.any(
      (provider) => provider.id == settings.activeProviderId,
    )) {
      return SettingSearchPrerequisite(
        targetId: 'ai.aiConfigProvidersTitle',
        reason: (l10n) => l10n.aiConfigProvidersTitle,
      );
    }
    return null;
  }

  return [
    entry(
      'account',
      'accountCenterComicAccount',
      (l10n) => l10n.accountCenterComicAccount,
      account,
      aliases: ['漫画账号', '漫畫帳號', '切换账号', '切換帳號', '热辣', '熱辣'],
    ),
    entry(
      'account',
      'accountCenterNovelAccount',
      (l10n) => l10n.accountCenterNovelAccount,
      account,
      description: (l10n) => l10n.accountCenterNovelCopyOnlyHint,
      aliases: ['小说账号', '小說帳號', '拷贝账号', '拷貝帳號'],
    ),
    entry(
      'account',
      'addAccountButton',
      (l10n) => l10n.addAccountButton,
      account,
      aliases: ['添加账号', '新增帳號', '登录', '登入'],
    ),
    entry(
      'ai',
      'aiConfigProvidersTitle',
      (l10n) => l10n.aiConfigProvidersTitle,
      ai,
      aliases: ['供应商管理', '供應商管理', '接口配置'],
    ),
    entry(
      'ai',
      'aiConfigAddProvider',
      (l10n) => l10n.aiConfigAddProvider,
      ai,
      aliases: ['添加供应商', '新增供應商', '自定义接口', '自訂接口'],
    ),
    entry(
      'ai',
      'aiConfigProviderNameLabel',
      (l10n) => l10n.aiConfigProviderNameLabel,
      ai,
      aliases: ['供应商名称', '供應商名稱', '接口名称'],
      prerequisite: needsProvider,
    ),
    entry(
      'ai',
      'apiKey',
      (l10n) => '${l10n.aiConfigProviderConfig} · API Key',
      ai,
      description: (l10n) => l10n.aiConfigConfigureBaseUrlAndApiKey,
      aliases: ['API Key', 'API密钥', 'API金鑰', '令牌', 'token'],
      prerequisite: needsProvider,
    ),
    entry(
      'ai',
      'baseUrl',
      (l10n) => '${l10n.aiConfigProviderConfig} · Base URL',
      ai,
      description: (l10n) => l10n.aiConfigFillBaseUrlAndApiKey,
      aliases: ['Base URL', '端点', '端點', '接口地址', 'API地址'],
      prerequisite: needsProvider,
    ),
    entry(
      'ai',
      'aiConfigApiFormatLabel',
      (l10n) => l10n.aiConfigApiFormatLabel,
      ai,
      aliases: ['接口格式', 'API格式', 'Responses', 'Chat Completions'],
      prerequisite: needsProvider,
    ),
    entry(
      'ai',
      'aiConfigDefaultModelLabel',
      (l10n) => l10n.aiConfigDefaultModelLabel,
      ai,
      aliases: ['默认模型', '預設模型', '模型管理', 'model'],
      prerequisite: needsProvider,
    ),
    entry(
      'cache',
      'cacheReaderImageLabel',
      (l10n) => l10n.cacheReaderImageLabel,
      cache,
      description: (l10n) => l10n.cacheReaderImageDesc,
      aliases: ['漫画图片缓存', '漫畫圖片快取', '阅读器缓存', '清理缓存'],
    ),
    entry(
      'cache',
      'cacheNovelIllustrationLabel',
      (l10n) => l10n.cacheNovelIllustrationLabel,
      cache,
      description: (l10n) => l10n.cacheNovelIllustrationDesc,
      aliases: ['小说插图缓存', '小說插圖快取', '清理插图'],
    ),
    entry(
      'cache',
      'cacheDefaultImageLabel',
      (l10n) => l10n.cacheDefaultImageLabel,
      cache,
      description: (l10n) => l10n.cacheDefaultImageDesc,
      aliases: ['封面缓存', '封面快取', '图片缓存', '清理封面'],
    ),
    entry(
      'cache',
      'cacheNovelTextLabel',
      (l10n) => l10n.cacheNovelTextLabel,
      cache,
      description: (l10n) => l10n.cacheNovelTextDesc,
      aliases: ['小说正文缓存', '小說正文快取', '清理正文'],
    ),
    entry(
      'cache',
      'cacheFontLabel',
      (l10n) => l10n.cacheFontLabel,
      cache,
      description: (l10n) => l10n.cacheFontDesc,
      aliases: ['字体缓存', '字型快取', '已下载字体', '清理字体'],
    ),
    entry(
      'about',
      'aboutCheckUpdateTitle',
      (l10n) => l10n.aboutCheckUpdateTitle,
      about,
      aliases: ['检查更新', '檢查更新', '升级', '升級'],
    ),
    entry(
      'about',
      'aboutStableChannelShort',
      (l10n) => l10n.aboutCheckUpdateTitle,
      about,
      description: (l10n) => l10n.aboutBetaChannelNote,
      aliases: ['更新渠道', '更新通道', '稳定版', '穩定版', 'beta', '预览版'],
    ),
    entry(
      'about',
      'aboutAutoCheckUpdateTitle',
      (l10n) => l10n.aboutAutoCheckUpdateTitle,
      about,
      aliases: ['更新频率', '更新頻率', '自动更新检查', '自動檢查'],
    ),
    entry(
      'about',
      'aboutMirrorPrefixTitle',
      (l10n) => l10n.aboutMirrorPrefixTitle,
      about,
      description: (l10n) => l10n.aboutMirrorPrefixHelper,
      aliases: ['使用镜像', '使用鏡像', '更新镜像', '下载加速', '下載加速'],
    ),
    entry(
      'about',
      'aboutLogTitle',
      (l10n) => l10n.aboutLogTitle,
      about,
      aliases: ['日志管理', '日誌管理', '错误日志', '錯誤日誌'],
    ),
    entry(
      'download',
      'downloadImageConcurrency',
      (l10n) => l10n.downloadImageConcurrency,
      comicDownloads,
      description: (l10n) => l10n.downloadImageConcurrencyDesc,
      aliases: ['漫画下载并发', '漫畫下載並行', '线程数', '執行緒'],
    ),
    entry(
      'download',
      'downloadSaveLocation',
      (l10n) => l10n.downloadSaveLocation,
      comicDownloads,
      aliases: ['漫画下载目录', '漫畫下載目錄', '保存路径', '儲存位置'],
      isSupported: () => AppPlatform.supportsCustomDownloadDirectory,
    ),
    entry(
      'download',
      'downloadChapterComments',
      (l10n) => l10n.downloadChapterComments,
      comicDownloads,
      aliases: ['下载评论', '下載評論', '章节评论', '章節評論'],
    ),
    entry(
      'download',
      'novelConcurrency',
      (l10n) => l10n.downloadImageConcurrency,
      novelDownloads,
      description: (l10n) => l10n.downloadImageConcurrencyDesc,
      aliases: ['小说下载并发', '小說下載並行', '线程数', '執行緒'],
    ),
    entry(
      'download',
      'novelSaveLocation',
      (l10n) => l10n.downloadSaveLocation,
      novelDownloads,
      aliases: ['小说下载目录', '小說下載目錄', '保存路径', '儲存位置'],
      isSupported: () => AppPlatform.supportsCustomDownloadDirectory,
    ),
    entry(
      'stats',
      'statsDisableButton',
      (l10n) => l10n.statsDisableButton,
      stats,
      description: (l10n) => l10n.statsPrivacyNote,
      aliases: ['统计开关', '統計開關', '启用统计', '啟用統計'],
    ),
    entry(
      'stats',
      'comicTabLabel',
      (l10n) => l10n.comicTabLabel,
      comicStats,
      description: (l10n) => l10n.statsVisibilityHint,
      aliases: ['显示漫画统计', '顯示漫畫統計', '隐藏漫画统计'],
      prerequisite: needsStats,
    ),
    entry(
      'stats',
      'novelTitle',
      (l10n) => l10n.novelTitle,
      novelStats,
      description: (l10n) => l10n.statsVisibilityHint,
      aliases: ['显示小说统计', '顯示小說統計', '隐藏小说统计'],
      prerequisite: needsStats,
    ),
    for (final isNovel in [false, true]) ...[
      entry(
        'stats',
        isNovel ? 'novelShowSections' : 'statsShowSections',
        (l10n) => l10n.statsShowSections,
        isNovel ? novelStats : comicStats,
        description: (l10n) => l10n.statsDragToReorder,
        aliases: ['统计组件', '統計元件', '排序', '拖动排序', '拖曳排序'],
        prerequisite: needsStats,
      ),
      entry(
        'stats',
        isNovel ? 'novelSectionOverview' : 'statsSectionOverview',
        (l10n) => l10n.statsSectionOverview,
        isNovel ? novelStats : comicStats,
        aliases: ['统计概览', '統計概覽', '显示概览'],
        prerequisite: needsStats,
      ),
      entry(
        'stats',
        isNovel ? 'novelSectionTags' : 'statsSectionTags',
        (l10n) => l10n.statsSectionTags,
        isNovel ? novelStats : comicStats,
        aliases: ['统计标签', '統計標籤', '常看类型'],
        prerequisite: needsStats,
      ),
      entry(
        'stats',
        isNovel ? 'novelSectionActivity' : 'statsSectionActivity',
        (l10n) => l10n.statsSectionActivity,
        isNovel ? novelStats : comicStats,
        aliases: ['活跃度开关', '活躍度開關', '显示活跃度'],
        prerequisite: needsStats,
      ),
      entry(
        'stats',
        isNovel ? 'novelChartStyle' : 'statsChartStyle',
        (l10n) => l10n.statsChartStyle,
        isNovel ? novelStats : comicStats,
        aliases: ['热力图', '熱力圖', '条形图', '長條圖', '统计样式'],
        prerequisite: needsStats,
      ),
    ],
    entry(
      'notice',
      'remoteNoticeTitle',
      (l10n) => l10n.remoteNoticeTitle,
      notice,
      description: (l10n) => l10n.remoteNoticeDesc,
      aliases: ['远程公告', '遠端公告', '通知开关', '通知開關'],
    ),
    entry(
      'log',
      'appLogRecordLogs',
      (l10n) => l10n.appLogRecordLogs,
      log,
      aliases: ['日志记录', '日誌記錄', '错误记录', '開啟日誌'],
    ),
    entry(
      'log',
      'appLogLevel',
      (l10n) => l10n.appLogLevel,
      log,
      aliases: ['日志级别', '日誌等級', 'debug', 'warning', 'error'],
    ),
  ];
}
