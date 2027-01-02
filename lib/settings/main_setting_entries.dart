import 'dart:async';

import '../backup/backup_category.dart';
import '../backup/backup_category_labels.dart';
import '../backup/backup_settings.dart';
import '../models/network_proxy_types.dart';
import '../models/network_settings.dart';
import '../models/theme_settings.dart';
import '../utils/app_platform.dart';
import '../utils/display_mode_preference.dart';
import 'setting_search_entry.dart';

List<SettingSearchEntry> mainSettingEntries() {
  SettingSearchEntry entry(
    String domain,
    String key,
    SettingSearchText title,
    SettingSearchText category, {
    SettingSearchText? description,
    List<String> aliases = const [],
    bool Function()? isSupported,
    FutureOr<SettingSearchPrerequisite?> Function()? prerequisite,
  }) => SettingSearchEntry(
    id: '$domain.$key',
    route: domain,
    title: title,
    category: category,
    description: description,
    aliases: aliases,
    isSupported: isSupported,
    prerequisite: prerequisite,
  );

  final theme = ThemeSettings();

  SettingSearchPrerequisite? needsStandardStyle() =>
      theme.interfaceStyle == InterfaceStyle.ink
      ? SettingSearchPrerequisite(
          targetId: 'appearance.appearanceInterfaceStyle',
          reason: (l10n) => l10n.appearanceInterfaceStyle,
        )
      : null;

  SettingSearchPrerequisite? needsManualColors() =>
      needsStandardStyle() ??
      (AppPlatform.supportsDynamicColor && theme.useDynamicColor
          ? SettingSearchPrerequisite(
              targetId: 'appearance.appearanceDynamicColor',
              reason: (l10n) => l10n.appearanceDynamicColor,
            )
          : null);

  return [
    entry(
      'appearance',
      'appearanceInterfaceStyle',
      (l) => l.appearanceInterfaceStyle,
      (l) => l.appearanceTitle,
      aliases: const ['漫绘', '漫繪', '漫画风', '漫畫風', '墨水屏', '墨水螢幕', 'e-ink'],
    ),
    entry(
      'appearance',
      'appearanceThemeMode',
      (l) => l.appearanceThemeMode,
      (l) => l.appearanceTitle,
      aliases: const ['暗色模式', '深色模式', '夜间', '夜間', '深色', 'dark mode'],
    ),
    entry(
      'appearance',
      'appearanceDarkCoverBrightness',
      (l) => l.appearanceDarkCoverBrightness,
      (l) => l.appearanceTitle,
      aliases: const ['封面亮度', '暗色封面', '深色封面亮度'],
    ),
    entry(
      'appearance',
      'appearanceThemeStyle',
      (l) => l.appearanceThemeStyle,
      (l) => l.appearanceTitle,
      aliases: const ['配色方案', '主題樣式', '主题风格', '主题样式'],
      prerequisite: needsManualColors,
    ),
    entry(
      'appearance',
      'appearanceThemeColor',
      (l) => l.appearanceThemeColor,
      (l) => l.appearanceTitle,
      aliases: const ['配色', '主题色', '主題色', '颜色', '色彩'],
      prerequisite: needsManualColors,
    ),
    entry(
      'appearance',
      'appearanceDynamicColor',
      (l) => l.appearanceDynamicColor,
      (l) => l.appearanceTitle,
      aliases: const ['莫奈', '动态取色', '動態取色', 'material you'],
      isSupported: () => AppPlatform.supportsDynamicColor,
      prerequisite: needsStandardStyle,
    ),
    entry(
      'appearance',
      'appearanceAmoledDark',
      (l) => l.appearanceAmoledDark,
      (l) => l.appearanceTitle,
      aliases: const ['amoled', '纯黑', '純黑', '黑色主题', '省电'],
      prerequisite: needsStandardStyle,
    ),
    entry(
      'appearance',
      'appearanceReduceMotion',
      (l) => l.appearanceReduceMotionTitle,
      (l) => l.appearanceTitle,
      aliases: const ['动效', '動效', '动画', '動畫', '减少动画'],
    ),
    entry(
      'appearance',
      'appearanceTextScale',
      (l) => l.appearanceTextScale,
      (l) => l.appearanceTitle,
      aliases: const ['字号', '字體大小', '字体大小', '字体放大'],
    ),
    entry(
      'appearance',
      'appearanceAppFont',
      (l) => l.appearanceAppFont,
      (l) => l.appearanceTitle,
      aliases: const ['字体', '字型', '系统字体', '系统字型', 'font'],
    ),
    entry(
      'appearance',
      'appearanceAddCustomFont',
      (l) => l.appearanceAddCustomFont,
      (l) => l.appearanceTitle,
      aliases: const ['自定义字体', '自訂字型', '导入字体', '匯入字型', '字体文件'],
    ),
    entry(
      'appearance',
      'appearanceImportLocalFont',
      (l) => l.appearanceImportLocalFont,
      (l) => l.appearanceTitle,
      aliases: const ['本地字体', '本機字型', '导入字体', '選擇字型檔案'],
    ),
    entry(
      'appearance',
      'appearanceCustomFontNameLabel',
      (l) => l.appearanceCustomFontNameLabel,
      (l) => l.appearanceTitle,
      aliases: const ['字体名称', '字型名稱', '自定义字体名'],
    ),
    entry(
      'appearance',
      'appearanceCustomFontUrlLabel',
      (l) => l.appearanceCustomFontUrlLabel,
      (l) => l.appearanceTitle,
      aliases: const ['字体下载地址', '字型網址', '字体链接', 'font url'],
    ),
    entry(
      'appearance',
      'appearanceDesktopFont',
      (l) => l.appearanceDesktopFont,
      (l) => l.appearanceTitle,
      aliases: const ['桌面字体', '桌面字型', 'windows 字体'],
      isSupported: () => AppPlatform.supportsDesktopReaderInput,
    ),
    entry(
      'appearance',
      'appearanceCardShadowSize',
      (l) => l.appearanceCardShadowSize,
      (l) => l.appearanceTitle,
      aliases: const ['阴影', '陰影', '卡片阴影', '卡片陰影', 'elevation'],
      prerequisite: needsStandardStyle,
    ),
    entry(
      'appearance',
      'appearanceAppIcon',
      (l) => l.appearanceAppIcon,
      (l) => l.appearanceTitle,
      aliases: const ['图标', '圖示', '桌面图标', 'logo'],
    ),
    entry(
      'appearance',
      'appearanceRefreshRateTitle',
      (l) => l.appearanceRefreshRateTitle,
      (l) => l.appearanceTitle,
      aliases: const ['刷新率', '屏幕刷新率', '高刷', 'hz'],
      isSupported: () => DisplayModePreference.isSupportedPlatform,
    ),
    entry(
      'appearance',
      'appearanceBottomNavLabelMode',
      (l) => l.appearanceBottomNavLabelMode,
      (l) => l.appearanceTitle,
      aliases: const ['底部导航标签', '底欄文字', '标签显示', '導覽標籤'],
    ),
    entry(
      'appearance',
      'appearanceNavSwipeTitle',
      (l) => l.appearanceNavSwipeTitle,
      (l) => l.appearanceTitle,
      aliases: const ['左右滑动', '左右滑動', '滑动切换', '滑動切換', '滑切'],
    ),
    entry(
      'appearance',
      'appearanceFloatingNavTitle',
      (l) => l.appearanceFloatingNavTitle,
      (l) => l.appearanceTitle,
      aliases: const ['悬浮导航', '懸浮導覽', '胶囊导航', '膠囊導覽'],
    ),
    entry(
      'appearance',
      'appearanceNavOrder',
      (l) => l.appearanceNavOrder,
      (l) => l.appearanceTitle,
      aliases: const ['导航排序', '導覽排序', '底部导航顺序', '拖动排序'],
    ),

    entry(
      'network',
      'networkProxySettings',
      (l) => l.networkProxySettings,
      (l) => l.networkTitle,
      aliases: const ['代理', 'proxy', '系统代理', '系統代理', '直连', '直連'],
    ),
    entry(
      'network',
      'networkProxyManual',
      (l) => l.networkProxyManual,
      (l) => l.networkTitle,
      aliases: const ['手动代理', '手動代理', '代理地址', '代理端口'],
      prerequisite: needsManualProxy,
    ),
    entry(
      'network',
      'networkProxyAddress',
      (l) => l.networkProxyAddress,
      (l) => l.networkTitle,
      aliases: const ['代理 IP', '代理端口', 'proxy host', 'proxy port'],
      prerequisite: needsManualProxy,
    ),
    entry(
      'network',
      'networkSaveAndEnableManualProxy',
      (l) => l.networkSaveAndEnableManualProxy,
      (l) => l.networkTitle,
      aliases: const ['保存代理', '啟用代理', '应用代理'],
      prerequisite: needsManualProxy,
    ),
    entry(
      'network',
      'networkSelectionMode',
      (l) => l.networkSelectionMode,
      (l) => l.networkTitle,
      aliases: const [
        '线路选择',
        '線路選擇',
        '自动选线',
        '自动选择线路',
        '自动选择',
        '自動選擇',
        '优先固定',
        '優先固定',
        '固定节点',
        '固定節點',
      ],
    ),
    entry(
      'network',
      'networkAutoTestEnabled',
      (l) => l.networkAutoTestEnabled,
      (l) => l.networkTitle,
      aliases: const ['自动测速', '自動測速', '测速切换', '偵測線路'],
    ),
    entry(
      'network',
      'networkAutoTestInterval',
      (l) => l.networkAutoTestInterval,
      (l) => l.networkTitle,
      aliases: const ['测速间隔', '測速間隔', '定时测速'],
      prerequisite: () => NetworkSettings().autoTestEnabled
          ? null
          : SettingSearchPrerequisite(
              targetId: 'network.networkAutoTestEnabled',
              reason: (l10n) => l10n.networkAutoTestEnabled,
            ),
    ),
    entry(
      'network',
      'networkTestLatencyShort',
      (l) => l.networkTestLatencyShort,
      (l) => l.networkTitle,
      aliases: const ['测速', '測速', '延迟测试', '延遲測試', 'ping'],
    ),
    entry(
      'network',
      'networkRefreshSystemProxy',
      (l) => l.networkRefreshSystemProxy,
      (l) => l.networkTitle,
      aliases: const ['刷新代理', '系统代理检测'],
    ),
    entry(
      'network',
      'networkAdvancedSettings',
      (l) => l.networkAdvancedSettings,
      (l) => l.networkTitle,
      aliases: const ['高级设置', '進階設定', '热辣高级配置'],
    ),
    entry(
      'network',
      'networkCopyAutoUpdate',
      (l) => l.networkCopyAutoUpdate,
      (l) => l.networkTitle,
      aliases: const ['热辣自动更新', '熱辣自動更新', '拷贝版本更新'],
    ),
    entry(
      'network',
      'networkCopyApiUrl',
      (l) => l.networkCopyApiUrl,
      (l) => l.networkTitle,
      aliases: const ['热辣接口', '熱辣介面', '拷贝接口', '接口地址'],
    ),
    entry(
      'network',
      'networkCopyAppVersion',
      (l) => l.networkCopyAppVersion,
      (l) => l.networkTitle,
      aliases: const ['热辣版本号', '熱辣版本號', '请求版本'],
    ),
    entry(
      'network',
      'networkCopyVersionCode',
      (l) => l.networkCopyVersionCode,
      (l) => l.networkTitle,
      aliases: const ['热辣版本代码', '版本代码'],
    ),
    entry(
      'network',
      'networkCopyLoginDomain',
      (l) => l.networkCopyLoginDomain,
      (l) => l.networkTitle,
      aliases: const [
        '拷贝登录域名',
        '拷貝登入域名',
        '拷贝登录',
        '拷貝登入',
        '拷贝网页',
        '拷貝網頁',
        '换域名',
        '備用網域',
      ],
    ),
    entry(
      'network',
      'networkHotWebDomain',
      (l) => l.networkHotWebDomain,
      (l) => l.networkTitle,
      aliases: const [
        '热辣网页',
        '熱辣網頁',
        '热辣官网',
        '熱辣官網',
        '热辣登录域名',
        '熱辣登入網域',
        '热辣注册域名',
      ],
    ),
    entry(
      'network',
      'networkCopyLoginDomainCustom',
      (l) => l.networkCopyLoginDomainCustom,
      (l) => l.networkTitle,
      aliases: const ['自定义域名', '自訂網域', '添加登录域名', '新增網域'],
    ),
    entry(
      'network',
      'networkFill',
      (l) => l.networkFill,
      (l) => l.networkTitle,
      aliases: const ['填充', '自动填入', '填入配置'],
    ),

    entry(
      'backup',
      'backupWebDav',
      (l) => l.backupWebDav,
      (l) => l.backupTitle,
      aliases: const ['webdav', '远程备份', '遠端備份', '云端备份', '云备份'],
    ),
    entry(
      'backup',
      'backupWebDavSettingsSection',
      (l) => l.backupWebDavSettingsSection,
      (l) => l.backupTitle,
      description: (l) => l.backupWebDav,
      aliases: const ['webdav 设置', '服务器配置', '伺服器設定'],
      prerequisite: () =>
          backupNeeds((data) => data.webDavEnabled, 'backup.backupWebDav'),
    ),
    entry(
      'backup',
      'backupWebDavServer',
      (l) => l.backupWebDavServer,
      (l) => l.backupWebDavSettingsSection,
      aliases: const ['服务器', '伺服器', '服务器地址', '伺服器網址'],
      prerequisite: () =>
          backupNeeds((data) => data.webDavEnabled, 'backup.backupWebDav'),
    ),
    entry(
      'backup',
      'backupWebDavDirectory',
      (l) => l.backupWebDavDirectory,
      (l) => l.backupWebDavSettingsSection,
      aliases: const ['备份目录', '備份目錄', '目录路径', '路徑'],
      prerequisite: () =>
          backupNeeds((data) => data.webDavEnabled, 'backup.backupWebDav'),
    ),
    entry(
      'backup',
      'backupWebDavUsername',
      (l) => l.backupWebDavUsername,
      (l) => l.backupWebDavSettingsSection,
      aliases: const ['用户名', '使用者名稱', '账号', '帳號'],
      prerequisite: () =>
          backupNeeds((data) => data.webDavEnabled, 'backup.backupWebDav'),
    ),
    entry(
      'backup',
      'backupWebDavPassword',
      (l) => l.backupWebDavPassword,
      (l) => l.backupWebDavSettingsSection,
      aliases: const ['密码', '密碼', '应用密码', '應用程式密碼'],
      prerequisite: () =>
          backupNeeds((data) => data.webDavEnabled, 'backup.backupWebDav'),
    ),
    entry(
      'backup',
      'backupRetentionTitle',
      (l) => l.backupRetentionTitle,
      (l) => l.backupWebDavSettingsSection,
      aliases: const ['保留数量', '保留個數', '备份保留', '滚动备份'],
      prerequisite: () =>
          backupNeeds((data) => data.webDavEnabled, 'backup.backupWebDav'),
    ),
    entry(
      'backup',
      'backupTestConnection',
      (l) => l.backupTestConnection,
      (l) => l.backupWebDavSettingsSection,
      aliases: const ['测试连接', '測試連線', '连接测试'],
      prerequisite: () =>
          backupNeeds((data) => data.webDavEnabled, 'backup.backupWebDav'),
    ),
    entry(
      'backup',
      'backupUpload',
      (l) => l.backupUpload,
      (l) => l.backupWebDavSettingsSection,
      aliases: const ['上传备份', '上傳備份', '立即备份'],
      prerequisite: () =>
          backupNeeds((data) => data.webDavEnabled, 'backup.backupWebDav'),
    ),
    entry(
      'backup',
      'backupRemoteFilesSection',
      (l) => l.backupRemoteFilesSection,
      (l) => l.backupWebDavSettingsSection,
      aliases: const ['云端备份列表', '远程文件', '恢復備份'],
      prerequisite: () =>
          backupNeeds((data) => data.webDavEnabled, 'backup.backupWebDav'),
    ),
    entry(
      'backup',
      'backupSchedule',
      (l) => l.backupSchedule,
      (l) => l.backupAutomationSection,
      aliases: const ['定时备份', '定時備份', '计划备份', '計劃備份'],
      prerequisite: () =>
          backupNeeds((data) => data.webDavEnabled, 'backup.backupWebDav'),
    ),
    entry(
      'backup',
      'backupScheduleInterval',
      (l) => l.backupScheduleInterval,
      (l) => l.backupAutomationSection,
      aliases: const ['备份频率', '備份頻率', '备份间隔', '備份間隔'],
      prerequisite: () => backupNeeds(
        (data) => data.webDavEnabled && data.schedule.enabled,
        'backup.backupSchedule',
      ),
    ),
    entry(
      'backup',
      'backupAutoSyncTitle',
      (l) => l.backupAutoSyncTitle,
      (l) => l.backupAutomationSection,
      aliases: const ['自动同步', '自動同步', '远端同步'],
      prerequisite: () =>
          backupNeeds((data) => data.webDavEnabled, 'backup.backupWebDav'),
    ),
    entry(
      'backup',
      'backupAutoSyncWindowTitle',
      (l) => l.backupAutoSyncWindowTitle,
      (l) => l.backupAutomationSection,
      aliases: const ['同步时间窗口', '同步時間', '允许同步时段'],
      prerequisite: () =>
          backupNeeds((data) => data.webDavEnabled, 'backup.backupWebDav'),
    ),
    entry(
      'backup',
      'backupEncryption',
      (l) => l.backupEncryption,
      (l) => l.backupWebDavSettingsSection,
      aliases: const ['加密', '密码加密', '密碼加密', 'encrypt'],
    ),
    entry(
      'backup',
      'backupPassword',
      (l) => l.backupPassword,
      (l) => l.backupWebDavSettingsSection,
      aliases: const ['备份密码', '備份密碼', '加密密码'],
      prerequisite: () =>
          backupNeeds((data) => data.encrypted, 'backup.backupEncryption'),
    ),
    entry(
      'backup',
      'backupContent',
      (l) => l.backupContent,
      (l) => l.backupTitle,
      aliases: const ['备份分类', '備份分類', '备份内容', '備份內容'],
    ),
    entry(
      'backup',
      'selectAll',
      (l) => l.selectAll,
      (l) => l.backupContent,
      aliases: const ['全选', '全選', '全部备份'],
    ),
    for (final category in BackupCategory.values)
      entry(
        'backup',
        backupCategorySettingId(category).substring('backup.'.length),
        (l) => backupCategoryLabel(category, l),
        (l) => l.backupContent,
        aliases: switch (category) {
          BackupCategory.settings => const ['应用设置', '應用設定', '偏好设置'],
          BackupCategory.readingHistory => const ['阅读历史', '閱讀歷史', '浏览历史'],
          BackupCategory.readingStatistics => const ['阅读统计', '閱讀統計', '统计数据'],
          BackupCategory.bookmarks => const ['书签', '書籤', '漫画书签'],
          BackupCategory.account => const ['账号信息', '帳號資訊', '登录凭据'],
          BackupCategory.aiConnection => const ['AI 配置', 'AI配置', '接口配置'],
        },
      ),
    entry(
      'backup',
      'backupImportLocal',
      (l) => l.backupImportLocal,
      (l) => l.backupLocal,
      aliases: const ['导入备份', '匯入備份', '恢复本地备份'],
    ),
    entry(
      'backup',
      'backupSaveLocal',
      (l) => l.backupSaveLocal,
      (l) => l.backupLocal,
      aliases: const ['导出备份', '匯出備份', '保存到本地'],
    ),
  ];
}

SettingSearchPrerequisite? needsManualProxy() =>
    NetworkSettings().proxyMode == NetworkProxyMode.manual
    ? null
    : SettingSearchPrerequisite(
        targetId: 'network.networkProxySettings',
        reason: (l10n) => l10n.networkProxyManual,
      );

Future<SettingSearchPrerequisite?> backupNeeds(
  bool Function(BackupSettingsData data) condition,
  String targetId,
) async {
  final data = await BackupSettings().load();
  if (condition(data)) return null;
  return SettingSearchPrerequisite(
    targetId: targetId,
    reason: (l10n) => switch (targetId) {
      'backup.backupWebDav' => l10n.backupWebDav,
      'backup.backupSchedule' => l10n.backupSchedule,
      'backup.backupEncryption' => l10n.backupEncryption,
      _ => l10n.backupTitle,
    },
  );
}
