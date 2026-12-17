import 'setting_search_entry.dart';

List<SettingSearchEntry> generalSettingEntries() => [
  SettingSearchEntry(
    id: 'general.bannerVisibleTitle',
    route: 'general',
    title: (l) => l.bannerVisibleTitle,
    category: (l) => l.generalTitle,
    aliases: const ['横幅', '橫幅', '轮播', '輪播', 'banner'],
  ),
  SettingSearchEntry(
    id: 'general.autoCheckClipboardSharedLinksTitle',
    route: 'general',
    title: (l) => l.autoCheckClipboardSharedLinksTitle,
    category: (l) => l.generalTitle,
    aliases: const ['剪贴板', '剪貼簿', '分享链接', '分享連結', 'clipboard'],
  ),
  SettingSearchEntry(
    id: 'general.backExitConfirmTitle',
    route: 'general',
    title: (l) => l.backExitConfirmTitle,
    category: (l) => l.generalTitle,
    aliases: const ['返回', '退出', '关闭应用', '關閉應用'],
  ),
  SettingSearchEntry(
    id: 'general.novelTitle',
    route: 'general',
    title: (l) => l.novelTitle,
    category: (l) => l.generalTitle,
    aliases: const ['小说开关', '小說開關', '小说入口', '小說入口'],
  ),
  SettingSearchEntry(
    id: 'general.languageTitle',
    route: 'general',
    title: (l) => l.languageTitle,
    category: (l) => l.generalTitle,
    aliases: const ['简体', '簡體', '繁体', '繁體', '语言', '語言', 'language'],
  ),
  SettingSearchEntry(
    id: 'general.cacheManagementTitle',
    route: 'general',
    title: (l) => l.cacheManagementTitle,
    category: (l) => l.generalTitle,
    aliases: const ['缓存', '快取', '清理', 'cache'],
  ),
  SettingSearchEntry(
    id: 'general.aiConfigTitle',
    route: 'general',
    title: (l) => l.aiConfigTitle,
    category: (l) => l.generalTitle,
    aliases: const ['人工智能', '人工智慧', 'ai'],
  ),
  SettingSearchEntry(
    id: 'general.resetAppTitle',
    route: 'general',
    title: (l) => l.resetAppTitle,
    category: (l) => l.generalTitle,
    aliases: const ['恢复默认', '恢復預設', '重置', 'reset'],
  ),
];
