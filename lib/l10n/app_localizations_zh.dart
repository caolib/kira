// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get settingsSearchTitle => '搜索设置';

  @override
  String get settingsSearchHint => '搜索设置名称或关键词';

  @override
  String get settingsSearchEmpty => '没有匹配的设置';

  @override
  String settingsSearchPrerequisite(String reason) {
    return '需先调整：$reason';
  }

  @override
  String get historyModeOnline => '在线';

  @override
  String get historyModeLocal => '本地';

  @override
  String get localReadingHistoryTitle => '本地阅读记录';

  @override
  String get localHistorySearchHint => '搜索作品名';

  @override
  String get localHistorySearchEmpty => '没有匹配的作品';

  @override
  String localHistoryTotal(int count) {
    return '共 $count 条阅读记录';
  }

  @override
  String get localHistorySwipeToDeleteHint => '左滑可删除';

  @override
  String localHistoryPageProgress(int page, int total) {
    return '第 $page / $total 页';
  }

  @override
  String localHistoryRemoveConfirm(String name) {
    return '确定移除《$name》的本机阅读进度和已读标记吗？不会删除下载内容、书签或在线记录。';
  }

  @override
  String localHistoryClearConfirm(String type) {
    return '确定清空本机所有$type阅读进度和已读标记吗？不会删除下载内容、书签或在线记录。';
  }

  @override
  String get browseHistorySeenLabel => '看到';

  @override
  String browseHistoryUpdatedAt(String time) {
    return '更新于 $time';
  }

  @override
  String get comicTabLabel => '漫画';

  @override
  String get novelTitle => '轻小说';

  @override
  String get novelDownloadUnavailable => '该卷未下载或本地文件已损坏，请前往下载中心重新下载。';

  @override
  String get cacheCategoryNovelHistory => '轻小说阅读记录';

  @override
  String get cacheNovelTextLabel => '轻小说正文缓存';

  @override
  String get cacheNovelTextDesc => '已阅读分卷的本地正文，清除后重新在线阅读需要重新请求；已下载到本机的分卷不受影响。';

  @override
  String get cacheNovelTextClearConfirm =>
      '清除已缓存的轻小说正文？阅读进度会保留，但离线时将无法继续阅读这些分卷。';

  @override
  String get cacheNovelTextCleared => '已清除轻小说正文缓存';

  @override
  String get searchTabLabel => '搜索';

  @override
  String get discoverTabLabel => '发现';

  @override
  String get searchFilterAll => '全部';

  @override
  String get searchEmptyResults => '没有找到相关漫画，试试其他关键词';

  @override
  String get searchRequestFailed => '搜索失败，请重试';

  @override
  String get discoverEmptyResults => '暂无符合条件的漫画，试试其他筛选条件';

  @override
  String get discoverRequestFailed => '漫画加载失败，请重试';

  @override
  String get discoverFiltersFailed => '筛选项加载失败，请重试';

  @override
  String get bookshelfTabLabel => '书架';

  @override
  String get profileTabLabel => '我的';

  @override
  String get noticeAnnouncementsTitle => '公告';

  @override
  String get noticeRemoteSectionTitle => '通知';

  @override
  String get startupNoticeTitle => '重要通知';

  @override
  String get startupNoticeBody =>
      '此前已发布通知，明确提醒大家：**不要在任何公开平台（抖音、B站等）宣传、推广本应用**，但目前仍有人公开传播。\n\n不允许公开宣传，是为了**避免用户规模扩大、引起官方注意，使应用面临制裁风险**。去年已经发生过一次类似的事情，希望不要重演。\n\n不要为了一些点赞或关注，让kira面临同样的风险。希望大家理解并配合，不在公开平台发布相关宣传内容，否则到头来又是空悲切。';

  @override
  String get startupNoticeAcknowledge => '我知道了';

  @override
  String startupNoticeAcknowledgeCountdown(int seconds) {
    return '我知道了（$seconds 秒）';
  }

  @override
  String startupNoticeSaveFailed(String reason) {
    return '保存失败：$reason';
  }

  @override
  String get disclaimerTitle => '免责声明';

  @override
  String get disclaimerAgreeNote =>
      '继续使用本应用，即表示您已阅读、理解并同意上述说明；如您不同意，请立即停止使用并退出本应用。';

  @override
  String get disclaimerConfirmAgeAndTerms => '我已年满 18 周岁，并已仔细阅读、充分理解且同意上述全部条款';

  @override
  String get disagreeAndExit => '不同意并退出';

  @override
  String get confirmButton => '确认';

  @override
  String get cancelButton => '取消';

  @override
  String get deleteButton => '删除';

  @override
  String get loadingInProgress => '加载中';

  @override
  String get loadingFailed => '加载失败';

  @override
  String get retryButton => '重试';

  @override
  String get startupFailedTitle => '启动失败';

  @override
  String get startupFailedBody =>
      '应用初始化没有完成，通常是安装包与设备环境不匹配。可先重试；若仍失败，请卸载后重新安装，或把下面的错误信息反馈给开发者。';

  @override
  String get startupFailedDetails => '错误信息';

  @override
  String get noContent => '暂无内容';

  @override
  String get copyHomeEmptyResponse => '暂无可显示内容';

  @override
  String get hotRecommend => '热门推荐';

  @override
  String get comicRanking => '漫画排行';

  @override
  String get rankingAuthorWorks => '作者作品';

  @override
  String get rankingThemeWorks => '主题作品';

  @override
  String get rankingNoAuthorWorks => '暂无作者作品';

  @override
  String get rankingNoThemeWorks => '暂无主题作品';

  @override
  String get rankingNoComics => '暂无漫画';

  @override
  String get moreButton => '更多';

  @override
  String get dayRank => '日榜';

  @override
  String get weekRank => '周榜';

  @override
  String get monthRank => '月榜';

  @override
  String get copyRecommend => '推荐';

  @override
  String get copyRanking => '排行榜';

  @override
  String get copyHotUpdate => '热门更新';

  @override
  String get copyNewArrival => '全新上架';

  @override
  String get copyFinished => '已完结';

  @override
  String get copyTopics => '专题';

  @override
  String get copyTopicComics => '专题漫画';

  @override
  String get switchToHotHome => '切换到 HOT 首页';

  @override
  String get switchToCopyHome => '切换到 COPY 首页';

  @override
  String get homeSourceHot => '热辣';

  @override
  String get homeSourceCopy => '拷贝';

  @override
  String get switchToHotSource => '切换到热辣源';

  @override
  String get switchToCopySource => '切换到拷贝源';

  @override
  String get localComicsTitle => '本地漫画';

  @override
  String get noLocalComicsTitle => '还没有本地漫画';

  @override
  String get noLocalComicsSubtitle => '去漫画详情页下载章节后，这里会显示离线内容';

  @override
  String get deleteLocalComicsTitle => '删除本地漫画';

  @override
  String deleteLocalComicsContent(int count) {
    return '确定删除选中的 $count 部本地漫画吗？已下载章节和封面都会被删除。';
  }

  @override
  String selectedCount(int count, String unit) {
    return '已选 $count $unit';
  }

  @override
  String selectedItems(int count) {
    return '已选 $count 部';
  }

  @override
  String downloadedCountUnit(int count, String unit) {
    return '已下载 $count $unit';
  }

  @override
  String localChaptersTitle(int count) {
    return '本地章节 ($count)';
  }

  @override
  String get deleteLocalChaptersTitle => '删除本地章节';

  @override
  String deleteChaptersConfirm(int count) {
    return '确定删除选中的 $count 个章节吗？';
  }

  @override
  String deletedChaptersCount(int count) {
    return '已删除 $count 个章节';
  }

  @override
  String get viewOnlineDetail => '查看在线详情';

  @override
  String get manageChapters => '管理章节';

  @override
  String get selectAll => '全选';

  @override
  String get sortReverse => '逆序（新→旧）';

  @override
  String get sortNormal => '正序（旧→新）';

  @override
  String get comicDetailEnableAutoLocate => '开启自动定位上次阅读章节';

  @override
  String get comicDetailDisableAutoLocate => '关闭自动定位上次阅读章节';

  @override
  String get novelDetailGridLayout => '切换为网格布局';

  @override
  String get novelDetailListLayout => '切换为列表布局';

  @override
  String novelDetailChapterCount(int count) {
    return '$count 章';
  }

  @override
  String get openDownloadFolder => '打开下载位置';

  @override
  String get batchManage => '批量管理';

  @override
  String get comicLabel => '漫画';

  @override
  String get hasUpdate => '有更新';

  @override
  String get updateBadge => '更新';

  @override
  String get unread => '未读';

  @override
  String get filterLabel => '筛选';

  @override
  String get bookshelfRefreshSettings => '刷新设置';

  @override
  String get manualRefreshOnly => '仅手动刷新';

  @override
  String get refreshPages => '刷新页数';

  @override
  String get cacheTtl => '缓存有效期';

  @override
  String get minutesUnit => '分钟';

  @override
  String get hoursUnit => '小时';

  @override
  String pageCountLabel(int count) {
    return '$count 页';
  }

  @override
  String refreshedAt(String time) {
    return '刷新于 $time';
  }

  @override
  String get sortByUpdate => '更新';

  @override
  String get sortByFavorite => '收藏';

  @override
  String get sortByRead => '阅读';

  @override
  String get sortLabel => '排序';

  @override
  String get sortMethod => '排序方式';

  @override
  String get sortByUpdateTime => '作品更新时间';

  @override
  String sortByUpdateTimeDesc(String type) {
    return '按$type最新章节的更新时间排序';
  }

  @override
  String get sortByFavoriteTime => '收藏时间';

  @override
  String get sortByFavoriteTimeDesc => '按加入书架的时间排序';

  @override
  String get sortByBrowseTime => '浏览时间';

  @override
  String get sortByBrowseTimeDesc => '按最近浏览的时间排序';

  @override
  String get bookshelfEmpty => '书架空空如也';

  @override
  String goFindSomething(String type) {
    return '去找点好看的$type吧';
  }

  @override
  String get refreshButton => '刷新';

  @override
  String get noComicUpdates => '没有漫画更新';

  @override
  String get noUnreadComics => '没有未读漫画';

  @override
  String get noComicUpdatesOrUnread => '没有有更新或未读的漫画';

  @override
  String get noNovelUpdates => '没有轻小说更新';

  @override
  String get noUnreadNovels => '没有未读轻小说';

  @override
  String get noNovelUpdatesOrUnread => '没有有更新或未读的轻小说';

  @override
  String get backToTop => '回到顶部';

  @override
  String get refreshSuccess => '刷新成功';

  @override
  String get refreshFailed => '刷新失败';

  @override
  String refreshFailedDetail(String detail) {
    return '刷新失败：$detail';
  }

  @override
  String get loginExpiredTitle => '登录已过期';

  @override
  String get loginExpiredBookshelfContent => '书架需要登录后才能继续使用，是否现在重新登录？';

  @override
  String get laterButton => '稍后再说';

  @override
  String get goLoginButton => '去登录';

  @override
  String get loginToViewBookshelf => '登录后可继续查看书架';

  @override
  String searchHint(String mode) {
    return '搜索$mode…';
  }

  @override
  String get searchClearTooltip => '清空搜索内容';

  @override
  String get hotSearchTitle => '热门搜索';

  @override
  String get allTagsTitle => '全部标签';

  @override
  String get tagsExpandAll => '展开';

  @override
  String get tagsCollapseAll => '收起';

  @override
  String get popularOrder => '热度';

  @override
  String get updateOrder => '更新';

  @override
  String get loadMore => '加载更多';

  @override
  String get loadMoreFailed => '加载更多失败，请重试';

  @override
  String loadMoreProgress(int loaded, int total) {
    return '加载更多（$loaded/$total）';
  }

  @override
  String searchResultSummary(String query, int total, String mode) {
    return '搜索 \"$query\" 找到 $total 个$mode结果';
  }

  @override
  String openFolderFailed(String error) {
    return '打开文件夹失败：$error';
  }

  @override
  String openFolderPathCopied(String path) {
    return '无法直接打开文件夹，已复制路径：$path';
  }

  @override
  String get deleteToastPrefix => '已删除 ';

  @override
  String get deleteToastSuffixComic => ' 部本地漫画';

  @override
  String localDeleteResult(int removed, int remaining) {
    return '已删除 $removed 部，$remaining 部未删除';
  }

  @override
  String get chapterUnit => '章';

  @override
  String get profilePreferencesGroup => '偏好设置';

  @override
  String get profileReadingDataGroup => '阅读与数据';

  @override
  String get profileMessagesAboutGroup => '消息与关于';

  @override
  String get generalHabitsGroup => '使用习惯';

  @override
  String get generalToolsGroup => '工具';

  @override
  String get generalTitle => '通用';

  @override
  String get remoteNoticeTitle => '通知';

  @override
  String get remoteNoticeDesc => '开启后启动时自动检查通知，6小时内不重复检查；进入通知中心始终获取最新通知';

  @override
  String get noticeSettingsTooltip => '通知设置';

  @override
  String get bannerVisibleTitle => '显示Banner';

  @override
  String get autoCheckClipboardSharedLinksTitle => '自动识别剪贴板分享链接';

  @override
  String get backExitConfirmTitle => '返回两次退出应用';

  @override
  String get backAgainToExitToast => '再次返回退出应用';

  @override
  String get languageTitle => '语言';

  @override
  String get languageSystem => '跟随系统';

  @override
  String get languageSimplified => '简体中文';

  @override
  String get languageTraditional => '繁體中文';

  @override
  String get cacheManagementTitle => '缓存管理';

  @override
  String get settingsBackupEmptyFile => '文件里没有可导入的配置';

  @override
  String get settingsBackupInvalidJson => '配置格式不是有效的 JSON';

  @override
  String get settingsBackupInvalidFormat => '配置格式不正确';

  @override
  String get settingsBackupWrongApp => '这不是 Kira 的设置备份';

  @override
  String get settingsBackupUnsupportedVersion => '备份版本不受支持';

  @override
  String get settingsBackupMissingContent => '配置内容缺失或格式不正确';

  @override
  String get settingsBackupUnsupportedField => '配置中包含不支持的字段';

  @override
  String get settingsBackupInvalidFieldFormat => '配置字段格式不正确';

  @override
  String get settingsBackupUnsupportedFieldType => '配置字段类型不受支持';

  @override
  String get resetAppTitle => '重置应用';

  @override
  String appResetToast(int count) {
    return '应用已重置，已清除 $count 项本地数据';
  }

  @override
  String resetFailed(String error) {
    return '重置失败：$error';
  }

  @override
  String get copyButton => '复制';

  @override
  String get confirmResetAppTitle => '确认重置应用';

  @override
  String get resetAppWarning => '此操作会清除应用本地保存的设置、账号、阅读记录和缓存，且无法撤销。';

  @override
  String resetAppInstruction(String text) {
    return '如需继续，请在下方输入框中输入“$text”。';
  }

  @override
  String get confirmTextLabel => '确认文本';

  @override
  String get confirmResetButton => '确认重置';

  @override
  String get errorLogTitle => '错误日志';

  @override
  String get closeButton => '关闭';

  @override
  String get profileCopyCredentialLabel => '拷贝漫画';

  @override
  String get profileHotCredentialLabel => '热辣漫画';

  @override
  String get accountAddedToast => '账号已添加';

  @override
  String get accountSwitchedToast => '账号已切换';

  @override
  String get addAccountButton => '添加账号';

  @override
  String get switchAccountFailedToast => '切换失败，请重试';

  @override
  String get logoutTitle => '退出登录';

  @override
  String get logoutConfirmContent => '确定要退出登录吗？';

  @override
  String get userInfoRefreshedToast => '用户信息已刷新';

  @override
  String get userInfoRefreshFailedToast => '刷新失败，请重试';

  @override
  String userInfoRefreshFailedDetail(String detail) {
    return '刷新失败：$detail';
  }

  @override
  String get tokenUnavailableToast => '暂无可复制的令牌';

  @override
  String get tokenCopiedToast => '令牌已复制';

  @override
  String get appearanceFontMotionGroup => '字体与动效';

  @override
  String get appearanceNavigationGroup => '导航栏';

  @override
  String get appearanceIconDisplayGroup => '图标与显示';

  @override
  String get appearanceTitle => '外观';

  @override
  String get appearanceLogoChanged => '图标已更换，桌面可能稍后刷新';

  @override
  String appearanceLogoFailed(String reason) {
    return '无法更换图标：$reason';
  }

  @override
  String get appearanceLogoSaveFailed => '无法更换图标：写入本地设置失败';

  @override
  String get appearanceColorPickerHeading => '点击色盘选择一个自定义主题色';

  @override
  String get appearanceColorPickerSubheading => '拖动取色点，实时预览主题色';

  @override
  String appearanceThemeColorUpdated(String color) {
    return '主题配色已更新为 $color';
  }

  @override
  String get appearanceBottomNavLabelMode => '底部导航栏文字';

  @override
  String get appearanceBottomNavLabelModeSelectedOnly => '选中时显示';

  @override
  String get appearanceBottomNavLabelModeHidden => '不显示文字';

  @override
  String get appearanceBottomNavLabelModeAlways => '始终显示文字';

  @override
  String get appearanceFloatingNavLabelModeHint => '悬浮底栏不支持始终显示文字，已改为选中时显示';

  @override
  String get appearanceNavOrder => '导航栏顺序';

  @override
  String get appearanceNavOrderDragHint => '长按可拖放排序';

  @override
  String get appearanceNavSwipeTitle => '左右滑动切换页面';

  @override
  String get appearanceFloatingNavTitle => '悬浮导航栏';

  @override
  String get appearanceAppIcon => '应用图标';

  @override
  String get appearanceRefreshRateTitle => '屏幕刷新率';

  @override
  String get appearanceInterfaceStyle => '界面风格';

  @override
  String get appearanceInterfaceStyleDefault => '默认';

  @override
  String get appearanceInterfaceStyleInk => '漫绘';

  @override
  String get appearanceInterfaceStyleSaveFailed => '无法保存界面风格：写入本地设置失败';

  @override
  String appearanceInterfaceStyleSaveFailedDetail(String reason) {
    return '无法保存界面风格：$reason';
  }

  @override
  String get appearanceThemeMode => '主题模式';

  @override
  String get appearanceSystemMode => '系统';

  @override
  String get appearanceLightMode => '浅色';

  @override
  String get appearanceDarkMode => '深色';

  @override
  String get appearanceDarkCoverBrightness => '暗色模式封面亮度';

  @override
  String get appearanceCardShadowSize => '统一阴影大小';

  @override
  String get appearanceTextScale => '全局文字缩放';

  @override
  String get appearanceThemeStyle => '主题风格';

  @override
  String get appearanceThemeColor => '主题配色';

  @override
  String get appearanceDynamicColor => '动态颜色';

  @override
  String get appearanceAmoledDark => 'AMOLED 纯黑模式';

  @override
  String get appearanceReduceMotionTitle => '减少动画';

  @override
  String appearanceRefreshRateRequested(String rate) {
    return '已请求刷新率 $rate';
  }

  @override
  String get appearanceRefreshRateSaved => '刷新率偏好已保存';

  @override
  String get appearanceAutoSystem => '自动（跟随系统）';

  @override
  String get appearanceAutoShort => '自动';

  @override
  String appearanceAutoRefreshRate(int rate) {
    return '自动 · ${rate}Hz';
  }

  @override
  String appearanceRefreshRateCurrent(int rate) {
    return '${rate}Hz（当前）';
  }

  @override
  String get appearanceRefreshRateDesc => '实际生效取决于系统和屏幕，部分设备可能需要重启应用后完全生效。';

  @override
  String get appearanceDefaultFontRestored => '已恢复系统默认字体，重启应用后完全生效';

  @override
  String appearanceFontChanged(String font) {
    return '字体已切换为 $font';
  }

  @override
  String appearanceFontLoadFailed(String error) {
    return '加载字体失败：$error';
  }

  @override
  String get appearanceAppFont => '应用字体';

  @override
  String get appearanceDesktopFont => '系统字体';

  @override
  String get appearanceSystemDefault => '系统默认';

  @override
  String get appearanceChooseFont => '选择字体';

  @override
  String get appearanceSearchFont => '搜索字体';

  @override
  String get appearanceFontDeleteTitle => '删除字体';

  @override
  String appearanceFontDeleteContent(String fontId) {
    return '确定要删除字体 $fontId 吗？删除后将恢复为系统默认字体。';
  }

  @override
  String get appearanceFontDownloadFailed => '字体下载失败';

  @override
  String get appearanceFontDownloadTooltip => '下载字体';

  @override
  String get appearanceFontNotDownloaded => '未下载';

  @override
  String get appearanceFontDownloadTitle => '下载字体';

  @override
  String appearanceFontDownloadPrompt(String fontName) {
    return '字体 $fontName 尚未下载，是否现在下载并应用？';
  }

  @override
  String get appearanceAddCustomFont => '添加自定义字体';

  @override
  String get appearanceCustomFontNameLabel => '字体名称';

  @override
  String get appearanceCustomFontNameHint => '例如：Source Han Sans';

  @override
  String get appearanceCustomFontUrlLabel => '字体下载链接';

  @override
  String get appearanceCustomFontUrlHint => 'https://example.com/font.ttf';

  @override
  String get appearanceCustomFontInvalid => '请填写有效的字体名称和 HTTP(S) 下载链接';

  @override
  String appearanceCustomFontAdded(String fontName) {
    return '已添加字体 $fontName';
  }

  @override
  String get appearanceCustomFontBadge => '自定义';

  @override
  String get appearanceImportLocalFont => '从本地导入字体';

  @override
  String get appearanceImportFontInvalid => '无法读取该字体文件，请选择有效的 .ttf / .otf 字体';

  @override
  String appearanceImportFontFailed(String error) {
    return '导入字体失败：$error';
  }

  @override
  String get appearanceCustomFontRemoveTitle => '移除自定义字体';

  @override
  String appearanceCustomFontRemoveContent(String fontName) {
    return '确定要移除自定义字体 $fontName 吗？';
  }

  @override
  String get cacheFontSection => '字体缓存';

  @override
  String get cacheFontLabel => '下载字体';

  @override
  String get cacheFontDesc => '已下载的字体文件，删除后将恢复为系统默认字体。';

  @override
  String get cacheClearFontTitle => '清除字体缓存';

  @override
  String cacheClearFontContent(int count, String size) {
    return '确定要删除 $count 个字体文件（$size）吗？删除后将恢复为系统默认字体。';
  }

  @override
  String get cacheFontClearedToast => '字体缓存已清除';

  @override
  String cacheFontDataTarget(int count, String size) {
    return '$count 个字体文件（$size）';
  }

  @override
  String get networkTitle => '网络';

  @override
  String get networkSelectionMode => '选择模式';

  @override
  String get networkAutoTestEnabled => '定时测速并切换线路';

  @override
  String get networkAutoTestInterval => '测速间隔';

  @override
  String get networkModeRoute => '线路';

  @override
  String networkRouteLabel(int index) {
    return '线路 $index';
  }

  @override
  String get networkTestingNodes => '正在检测各节点…';

  @override
  String networkSpeedTestFailedDetail(String detail) {
    return '测速失败：$detail';
  }

  @override
  String get networkHighLatencyHint => '当前线路延迟较高';

  @override
  String get networkRateLimitMessage => '请求过于频繁，已被限速，请稍后再试';

  @override
  String networkRequestFailedCode(String code) {
    return '请求失败（code: $code）';
  }

  @override
  String get networkCopyLoginHost => '拷贝链接';

  @override
  String get networkCopyApiHost => '拷贝 API 链接';

  @override
  String get networkHotWebHost => '热辣链接';

  @override
  String get networkSystemProxyNotDetected => '系统代理：未检测到';

  @override
  String get networkManualProxyNotConfigured => '手动代理：未配置';

  @override
  String get networkOtherRouteGroup => '其他';

  @override
  String get networkProxySettings => '代理设置';

  @override
  String get networkRefreshSystemProxy => '重新检测系统代理';

  @override
  String get networkProxySystem => '系统';

  @override
  String get networkProxyManual => '手动';

  @override
  String get networkProxyDirect => '直连';

  @override
  String get networkProxyDirectActive => '直连（不使用代理）';

  @override
  String get networkProxyDirectHint => '已忽略系统代理，所有请求直接连接';

  @override
  String get networkProxyAddress => '代理地址';

  @override
  String get networkProxyAddressHint =>
      '127.0.0.1:7890 或 http://127.0.0.1:7890';

  @override
  String get networkSaveAndEnableManualProxy => '保存并启用手动代理';

  @override
  String get networkAdvancedSettings => '高级设置';

  @override
  String get networkCopyLoginDomain => '拷贝网页域名';

  @override
  String get networkHotWebDomain => '热辣网页域名';

  @override
  String get networkCopyLoginDomainHint => '拷贝账号登录接口使用的域名，登录失败时可切换重试';

  @override
  String get networkCopyLoginDomainDefault => '默认';

  @override
  String get networkCopyLoginDomainCustom => '自定义';

  @override
  String get networkCopyLoginDomainEditTitle => '修改网页域名';

  @override
  String get networkCopyLoginDomainDuplicate => '该域名已在列表中';

  @override
  String get networkCopyApiUrl => 'API URL';

  @override
  String get networkCopyAppVersion => '请求版本号';

  @override
  String get networkCopyVersionCode => 'versionCode';

  @override
  String get networkCopyAutoUpdate => '每天自动更新';

  @override
  String get networkCopyAutoUpdateNever => '尚未更新';

  @override
  String networkCopyAutoUpdateLast(String time) {
    return '上次更新：$time';
  }

  @override
  String get networkFill => '填充';

  @override
  String get networkAverageTesting => '平均：检测中';

  @override
  String get networkAverageTimeout => '平均：超时';

  @override
  String networkAverageLatency(int milliseconds) {
    return '平均：$milliseconds ms';
  }

  @override
  String networkNodeLabel(int index) {
    return '节点 $index';
  }

  @override
  String get networkTesting => '检测中';

  @override
  String get networkTimeout => '超时';

  @override
  String get networkNoSystemProxyDetected => '未检测到系统代理';

  @override
  String networkSystemProxyDetected(String proxy) {
    return '已检测到 $proxy';
  }

  @override
  String get networkCopyAdvancedSaved => '已保存 COPY 高级设置';

  @override
  String get networkCopyAdvancedReset => '已重置 COPY 高级设置';

  @override
  String networkCopyAutoFilled(String apiHost, String version) {
    return '已自动填充 COPY API 地址：$apiHost，版本号：$version';
  }

  @override
  String get networkCopyFillIncomplete => '远程配置不完整，缺失或无效的字段已保留原值';

  @override
  String networkAutoFillFailed(String error) {
    return '自动填充失败：$error';
  }

  @override
  String get networkInvalidProxyAddress => '请输入有效的代理地址，例如 127.0.0.1:7890';

  @override
  String networkProxyEnabled(String proxy) {
    return '已启用 $proxy';
  }

  @override
  String get networkStatusGood => '网络通畅';

  @override
  String networkStatusGoodHint(int ms) {
    return '当前最佳延迟 $ms ms，状态良好';
  }

  @override
  String get networkStatusGoodFallback => '连接正常，状态良好';

  @override
  String get networkStatusWarn => '延迟偏高';

  @override
  String networkStatusWarnHint(int ms) {
    return '当前延迟约 $ms ms';
  }

  @override
  String get networkStatusBad => '连接异常';

  @override
  String get networkStatusBusy => '正在检测';

  @override
  String get networkStatusUnknown => '尚未检测';

  @override
  String get networkStatusUnknownHint => '点击下方按钮测速，了解各节点延迟';

  @override
  String get networkTestLatencyShort => '测速';

  @override
  String get networkModeFixedNodeShort => '节点';

  @override
  String get networkCurrentInUse => '使用中';

  @override
  String get networkNodesSectionTitle => '线路与节点';

  @override
  String get aiConfigTitle => 'AI配置';

  @override
  String get aiConfigNewChat => '新对话';

  @override
  String get aiConfigProvidersTitle => 'AI 供应商';

  @override
  String get aiConfigAdd => '新增';

  @override
  String aiConfigProviderSummary(int count, String format, String baseUrl) {
    return '$count 个模型 · $format\n$baseUrl';
  }

  @override
  String get aiConfigEdit => '编辑';

  @override
  String get aiConfigCustomProvider => '自定义供应商';

  @override
  String get aiConfigZhipuName => '智谱清言';

  @override
  String get aiConfigAddModel => '添加模型';

  @override
  String get aiConfigModelIdLabel => '模型 ID';

  @override
  String get aiConfigFillBaseUrlAndApiKey => '请先填写 Base URL 和 API Key';

  @override
  String aiConfigFetchModelsFailed(String error) {
    return '获取模型失败：$error';
  }

  @override
  String get aiConfigNoAvailableModels => '未获取到可用模型';

  @override
  String get aiConfigSearchModel => '搜索模型';

  @override
  String get aiConfigAddSelected => '添加所选';

  @override
  String get aiConfigAddProvider => '新增供应商';

  @override
  String get aiConfigEditProvider => '编辑供应商';

  @override
  String get aiConfigProviderNameLabel => '供应商名称';

  @override
  String get aiConfigCustomNameLabel => '自定义名称';

  @override
  String get aiConfigCustomNameHint => 'OpenAI / One API / 自定义';

  @override
  String get aiConfigApiFormatLabel => '接口格式';

  @override
  String get aiConfigDefaultModelLabel => '默认模型';

  @override
  String get aiConfigNoSelection => '未选择';

  @override
  String get aiConfigFetch => '获取模型';

  @override
  String get aiConfigClear => '清空';

  @override
  String get aiConfigGetZhipuApiKey => '获取智谱 API 密钥';

  @override
  String get aiConfigAgnesName => 'Agnes';

  @override
  String get aiConfigGetAgnesApiKey => '获取 Agnes API 密钥';

  @override
  String get aiConfigProviderSaved => '供应商已保存';

  @override
  String get aiConfigConfigureBaseUrlAndApiKey => '请先配置 Base URL 和 API 密钥';

  @override
  String get aiConfigModelReturnedEmpty => '(模型未返回内容)';

  @override
  String aiConfigRequestFailed(String error) {
    return '请求失败：$error';
  }

  @override
  String aiConfigPartialResponseError(String content, String error) {
    return '$content\n\n[出错：$error]';
  }

  @override
  String get aiConfigSessionHistory => '会话历史';

  @override
  String get aiConfigNewSession => '新会话';

  @override
  String get aiConfigNoSessionHistory => '暂无历史会话';

  @override
  String aiConfigMessageCount(int count) {
    return '$count 条消息';
  }

  @override
  String get aiConfigDeleteSession => '删除会话';

  @override
  String get aiConfigClearSessions => '清空会话';

  @override
  String get aiConfigProviderConfig => '接口配置';

  @override
  String get aiConfigClearChat => '清空对话';

  @override
  String get aiConfigInputHint => '说点什么…';

  @override
  String get aiConfigSend => '发送';

  @override
  String get aiConfigReadyEmptyHint => '配置AI后可以在章节评论中用于总结评论和屏蔽剧透';

  @override
  String get aiConfigSetupEmptyHint => '先在右上角配置接口';

  @override
  String get aiLegacyDefaultPromptBasic =>
      '先梳理评论区的主流声音、分歧点、大家吐槽/夸赞的核心内容；之后直抒胸臆，大胆表达你的立场，好坏直接点明，不中和、不打太极；绝对不要虚构漫画剧情，所有内容都基于现有评论；语言干练接地气，用 Markdown 输出一份犀利总结，类似下面的格式：\n### 大家在聊什么 （不超过7项，取多数人讨论的，每一项字数保持在25字以内）\n- 很多人都表示...\n- 有些人觉得...\n- 个别人认为...\n### 我的评论\n（发表你的评论，简短10-20字左右，不要附和他人观点，不是对其他人的看法，而是直接说你自己的看法或吐槽，表现得自然一点）';

  @override
  String get aiDefaultPromptBasic =>
      '先梳理评论区的主流声音、分歧点、大家吐槽/夸赞的核心内容；之后直抒胸臆，大胆表达你的立场，好坏直接点明，不中和、不打太极；绝对不要虚构漫画剧情，所有内容都基于现有评论；语言干练接地气，用 Markdown 输出一份犀利总结，类似下面的格式：\n### 大家在聊什么 （不超过7项，取多数人讨论的，每一项字数保持在25字以内）\n- 角色A做了什么...\n- 很多人吐槽...\n- xxxx...\n### 我的评论\n（发表你的评论，简短10-20字左右，不要附和他人观点，不是对其他人的看法，而是直接说你自己的看法或吐槽，表现得自然一点）';

  @override
  String get aiSpoilerAnalysisPromptAppendix =>
      '【剧透分析附加要求】\n用户已开启剧透分析。请在遵循上方提示词的基础上，额外满足以下要求：\n- 正文总结中不要复述、描述、暗示或概括任何剧透内容；\n- 可以输出 **剧透警告**，但仅当存在剧透评论时才输出此段，且只能写\"本章评论中有 N（这个N是剧透的数量） 处涉及剧透，已遮罩\"这一句，绝对不要描述、暗示或概括任何剧情/转折/结局；如果没有任何剧透评论则整段省略。\n\n【剧透的判定标准 · 非常重要】\n只有同时满足以下全部条件的评论才应标记为剧透：\n- 明确透露（包含猜测，有些用户会通过猜测进行剧透）了尚未在当前章节及之前出场过的剧情走向、角色命运（死亡、复活、背叛等）或结局结果；\n- 普通的感想（如\"太好看了\"\"画风不错\"）、角色喜爱（如\"XX好帅\"）、对已发生情节的正常讨论、对后续的模糊期待（如\"期待下一话\"）【不算】剧透；\n【机读输出】用户消息中每条评论开头都是它的数字 id（形如 \"81216. xxx: ...\"）。在整篇输出的最末尾追加一个 fenced code block（用三个反引号包裹），里面只放一个 JSON 数字数组，列出【高度剧透嫌疑】的评论 id：\n```\n[81216, 81230]\n```\n如果没有任何高度剧透的评论，依然必须输出该代码块，数组为空：\n```\n[]\n```\n硬性要求：\n1) 必须是整篇输出的最后一段，下面不要再写任何字；\n2) 必须用三个反引号包裹（语言标识写不写都行）；\n3) 中括号里只能有数字和英文逗号，不要写解释、不要带 id= 前缀；\n4) 哪怕没有剧透也要写空数组 []，不能省略整个代码块；\n';

  @override
  String get aiPromptBasicName => '基础提示词';

  @override
  String get noticeCenterTitle => '通知中心';

  @override
  String get downloadCenterTitle => '下载中心';

  @override
  String get browseHistoryTitle => '浏览记录';

  @override
  String get bookmarksTitle => '书签';

  @override
  String get sideNavBrowseLabel => '浏览';

  @override
  String get sideNavDownloadLabel => '下载';

  @override
  String bookmarksTabClearContent(String type) {
    return '确定清空所有$type书签？';
  }

  @override
  String get novelBookmarksEmptySubtitle => '阅读轻小说时，点击工具栏右上角添加书签';

  @override
  String get bookmarksLoadFailed => '书签加载失败，请重试';

  @override
  String bookmarksUpdateFailedDetail(String detail) {
    return '书签保存失败：$detail';
  }

  @override
  String get bookmarksSearchHint => '搜索书名或章节';

  @override
  String get bookmarksSearchEmpty => '没有找到相关书签，试试其他关键词';

  @override
  String get statsTitle => '阅读统计';

  @override
  String continueReadingPageLabel(int page) {
    return '第 $page 页';
  }

  @override
  String get continueReadingChapterFallback => '未知章节';

  @override
  String get statsEnableTitle => '阅读统计';

  @override
  String get statsEnableButton => '开启';

  @override
  String get statsDisableButton => '统计功能';

  @override
  String get statsRecordComics => '读过的漫画与轻小说数量';

  @override
  String get statsRecordChapters => '读过的章节与小说卷数';

  @override
  String get statsRecordPages => '漫画阅读页数与小说阅读字数';

  @override
  String get statsRecordTags => '常看类型';

  @override
  String get statsRecordHeatmap => '每日阅读活跃度热力图';

  @override
  String get statsPrivacyNote => '数据仅保存在本地，不上传服务器，可随时关闭或清除。';

  @override
  String get statsComicsRead => '漫画';

  @override
  String get statsNovelsRead => '小说';

  @override
  String get statsNovelVolumesRead => '卷数';

  @override
  String get statsNovelWordsRead => '字数';

  @override
  String get statsNovelChartStyleBarDesc => '按天展示两周阅读字数';

  @override
  String get statsVisibilityHint => '仅隐藏此类统计，不停止记录';

  @override
  String get statsKeepAtLeastOneType => '至少显示一类统计';

  @override
  String statsClearTypeConfirmTitle(String type) {
    return '清除$type阅读统计？';
  }

  @override
  String statsClearTypeConfirmContent(String type) {
    return '将删除全部$type阅读统计，不影响另一类统计，此操作不可恢复。';
  }

  @override
  String get statsAccuracyHint => '统计数据供参考，并非精确数据';

  @override
  String statsNovelWordsOnDate(int count) {
    return '$count 字';
  }

  @override
  String get statsChaptersRead => '章节';

  @override
  String get statsPagesRead => '页数';

  @override
  String get statsTopTags => '常看类型';

  @override
  String get statsNoTags => '暂无标签数据';

  @override
  String get statsActivityHeatmap => '阅读活跃度';

  @override
  String get statsHeatmapLess => '少';

  @override
  String get statsHeatmapMore => '多';

  @override
  String get statsHeatmapWeekdayMon => '一';

  @override
  String get statsHeatmapWeekdayWed => '三';

  @override
  String get statsHeatmapWeekdayFri => '五';

  @override
  String statsRecordingSince(String date) {
    return '开始于 $date';
  }

  @override
  String statsPagesOnDate(int count) {
    return '$count 页';
  }

  @override
  String get statsBarChartWeekdayMon => '一';

  @override
  String get statsBarChartWeekdayTue => '二';

  @override
  String get statsBarChartWeekdayWed => '三';

  @override
  String get statsBarChartWeekdayThu => '四';

  @override
  String get statsBarChartWeekdayFri => '五';

  @override
  String get statsBarChartWeekdaySat => '六';

  @override
  String get statsBarChartWeekdaySun => '日';

  @override
  String get statsChartStyle => '图表样式';

  @override
  String get statsChartStyleHeatmap => '热力图';

  @override
  String get statsChartStyleHeatmapDesc => '按周展示近一年阅读活跃度';

  @override
  String get statsChartStyleBar => '条形图';

  @override
  String get statsChartStyleBarDesc => '按天展示两周阅读页数';

  @override
  String get statsShowSections => '显示组件';

  @override
  String get statsDragToReorder => '长按拖动排序';

  @override
  String get statsSectionOverview => '概览';

  @override
  String get statsSectionTags => '常看类型';

  @override
  String get statsSectionActivity => '阅读活跃度';

  @override
  String get statsKeepAtLeastOne => '至少保留一个组件';

  @override
  String get statsClearButton => '清除';

  @override
  String get statsClearConfirmTitle => '清除阅读统计？';

  @override
  String get statsClearConfirmContent => '将删除全部阅读统计数据，此操作不可恢复。';

  @override
  String get statsSettings => '阅读统计设置';

  @override
  String get bookmarkAdd => '添加书签';

  @override
  String get bookmarkRemove => '取消书签';

  @override
  String get bookmarkAdded => '已添加书签';

  @override
  String get bookmarkRemoved => '已取消书签';

  @override
  String bookmarkRemoveGroupContent(int count) {
    return '该作品有 $count 条书签，取消书签会一并删除。';
  }

  @override
  String bookmarkPage(int page) {
    return '第 $page 页';
  }

  @override
  String get bookmarkDeleted => '已删除书签';

  @override
  String get bookmarkUndo => '撤销';

  @override
  String bookmarksCount(int count) {
    return '$count 条书签';
  }

  @override
  String get bookmarksEmptyTitle => '还没有书签';

  @override
  String get bookmarksEmptySubtitle => '阅读时点右上角书签即可标记';

  @override
  String get bookmarksClearTitle => '清空书签';

  @override
  String bookmarksGroupDeleted(int count) {
    return '已删除 $count 条书签';
  }

  @override
  String get bookmarksSwipeHint => '左滑书签组可置顶或删除，左滑单条书签直接删除';

  @override
  String get bookmarkGroupPin => '置顶';

  @override
  String get bookmarkGroupUnpin => '取消置顶';

  @override
  String get bookmarkGroupPinned => '已置顶';

  @override
  String get aboutTitle => '关于';

  @override
  String get aboutBrandTagline => '一个开源免费的漫画阅读软件';

  @override
  String get notLoggedInTitle => '未登录';

  @override
  String get refreshUserButton => '刷新用户';

  @override
  String get copyTokenButton => '复制令牌';

  @override
  String get appDisclaimerIntro => '请在使用本应用前仔细阅读以下声明：';

  @override
  String get appDisclaimerItem1 =>
      '本应用（以下简称\"本软件\"）系独立开发的非官方第三方客户端，与任何内容平台、出版商或权利人均无隶属、合作或代理关系。';

  @override
  String get appDisclaimerItem2 =>
      '本软件不生产、上传、存储、编辑、修改、推荐或预先审查任何具体内容。所有内容均来源于第三方平台公开接口或可访问资源，其合法性、准确性、完整性及合规性由相应内容提供方独立负责。';

  @override
  String get appDisclaimerItem3 =>
      '本软件所展示的内容可能包含成人向、暴力、恐怖或其他不适宜未成年人浏览的信息。您确认您已年满 18 周岁，且您所在地法律法规允许您访问此类内容。如您不符合前述条件，请立即停止使用并卸载本软件。';

  @override
  String get appDisclaimerItem4 =>
      '您应自行判断所浏览内容是否适合，并确保您的使用行为完全符合您所在地现行有效的法律法规。因您使用本软件而产生的一切法律后果由您自行承担。';

  @override
  String get appDisclaimerItem5 =>
      '如任何第三方内容涉嫌侵犯他人合法权益或违反法律法规，权利人可通过本软件提供的联系方式向开发者发送有效通知，开发者将在合理期限内核实并采取必要措施。';

  @override
  String get appDisclaimerItem6 =>
      '本软件按\"现状\"提供，开发者不对其功能性、可用性、准确性或可靠性作出任何明示或默示的保证。在任何情况下，开发者均不对因使用或无法使用本软件而产生的任何直接、间接、附带、特殊或后果性损害承担责任。';

  @override
  String get profileUsernamePasswordRequired => '请输入用户名和密码';

  @override
  String profileLoginFailedDetail(String detail) {
    return '登录失败：$detail';
  }

  @override
  String get profileLoginIpBlockedHint => '当前 IP 被封禁，请更换网络环境或代理节点后重试';

  @override
  String get profileTokenRequired => '请输入令牌';

  @override
  String get profileLoginTitle => '登录';

  @override
  String get profileTokenLoginEntry => '令牌登录';

  @override
  String get copyAccountChannelWebApi => '网页接口';

  @override
  String get copyAccountChannelWeb => '网页';

  @override
  String get copyAccountChannelApp => 'App接口';

  @override
  String copyAccountInterfaceLoginFailed(String detail) {
    return '登录失败：$detail';
  }

  @override
  String get profileWebLoginPageTitle => '官网登录';

  @override
  String get profileWebLoginHint => '在应用内打开拷贝官网登录页并自动填入账号密码，由网页完成登录后自动回填。';

  @override
  String get profileWebLoginCompleting => '已获取登录信息，正在验证…';

  @override
  String get profileWebLoginFailed => '官网登录失败';

  @override
  String profileCopyAutoLoginRejected(String detail) {
    return '登录被拒绝：$detail';
  }

  @override
  String get profileUsernameLabel => '用户名';

  @override
  String get profilePasswordLabel => '密码';

  @override
  String get profileTokenLabel => '令牌 (Token)';

  @override
  String get profileTokenHint => '粘贴你的登录令牌';

  @override
  String get profileRememberAccountLabel => '记住账号';

  @override
  String get profileLoginButton => '登录';

  @override
  String get profileRegisterButton => '注册';

  @override
  String get profileRegisterHotMangaAccountButton => '注册热辣漫画账号';

  @override
  String get profileRegisterSuccessLoginToast => '注册成功，请登录';

  @override
  String get profileRegisterInfoRequired => '请填写完整注册信息';

  @override
  String get profilePasswordMismatch => '两次输入的密码不一致';

  @override
  String get profileSecurityQuestionRequired => '请选择安全问题';

  @override
  String get profileRegisterFailed => '注册失败';

  @override
  String get profileConfirmPasswordLabel => '确认密码';

  @override
  String get profileSecurityQuestionLabel => '账号安全问题';

  @override
  String get profileSecurityAnswerLabel => '安全问题答案';

  @override
  String get profileSecurityAnswerHelper => '用于找回密码的密保，随意填写并记住即可';

  @override
  String get profileReloadSecurityQuestionsButton => '重新加载安全问题';

  @override
  String get profileOpenOfficialRegisterFailed => '无法打开官网注册页';

  @override
  String get loginGoOfficialRegister => '前往官网注册账号';

  @override
  String get aboutMirrorPrefixTitle => '设置镜像源';

  @override
  String get aboutMirrorPrefixLabel => '镜像源地址';

  @override
  String get aboutMirrorPrefixHelper => '留空将恢复默认镜像源';

  @override
  String get aboutInvalidMirrorPrefix => '请输入有效的 http(s) 地址';

  @override
  String get aboutRestoreDefaultButton => '重置';

  @override
  String get aboutSaveButton => '保存';

  @override
  String get aboutMirrorPrefixSavedToast => '镜像源已保存';

  @override
  String get aboutStableChannelShort => '稳定版';

  @override
  String get aboutBetaChannelConfirmTitle => '是否切换?';

  @override
  String get aboutBetaChannelNote => '预览版更新更快，问题也可能更多';

  @override
  String get aboutBetaChannelArm64Only => '仅限 Android arm64 设备。';

  @override
  String aboutBetaChannelDevice(String os, String arch) {
    return '当前设备：$os $arch。';
  }

  @override
  String get aboutWebsiteLabel => '官网';

  @override
  String get aboutRepositoryLabel => '源代码';

  @override
  String get aboutOpenLinkFailed => '无法打开链接，请稍后重试';

  @override
  String get aboutFeedbackLabel => '反馈';

  @override
  String get aboutQqChannelLabel => '频道';

  @override
  String get aboutCheckUpdateTitle => '检查更新';

  @override
  String get aboutAutoCheckUpdateTitle => '自动检查更新';

  @override
  String get updateCheckNever => '从不检查';

  @override
  String get updateCheckStartup => '启动时检查';

  @override
  String get updateCheckDaily => '每天一次';

  @override
  String get updateCheckWeekly => '每周一次';

  @override
  String get updateCheckMonthly => '每月一次';

  @override
  String get aboutLogTitle => '日志';

  @override
  String get aboutLicenseTitle => '开源许可';

  @override
  String get licenseMitSummary => '本项目采用 MIT 开源许可证';

  @override
  String get licenseThirdPartyTitle => '第三方依赖';

  @override
  String get licenseFontsTitle => '字体';

  @override
  String get licenseThirdPartyEmpty => '未收集到第三方许可';

  @override
  String licenseCount(int count) {
    return '$count 份许可';
  }

  @override
  String get cacheDeleteEntryTitle => '删除缓存项';

  @override
  String cacheDeleteEntryContent(String key) {
    return '确定要删除 $key 吗？此操作不可恢复。';
  }

  @override
  String cacheEntryDeletedToast(String key) {
    return '已删除 $key';
  }

  @override
  String cacheDeleteFailedToast(String error) {
    return '删除失败：$error';
  }

  @override
  String cacheLocalDataTarget(int count) {
    return '$count 项本地数据';
  }

  @override
  String cacheImageDataTarget(int count, String size) {
    return '$count 个图片缓存（$size）';
  }

  @override
  String get cacheDeleteSelectedTitle => '删除选中缓存';

  @override
  String cacheDeleteSelectedContent(String targets) {
    return '确定要删除选中卡片中的 $targets 吗？此操作不可恢复。';
  }

  @override
  String get cacheSelectedDeletedToast => '已删除选中缓存';

  @override
  String get cacheNoImageCacheToClear => '暂无可清理的图片缓存';

  @override
  String get cacheClearImageCacheTitle => '清空图片缓存';

  @override
  String cacheClearImageCacheContent(String label, int fileCount, String size) {
    return '确定要清空 $label 吗？将删除 $fileCount 个文件，释放约 $size。';
  }

  @override
  String get cacheClearButton => '清空';

  @override
  String cacheClearDataSectionContent(String sectionLabel) {
    return '确定要清空 $sectionLabel 中的所有数据吗？';
  }

  @override
  String cacheImageCacheClearedToast(String label) {
    return '已清空 $label';
  }

  @override
  String cacheCleanFailedToast(String error) {
    return '清理失败：$error';
  }

  @override
  String get cacheReaderImageLabel => '漫画阅读器';

  @override
  String get cacheReaderImageDesc => '漫画章节图片缓存。再次打开读过的章节时，图片会优先从这里读取。';

  @override
  String get cacheNovelIllustrationLabel => '小说插图';

  @override
  String get cacheNovelIllustrationDesc => '看过的小说插图缓存 7 天，重开时优先读取。清理不影响已下载的卷。';

  @override
  String get cacheDefaultImageLabel => '封面与头像';

  @override
  String get cacheDefaultImageDesc => '封面、头像等 CachedNetworkImage 默认使用的图片缓存。';

  @override
  String get commentSettingsEditBuiltInPromptTitle => '编辑内置提示词';

  @override
  String get commentSettingsEditPromptTitle => '编辑提示词';

  @override
  String get commentSettingsAddPromptTitle => '添加提示词';

  @override
  String get commentSettingsNameLabel => '名称';

  @override
  String get commentSettingsPromptLabel => '提示词';

  @override
  String get commentSettingsResetButton => '重置';

  @override
  String get commentSettingsSaveButton => '保存';

  @override
  String get commentSettingsAddButton => '添加';

  @override
  String get commentSettingsTitle => '评论区设置';

  @override
  String get commentSettingsLayoutSection => '布局';

  @override
  String get commentSettingsCompactLayout => '紧凑布局';

  @override
  String get commentSettingsListLayout => '列表布局';

  @override
  String get commentSettingsShowAvatar => '显示头像';

  @override
  String get commentSettingsShowUserName => '显示用户名';

  @override
  String get commentSettingsShowCommentTime => '显示评论时间';

  @override
  String get commentSettingsPreloadTitle => '预加载评论';

  @override
  String get commentSettingsPreloadDesc => '进入章节时提前加载评论并显示数量';

  @override
  String get commentSettingsDisplaySection => '评论区布局';

  @override
  String get commentSettingsLoadingSection => '加载';

  @override
  String get commentSettingsFilteringSection => '屏蔽';

  @override
  String commentSettingsInitialCountTitle(int count) {
    return '初始加载$count条评论';
  }

  @override
  String get commentSettingsFontSizeTitle => '评论内容字体大小';

  @override
  String get chapterCommentsNoSummaryComments => '当前没有可总结的评论';

  @override
  String get chapterCommentsEnableAiSummaryFirst => '请先在评论区设置中启用 AI 总结';

  @override
  String chapterCommentsPromptComicLine(String comicName) {
    return '漫画：$comicName\n';
  }

  @override
  String chapterCommentsPromptUser(
    String comicLine,
    String chapterName,
    int count,
    String snippets,
  ) {
    return '$comicLine章节：$chapterName\n共 $count 条不同评论（相同内容已合并）。每条行首数字为该评论的 id：\n\n$snippets';
  }

  @override
  String chapterCommentsMergedSnippet(int id, int count, String text) {
    return '$id. [$count人] $text\n';
  }

  @override
  String chapterCommentsSingleSnippet(int id, String userName, String text) {
    return '$id. $userName: $text\n';
  }

  @override
  String chapterCommentsSnippetsTruncated(int count) {
    return '…（已截断，共 $count 条不同评论）';
  }

  @override
  String get chapterCommentsDioException => 'Dio 异常';

  @override
  String get chapterCommentsCopyLog => '复制日志';

  @override
  String get chapterCommentsLoginRequiredToPost => '请先登录后再发表评论';

  @override
  String get chapterCommentsLengthRange => '评论字数需在 3-200 之间';

  @override
  String get chapterCommentsPosted => '评论已发布';

  @override
  String get chapterCommentsPostTitle => '发表评论';

  @override
  String get chapterCommentsPostHint => '吐槽一下';

  @override
  String get chapterCommentsLengthHelper => '评论字数 3-200';

  @override
  String get chapterCommentsLogCopied => '日志已复制';

  @override
  String get chapterCommentsPublish => '发布';

  @override
  String get chapterCommentsActionTitle => '评论操作';

  @override
  String get chapterCommentsPlusOneSubtitle => '发送一条相同评论';

  @override
  String get chapterCommentsBlockUser => '屏蔽用户';

  @override
  String chapterCommentsHideUserComments(String userName) {
    return '隐藏 $userName 的评论';
  }

  @override
  String get chapterCommentsCopied => '已复制';

  @override
  String get chapterCommentsUserBlocked => '已屏蔽该用户';

  @override
  String get chapterCommentsBlockUnnamedConfirm => '确定屏蔽该用户吗？屏蔽后将不再显示其评论。';

  @override
  String chapterCommentsBlockNamedConfirm(String name) {
    return '确定屏蔽「$name」吗？屏蔽后将不再显示其评论。\n可在评论区设置 → 黑名单中解除。';
  }

  @override
  String get chapterCommentsNoRemindAgain => '不再提醒';

  @override
  String get chapterCommentsBlock => '屏蔽';

  @override
  String get chapterCommentsPlusOneLengthInvalid => '评论字数需在 3-200 之间，无法 +1';

  @override
  String get chapterCommentsPlusOneSent => '+1 已发送';

  @override
  String get chapterCommentsPostFailed => '发表评论失败';

  @override
  String get chapterCommentsTitle => '章节评论';

  @override
  String get chapterCommentsAiSummaryTooltip => 'AI 总结评论';

  @override
  String get chapterCommentsRegenerateAiSummaryTooltip => '重新生成 AI 总结';

  @override
  String chapterCommentsTotalCount(int count) {
    return '$count 条';
  }

  @override
  String chapterCommentsCountWithBlocked(int shown, int total, int blocked) {
    return '$shown/$total|$blocked';
  }

  @override
  String get chapterCommentsComment => '评论';

  @override
  String get chapterCommentsCatalog => '目录';

  @override
  String get chapterCommentsNext => '下一话';

  @override
  String get chapterCommentsLoadFailed => '评论加载失败';

  @override
  String get chapterCommentsEmptyTitle => '还没有评论';

  @override
  String get chapterCommentsEmptySubtitle => '这个章节暂时没人发言';

  @override
  String get chapterCommentsSwitchModel => '切换模型';

  @override
  String get chapterCommentsCannotSwitchModelGenerating => '生成中无法切换模型';

  @override
  String chapterCommentsModelSummary(String model) {
    return '$model 总结';
  }

  @override
  String chapterCommentsActiveModel(String provider, String model) {
    return '当前模型：$provider / $model';
  }

  @override
  String get chapterCommentsReasoning => '思考过程';

  @override
  String get chapterCommentsGenerating => '正在生成中…';

  @override
  String get chapterCommentsCollapse => '收起';

  @override
  String get chapterCommentsExpand => '展开';

  @override
  String chapterCommentsSummaryFailed(String error) {
    return '生成失败：$error';
  }

  @override
  String get chapterCommentsStop => '停止';

  @override
  String get chapterCommentsRegenerate => '重新生成';

  @override
  String get chapterCommentsClearSummary => '清除总结';

  @override
  String get comicCommentTitle => '漫画评论';

  @override
  String get comicCommentSettingsTooltip => '评论设置';

  @override
  String get comicCommentLoadFailed => '评论加载失败';

  @override
  String get comicCommentEmptySubtitle => '这部漫画暂时没人发言';

  @override
  String get comicCommentCollapseReplies => '收起回复';

  @override
  String comicCommentExpandReplies(int count) {
    return '展开 $count 条回复';
  }

  @override
  String get comicCommentReplyLoadFailed => '回复加载失败';

  @override
  String get comicCommentEmptyReplies => '暂无可显示的回复';

  @override
  String get comicCommentRetryLoadMoreReplies => '重试加载更多回复';

  @override
  String comicCommentLoadMoreReplies(int loaded, int total) {
    return '加载更多回复 ($loaded/$total)';
  }

  @override
  String get comicCommentCopied => '评论已复制';

  @override
  String comicCommentBlockNamedConfirm(String name) {
    return '确定屏蔽「$name」吗？屏蔽后将不再显示其评论。\n可在黑名单中解除。';
  }

  @override
  String comicCommentReplyTitle(String userName) {
    return '回复 $userName';
  }

  @override
  String comicCommentReplyHint(String userName) {
    return '回复 $userName…';
  }

  @override
  String get comicCommentPostHint => '说点什么…';

  @override
  String get comicCommentReplyPosted => '回复已发布';

  @override
  String get comicCommentReplyButton => '回复';

  @override
  String get comicCommentExpandFullText => '展开全文';

  @override
  String get readerTapRegionsTitle => '点击区域';

  @override
  String get readerTapActionNone => '无动作';

  @override
  String get readerTapActionToolbar => '显示／隐藏工具栏';

  @override
  String get readerTapActionBackward => '上一页';

  @override
  String get readerTapActionForward => '下一页';

  @override
  String get readerTapActionPreviousChapter => '上一话';

  @override
  String get readerTapActionNextChapter => '下一话';

  @override
  String get readerTapSplitHorizontal => '横切';

  @override
  String get readerTapSplitVertical => '竖切';

  @override
  String get readerTapPresetVerticalThirds => '竖切三等分';

  @override
  String get readerTapPresetHorizontalThirds => '横切三等分';

  @override
  String get readerTapPresetGrid => '九宫格';

  @override
  String get readerTapDeleteRegion => '删除';

  @override
  String get readerTapDeleteUnavailable => '选中区域后可删除；最后一个区域或同级邻区已细分时不能删除';

  @override
  String get readerTapSave => '保存';

  @override
  String get readerTapRestoreDefault => '恢复默认';

  @override
  String get readerTapRestoreDefaultQuestion => '恢复当前模式的默认点击区域？';

  @override
  String get readerTapChooseAction => '区域动作';

  @override
  String readerTapRegionNumber(int number) {
    return '区域 $number';
  }

  @override
  String get readerTapFullCanvas => '全屏画布';

  @override
  String get readerTapShowTools => '显示工具栏（可拖动）';

  @override
  String get readerTapToolbarRequired => '每种模式至少保留一个显示／隐藏工具栏的区域';

  @override
  String get readerTapDiscardQuestion => '放弃未保存的点击区域修改？';

  @override
  String readerTapSaveFailed(String error) {
    return '保存失败：$error';
  }

  @override
  String readerTapActionFailed(String error) {
    return '操作失败：$error';
  }

  @override
  String get readerSettingsTitle => '阅读设置';

  @override
  String get readerScrollMode => '滚动';

  @override
  String get readerPageMode => '翻页';

  @override
  String get readerLeftToRight => '左到右';

  @override
  String get readerRightToLeft => '右到左';

  @override
  String get readerTopToBottom => '上到下';

  @override
  String get readerImageGap => '图片间距';

  @override
  String get readerContinuousReading => '连续阅读';

  @override
  String get readerContinuousReadingDesc => '到末页后直接拼接下一话，上滑到顶拼接上一话，不重新加载';

  @override
  String get readerHorizontalImageScale => '横向图片大小';

  @override
  String get readerDesktopScrollWidth => '漫画列宽';

  @override
  String get readerDesktopPageScale => '翻页画面大小';

  @override
  String get readerDesktopFollowWindow => '跟随窗口';

  @override
  String get readerDesktopSizeReset => '恢复默认';

  @override
  String readerImageSizeSaveFailed(String error) {
    return '保存画面大小失败：$error';
  }

  @override
  String get readerAutoScroll => '自动滚动';

  @override
  String get readerAutoScrollDesc => '开启后在导航栏显示自动滚动按钮';

  @override
  String get readerAutoScrollDistance => '滚动幅度';

  @override
  String get readerAutoScrollPause => '停顿时长';

  @override
  String readerSeconds(String seconds) {
    return '$seconds 秒';
  }

  @override
  String get readerAutoResume => '自动恢复';

  @override
  String get readerAutoResumeDesc => '一段时间无动作后自动恢复滚动';

  @override
  String get readerAutoResumeDelay => '恢复延迟';

  @override
  String get readerPageSection => '翻页';

  @override
  String get readerVolumeKeyPageTurn => '音量键翻页';

  @override
  String get readerVolumeKeyPageTurnDesc => '音量+上一页，音量-下一页';

  @override
  String get readerInstantPageTurn => '无动画翻页';

  @override
  String get readerDoublePage => '双页模式';

  @override
  String get readerDoublePageCoverAlone => '首页单独显示';

  @override
  String get readerNextPageLandscapeHint => '下一页是横图';

  @override
  String get readerLongPressZoom => '长按缩放';

  @override
  String get readerLongPressZoomDesc => '长按图片放大，按住移动可查看细节，松手恢复';

  @override
  String get readerLongPressZoomPanSensitivity => '拖动灵敏度';

  @override
  String get readerLongPressZoomHoldDuration => '触发时长';

  @override
  String get readerDoubleTapViewer => '双击进入查看器模式';

  @override
  String get readerStatusOverlay => '状态显示';

  @override
  String get readerStatusTime => '时间';

  @override
  String get readerStatusNetwork => '网络';

  @override
  String get readerStatusBattery => '电量';

  @override
  String get readerStatusChapter => '章节名';

  @override
  String get readerStatusPage => '页码';

  @override
  String get readerStatusProgress => '进度';

  @override
  String get readerStatusFps => '帧率';

  @override
  String get readerStatusOverlayPosition => '显示位置';

  @override
  String get readerStatusOverlayTopLeft => '左上';

  @override
  String get readerStatusOverlayTopCenter => '顶部中间';

  @override
  String get readerStatusOverlayTopRight => '右上';

  @override
  String get readerStatusOverlayBottomRight => '右下';

  @override
  String get readerStatusOverlayBottomCenter => '底部中间';

  @override
  String get readerStatusOverlayBottomLeft => '左下';

  @override
  String get readerStatusOverlayOpacity => '背景不透明度';

  @override
  String get readerStatusOverlayForeground => '前景色';

  @override
  String get readerStatusOverlayBackground => '背景色';

  @override
  String get readerStatusOverlayFollowTheme => '跟随阅读主题';

  @override
  String get readerStatusOverlayDefaultColor => '默认';

  @override
  String get readerStatusOverlayColorPicker => '选择颜色';

  @override
  String get readerDimming => '降低亮度';

  @override
  String get readerImageLoadingSection => '图片加载';

  @override
  String get readerTimeout => '超时时间';

  @override
  String get readerTimeoutDesc => '设置太小可能导致图片加载失败，太大可能导致长时间转圈';

  @override
  String readerRecentLoadStats(int count, String seconds) {
    return '最近10分钟内加载了 $count 张，平均 $seconds s';
  }

  @override
  String get readerRetryCount => '重试次数';

  @override
  String get offButton => '关闭';

  @override
  String readerTimes(int count) {
    return '$count 次';
  }

  @override
  String get browseHistoryClearTitle => '清空浏览记录';

  @override
  String browseHistoryClearContent(String mode) {
    return '确定要清空所有$mode浏览记录吗？此操作不可撤销。';
  }

  @override
  String browseHistoryCleared(String mode) {
    return '已清空$mode浏览记录';
  }

  @override
  String browseHistoryClearFailed(String error) {
    return '清空失败：$error';
  }

  @override
  String get browseHistoryLoginExpiredContent => '浏览记录需要登录后才能继续查看，是否现在重新登录？';

  @override
  String get browseHistoryLoginToView => '登录后可继续查看浏览记录';

  @override
  String get browseHistoryLoginHintComicOnly => '浏览过的漫画会同步显示在这里';

  @override
  String browseHistoryLoadFailed(String detail) {
    return '浏览记录加载失败：$detail';
  }

  @override
  String browseHistoryEmptyTitle(String mode) {
    return '还没有$mode浏览记录';
  }

  @override
  String browseHistoryEmptySubtitle(String mode) {
    return '去看几部$mode后，这里会显示最近浏览内容';
  }

  @override
  String browseHistoryTotal(int count, String mode) {
    return '共 $count 条$mode浏览记录';
  }

  @override
  String hundredMillionUnit(String value) {
    return '$value亿';
  }

  @override
  String tenThousandUnit(String value) {
    return '$value万';
  }

  @override
  String get browseHistoryLatestLabel => '最新';

  @override
  String cacheSelectedCards(int count) {
    return '已选 $count 个卡片';
  }

  @override
  String get cacheDeleteSelectedCardsTooltip => '删除选中卡片';

  @override
  String get cacheExitMultiSelectTooltip => '退出多选';

  @override
  String get cacheMultiSelectTooltip => '多选卡片';

  @override
  String cacheSummary(int localTotal, String size) {
    return '共 $localTotal 项本地数据 · $size';
  }

  @override
  String get cacheImageCacheSection => '图片缓存';

  @override
  String get cacheNovelTextSection => '轻小说缓存';

  @override
  String get cacheDataCacheSection => '数据缓存';

  @override
  String get cacheDataCacheWarning => '数据缓存包含书架、设置与阅读历史，删除会丢失。';

  @override
  String get cacheNoLocalKeyValueData => '没有可显示的本地键值数据';

  @override
  String cacheEntryCountSize(int count, String size) {
    return '$count 项 · $size';
  }

  @override
  String get cacheHideSensitiveTooltip => '隐藏敏感内容';

  @override
  String get cacheShowSensitiveTooltip => '显示敏感内容';

  @override
  String get cacheEntryDataTitle => '缓存项数据';

  @override
  String get cacheDataCopiedToast => '缓存数据已复制';

  @override
  String cacheFileCountSize(int count, String size) {
    return '$count 个文件 · $size';
  }

  @override
  String get cacheCategoryPersistentCache => '业务缓存';

  @override
  String get cacheCategoryAccount => '账号数据';

  @override
  String get cacheCategoryAppSettings => '应用设置';

  @override
  String get cacheCategoryMangaHistory => '漫画阅读历史';

  @override
  String get cacheCategoryAiSummaryCache => 'AI 总结缓存';

  @override
  String get cacheCategoryOther => '其他数据';

  @override
  String get themeColorBlueGrey => '蓝灰';

  @override
  String get themeColorTeal => '青绿';

  @override
  String get themeColorIndigo => '靛蓝';

  @override
  String get themeColorGreen => '森绿';

  @override
  String get themeColorOrange => '橙金';

  @override
  String get themeColorPink => '粉色';

  @override
  String get themeColorBrightBlue => '亮蓝';

  @override
  String get themeColorViolet => '紫罗兰';

  @override
  String get themeColorOrchid => '兰紫';

  @override
  String get themeColorCyan => '湖青';

  @override
  String get themeColorEmerald => '翡翠';

  @override
  String get themeColorLime => '青柠';

  @override
  String get themeColorAmber => '琥珀';

  @override
  String get themeColorCoral => '珊瑚';

  @override
  String get themeColorCustom => '自定';

  @override
  String get themeVariantTonalSpot => '柔和';

  @override
  String get themeVariantTonalSpotDesc => 'Material 默认风格，低饱和、耐看。';

  @override
  String get themeVariantVibrant => '鲜明';

  @override
  String get themeVariantVibrantDesc => '提高主色饱和度，整体更醒目。';

  @override
  String get themeVariantExpressive => '表现';

  @override
  String get themeVariantExpressiveDesc => '会偏移主色相，风格更有个性。';

  @override
  String get themeVariantFidelity => '准确';

  @override
  String get themeVariantFidelityDesc => '尽量贴近所选主色的原始观感。';

  @override
  String get themeVariantContent => '内容';

  @override
  String get themeVariantContentDesc => '容器颜色更贴近主色，强调层次。';

  @override
  String get themeVariantNeutral => '中性';

  @override
  String get themeVariantNeutralDesc => '接近灰阶，适合更克制的界面。';

  @override
  String get themeVariantMonochrome => '黑白';

  @override
  String get themeVariantMonochromeDesc => '完全灰阶，只保留明暗关系。';

  @override
  String get themeVariantRainbow => '彩虹';

  @override
  String get themeVariantRainbowDesc => '跳脱主色限制，整体更活泼。';

  @override
  String get appLogEmpty => '暂无错误日志';

  @override
  String get appLogDisabledTitle => '日志记录已关闭';

  @override
  String get appLogCopied => '日志已复制';

  @override
  String appLogCopyFailed(String error) {
    return '复制失败：$error';
  }

  @override
  String get appLogClearTitle => '清空错误日志';

  @override
  String get appLogClearContent => '确定要删除本地保存的错误日志吗？';

  @override
  String get appLogCleared => '错误日志已清空';

  @override
  String appLogClearFailed(String error) {
    return '清空失败：$error';
  }

  @override
  String get settingsTooltip => '设置';

  @override
  String get appLogSettingsTitle => '日志设置';

  @override
  String get appLogRecordLogs => '记录日志';

  @override
  String get appLogLevel => '日志级别';

  @override
  String get appLogLevelDebug => '调试';

  @override
  String get appLogLevelInfo => '信息';

  @override
  String get appLogLevelWarning => '警告';

  @override
  String get appLogLevelError => '错误';

  @override
  String get appLogExportTooltip => '导出日志文件';

  @override
  String get appLogExported => '日志已导出';

  @override
  String appLogExportFailed(String error) {
    return '导出失败：$error';
  }

  @override
  String get appLogClearLogsTooltip => '清空日志';

  @override
  String get appLogAllLevels => '全部';

  @override
  String get appLogCopyThisLogTooltip => '复制此日志';

  @override
  String get appLogContextTitle => '上下文';

  @override
  String get appLogStackTitle => '堆栈';

  @override
  String get relativeTimeJustNow => '刚刚';

  @override
  String relativeTimeMinutesAgo(int minutes) {
    return '$minutes分钟前';
  }

  @override
  String relativeTimeHoursAgo(int hours) {
    return '$hours小时前';
  }

  @override
  String relativeTimeDaysAgo(int days) {
    return '$days天前';
  }

  @override
  String relativeTimeMonthsAgo(int months) {
    return '$months个月前';
  }

  @override
  String relativeTimeYearsAgo(int years) {
    return '$years年前';
  }

  @override
  String get comicDetailEmptyChapters => '暂无章节';

  @override
  String get timelineTitle => '更新时间线';

  @override
  String timelineChapterRange(String first, String last, int count) {
    return '$first – $last，共 $count 话';
  }

  @override
  String timelineDateRange(String start, String end, int days) {
    return '$start – $end，历经 $days 天';
  }

  @override
  String get timelineUnnamed => '未命名章节';

  @override
  String timelineChapters(int count) {
    return '$count 话';
  }

  @override
  String timelineSinceLatest(int days) {
    return '已 $days 天未更新';
  }

  @override
  String timelineInterval(int days) {
    return '间隔 $days 天';
  }

  @override
  String get timelineUnavailable => '日期暂不可用';

  @override
  String get timelineNoDates => '当前来源未提供可用日期';

  @override
  String get timelineUnknown => '日期未知';

  @override
  String get timelinePageAverage => '平均';

  @override
  String timelineFinishedAt(String date) {
    return '已完结于 $date';
  }

  @override
  String timelineDaysPerChapter(String days) {
    return '$days 天/话';
  }

  @override
  String get timelineIntervalAxis => '更新间隔（天）';

  @override
  String get timelineMinPages => '每话最少页数';

  @override
  String get timelineMinPagesHint => '仅影响所有漫画的柱状图。设为 1 不过滤。';

  @override
  String get timelineNotEnoughDays => '符合条件的更新日不足两天';

  @override
  String get timelineUntilNow => '至今';

  @override
  String timelineExpected(String date, int days) {
    return '预计下次更新 $date（还有 $days 天）';
  }

  @override
  String timelineExpectedToday(String date) {
    return '预计今天更新（$date）';
  }

  @override
  String timelineOverdue(String date, int days) {
    return '原预计 $date 更新，已过 $days 天';
  }

  @override
  String get comicDetailCommentsUnavailable => '当前漫画暂时无法查看评论';

  @override
  String get comicDetailAuthorUnavailable => '当前作者暂时无法查看作品';

  @override
  String get comicDetailThemeUnavailable => '当前主题暂时无法查看作品';

  @override
  String get comicDetailSelectUndownloadedChapters => '请选择未下载的章节';

  @override
  String get comicDetailShare => '分享漫画';

  @override
  String comicDetailShareContent(String name, String url) {
    return '《$name》 $url';
  }

  @override
  String sharedLinkDetected(String name) {
    return '检测到分享的漫画《$name》';
  }

  @override
  String get sharedLinkOpen => '打开';

  @override
  String comicDetailAddedToDownloadQueue(int count) {
    return '已加入下载队列：$count 章';
  }

  @override
  String get comicDetailSelectedAlreadyDownloadedOrQueued => '所选章节已下载或已在队列中';

  @override
  String comicDetailDownloadSelectedCount(int count) {
    return '下载$count话';
  }

  @override
  String get downloadSettingsTitle => '设置';

  @override
  String get downloadImageConcurrency => '并发线程数';

  @override
  String get downloadImageConcurrencyDesc => '并发设置过大有 IP 被限流或封禁的风险，后果自负';

  @override
  String get downloadChapterComments => '下载章节评论';

  @override
  String get comicDownloadSection => '漫画下载设置';

  @override
  String get novelDownloadSection => '轻小说下载设置';

  @override
  String get novelDownloadDirectoryOverlap => '轻小说与漫画下载目录不能相同或互相包含';

  @override
  String novelDownloadMigrateConfirmContent(int count) {
    return '将把已下载的 $count 部轻小说移动到新目录，迁移期间请勿退出应用。';
  }

  @override
  String get downloadSaveLocation => '保存位置';

  @override
  String get downloadSaveLocationDefault => '应用内部目录（默认）';

  @override
  String get downloadSaveLocationPickerTitle => '选择下载保存目录';

  @override
  String get downloadSaveLocationPermissionDenied => '未授予存储权限，无法自定义保存目录';

  @override
  String get downloadSaveLocationNotWritable => '所选目录不可写，请更换其他目录';

  @override
  String get downloadSaveLocationReset => '恢复默认目录';

  @override
  String get downloadSaveLocationChanged => '保存目录已更新';

  @override
  String get downloadMigrateConfirmTitle => '迁移已有下载？';

  @override
  String get downloadTargetNotEmpty => '目标目录不为空，请选择空目录。已有文件不会被覆盖。';

  @override
  String get downloadRootOverlap => '新旧下载目录不能互相包含，请选择其他目录';

  @override
  String get downloadDirectoryWriteFailed => '保存目录设置失败，原下载文件已保留';

  @override
  String downloadMigrateConfirmContent(int count) {
    return '将把 $count 部漫画迁移到空目录。请预留一份副本所需的空间，迁移期间请勿退出应用。';
  }

  @override
  String get downloadMigratingTitle => '正在迁移下载内容';

  @override
  String downloadMigratingProgress(int current, int total) {
    return '$current / $total';
  }

  @override
  String get downloadQueueBusy => '有下载任务进行中，请等待完成后再更改保存目录';

  @override
  String downloadSaveLocationFailed(String reason) {
    return '更改保存目录失败：$reason';
  }

  @override
  String comicDetailSequentialDownloading(int count) {
    return '下载中 $count 章';
  }

  @override
  String comicDetailDownloadProgress(int completed, int total) {
    return '下载 $completed/$total';
  }

  @override
  String get comicDetailQueued => '排队中';

  @override
  String get collectButton => '收藏';

  @override
  String get downloadQueueTab => '队列';

  @override
  String get downloadQueueEmpty => '下载队列为空';

  @override
  String get downloadQueueEmptyComicHint => '去漫画详情页添加下载任务';

  @override
  String get downloadingStatus => '下载中';

  @override
  String get waitingStatus => '等待中';

  @override
  String get pausedStatus => '已暂停';

  @override
  String get novelDownloadCompleted => '已完成';

  @override
  String get novelDownloadPartial => '正文已下载，部分插图缺失';

  @override
  String get novelDownloadFailed => '下载失败';

  @override
  String get novelDownloadUnauthorized => '登录后重试';

  @override
  String get novelDownloadLocked => '内容受限';

  @override
  String get novelDownloadNeedsRepair => '文件待修复';

  @override
  String novelDownloadDeleteConfirm(String volume) {
    return '确定删除「$volume」的轻小说下载吗？本地卷文件也会删除。';
  }

  @override
  String get downloadPauseButton => '暂停下载';

  @override
  String get downloadResumeButton => '继续下载';

  @override
  String get downloadQueuePause => '暂停';

  @override
  String get downloadQueueResume => '继续';

  @override
  String get downloadQueueDeleteTitle => '删除下载任务';

  @override
  String downloadQueueDeleteContent(String chapter, int count) {
    return '确定删除「$chapter」的下载任务吗？已下载的 $count 页文件将一并删除。';
  }

  @override
  String downloadQueueDeleteBatchTitle(int count) {
    return '删除 $count 个下载任务';
  }

  @override
  String get downloadQueueDeleteSelectedConfirm => '所选下载任务及已保存的相关文件都会被删除。';

  @override
  String get downloadDeleteFailed => '删除失败，请检查文件权限后重试';

  @override
  String get downloadQueueTaskChanged => '任务已完成或已变更，已跳过';

  @override
  String downloadQueueDeleteResult(int removed, int failed, String reason) {
    return '已删除 $removed 个下载任务，$failed 个未删除：$reason';
  }

  @override
  String get downloadQueueSelect => '多选';

  @override
  String get downloadQueueSelectAll => '全选';

  @override
  String get downloadQueueDeselectAll => '取消全选';

  @override
  String get downloadQueueFilterAll => '全部';

  @override
  String get downloadQueueFilterDownloading => '下载中';

  @override
  String get downloadQueueFilterPaused => '已暂停';

  @override
  String get downloadQueueDeleteSelected => '删除所选';

  @override
  String downloadProgressCount(String percent, int completed, int total) {
    return '$percent% ($completed/$total)';
  }

  @override
  String get commentSettingsAiSummarySection => 'AI 总结';

  @override
  String downloadChapterPartialFailed(int count) {
    return '缺 $count 页';
  }

  @override
  String downloadProgressPartial(
    String percent,
    int completed,
    int total,
    int failed,
  ) {
    return '$percent% ($completed/$total)，失败 $failed';
  }

  @override
  String downloadBatchFailedCount(int count) {
    return '有 $count 章下载失败（自动重试后仍未成功）';
  }

  @override
  String get downloadBatchRetryAll => '重试失败章节';

  @override
  String downloadBatchRequeued(int count) {
    return '已重新加入下载队列 $count 章';
  }

  @override
  String get commentSettingsEnableAiSummary => '启用 AI 总结';

  @override
  String get commentSettingsAiSummaryEnabledDesc => '评论顶部显示 AI 总结按钮';

  @override
  String get commentSettingsAiSummaryDisabled => '未启用';

  @override
  String get commentSettingsConfigureAiFirst => '请先在「我的 → AI配置」中配置 API 密钥';

  @override
  String get commentSettingsCollapseAiComment => '折叠 AI 评论';

  @override
  String get commentSettingsCollapseAiCommentDesc => '开启后 AI 评论默认折叠，生成中也保持折叠';

  @override
  String get commentSettingsAutoAiSummary => '自动 AI 总结';

  @override
  String commentSettingsAutoAiSummaryDesc(int count) {
    return '评论数 ≥ $count 条时自动生成';
  }

  @override
  String get commentSettingsMinCommentCount => '最少已加载评论数';

  @override
  String get commentSettingsTriggerTiming => '调用时机';

  @override
  String get commentSettingsTimingOnOpen => '打开评论区时';

  @override
  String get commentSettingsTimingAfterPreload => '预加载完成后';

  @override
  String get commentSettingsPreloadRequiredForTiming => '选择“预加载完成后”需要先开启预加载评论。';

  @override
  String get commentSettingsSpoilerAnalysis => '剧透分析';

  @override
  String get commentSettingsSpoilerAnalysisDesc => '开启后会在当前提示词后自动追加剧透分析要求';

  @override
  String get commentSettingsSpoilerWarn => '打开剧透评论弹出提醒';

  @override
  String get commentSettingsPromptPresets => '提示词预设';

  @override
  String get commentSettingsBlacklistSection => '黑名单';

  @override
  String get commentSettingsBlacklistDesc => '长按评论可选择「屏蔽用户」，被屏蔽的评论将不再显示。';

  @override
  String get commentSettingsClearBlacklist => '清空黑名单';

  @override
  String get commentSettingsAnonymousUser => '匿名用户';

  @override
  String get commentSettingsRemoveFromBlacklist => '移出黑名单';

  @override
  String get commentSettingsBlockwordsSection => '屏蔽词';

  @override
  String get commentSettingsBlockwordsDesc => '包含屏蔽词的评论将被自动过滤，大小写不敏感。';

  @override
  String get commentSettingsBlockwordsHint => '输入屏蔽词';

  @override
  String get commentSettingsClearBlockwords => '清空屏蔽词';

  @override
  String get commentSettingsBlockGroupSpam => '屏蔽群号广告';

  @override
  String get commentSettingsBlockGroupSpamDesc => '同时包含「群」和 8~12 位数字的评论将被自动过滤';

  @override
  String get readerImageLinksRefreshed => '图片链接已刷新';

  @override
  String refreshFailedWithError(String error) {
    return '刷新失败：$error';
  }

  @override
  String get readerLocalChapterNoRefresh => '本地章节无需刷新';

  @override
  String readerAutoSummaryFailed(String error) {
    return '后台自动总结失败：$error';
  }

  @override
  String readerChainChapterFailedDetail(String detail) {
    return '加载相邻章节失败：$detail';
  }

  @override
  String get readerNoPreviousChapter => '当前已无上一话';

  @override
  String get readerPreviousChapter => '上一章';

  @override
  String get readerPauseAutoScroll => '暂停自动滚动';

  @override
  String get readerAutoScrollWillResume => '自动滚动即将恢复';

  @override
  String get readerEnableAutoScroll => '开启自动滚动';

  @override
  String get readerLoadingNextChapter => '正在加载下一话…';

  @override
  String get readerLoadingPrevChapter => '正在加载上一话…';

  @override
  String get readerScrollUpPrevChapter => '上滑加载上一话';

  @override
  String get readerRefresh => '刷新本话';

  @override
  String get readerAlreadyFirstChapter => '梦开始的地方';

  @override
  String get readerContinuePageNextChapter => '继续翻页进入下一话';

  @override
  String get readerAlreadyLastChapter => '当前已无下一话';

  @override
  String get readerContinueScrollOrTapNextChapter => '继续下滑或点击按钮进入下一话';

  @override
  String get readerImagePathCopied => '图片路径已复制';

  @override
  String get readerImageUrlCopied => '图片链接已复制';

  @override
  String get readerLocalImageMissing => '本地图片损坏或缺失';

  @override
  String get readerCopyImagePath => '复制图片路径';

  @override
  String readerImageRetrying(int attempt, int total) {
    return '加载失败，正在重试 $attempt/$total';
  }

  @override
  String get readerReloadImage => '重新加载';

  @override
  String get readerCopyImageUrl => '复制图片链接';

  @override
  String get readerSaveImage => '保存图片';

  @override
  String get readerImageSaved => '图片已保存到相册';

  @override
  String readerSaveImageFailedDetail(String detail) {
    return '图片保存失败：$detail';
  }

  @override
  String get readerSaveImagePermissionDenied => '没有相册写入权限，保存失败';

  @override
  String get updateAlreadyLatest => '当前已是最新版本';

  @override
  String get updateNoPackageForPlatform => '当前平台暂无安装包';

  @override
  String get updateOpenDownloadFailed => '无法打开下载链接';

  @override
  String get updateViewNotes => '更新说明';

  @override
  String get updateNoReleaseNotes => '暂无更新说明';

  @override
  String get updateCurrentVersionNotes => '当前版本';

  @override
  String get updateCiBuildUnstable => 'CI 自动构建版本，不保证稳定性。';

  @override
  String get updateOpenReleasePage => '打开发布页';

  @override
  String updateOtherPackages(int count) {
    return '其他安装包（$count）';
  }

  @override
  String get updateSkipVersion => '跳过此版本';

  @override
  String get updateDisableAutoCheck => '取消自动检查更新';

  @override
  String updateDownloading(int percent) {
    return '下载中 $percent%';
  }

  @override
  String get updateDownloadFailed => '下载失败，请稍后重试';

  @override
  String updateDownloadFailedDetail(String detail) {
    return '下载失败：$detail';
  }

  @override
  String updateDownloadFallback(int count) {
    return '下载源切换中（第 $count 个备用源）';
  }

  @override
  String get updateInstallFailed => '无法启动安装，请改用浏览器下载';

  @override
  String updateInstallFailedDetail(String detail) {
    return '无法启动安装：$detail';
  }

  @override
  String get updateInstallPermissionNeeded => '需要「安装未知应用」权限才能安装更新';

  @override
  String get updateDownloadPreparing => '准备下载…';

  @override
  String get updateInstalling => '正在安装…';

  @override
  String get updateVerifying => '正在校验安装包…';

  @override
  String get updateInstallNow => '立即安装';

  @override
  String get updateReadyTitle => '更新已就绪';

  @override
  String get updateReadyBody => '是否立即关闭 Kira 并安装更新？安装完成后将自动重启。';

  @override
  String get updateCardChecking => '正在检查更新…';

  @override
  String get updateCardFailed => '检查更新失败，点击重试';

  @override
  String get updateCardRetry => '重试';

  @override
  String get updateButtonUpdate => '更新';

  @override
  String get updateManualDownload => '手动下载';

  @override
  String get updateUseMirror => '使用镜像';

  @override
  String get totalRank => '总榜';

  @override
  String get maleAudience => '男生';

  @override
  String get femaleAudience => '女生';

  @override
  String get noticeRefreshFailed => '刷新通知失败，请稍后重试';

  @override
  String noticeRefreshFailedDetail(String detail) {
    return '刷新通知失败：$detail';
  }

  @override
  String get noticeReadFailed => '读取通知失败';

  @override
  String noticeReadFailedDetail(String detail) {
    return '读取通知失败：$detail';
  }

  @override
  String get noticeAllMarkedRead => '所有通知已标记为已读';

  @override
  String get noticeMarkAllReadTooltip => '全部已读';

  @override
  String get noticeRefreshTooltip => '刷新通知';

  @override
  String get noticeEmptyTitle => '暂无通知';

  @override
  String get noticeExpiredTitle => '过期通知';

  @override
  String get noticePinnedNodeSemantics => '置顶通知节点';

  @override
  String get noticeNodeSemantics => '通知节点';

  @override
  String get noticeOpenLink => '打开链接';

  @override
  String get noticeUnreadSemantics => '未读通知';

  @override
  String get noticeExpiredBadge => '已过期';

  @override
  String get readerImageViewerSettingsTooltip => '查看器设置';

  @override
  String get resetButton => '重置';

  @override
  String get readerRotateLeft => '向左旋转';

  @override
  String get readerRotateRight => '向右旋转';

  @override
  String get readerImageViewerSettingsTitle => '图片查看器设置';

  @override
  String get readerAutoRotateLandscape => '横向图片自动旋转';

  @override
  String get readerAutoRotateLandscapeDesc => '打开宽图时自动旋转 90 度';

  @override
  String get readerRotationDirection => '旋转方向';

  @override
  String get readerRotateLeftShort => '向左';

  @override
  String get readerRotateRightShort => '向右';

  @override
  String get spoilerWarningTitle => '剧透警告';

  @override
  String get spoilerWarningContent => '真的要打开吗？前方是地狱啊！';

  @override
  String get openButton => '打开';

  @override
  String get spoilerSuspectedComment => '这是一条高度剧透嫌疑的评论';

  @override
  String get spoilerTapToView => '含剧透，点击查看';

  @override
  String get alreadyCollectedLabel => '已收藏';

  @override
  String get downloadActionButton => '下载';

  @override
  String get downloadForegroundTitle => '正在下载漫画';

  @override
  String get downloadForegroundChannel => '漫画下载';

  @override
  String downloadForegroundBody(int active, int pending) {
    return '下载中 $active 章 · 等待 $pending 章';
  }

  @override
  String get downloadForegroundGenericTitle => '正在下载内容';

  @override
  String get downloadForegroundGenericChannel => '内容下载';

  @override
  String downloadForegroundGenericBody(int active, int pending) {
    return '下载中 $active 项 · 等待 $pending 项';
  }

  @override
  String downloadForegroundFiles(int done, int total) {
    return '文件 $done/$total';
  }

  @override
  String downloadForegroundImages(int done, int total) {
    return '图片 $done/$total';
  }

  @override
  String get backupTitle => '备份与同步';

  @override
  String get backupContent => '备份内容';

  @override
  String get backupCategorySettings => '应用设置';

  @override
  String get backupCategoryHistory => '阅读历史';

  @override
  String get backupCategoryStatistics => '阅读统计';

  @override
  String get backupCategoryBookmarks => '书签';

  @override
  String get backupCategoryAccount => '账号信息';

  @override
  String get backupCategoryAiConnection => 'AI 配置';

  @override
  String get backupEncryption => '备份文件加密';

  @override
  String get backupEncryptedFormat => '备份文件已加密';

  @override
  String get backupUnencryptedFormat => '备份文件未加密';

  @override
  String get backupPassword => '备份密码';

  @override
  String get backupPasswordNotSet => '未设置';

  @override
  String get backupPasswordRemembered => '已记住';

  @override
  String get backupPasswordSessionOnly => '已设置';

  @override
  String get backupPasswordExplanation => '请记好密码，旧备份仍需使用原来的密码。';

  @override
  String get backupConfirmPassword => '再次输入密码';

  @override
  String get backupPasswordMismatch => '两次输入的密码不一致';

  @override
  String get backupRememberPassword => '记住密码';

  @override
  String get backupDecryptPassword => '输入此备份的密码';

  @override
  String get backupLocal => '本地文件';

  @override
  String get backupWebDav => 'WebDAV';

  @override
  String get backupSaveLocal => '导出';

  @override
  String get backupImportLocal => '导入';

  @override
  String get backupPreview => '备份预览';

  @override
  String backupCategorySize(int count, String bytes, String percent) {
    return '$count 项 · $bytes · $percent%';
  }

  @override
  String backupFinalSize(String size) {
    return '文件大小：$size';
  }

  @override
  String get backupSensitiveWarningTitle => '备份文件未加密？';

  @override
  String get backupSensitiveWarning =>
      '这份备份包含账号或 AI 连接信息，拿到文件的人和服务器管理员都能读取其中的账号和密钥。仍要继续吗？';

  @override
  String get backupAcceptRisk => '仍然继续';

  @override
  String get backupRestoreTitle => '选择恢复内容';

  @override
  String get backupRestoreWarning => '将覆盖所选内容，其他数据保持不变。';

  @override
  String backupCategoryCountSize(int count, String bytes) {
    return '$count 项 · $bytes';
  }

  @override
  String backupLegacyWarning(int count) {
    return '已跳过 $count 项不适用的数据。';
  }

  @override
  String get backupRestore => '恢复';

  @override
  String get backupRestored => '恢复完成';

  @override
  String get backupSaved => '备份文件已保存';

  @override
  String get backupUploaded => '备份已上传';

  @override
  String get backupDeleted => '远端备份已删除';

  @override
  String get backupSelectFiles => '多选';

  @override
  String backupSelectedCount(int count) {
    return '已选 $count 份';
  }

  @override
  String backupDeleteSelectedWarning(int count) {
    return '确定删除选中的 $count 份远端备份？删除后无法找回。';
  }

  @override
  String get backupRetentionTitle => '备份数量上限';

  @override
  String get backupRetentionUnlimited => '不限';

  @override
  String backupRetentionCount(int count) {
    return '$count 份';
  }

  @override
  String get backupRetentionHint => '上传成功后，若超过上限，自动删除最旧的远端备份。';

  @override
  String get backupRetentionInvalid => '请输入正整数';

  @override
  String backupRetentionFailed(String reason) {
    return '新备份已上传，旧备份未清理完：$reason';
  }

  @override
  String get backupWebDavConfiguration => '连接设置';

  @override
  String get backupWebDavServer => '服务器地址';

  @override
  String get backupWebDavServerRequired => '请填写服务器地址';

  @override
  String get backupWebDavPresetTitle => '常用服务器';

  @override
  String get backupWebDavPresetJianguoyun => '坚果云';

  @override
  String get backupWebDavDirectory => '备份文件夹（可选）';

  @override
  String get backupWebDavDirectoryHint => '留空则保存到服务器根目录';

  @override
  String get backupWebDavUsername => '用户名';

  @override
  String get backupWebDavUsernameRequired => '请填写用户名';

  @override
  String get backupWebDavPassword => '密码';

  @override
  String get backupWebDavPasswordRequired => '请填写密码';

  @override
  String get backupSaveConfiguration => '保存';

  @override
  String get backupWebDavNotConfigured => '未设置服务器';

  @override
  String get backupWebDavCleared => '连接设置已清除';

  @override
  String get backupSchedule => '定时备份';

  @override
  String get backupSchedulePasswordRequired => '请先设置备份密码';

  @override
  String get backupScheduleCategoryRequired => '请先至少选择一项备份内容';

  @override
  String get backupScheduleEmptyHint => '未选择备份内容，定时备份将跳过直到重新选择';

  @override
  String get backupScheduleSensitiveWarningTitle => '允许定时明文备份敏感信息？';

  @override
  String get backupScheduleSensitiveWarning =>
      '定时备份未加密且包含账号信息或 AI 配置，拿到文件的人和服务器管理员都能读取其中的账号和密钥。确认后，本机后续定时备份将不再提示。';

  @override
  String get backupScheduleUnencryptedSensitiveHint => '未加密定时备份当前会跳过敏感项，点击确认允许';

  @override
  String get backupScheduleInterval => '备份间隔';

  @override
  String get backupScheduleMinutes => '分钟';

  @override
  String get backupScheduleHours => '小时';

  @override
  String get backupScheduleDays => '天';

  @override
  String get backupTestConnection => '测试';

  @override
  String get backupTestSucceeded => '连接正常';

  @override
  String get backupUpload => '上传';

  @override
  String get backupNoRemoteFiles => '暂无备份';

  @override
  String get backupRemoteFilesHint => '下拉刷新以查看备份';

  @override
  String get backupDeleteTitle => '删除远端备份？';

  @override
  String backupDeleteWarning(String name) {
    return '确定删除「$name」？删除后无法找回。';
  }

  @override
  String get backupHttpWarningTitle => '继续使用此地址？';

  @override
  String get backupHttpWarning => '此连接无法保护你的账号和密码，仍要继续吗？';

  @override
  String get backupReading => '正在读取…';

  @override
  String get backupCompressing => '正在准备备份…';

  @override
  String get backupEncrypting => '正在加密备份…';

  @override
  String get backupDecoding => '正在读取备份…';

  @override
  String get backupTesting => '正在测试连接…';

  @override
  String get backupListing => '正在读取备份列表…';

  @override
  String get backupUploading => '正在上传…';

  @override
  String get backupDownloading => '正在下载…';

  @override
  String get backupRestoring => '正在恢复，请勿关闭应用…';

  @override
  String get backupDeleting => '正在删除…';

  @override
  String get backupCancelling => '正在取消…';

  @override
  String get backupCancelled => '操作已取消';

  @override
  String get backupTooLarge => '备份文件不得超过 16 MiB，解压内容不得超过 64 MiB。';

  @override
  String get backupPasswordRequired => '请输入备份密码';

  @override
  String get backupAuthenticationFailed => '密码不正确，或文件已损坏。';

  @override
  String get backupInvalidEncryptionParameters => '无法读取这份备份，请检查文件是否完整。';

  @override
  String get backupSelectCategory => '请选择要备份或恢复的内容';

  @override
  String get backupBusy => '已有备份操作正在进行';

  @override
  String get backupWriteFailed => '恢复失败，已还原原有数据。请检查可用空间后重试。';

  @override
  String get backupRecoveryRequired => '数据恢复尚未完成。请解锁设备、检查可用空间后重试。';

  @override
  String get backupRecoveryTitle => '恢复本机数据';

  @override
  String get backupOperationFailed => '操作失败，请检查文件权限和可用空间后重试。';

  @override
  String backupOperationFailedDetail(String detail) {
    return '操作失败：$detail';
  }

  @override
  String get backupWebDavInvalidConfig => '请检查服务器地址、用户名和文件夹路径。';

  @override
  String get backupWebDavAuthentication => '登录失败，请检查用户名和密码。';

  @override
  String get backupWebDavForbidden => '没有操作权限，请检查服务器设置。';

  @override
  String get backupWebDavNotFound => '找不到备份，请刷新后重试。';

  @override
  String get backupWebDavMoveUnsupported => '此服务器暂不支持备份上传，请更换服务器。';

  @override
  String get backupWebDavMethodUnsupported => '此地址无法用于备份，请检查服务器设置。';

  @override
  String get backupWebDavRedirectRefused => '连接地址已变更，请填写新的服务器地址。';

  @override
  String get backupWebDavUnsafePath => '无法访问这份备份，请检查文件夹设置。';

  @override
  String get backupWebDavInvalidResponse => '无法读取服务器上的备份，请检查连接设置。';

  @override
  String get backupWebDavConnection => '无法连接服务器，请检查网络和连接设置。';

  @override
  String get backupWebDavTimeout => '连接超时，请重试。';

  @override
  String get backupWebDavConflict => '无法保存到此文件夹，原有备份未被覆盖。';

  @override
  String get backupPreviewContents => '内容占比（压缩前）';

  @override
  String get backupEmptyCategory => '没有内容，恢复后将清空';

  @override
  String get backupAutoSyncTitle => '自动同步最近配置变化';

  @override
  String get backupAutoSyncWindowTitle => '同步时间窗口';

  @override
  String get backupAutoSyncWindowDialogHint => '仅自动恢复此时间内其他设备上传的最新备份。';

  @override
  String backupAutoSyncWindowMinutes(int minutes) {
    return '最近 $minutes 分钟';
  }

  @override
  String backupAutoSyncWindowHours(int hours) {
    return '最近 $hours 小时';
  }

  @override
  String get backupAutoSyncWindowCustom => '自定义（分钟）';

  @override
  String get backupAutoSyncWindowInvalid => '请输入 1 到 10080 之间的整数';

  @override
  String get backupAutoSyncInProgress => '正在自动同步…';

  @override
  String backupAutoSyncRestored(String time) {
    return '已自动同步 $time 的配置';
  }

  @override
  String get backupAutoSyncSkippedNoPassword => '发现其他设备的加密备份，但本机未保存密码，请前往备份页处理';

  @override
  String get backupAutoSyncSkippedWrongPassword =>
      '发现其他设备的加密备份，但本机密码不匹配，请前往备份页处理';

  @override
  String backupAutoSyncFailed(String reason) {
    return '自动同步失败：$reason';
  }

  @override
  String backupAutoSyncStatusRestored(String time) {
    return '上次同步：$time（已恢复）';
  }

  @override
  String backupAutoSyncStatusUpToDate(String time) {
    return '上次检查：$time（已是最新）';
  }

  @override
  String backupAutoSyncStatusNoPassword(String time) {
    return '上次检查：$time（加密备份缺少密码）';
  }

  @override
  String backupAutoSyncStatusWrongPassword(String time) {
    return '上次检查：$time（加密备份密码不匹配）';
  }

  @override
  String backupAutoSyncStatusFailed(String time) {
    return '上次检查：$time（失败）';
  }

  @override
  String get backupRemoteFilesSection => '远端备份';

  @override
  String get backupAutomationSection => '自动同步与定时备份';

  @override
  String get backupWebDavSettingsSection => 'WebDAV 设置';

  @override
  String get novelBookshelf => '小说书架';

  @override
  String get novelSearchHint => '搜索轻小说';

  @override
  String get epubLibraryTitle => '本地书库';

  @override
  String get epubMergeWorks => '合并';

  @override
  String get epubMergeWorksTitle => '合并为一本小说';

  @override
  String get epubMergeWorksSuccess => '已合并';

  @override
  String get epubGroupName => '书名';

  @override
  String get epubGroupNameRequired => '请输入书名';

  @override
  String get epubChooseGroupName => '选择已有书名';

  @override
  String get epubRenameGroup => '修改书名';

  @override
  String get epubReorderVolumes => '调整卷顺序';

  @override
  String get epubMoveVolumeUp => '上移';

  @override
  String get epubMoveVolumeDown => '下移';

  @override
  String get epubDragVolume => '拖动排序';

  @override
  String get epubDetachVolumes => '移出分组';

  @override
  String epubDetachVolumesConfirm(int count) {
    return '将选中的 $count 卷分别移为独立书籍？文件、阅读进度和书签不变。';
  }

  @override
  String epubDetachVolumesSuccess(int count) {
    return '已移出 $count 卷';
  }

  @override
  String get bookshelfLocalTab => '本地';

  @override
  String get bookshelfLocalImportedSection => '本地导入';

  @override
  String bookshelfLocalStateFailed(String error) {
    return '折叠状态出错：$error';
  }

  @override
  String epubVolumeNumber(String number) {
    return '第 $number 卷';
  }

  @override
  String get epubEmptyLibrary => '还没有导入 EPUB';

  @override
  String get epubImportBook => '导入 EPUB';

  @override
  String get epubImportMode => '导入方式';

  @override
  String get epubImportCopy => '复制';

  @override
  String get epubImportCopyDetail => '在应用内保存副本，不依赖原文件。';

  @override
  String get epubImportLink => '链接';

  @override
  String get epubImportLinkDetail => '不保留 EPUB 副本，阅读时需要能访问原文件。';

  @override
  String epubDeleteLinkedContent(String title) {
    return '确定从本地书库移除《$title》的链接吗？';
  }

  @override
  String epubDeleteLinkedWorksContent(int count) {
    return '确定删除选中的 $count 部作品吗？系列的所有已导入分卷都会移除。';
  }

  @override
  String get epubDeleteOriginal => '删除原文件';

  @override
  String get epubErrorSourceDeleteDenied => '文件提供方不允许删除原文件，书库链接已保留。';

  @override
  String get epubErrorOriginalDeleted => '原文件已删除，但移除书库链接失败。请取消勾选后重试。';

  @override
  String get epubImportModeConflict => '此文件已经用另一种方式导入。要更换方式，请先移除书库条目。';

  @override
  String get epubDeleteOriginalDetail => '仅删除链接书籍的原文件，复制导入的原文件不受影响。';

  @override
  String get epubErrorSourceChanged => '链接的原文件已变化，请重新导入。';

  @override
  String get epubErrorSourceUnavailable => '无法访问链接的原文件，可能已移动、删除或被撤销授权。';

  @override
  String get epubImporting => '正在导入 EPUB…';

  @override
  String epubImportBatchProgress(int current, int total) {
    return '正在导入 EPUB（$current/$total）…';
  }

  @override
  String epubImportBatchFailure(int total, int failed) {
    return '已处理 $total 个文件，$failed 个导入失败';
  }

  @override
  String get epubDeleting => '正在删除书籍…';

  @override
  String get epubDeleteTitle => '删除本地书籍';

  @override
  String epubDeleteBookTooltip(String title) {
    return '删除《$title》';
  }

  @override
  String epubDeleteContent(String title) {
    return '确定从本地书库删除《$title》吗？不会删除原文件。';
  }

  @override
  String epubDeleteWorksContent(int count) {
    return '确定删除选中的 $count 部作品吗？系列的所有已导入分卷都会删除，原文件不受影响。';
  }

  @override
  String epubDeleteWorksSuccess(int count) {
    return '已删除 $count 部作品';
  }

  @override
  String epubDeleteBatchFailure(int total, int failed) {
    return '所选 $total 个 EPUB 文件中，$failed 个删除失败';
  }

  @override
  String epubDeleteVolumesContent(int count) {
    return '确定删除选中的 $count 卷吗？不会删除原文件。';
  }

  @override
  String epubDeleteLinkedVolumesContent(int count) {
    return '确定删除选中的 $count 卷吗？链接书籍的原文件默认保留。';
  }

  @override
  String epubDeleteVolumesSuccess(int count) {
    return '已删除 $count 卷';
  }

  @override
  String epubDeleteVolumesBatchFailure(int total, int failed) {
    return '所选 $total 卷中，$failed 卷删除失败';
  }

  @override
  String epubPublisher(String publisher) {
    return '出版社：$publisher';
  }

  @override
  String get epubDescriptionTitle => '简介';

  @override
  String get epubSelectDescriptionVolume => '选择简介分卷';

  @override
  String epubVolumeDescription(String volume) {
    return '$volume · 简介';
  }

  @override
  String get epubUnread => '未读';

  @override
  String get epubRead => '有阅读记录';

  @override
  String epubReadingProgress(String percent) {
    return '读至 $percent%';
  }

  @override
  String get epubSourceFileUnavailable => '无法读取所选文件，请选择可访问的本地 EPUB 文件。';

  @override
  String get epubUnsupportedFile => '请选择 .epub 文件。';

  @override
  String get epubErrorDrm => '此 EPUB 受 DRM 保护，无法导入或阅读。';

  @override
  String get epubErrorTooLarge => '此 EPUB 或其中的内容超过大小限制。';

  @override
  String get epubErrorCorrupted => 'EPUB 格式无效或文件已损坏。';

  @override
  String get epubErrorNotFound => '本地书籍文件不存在，请重新导入。';

  @override
  String get epubErrorIo => '无法读取或写入本地书籍文件。';

  @override
  String epubErrorIoDetail(String detail) {
    return '无法读取或写入本地书籍文件：$detail';
  }

  @override
  String get epubReturnToText => '返回原文';

  @override
  String get epubImageUnavailable => '插图无法显示';

  @override
  String get epubOriginalLayout => '原书排版';

  @override
  String get epubPreviousPage => '上一页';

  @override
  String get epubNextPage => '下一页';

  @override
  String get epubPreviousChapter => '上一章';

  @override
  String get epubNextChapter => '下一章';

  @override
  String get epubOriginalLayoutUnavailable => '当前平台无法显示原书排版';

  @override
  String get epubPageSizeUnavailable => '无法确定固定版式页面尺寸';

  @override
  String get novelSearchEmpty => '没有找到相关轻小说，换个关键词试试';

  @override
  String get novelSearchFailed => '搜索失败，请重试';

  @override
  String get continueReadingComic => '继续阅读漫画';

  @override
  String get continueReadingNovel => '继续阅读轻小说';

  @override
  String get historyTabComic => '漫画';

  @override
  String get historyTabNovel => '轻小说';

  @override
  String get novelHistory => '阅读记录';

  @override
  String get novelCopyLoginRequired => '登录拷贝账户后查看书架、收藏';

  @override
  String get novelCopyLogin => '登录拷贝账户';

  @override
  String get novelContinueReading => '继续阅读';

  @override
  String get novelStartReading => '开始阅读';

  @override
  String get novelAllThemes => '全部';

  @override
  String get novelThemes => '题材';

  @override
  String get novelEmptyBooks => '暂无书籍，试试其他题材';

  @override
  String get novelLoadMoreFailed => '加载失败，点击重试';

  @override
  String get novelLoadFailed => '书籍加载失败';

  @override
  String get novelThemesFailed => '题材加载失败';

  @override
  String get novelVolumes => '分卷目录';

  @override
  String get novelNoVolumes => '暂无可阅读的分卷';

  @override
  String get novelVolumesFailed => '目录加载失败';

  @override
  String get novelLocalTitle => '轻小说本地';

  @override
  String get novelNoLocalTitle => '还没有本地轻小说';

  @override
  String get novelNoLocalSubtitle => '去轻小说详情页下载分卷后，这里会显示离线内容';

  @override
  String get novelDeleteLocalTitle => '删除本地轻小说';

  @override
  String novelDeleteLocalContent(int count) {
    return '确定删除选中的 $count 部本地轻小说吗？已下载分卷和封面都会被删除。';
  }

  @override
  String novelLocalVolumesTitle(int count) {
    return '本地分卷 ($count)';
  }

  @override
  String get novelDeleteLocalVolumesTitle => '删除本地分卷';

  @override
  String novelDeleteLocalVolumesContent(int count) {
    return '确定删除选中的 $count 卷吗？对应的正文与插图都会被删除。';
  }

  @override
  String novelDeletedVolumesToast(int count) {
    return '已删除 $count 卷';
  }

  @override
  String novelDeletedVolumesResult(int removed, int failed, String reason) {
    return '已删除 $removed 卷，$failed 卷失败：$reason';
  }

  @override
  String get novelManageVolumes => '管理分卷';

  @override
  String get novelVolumeUnit => '卷';

  @override
  String get novelDeleteToastSuffix => ' 部本地轻小说';

  @override
  String get novelNoBrief => '暂无简介';

  @override
  String get novelUncollect => '取消收藏';

  @override
  String get novelCollectFailed => '收藏操作失败，请重试';

  @override
  String novelCollectFailedDetail(String detail) {
    return '收藏操作失败：$detail';
  }

  @override
  String novelDownloadEnqueueFailed(String detail) {
    return '加入下载失败：$detail';
  }

  @override
  String get novelQueryFailed => '阅读与收藏状态加载失败';

  @override
  String get novelEmptyShelf => '书架还是空的，去发现喜欢的小说吧';

  @override
  String get novelEmptyHistory => '开始阅读后，进度会保存在这里';

  @override
  String get novelHistoryFailed => '阅读记录加载失败';

  @override
  String get novelClearHistory => '清空阅读记录';

  @override
  String get novelRemoveHistory => '移除阅读记录';

  @override
  String novelHistoryDeleteFailedDetail(String detail) {
    return '移除失败：$detail';
  }

  @override
  String get novelBookDetails => '查看详情';

  @override
  String get novelNoComments => '暂无评论';

  @override
  String get novelCommentsFailed => '评论加载失败';

  @override
  String get novelCommentsClosed => '本书已关闭评论';

  @override
  String get novelWriteComment => '写下你的评论';

  @override
  String get novelPostComment => '发表评论';

  @override
  String get novelCommentPosted => '评论已发表';

  @override
  String get novelCommentFailed => '发表失败，内容已保留，请重试';

  @override
  String get novelReply => '回复';

  @override
  String get novelReplyTitle => '评论回复';

  @override
  String get novelCommentCollapseReplies => '收起回复';

  @override
  String novelCommentExpandReplies(Object count) {
    return '展开 $count 条回复';
  }

  @override
  String get novelCommentReplyLoadFailed => '回复加载失败';

  @override
  String get novelCommentRetryLoadMoreReplies => '重试加载更多回复';

  @override
  String get novelCommentEmptyReplies => '暂无可显示的回复';

  @override
  String novelCommentLoadMoreReplies(Object loaded, Object total) {
    return '加载更多回复 ($loaded/$total)';
  }

  @override
  String novelCommentReplyTitle(Object userName) {
    return '回复 $userName';
  }

  @override
  String novelCommentReplyHint(Object userName) {
    return '回复 $userName…';
  }

  @override
  String get novelSerializing => '连载中';

  @override
  String get novelCompleted => '已完结';

  @override
  String get novelReaderTitle => '轻小说阅读器';

  @override
  String get novelReaderBack => '返回';

  @override
  String get novelReaderShowToolbar => '展开工具栏';

  @override
  String get novelReaderContents => '目录';

  @override
  String get novelReaderCatalog => '总目录';

  @override
  String get novelReaderVolume => '卷册';

  @override
  String get novelReaderBookmark => '书签';

  @override
  String get novelReaderVolumesRetry => '卷册加载失败，重试';

  @override
  String novelReaderVolumesRetryDetail(String detail) {
    return '卷册加载失败：$detail（点击重试）';
  }

  @override
  String get novelReaderPrevious => '上一卷';

  @override
  String get novelReaderNext => '下一卷';

  @override
  String get novelReaderSettings => '阅读设置';

  @override
  String get novelReaderRealisticPageTurn => '仿真翻页';

  @override
  String get novelReaderTypography => '排版';

  @override
  String get novelReaderFontSize => '字号';

  @override
  String get novelReaderLineHeight => '行距';

  @override
  String get novelReaderParagraphSpacing => '段距';

  @override
  String get novelReaderContentWidth => '正文宽度';

  @override
  String get novelReaderTheme => '阅读主题';

  @override
  String get novelReaderFontFamily => '正文字体';

  @override
  String get novelReaderFontFollowApp => '跟随应用字体';

  @override
  String novelReaderFontUnavailable(String name) {
    return '$name（不可用）';
  }

  @override
  String get novelReaderThemePaper => '纸张';

  @override
  String get novelReaderThemeDark => '夜间';

  @override
  String get novelReaderThemeWhite => '白底';

  @override
  String get novelReaderThemeGreen => '护眼绿';

  @override
  String get novelReaderThemeGray => '灰';

  @override
  String get novelReaderThemeCustom => '自定义主题';

  @override
  String get novelReaderThemeLightMode => '浅色模式';

  @override
  String get novelReaderThemeDarkMode => '深色模式';

  @override
  String get novelReaderThemeAdd => '新建配色方案';

  @override
  String get novelReaderThemeNameTitle => '方案名称';

  @override
  String novelReaderThemeEditTitle(String name) {
    return '编辑「$name」';
  }

  @override
  String get novelReaderThemeEdit => '编辑方案';

  @override
  String get novelReaderThemeDeleteTitle => '删除配色方案';

  @override
  String novelReaderThemeDeleteContent(String name) {
    return '确定删除「$name」？绑定它的模式会回退到默认方案。';
  }

  @override
  String get novelReaderBackgroundColor => '背景颜色';

  @override
  String get novelReaderTextColor => '文字颜色';

  @override
  String get novelReaderPreviewText => '夜色温柔，街灯次第亮起，故事从这一页开始。';

  @override
  String get novelReaderColorScheme => '配色方案';

  @override
  String get novelReaderDialogueStyle => '对白样式';

  @override
  String get novelReaderDialogueQuoteCorner => '单层直角引号';

  @override
  String get novelReaderDialogueQuoteDoubleCorner => '双层直角引号';

  @override
  String get novelReaderDialogueQuoteCurlyDouble => '弯双引号';

  @override
  String get novelReaderDialogueQuoteStraightDouble => '英文直双引号';

  @override
  String get novelReaderDialogueAutomatic => '自动适配';

  @override
  String get novelReaderDialogueFollowBody => '跟随正文';

  @override
  String get novelReaderDialogueCustom => '自选颜色';

  @override
  String get novelReaderDialogueWeight => '字重';

  @override
  String get novelReaderDialogueMedium => '中等';

  @override
  String get novelReaderDialogueBold => '加粗';

  @override
  String get novelReaderDialogueBackground => '对白底色';

  @override
  String get novelReaderDialogueBackgroundStrength => '底色强度';

  @override
  String get novelReaderDialogueLowContrast => '对白与背景对比度较低';

  @override
  String get novelReaderDialoguePreviewText =>
      '「听。」她推开窗。『是风吗？』“是汽笛。”楼下有人喊：\"末班车来了！\"\n「故事里还有『未说完的话』，我们继续吧。」\n街灯亮起，远处传来列车经过的声音，像一段熟悉的旋律。\n『等到天亮，我们就一起出发。』\n「如果路上迷失方向，\n就记住窗边这盏灯，我会在这里等你回来。」\n她合上书，笑着望向窗外。她说：「这一句尚未结束……';

  @override
  String get novelReaderKeepScreenOn => '阅读时屏幕常亮';

  @override
  String get novelReaderIgnoreBlankParagraphs => '隐藏空白段落';

  @override
  String get novelReaderIgnoreBlankParagraphsDenseHint => '可以适当增大段距以免文字过于密集';

  @override
  String get novelReaderFocusMode => '专注模式';

  @override
  String get novelReaderFocusKeepStatusVisible => '不遮挡状态组件';

  @override
  String get novelReaderFocusTopBound => '上边界';

  @override
  String get novelReaderFocusBottomBound => '下边界';

  @override
  String get novelReaderFocusOpacity => '遮罩浓度';

  @override
  String get novelReaderIllustration => '插图';

  @override
  String get novelReaderImageFailed => '插图加载失败';

  @override
  String get novelReaderEmptyChapter => '本章节暂无正文';

  @override
  String get novelReaderEmptyVolume => '本卷暂无可阅读的正文';

  @override
  String get novelReaderLoadFailed => '正文加载失败，请重试或打开本地缓存';

  @override
  String get novelReaderLocked => '本卷暂不可访问，请确认拷贝账号的阅读权限';

  @override
  String get novelReaderLoginRequired => '请登录拷贝账号后重试';

  @override
  String get novelReaderCopyLogin => '登录拷贝账号';

  @override
  String get novelReaderOpenCache => '打开本地缓存';

  @override
  String get novelReaderNoCache => '本卷没有可用的本地缓存';

  @override
  String novelReaderUnnamedChapter(int number) {
    return '章节 $number';
  }

  @override
  String get copyAccountLoginTitle => '登录拷贝账号';

  @override
  String get copyAccountIndependentHint => '仅用于拷贝轻小说。登录、切换或退出此账号都不会改变当前主账号。';

  @override
  String get copyAccountStorageFailed => '无法保存拷贝账号，请稍后重试；原账号保持不变。';

  @override
  String get copyAccountLoginSuperseded => '账号状态已改变，本次登录已取消，请重试。';

  @override
  String get accountCenterTitle => '账号中心';

  @override
  String get accountCenterActiveLabel => '使用中的账号';

  @override
  String get accountCenterSavedLabel => '登录过的账号';

  @override
  String get accountCenterComicAccount => '漫画账号';

  @override
  String get accountCenterNovelAccount => '轻小说账号';

  @override
  String get accountCenterNovelCopyOnlyHint => '轻小说仅支持使用拷贝账号';

  @override
  String get accountCenterNotLoggedIn => '未登录';

  @override
  String get accountProfileMissing => '已登录（未获取资料）';

  @override
  String accountCenterRemoveConfirm(String name) {
    return '确定移除「$name」吗？仅删除本机保存的登录状态。';
  }

  @override
  String accountCenterNovelBoundToast(String name) {
    return '轻小说已切换到 $name';
  }

  @override
  String get accountViewTitle => '查看账号';

  @override
  String get accountViewUsernameLabel => '用户名';

  @override
  String get accountViewPasswordLabel => '密码';

  @override
  String get accountViewPasswordUnavailable => '未保存密码（该账号未勾选「记住账号」或使用令牌登录）';

  @override
  String get accountViewTokenLabel => '令牌 (Token)';

  @override
  String get accountViewCopiedToast => '已复制';

  @override
  String get novelTtsTitle => '听书';

  @override
  String get novelTtsPlay => '播放';

  @override
  String get novelTtsPause => '暂停';

  @override
  String get novelTtsPrevious => '上一句';

  @override
  String get novelTtsNext => '下一句';

  @override
  String get novelTtsClose => '关闭听书';

  @override
  String get novelTtsSettings => '听书设置';

  @override
  String get novelTtsVoice => '声音';

  @override
  String get novelTtsRate => '语速';

  @override
  String get novelTtsPitch => '音调';

  @override
  String get novelTtsRateAndPitch => '语速与音调';

  @override
  String get novelTtsSleepTimer => '定时关闭';

  @override
  String get novelTtsSleepOff => '关闭';

  @override
  String novelTtsSleepMinutes(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String get novelTtsSleepEndOfChapter => '播完本章';

  @override
  String get novelTtsAutoNextVolume => '卷末自动连播下一卷';

  @override
  String get novelTtsReturnToReading => '回到朗读位置';

  @override
  String get novelTtsReadFromHere => '从此处朗读';

  @override
  String get novelTtsLoading => '正在合成语音…';

  @override
  String get novelTtsPaused => '已暂停';

  @override
  String get novelTtsOriginalLayoutUnsupported => '原书排版暂不支持听书，请先在阅读设置中关闭原书排版';

  @override
  String get novelTtsRetry => '重试';

  @override
  String get novelTtsPreview => '声音试听';

  @override
  String get novelTtsPreviewHint => '点击声音使用当前语速与音调试听';

  @override
  String get novelTtsPreviewStop => '停止试听';

  @override
  String get novelTtsVoiceFemale => '女声';

  @override
  String get novelTtsVoiceMale => '男声';

  @override
  String get novelTtsNarrationVoice => '旁白';

  @override
  String get novelTtsSeparateDialogueVoices => '区分旁白与对话';

  @override
  String get novelTtsSeparateDialogueVoicesDesc => '仅对单独成行的对话生效，相邻对话在甲/乙间交替';

  @override
  String get novelTtsDialogueVoiceA => '甲';

  @override
  String get novelTtsDialogueVoiceB => '乙';

  @override
  String get novelTtsPreviewDialogueA => '「听到了吗？风好像停了。」';

  @override
  String get novelTtsPreviewDialogueB => '「嗯，我们出发吧。」';

  @override
  String get novelTtsHideBar => '隐藏听书状态栏';

  @override
  String get novelTtsShowBar => '显示听书状态栏';
}

/// The translations for Chinese, using the Han script (`zh_Hant`).
class AppLocalizationsZhHant extends AppLocalizationsZh {
  AppLocalizationsZhHant() : super('zh_Hant');

  @override
  String get settingsSearchTitle => '搜尋設定';

  @override
  String get settingsSearchHint => '搜尋設定名稱或關鍵字';

  @override
  String get settingsSearchEmpty => '沒有符合的設定';

  @override
  String settingsSearchPrerequisite(String reason) {
    return '需先調整：$reason';
  }

  @override
  String get historyModeOnline => '線上';

  @override
  String get historyModeLocal => '本機';

  @override
  String get localReadingHistoryTitle => '本機閱讀記錄';

  @override
  String get localHistorySearchHint => '搜尋作品名';

  @override
  String get localHistorySearchEmpty => '沒有符合的作品';

  @override
  String localHistoryTotal(int count) {
    return '共 $count 條閱讀記錄';
  }

  @override
  String get localHistorySwipeToDeleteHint => '左滑可刪除';

  @override
  String localHistoryPageProgress(int page, int total) {
    return '第 $page / $total 頁';
  }

  @override
  String localHistoryRemoveConfirm(String name) {
    return '確定移除《$name》的本機閱讀進度和已讀標記嗎？不會刪除下載內容、書籤或線上記錄。';
  }

  @override
  String localHistoryClearConfirm(String type) {
    return '確定清空本機所有$type閱讀進度和已讀標記嗎？不會刪除下載內容、書籤或線上記錄。';
  }

  @override
  String get browseHistorySeenLabel => '看到';

  @override
  String browseHistoryUpdatedAt(String time) {
    return '更新於 $time';
  }

  @override
  String get comicTabLabel => '漫畫';

  @override
  String get novelTitle => '輕小說';

  @override
  String get novelDownloadUnavailable => '該卷未下載或本機檔案已損壞，請前往下載中心重新下載。';

  @override
  String get cacheCategoryNovelHistory => '輕小說閱讀記錄';

  @override
  String get cacheNovelTextLabel => '輕小說正文快取';

  @override
  String get cacheNovelTextDesc => '已閱讀卷冊的本機正文，清除後重新線上閱讀需要重新請求；已下載到本機的分卷不受影響。';

  @override
  String get cacheNovelTextClearConfirm =>
      '清除已快取的輕小說正文？閱讀進度會保留，但離線時將無法繼續閱讀這些卷冊。';

  @override
  String get cacheNovelTextCleared => '已清除輕小說正文快取';

  @override
  String get searchTabLabel => '搜尋';

  @override
  String get discoverTabLabel => '發現';

  @override
  String get searchFilterAll => '全部';

  @override
  String get searchEmptyResults => '沒有找到相關漫畫，試試其他關鍵詞';

  @override
  String get searchRequestFailed => '搜尋失敗，請重試';

  @override
  String get discoverEmptyResults => '暫無符合條件的漫畫，試試其他篩選條件';

  @override
  String get discoverRequestFailed => '漫畫載入失敗，請重試';

  @override
  String get discoverFiltersFailed => '篩選項載入失敗，請重試';

  @override
  String get bookshelfTabLabel => '書架';

  @override
  String get profileTabLabel => '我的';

  @override
  String get noticeAnnouncementsTitle => '公告';

  @override
  String get noticeRemoteSectionTitle => '通知';

  @override
  String get startupNoticeTitle => '重要通知';

  @override
  String get startupNoticeBody =>
      '此前已發布通知，明確提醒大家：**不要在任何公開平台（抖音、B站等）宣傳、推廣本應用**，但目前仍有人公開傳播。\n\n不允許公開宣傳，是為了**避免使用者規模擴大、引起官方注意，使應用面臨制裁風險**。去年已經發生過一次類似的事情，希望不要重演。\n\n不要為了一些按讚或關注，讓kira面臨同樣的風險。希望大家理解並配合，不在公開平台發布相關宣傳內容，否則到頭來又是空悲切。';

  @override
  String get startupNoticeAcknowledge => '我知道了';

  @override
  String startupNoticeAcknowledgeCountdown(int seconds) {
    return '我知道了（$seconds 秒）';
  }

  @override
  String startupNoticeSaveFailed(String reason) {
    return '儲存失敗：$reason';
  }

  @override
  String get disclaimerTitle => '免責聲明';

  @override
  String get disclaimerAgreeNote =>
      '繼續使用本應用，即表示您已閱讀、理解並同意上述說明；如您不同意，請立即停止使用並退出本應用。';

  @override
  String get disclaimerConfirmAgeAndTerms => '我已年滿 18 歲，並已仔細閱讀、充分理解且同意上述全部條款';

  @override
  String get disagreeAndExit => '不同意並退出';

  @override
  String get confirmButton => '確認';

  @override
  String get cancelButton => '取消';

  @override
  String get deleteButton => '刪除';

  @override
  String get loadingInProgress => '載入中';

  @override
  String get loadingFailed => '載入失敗';

  @override
  String get retryButton => '重試';

  @override
  String get startupFailedTitle => '啟動失敗';

  @override
  String get startupFailedBody =>
      '應用程式初始化沒有完成，通常是安裝包與裝置環境不匹配。可先重試；若仍失敗，請解除安裝後重新安裝，或把下面的錯誤資訊回饋給開發者。';

  @override
  String get startupFailedDetails => '錯誤資訊';

  @override
  String get noContent => '暫無內容';

  @override
  String get copyHomeEmptyResponse => '暫無可顯示內容';

  @override
  String get hotRecommend => '熱門推薦';

  @override
  String get comicRanking => '漫畫排行';

  @override
  String get rankingAuthorWorks => '作者作品';

  @override
  String get rankingThemeWorks => '主題作品';

  @override
  String get rankingNoAuthorWorks => '暫無作者作品';

  @override
  String get rankingNoThemeWorks => '暫無主題作品';

  @override
  String get rankingNoComics => '暫無漫畫';

  @override
  String get moreButton => '更多';

  @override
  String get dayRank => '日榜';

  @override
  String get weekRank => '週榜';

  @override
  String get monthRank => '月榜';

  @override
  String get copyRecommend => '推薦';

  @override
  String get copyRanking => '排行榜';

  @override
  String get copyHotUpdate => '熱門更新';

  @override
  String get copyNewArrival => '全新上架';

  @override
  String get copyFinished => '已完結';

  @override
  String get copyTopics => '專題';

  @override
  String get copyTopicComics => '專題漫畫';

  @override
  String get switchToHotHome => '切換到 HOT 首頁';

  @override
  String get switchToCopyHome => '切換到 COPY 首頁';

  @override
  String get homeSourceHot => '熱辣';

  @override
  String get homeSourceCopy => '拷貝';

  @override
  String get switchToHotSource => '切換到熱辣源';

  @override
  String get switchToCopySource => '切換到拷貝源';

  @override
  String get localComicsTitle => '本地漫畫';

  @override
  String get noLocalComicsTitle => '還沒有本地漫畫';

  @override
  String get noLocalComicsSubtitle => '去漫畫詳情頁下載章節後，這裡會顯示離線內容';

  @override
  String get deleteLocalComicsTitle => '刪除本地漫畫';

  @override
  String deleteLocalComicsContent(int count) {
    return '確定刪除選中的 $count 部本地漫畫嗎？已下載章節和封面都會被刪除。';
  }

  @override
  String selectedCount(int count, String unit) {
    return '已選 $count $unit';
  }

  @override
  String selectedItems(int count) {
    return '已選 $count 部';
  }

  @override
  String downloadedCountUnit(int count, String unit) {
    return '已下載 $count $unit';
  }

  @override
  String localChaptersTitle(int count) {
    return '本地章節 ($count)';
  }

  @override
  String get deleteLocalChaptersTitle => '刪除本地章節';

  @override
  String deleteChaptersConfirm(int count) {
    return '確定刪除選中的 $count 個章節嗎？';
  }

  @override
  String deletedChaptersCount(int count) {
    return '已刪除 $count 個章節';
  }

  @override
  String get viewOnlineDetail => '檢視線上詳情';

  @override
  String get manageChapters => '管理章節';

  @override
  String get selectAll => '全選';

  @override
  String get sortReverse => '逆序（新→舊）';

  @override
  String get sortNormal => '正序（舊→新）';

  @override
  String get comicDetailEnableAutoLocate => '開啟自動定位上次閱讀章節';

  @override
  String get comicDetailDisableAutoLocate => '關閉自動定位上次閱讀章節';

  @override
  String get novelDetailGridLayout => '切換為網格佈局';

  @override
  String get novelDetailListLayout => '切換為列表佈局';

  @override
  String novelDetailChapterCount(int count) {
    return '$count 章';
  }

  @override
  String get openDownloadFolder => '開啟下載位置';

  @override
  String get batchManage => '批量管理';

  @override
  String get comicLabel => '漫畫';

  @override
  String get hasUpdate => '有更新';

  @override
  String get updateBadge => '更新';

  @override
  String get unread => '未讀';

  @override
  String get filterLabel => '篩選';

  @override
  String get bookshelfRefreshSettings => '重新整理設定';

  @override
  String get manualRefreshOnly => '僅手動重新整理';

  @override
  String get refreshPages => '重新整理頁數';

  @override
  String get cacheTtl => '快取有效期限';

  @override
  String get minutesUnit => '分鐘';

  @override
  String get hoursUnit => '小時';

  @override
  String pageCountLabel(int count) {
    return '$count 頁';
  }

  @override
  String refreshedAt(String time) {
    return '重新整理於 $time';
  }

  @override
  String get sortByUpdate => '更新';

  @override
  String get sortByFavorite => '收藏';

  @override
  String get sortByRead => '閱讀';

  @override
  String get sortLabel => '排序';

  @override
  String get sortMethod => '排序方式';

  @override
  String get sortByUpdateTime => '作品更新時間';

  @override
  String sortByUpdateTimeDesc(String type) {
    return '按$type最新章節的更新時間排序';
  }

  @override
  String get sortByFavoriteTime => '收藏時間';

  @override
  String get sortByFavoriteTimeDesc => '按加入書架的時間排序';

  @override
  String get sortByBrowseTime => '瀏覽時間';

  @override
  String get sortByBrowseTimeDesc => '按最近瀏覽的時間排序';

  @override
  String get bookshelfEmpty => '書架空空如也';

  @override
  String goFindSomething(String type) {
    return '去找點好看的$type吧';
  }

  @override
  String get refreshButton => '重新整理';

  @override
  String get noComicUpdates => '沒有漫畫更新';

  @override
  String get noUnreadComics => '沒有未讀漫畫';

  @override
  String get noComicUpdatesOrUnread => '沒有有更新或未讀的漫畫';

  @override
  String get noNovelUpdates => '沒有輕小說更新';

  @override
  String get noUnreadNovels => '沒有未讀輕小說';

  @override
  String get noNovelUpdatesOrUnread => '沒有有更新或未讀的輕小說';

  @override
  String get backToTop => '回到頂部';

  @override
  String get refreshSuccess => '重新整理成功';

  @override
  String get refreshFailed => '重新整理失敗';

  @override
  String refreshFailedDetail(String detail) {
    return '重新整理失敗：$detail';
  }

  @override
  String get loginExpiredTitle => '登入已過期';

  @override
  String get loginExpiredBookshelfContent => '書架需要登入後才能繼續使用，是否現在重新登入？';

  @override
  String get laterButton => '稍後再說';

  @override
  String get goLoginButton => '去登入';

  @override
  String get loginToViewBookshelf => '登入後可繼續檢視書架';

  @override
  String searchHint(String mode) {
    return '搜尋$mode…';
  }

  @override
  String get searchClearTooltip => '清空搜尋內容';

  @override
  String get hotSearchTitle => '熱門搜尋';

  @override
  String get allTagsTitle => '全部標籤';

  @override
  String get tagsExpandAll => '展開';

  @override
  String get tagsCollapseAll => '收起';

  @override
  String get popularOrder => '熱度';

  @override
  String get updateOrder => '更新';

  @override
  String get loadMore => '載入更多';

  @override
  String get loadMoreFailed => '載入更多失敗，請重試';

  @override
  String loadMoreProgress(int loaded, int total) {
    return '載入更多（$loaded/$total）';
  }

  @override
  String searchResultSummary(String query, int total, String mode) {
    return '搜尋 \"$query\" 找到 $total 個$mode結果';
  }

  @override
  String openFolderFailed(String error) {
    return '開啟資料夾失敗：$error';
  }

  @override
  String openFolderPathCopied(String path) {
    return '無法直接開啟資料夾，已複製路徑：$path';
  }

  @override
  String get deleteToastPrefix => '已刪除 ';

  @override
  String get deleteToastSuffixComic => ' 部本地漫畫';

  @override
  String localDeleteResult(int removed, int remaining) {
    return '已刪除 $removed 部，$remaining 部未刪除';
  }

  @override
  String get chapterUnit => '章';

  @override
  String get profilePreferencesGroup => '偏好設定';

  @override
  String get profileReadingDataGroup => '閱讀與資料';

  @override
  String get profileMessagesAboutGroup => '訊息與關於';

  @override
  String get generalHabitsGroup => '使用習慣';

  @override
  String get generalToolsGroup => '工具';

  @override
  String get generalTitle => '通用';

  @override
  String get remoteNoticeTitle => '通知';

  @override
  String get remoteNoticeDesc => '開啟後啟動時自動檢查通知，6小時內不重複檢查；進入通知中心始終獲取最新通知';

  @override
  String get noticeSettingsTooltip => '通知設定';

  @override
  String get bannerVisibleTitle => '顯示 Banner';

  @override
  String get autoCheckClipboardSharedLinksTitle => '自動識別剪貼簿分享連結';

  @override
  String get backExitConfirmTitle => '返回兩次退出應用';

  @override
  String get backAgainToExitToast => '再次返回退出應用';

  @override
  String get languageTitle => '語言';

  @override
  String get languageSystem => '跟隨系統';

  @override
  String get languageSimplified => '簡體中文';

  @override
  String get languageTraditional => '繁體中文';

  @override
  String get cacheManagementTitle => '快取管理';

  @override
  String get settingsBackupEmptyFile => '檔案裡沒有可匯入的設定';

  @override
  String get settingsBackupInvalidJson => '設定格式不是有效的 JSON';

  @override
  String get settingsBackupInvalidFormat => '設定格式不正確';

  @override
  String get settingsBackupWrongApp => '這不是 Kira 的設定備份';

  @override
  String get settingsBackupUnsupportedVersion => '備份版本不受支援';

  @override
  String get settingsBackupMissingContent => '設定內容缺失或格式不正確';

  @override
  String get settingsBackupUnsupportedField => '設定中包含不支援的欄位';

  @override
  String get settingsBackupInvalidFieldFormat => '設定欄位格式不正確';

  @override
  String get settingsBackupUnsupportedFieldType => '設定欄位類型不受支援';

  @override
  String get resetAppTitle => '重設應用';

  @override
  String appResetToast(int count) {
    return '應用已重設，已清除 $count 項本地資料';
  }

  @override
  String resetFailed(String error) {
    return '重設失敗：$error';
  }

  @override
  String get copyButton => '複製';

  @override
  String get confirmResetAppTitle => '確認重設應用';

  @override
  String get resetAppWarning => '此操作會清除應用本地儲存的設定、帳號、閱讀記錄和快取，且無法復原。';

  @override
  String resetAppInstruction(String text) {
    return '如需繼續，請在下方輸入框中輸入「$text」。';
  }

  @override
  String get confirmTextLabel => '確認文字';

  @override
  String get confirmResetButton => '確認重設';

  @override
  String get errorLogTitle => '錯誤日誌';

  @override
  String get closeButton => '關閉';

  @override
  String get profileCopyCredentialLabel => '拷貝漫畫';

  @override
  String get profileHotCredentialLabel => '熱辣漫畫';

  @override
  String get accountAddedToast => '帳號已新增';

  @override
  String get accountSwitchedToast => '帳號已切換';

  @override
  String get addAccountButton => '新增帳號';

  @override
  String get switchAccountFailedToast => '切換失敗，請重試';

  @override
  String get logoutTitle => '登出';

  @override
  String get logoutConfirmContent => '確定要登出嗎？';

  @override
  String get userInfoRefreshedToast => '使用者資訊已重新整理';

  @override
  String get userInfoRefreshFailedToast => '重新整理失敗，請重試';

  @override
  String userInfoRefreshFailedDetail(String detail) {
    return '重新整理失敗：$detail';
  }

  @override
  String get tokenUnavailableToast => '暫無可複製的權杖';

  @override
  String get tokenCopiedToast => '權杖已複製';

  @override
  String get appearanceFontMotionGroup => '字型與動效';

  @override
  String get appearanceNavigationGroup => '導覽列';

  @override
  String get appearanceIconDisplayGroup => '圖示與顯示';

  @override
  String get appearanceTitle => '外觀';

  @override
  String get appearanceLogoChanged => '圖示已更換，桌面可能稍後重新整理';

  @override
  String appearanceLogoFailed(String reason) {
    return '無法更換圖示：$reason';
  }

  @override
  String get appearanceLogoSaveFailed => '無法更換圖示：寫入本機設定失敗';

  @override
  String get appearanceColorPickerHeading => '點擊色盤選擇一個自訂主題色';

  @override
  String get appearanceColorPickerSubheading => '拖動取色點，即時預覽主題色';

  @override
  String appearanceThemeColorUpdated(String color) {
    return '主題配色已更新為 $color';
  }

  @override
  String get appearanceBottomNavLabelMode => '底部導覽列文字';

  @override
  String get appearanceBottomNavLabelModeSelectedOnly => '選中時顯示';

  @override
  String get appearanceBottomNavLabelModeHidden => '不顯示文字';

  @override
  String get appearanceBottomNavLabelModeAlways => '始終顯示文字';

  @override
  String get appearanceFloatingNavLabelModeHint => '懸浮底欄不支援始終顯示文字，已改為選中時顯示';

  @override
  String get appearanceNavOrder => '導覽列順序';

  @override
  String get appearanceNavOrderDragHint => '長按可拖放排序';

  @override
  String get appearanceNavSwipeTitle => '左右滑動切換頁面';

  @override
  String get appearanceFloatingNavTitle => '懸浮導覽列';

  @override
  String get appearanceAppIcon => '應用圖示';

  @override
  String get appearanceRefreshRateTitle => '螢幕重新整理率';

  @override
  String get appearanceInterfaceStyle => '介面風格';

  @override
  String get appearanceInterfaceStyleDefault => '預設';

  @override
  String get appearanceInterfaceStyleInk => '漫繪';

  @override
  String get appearanceInterfaceStyleSaveFailed => '無法儲存介面風格：寫入本機設定失敗';

  @override
  String appearanceInterfaceStyleSaveFailedDetail(String reason) {
    return '無法儲存介面風格：$reason';
  }

  @override
  String get appearanceThemeMode => '主題模式';

  @override
  String get appearanceSystemMode => '系統';

  @override
  String get appearanceLightMode => '淺色';

  @override
  String get appearanceDarkMode => '深色';

  @override
  String get appearanceDarkCoverBrightness => '暗色模式封面亮度';

  @override
  String get appearanceCardShadowSize => '統一陰影大小';

  @override
  String get appearanceTextScale => '全域文字縮放';

  @override
  String get appearanceThemeStyle => '主題風格';

  @override
  String get appearanceThemeColor => '主題配色';

  @override
  String get appearanceDynamicColor => '動態顏色';

  @override
  String get appearanceAmoledDark => 'AMOLED 純黑模式';

  @override
  String get appearanceReduceMotionTitle => '減少動畫';

  @override
  String appearanceRefreshRateRequested(String rate) {
    return '已請求重新整理率 $rate';
  }

  @override
  String get appearanceRefreshRateSaved => '重新整理率偏好已儲存';

  @override
  String get appearanceAutoSystem => '自動（跟隨系統）';

  @override
  String get appearanceAutoShort => '自動';

  @override
  String appearanceAutoRefreshRate(int rate) {
    return '自動 · ${rate}Hz';
  }

  @override
  String appearanceRefreshRateCurrent(int rate) {
    return '${rate}Hz（目前）';
  }

  @override
  String get appearanceRefreshRateDesc => '實際生效取決於系統和螢幕，部分裝置可能需要重啟應用後完全生效。';

  @override
  String get appearanceDefaultFontRestored => '已恢復系統預設字型，重啟應用後完全生效';

  @override
  String appearanceFontChanged(String font) {
    return '字型已切換為 $font';
  }

  @override
  String appearanceFontLoadFailed(String error) {
    return '載入字型失敗：$error';
  }

  @override
  String get appearanceAppFont => '應用字型';

  @override
  String get appearanceDesktopFont => '系統字型';

  @override
  String get appearanceSystemDefault => '系統預設';

  @override
  String get appearanceChooseFont => '選擇字型';

  @override
  String get appearanceSearchFont => '搜尋字型';

  @override
  String get appearanceFontDeleteTitle => '刪除字型';

  @override
  String appearanceFontDeleteContent(String fontId) {
    return '確定要刪除字型 $fontId 嗎？刪除後將恢復為系統預設字型。';
  }

  @override
  String get appearanceFontDownloadFailed => '字型下載失敗';

  @override
  String get appearanceFontDownloadTooltip => '下載字型';

  @override
  String get appearanceFontNotDownloaded => '未下載';

  @override
  String get appearanceFontDownloadTitle => '下載字型';

  @override
  String appearanceFontDownloadPrompt(String fontName) {
    return '字型 $fontName 尚未下載，是否現在下載並套用？';
  }

  @override
  String get appearanceAddCustomFont => '新增自訂字型';

  @override
  String get appearanceCustomFontNameLabel => '字型名稱';

  @override
  String get appearanceCustomFontNameHint => '例如：Source Han Sans';

  @override
  String get appearanceCustomFontUrlLabel => '字型下載連結';

  @override
  String get appearanceCustomFontUrlHint => 'https://example.com/font.ttf';

  @override
  String get appearanceCustomFontInvalid => '請填寫有效的字型名稱與 HTTP(S) 下載連結';

  @override
  String appearanceCustomFontAdded(String fontName) {
    return '已新增字型 $fontName';
  }

  @override
  String get appearanceCustomFontBadge => '自訂';

  @override
  String get appearanceImportLocalFont => '從本機匯入字型';

  @override
  String get appearanceImportFontInvalid => '無法讀取該字型檔案，請選擇有效的 .ttf / .otf 字型';

  @override
  String appearanceImportFontFailed(String error) {
    return '匯入字型失敗：$error';
  }

  @override
  String get appearanceCustomFontRemoveTitle => '移除自訂字型';

  @override
  String appearanceCustomFontRemoveContent(String fontName) {
    return '確定要移除自訂字型 $fontName 嗎？';
  }

  @override
  String get cacheFontSection => '字型快取';

  @override
  String get cacheFontLabel => '下載字型';

  @override
  String get cacheFontDesc => '已下載的字型的字型檔案，刪除後將恢復為系統預設字型。';

  @override
  String get cacheClearFontTitle => '清除字型快取';

  @override
  String cacheClearFontContent(int count, String size) {
    return '確定要刪除 $count 個字型檔案（$size）嗎？刪除後將恢復為系統預設字型。';
  }

  @override
  String get cacheFontClearedToast => '字型快取已清除';

  @override
  String cacheFontDataTarget(int count, String size) {
    return '$count 個字型檔案（$size）';
  }

  @override
  String get networkTitle => '網路';

  @override
  String get networkSelectionMode => '選擇模式';

  @override
  String get networkAutoTestEnabled => '定時測速並切換線路';

  @override
  String get networkAutoTestInterval => '測速間隔';

  @override
  String get networkModeRoute => '線路';

  @override
  String networkRouteLabel(int index) {
    return '線路 $index';
  }

  @override
  String get networkTestingNodes => '正在檢測各節點…';

  @override
  String networkSpeedTestFailedDetail(String detail) {
    return '測速失敗：$detail';
  }

  @override
  String get networkHighLatencyHint => '目前線路延遲較高';

  @override
  String get networkRateLimitMessage => '請求過於頻繁，已被限速，請稍後再試';

  @override
  String networkRequestFailedCode(String code) {
    return '請求失敗（code: $code）';
  }

  @override
  String get networkCopyLoginHost => '拷貝連結';

  @override
  String get networkCopyApiHost => '拷貝 API 連結';

  @override
  String get networkHotWebHost => '熱辣連結';

  @override
  String get networkSystemProxyNotDetected => '系統代理：未檢測到';

  @override
  String get networkManualProxyNotConfigured => '手動代理：未設定';

  @override
  String get networkOtherRouteGroup => '其他';

  @override
  String get networkProxySettings => '代理設定';

  @override
  String get networkRefreshSystemProxy => '重新檢測系統代理';

  @override
  String get networkProxySystem => '系統';

  @override
  String get networkProxyManual => '手動';

  @override
  String get networkProxyDirect => '直連';

  @override
  String get networkProxyDirectActive => '直連（不使用代理）';

  @override
  String get networkProxyDirectHint => '已忽略系統代理，所有請求直接連線';

  @override
  String get networkProxyAddress => '代理地址';

  @override
  String get networkProxyAddressHint =>
      '127.0.0.1:7890 或 http://127.0.0.1:7890';

  @override
  String get networkSaveAndEnableManualProxy => '儲存並啟用手動代理';

  @override
  String get networkAdvancedSettings => '進階設定';

  @override
  String get networkCopyLoginDomain => '拷貝網頁域名';

  @override
  String get networkHotWebDomain => '熱辣網頁域名';

  @override
  String get networkCopyLoginDomainHint => '拷貝帳號登入介面使用的域名，登入失敗時可切換重試';

  @override
  String get networkCopyLoginDomainDefault => '預設';

  @override
  String get networkCopyLoginDomainCustom => '自訂';

  @override
  String get networkCopyLoginDomainEditTitle => '修改網頁域名';

  @override
  String get networkCopyLoginDomainDuplicate => '該域名已在列表中';

  @override
  String get networkCopyApiUrl => 'API URL';

  @override
  String get networkCopyAppVersion => '請求版本號';

  @override
  String get networkCopyVersionCode => 'versionCode';

  @override
  String get networkCopyAutoUpdate => '每天自動更新';

  @override
  String get networkCopyAutoUpdateNever => '尚未更新';

  @override
  String networkCopyAutoUpdateLast(String time) {
    return '上次更新：$time';
  }

  @override
  String get networkFill => '填入';

  @override
  String get networkAverageTesting => '平均：檢測中';

  @override
  String get networkAverageTimeout => '平均：逾時';

  @override
  String networkAverageLatency(int milliseconds) {
    return '平均：$milliseconds ms';
  }

  @override
  String networkNodeLabel(int index) {
    return '節點 $index';
  }

  @override
  String get networkTesting => '檢測中';

  @override
  String get networkTimeout => '逾時';

  @override
  String get networkNoSystemProxyDetected => '未檢測到系統代理';

  @override
  String networkSystemProxyDetected(String proxy) {
    return '已檢測到 $proxy';
  }

  @override
  String get networkCopyAdvancedSaved => '已儲存 COPY 進階設定';

  @override
  String get networkCopyAdvancedReset => '已重設 COPY 進階設定';

  @override
  String networkCopyAutoFilled(String apiHost, String version) {
    return '已自動填入 COPY API 地址：$apiHost，版本號：$version';
  }

  @override
  String get networkCopyFillIncomplete => '遠端設定不完整，缺少或無效的欄位已保留原值';

  @override
  String networkAutoFillFailed(String error) {
    return '自動填入失敗：$error';
  }

  @override
  String get networkInvalidProxyAddress => '請輸入有效的代理地址，例如 127.0.0.1:7890';

  @override
  String networkProxyEnabled(String proxy) {
    return '已啟用 $proxy';
  }

  @override
  String get networkStatusGood => '網路通暢';

  @override
  String networkStatusGoodHint(int ms) {
    return '目前延遲 $ms ms，狀態良好';
  }

  @override
  String get networkStatusGoodFallback => '節點網路狀態良好';

  @override
  String get networkStatusWarn => '延遲偏高';

  @override
  String networkStatusWarnHint(int ms) {
    return '目前延遲約 $ms ms';
  }

  @override
  String get networkStatusBad => '網路異常';

  @override
  String get networkStatusBusy => '正在檢測';

  @override
  String get networkStatusUnknown => '尚未檢測';

  @override
  String get networkStatusUnknownHint => '點擊線路按鈕測速，了解各節點延遲';

  @override
  String get networkTestLatencyShort => '測速';

  @override
  String get networkModeFixedNodeShort => '節點';

  @override
  String get networkCurrentInUse => '使用中';

  @override
  String get networkNodesSectionTitle => '線路與節點';

  @override
  String get aiConfigTitle => 'AI 設定';

  @override
  String get aiConfigNewChat => '新對話';

  @override
  String get aiConfigProvidersTitle => 'AI 供應商';

  @override
  String get aiConfigAdd => '新增';

  @override
  String aiConfigProviderSummary(int count, String format, String baseUrl) {
    return '$count 個模型 · $format\n$baseUrl';
  }

  @override
  String get aiConfigEdit => '編輯';

  @override
  String get aiConfigCustomProvider => '自訂供應商';

  @override
  String get aiConfigZhipuName => '智譜清言';

  @override
  String get aiConfigAddModel => '新增模型';

  @override
  String get aiConfigModelIdLabel => '模型 ID';

  @override
  String get aiConfigFillBaseUrlAndApiKey => '請先填寫 Base URL 和 API Key';

  @override
  String aiConfigFetchModelsFailed(String error) {
    return '獲取模型失敗：$error';
  }

  @override
  String get aiConfigNoAvailableModels => '未獲取到可用模型';

  @override
  String get aiConfigSearchModel => '搜尋模型';

  @override
  String get aiConfigAddSelected => '新增所選';

  @override
  String get aiConfigAddProvider => '新增供應商';

  @override
  String get aiConfigEditProvider => '編輯供應商';

  @override
  String get aiConfigProviderNameLabel => '供應商名稱';

  @override
  String get aiConfigCustomNameLabel => '自訂名稱';

  @override
  String get aiConfigCustomNameHint => 'OpenAI / One API / 自訂';

  @override
  String get aiConfigApiFormatLabel => '介面格式';

  @override
  String get aiConfigDefaultModelLabel => '預設模型';

  @override
  String get aiConfigNoSelection => '未選擇';

  @override
  String get aiConfigFetch => '獲取模型';

  @override
  String get aiConfigClear => '清空';

  @override
  String get aiConfigGetZhipuApiKey => '獲取智譜 API 金鑰';

  @override
  String get aiConfigAgnesName => 'Agnes';

  @override
  String get aiConfigGetAgnesApiKey => '獲取 Agnes API 金鑰';

  @override
  String get aiConfigProviderSaved => '供應商已儲存';

  @override
  String get aiConfigConfigureBaseUrlAndApiKey => '請先設定 Base URL 和 API 金鑰';

  @override
  String get aiConfigModelReturnedEmpty => '(模型未返回內容)';

  @override
  String aiConfigRequestFailed(String error) {
    return '請求失敗：$error';
  }

  @override
  String aiConfigPartialResponseError(String content, String error) {
    return '$content\n\n[出錯：$error]';
  }

  @override
  String get aiConfigSessionHistory => '會話歷史';

  @override
  String get aiConfigNewSession => '新會話';

  @override
  String get aiConfigNoSessionHistory => '暫無歷史會話';

  @override
  String aiConfigMessageCount(int count) {
    return '$count 條訊息';
  }

  @override
  String get aiConfigDeleteSession => '刪除會話';

  @override
  String get aiConfigClearSessions => '清空會話';

  @override
  String get aiConfigProviderConfig => '介面設定';

  @override
  String get aiConfigClearChat => '清空對話';

  @override
  String get aiConfigInputHint => '說點什麼…';

  @override
  String get aiConfigSend => '傳送';

  @override
  String get aiConfigReadyEmptyHint => '設定 AI 後可以在章節評論中用於總結評論和屏蔽劇透';

  @override
  String get aiConfigSetupEmptyHint => '先在右上角設定介面';

  @override
  String get aiLegacyDefaultPromptBasic =>
      '先梳理評論區的主流聲音、分歧點、大家吐槽/誇讚的核心內容；之後直抒胸臆，大膽表達你的立場，好壞直接點明，不中和、不打太極；絕對不要虛構漫畫劇情，所有內容都基於現有評論；語言幹練接地氣，用 Markdown 輸出一份犀利總結，類似下面的格式：\n### 大家在聊什麼 （不超過7項，取多數人討論的，每一項字數保持在25字以內）\n- 很多人都表示...\n- 有些人覺得...\n- 個別人認為...\n### 我的評論\n（發表你的評論，簡短10-20字左右，不要附和他人觀點，不是對其他人的看法，而是直接說你自己的看法或吐槽，表現得自然一點）';

  @override
  String get aiDefaultPromptBasic =>
      '先梳理評論區的主流聲音、分歧點、大家吐槽/誇讚的核心內容；之後直抒胸臆，大膽表達你的立場，好壞直接點明，不中和、不打太極；絕對不要虛構漫畫劇情，所有內容都基於現有評論；語言幹練接地氣，用 Markdown 輸出一份犀利總結，類似下面的格式：\n### 大家在聊什麼 （不超過7項，取多數人討論的，每一項字數保持在25字以內）\n- 角色A做了什麼...\n- 很多人吐槽...\n- xxxx...\n### 我的評論\n（發表你的評論，簡短10-20字左右，不要附和他人觀點，不是對其他人的看法，而是直接說你自己的看法或吐槽，表現得自然一點）';

  @override
  String get aiSpoilerAnalysisPromptAppendix =>
      '【劇透分析附加要求】\n使用者已開啟劇透分析。請在遵循上方提示詞的基礎上，額外滿足以下要求：\n- 正文總結中不要複述、描述、暗示或概括任何劇透內容；\n- 可以輸出 **劇透警告**，但僅當存在劇透評論時才輸出此段，且只能寫\"本章評論中有 N（這個N是劇透的數量） 處涉及劇透，已遮罩\"這一句，絕對不要描述、暗示或概括任何劇情/轉折/結局；如果沒有任何劇透評論則整段省略。\n\n【劇透的判定標準 · 非常重要】\n只有同時滿足以下全部條件的評論才應標記為劇透：\n- 明確透露（包含猜測，有些使用者會透過猜測進行劇透）了尚未在目前章節及之前出場過的劇情走向、角色命運（死亡、復活、背叛等）或結局結果；\n- 普通的感想（如\"太好看了\"\"畫風不錯\"）、角色喜愛（如\"XX好帥\"）、對已發生情節的正常討論、對後續的模糊期待（如\"期待下一話\"）【不算】劇透；\n【機讀輸出】使用者訊息中每條評論開頭都是它的數字 id（形如 \"81216. xxx: ...\"）。在整篇輸出的最末尾追加一個 fenced code block（用三個反引號包裹），裡面只放一個 JSON 數字陣列，列出【高度劇透嫌疑】的評論 id：\n```\n[81216, 81230]\n```\n如果沒有任何高度劇透的評論，依然必須輸出該程式碼區塊，陣列為空：\n```\n[]\n```\n硬性要求：\n1) 必須是整篇輸出的最後一段，下面不要再寫任何字；\n2) 必須用三個反引號包裹（語言標識寫不寫都行）；\n3) 中括號裡只能有數字和英文逗號，不要寫解釋、不要帶 id= 前綴；\n4) 哪怕沒有劇透也要寫空陣列 []，不能省略整個程式碼區塊；\n';

  @override
  String get aiPromptBasicName => '基礎提示詞';

  @override
  String get noticeCenterTitle => '通知中心';

  @override
  String get downloadCenterTitle => '下載中心';

  @override
  String get browseHistoryTitle => '瀏覽記錄';

  @override
  String get bookmarksTitle => '書籤';

  @override
  String get sideNavBrowseLabel => '瀏覽';

  @override
  String get sideNavDownloadLabel => '下載';

  @override
  String bookmarksTabClearContent(String type) {
    return '確定清空所有$type書籤？';
  }

  @override
  String get novelBookmarksEmptySubtitle => '閱讀輕小說時，點擊工具列右上角新增書籤';

  @override
  String get bookmarksLoadFailed => '書籤載入失敗，請重試';

  @override
  String bookmarksUpdateFailedDetail(String detail) {
    return '書籤儲存失敗：$detail';
  }

  @override
  String get bookmarksSearchHint => '搜尋書名或章節';

  @override
  String get bookmarksSearchEmpty => '沒有找到相關書籤，試試其他關鍵詞';

  @override
  String get statsTitle => '閱讀統計';

  @override
  String continueReadingPageLabel(int page) {
    return '第 $page 頁';
  }

  @override
  String get continueReadingChapterFallback => '未知章節';

  @override
  String get statsEnableTitle => '閱讀統計';

  @override
  String get statsEnableButton => '開啟';

  @override
  String get statsDisableButton => '統計功能';

  @override
  String get statsRecordComics => '讀過的漫畫與輕小說數量';

  @override
  String get statsRecordChapters => '讀過的章節與小說卷數';

  @override
  String get statsRecordPages => '漫畫閱讀頁數與小說閱讀字數';

  @override
  String get statsRecordTags => '常看類型';

  @override
  String get statsRecordHeatmap => '每日閱讀活躍度熱力圖';

  @override
  String get statsPrivacyNote => '資料僅儲存在本地，不上傳伺服器，可隨時關閉或清除。';

  @override
  String get statsComicsRead => '漫畫';

  @override
  String get statsNovelsRead => '小說';

  @override
  String get statsNovelVolumesRead => '卷數';

  @override
  String get statsNovelWordsRead => '字數';

  @override
  String get statsNovelChartStyleBarDesc => '按天展示兩週閱讀字數';

  @override
  String get statsVisibilityHint => '僅隱藏此類統計，不停止記錄';

  @override
  String get statsKeepAtLeastOneType => '至少顯示一類統計';

  @override
  String statsClearTypeConfirmTitle(String type) {
    return '清除$type閱讀統計？';
  }

  @override
  String statsClearTypeConfirmContent(String type) {
    return '將刪除全部$type閱讀統計，不影響另一類統計，此操作不可復原。';
  }

  @override
  String get statsAccuracyHint => '統計數據供參考，並非精確數據';

  @override
  String statsNovelWordsOnDate(int count) {
    return '$count 字';
  }

  @override
  String get statsChaptersRead => '章節';

  @override
  String get statsPagesRead => '頁數';

  @override
  String get statsTopTags => '常看類型';

  @override
  String get statsNoTags => '暫無標籤資料';

  @override
  String get statsActivityHeatmap => '閱讀活躍度';

  @override
  String get statsHeatmapLess => '少';

  @override
  String get statsHeatmapMore => '多';

  @override
  String get statsHeatmapWeekdayMon => '一';

  @override
  String get statsHeatmapWeekdayWed => '三';

  @override
  String get statsHeatmapWeekdayFri => '五';

  @override
  String statsRecordingSince(String date) {
    return '開始於 $date';
  }

  @override
  String statsPagesOnDate(int count) {
    return '$count 頁';
  }

  @override
  String get statsBarChartWeekdayMon => '一';

  @override
  String get statsBarChartWeekdayTue => '二';

  @override
  String get statsBarChartWeekdayWed => '三';

  @override
  String get statsBarChartWeekdayThu => '四';

  @override
  String get statsBarChartWeekdayFri => '五';

  @override
  String get statsBarChartWeekdaySat => '六';

  @override
  String get statsBarChartWeekdaySun => '日';

  @override
  String get statsChartStyle => '圖表樣式';

  @override
  String get statsChartStyleHeatmap => '熱力圖';

  @override
  String get statsChartStyleHeatmapDesc => '按週展示近一年閱讀活躍度';

  @override
  String get statsChartStyleBar => '條形圖';

  @override
  String get statsChartStyleBarDesc => '按天展示兩週閱讀頁數';

  @override
  String get statsShowSections => '顯示元件';

  @override
  String get statsDragToReorder => '長按拖動排序';

  @override
  String get statsSectionOverview => '概覽';

  @override
  String get statsSectionTags => '常看類型';

  @override
  String get statsSectionActivity => '閱讀活躍度';

  @override
  String get statsKeepAtLeastOne => '至少保留一個元件';

  @override
  String get statsClearButton => '清除';

  @override
  String get statsClearConfirmTitle => '清除閱讀統計？';

  @override
  String get statsClearConfirmContent => '將刪除全部閱讀統計資料，此操作不可復原。';

  @override
  String get statsSettings => '閱讀統計設置';

  @override
  String get bookmarkAdd => '新增書籤';

  @override
  String get bookmarkRemove => '取消書籤';

  @override
  String get bookmarkAdded => '已新增書籤';

  @override
  String get bookmarkRemoved => '已取消書籤';

  @override
  String bookmarkRemoveGroupContent(int count) {
    return '該作品有 $count 條書籤，取消書籤會一併刪除。';
  }

  @override
  String bookmarkPage(int page) {
    return '第 $page 頁';
  }

  @override
  String get bookmarkDeleted => '已刪除書籤';

  @override
  String get bookmarkUndo => '復原';

  @override
  String bookmarksCount(int count) {
    return '$count 條書籤';
  }

  @override
  String get bookmarksEmptyTitle => '還沒有書籤';

  @override
  String get bookmarksEmptySubtitle => '閱讀時點右上角書籤即可標記';

  @override
  String get bookmarksClearTitle => '清空書籤';

  @override
  String bookmarksGroupDeleted(int count) {
    return '已刪除 $count 條書籤';
  }

  @override
  String get bookmarksSwipeHint => '左滑書籤群組可置頂或刪除，左滑單筆書籤直接刪除';

  @override
  String get bookmarkGroupPin => '置頂';

  @override
  String get bookmarkGroupUnpin => '取消置頂';

  @override
  String get bookmarkGroupPinned => '已置頂';

  @override
  String get aboutTitle => '關於';

  @override
  String get aboutBrandTagline => '一個開源免費的漫畫閱讀軟體';

  @override
  String get notLoggedInTitle => '未登入';

  @override
  String get refreshUserButton => '重新整理使用者';

  @override
  String get copyTokenButton => '複製權杖';

  @override
  String get appDisclaimerIntro => '請在使用本應用前仔細閱讀以下聲明：';

  @override
  String get appDisclaimerItem1 =>
      '本應用（以下簡稱\"本軟體\"）係獨立開發的非官方第三方用戶端，與任何內容平台、出版商或權利人均無隸屬、合作或代理關係。';

  @override
  String get appDisclaimerItem2 =>
      '本軟體不生產、上傳、儲存、編輯、修改、推薦或預先審查任何具體內容。所有內容均來源於第三方平台公開介面或可存取資源，其合法性、準確性、完整性及合規性由相應內容提供方獨立負責。';

  @override
  String get appDisclaimerItem3 =>
      '本軟體所展示的內容可能包含成人向、暴力、恐怖或其他不適宜未成年人瀏覽的資訊。您確認您已年滿 18 歲，且您所在地法律法規允許您存取此類內容。如您不符合前述條件，請立即停止使用並解除安裝本軟體。';

  @override
  String get appDisclaimerItem4 =>
      '您應自行判斷所瀏覽內容是否適合，並確保您的使用行為完全符合您所在地現行有效的法律法規。因您使用本軟體而產生的一切法律後果由您自行承擔。';

  @override
  String get appDisclaimerItem5 =>
      '如任何第三方內容涉嫌侵犯他人合法權益或違反法律法規，權利人可透過本軟體提供的聯絡方式向開發者傳送有效通知，開發者將在合理期限內核實並採取必要措施。';

  @override
  String get appDisclaimerItem6 =>
      '本軟體按\"現狀\"提供，開發者不對其功能性、可用性、準確性或可靠性作出任何明示或默示的保證。在任何情況下，開發者均不對因使用或無法使用本軟體而產生的任何直接、間接、附帶、特殊或後果性損害承擔責任。';

  @override
  String get profileUsernamePasswordRequired => '請輸入使用者名稱和密碼';

  @override
  String profileLoginFailedDetail(String detail) {
    return '登入失敗：$detail';
  }

  @override
  String get profileLoginIpBlockedHint => '目前 IP 已被封鎖，請更換網路環境或代理節點後重試';

  @override
  String get profileTokenRequired => '請輸入權杖';

  @override
  String get profileLoginTitle => '登入';

  @override
  String get profileTokenLoginEntry => '權杖登入';

  @override
  String get copyAccountChannelWebApi => '網頁介面';

  @override
  String get copyAccountChannelWeb => '網頁';

  @override
  String get copyAccountChannelApp => 'App介面';

  @override
  String copyAccountInterfaceLoginFailed(String detail) {
    return '登入失敗：$detail';
  }

  @override
  String get profileWebLoginPageTitle => '官網登入';

  @override
  String get profileWebLoginHint => '在應用內開啟拷貝官網登入頁並自動填入帳號密碼，由網頁完成登入後自動回填。';

  @override
  String get profileWebLoginCompleting => '已獲取登入資訊，正在驗證…';

  @override
  String get profileWebLoginFailed => '官網登入失敗';

  @override
  String profileCopyAutoLoginRejected(String detail) {
    return '登入被拒絕：$detail';
  }

  @override
  String get profileUsernameLabel => '使用者名稱';

  @override
  String get profilePasswordLabel => '密碼';

  @override
  String get profileTokenLabel => '權杖 (Token)';

  @override
  String get profileTokenHint => '貼上你的登入權杖';

  @override
  String get profileRememberAccountLabel => '記住帳號';

  @override
  String get profileLoginButton => '登入';

  @override
  String get profileRegisterButton => '註冊';

  @override
  String get profileRegisterHotMangaAccountButton => '註冊熱辣漫畫帳號';

  @override
  String get profileRegisterSuccessLoginToast => '註冊成功，請登入';

  @override
  String get profileRegisterInfoRequired => '請填寫完整註冊資訊';

  @override
  String get profilePasswordMismatch => '兩次輸入的密碼不一致';

  @override
  String get profileSecurityQuestionRequired => '請選擇安全問題';

  @override
  String get profileRegisterFailed => '註冊失敗';

  @override
  String get profileConfirmPasswordLabel => '確認密碼';

  @override
  String get profileSecurityQuestionLabel => '帳號安全問題';

  @override
  String get profileSecurityAnswerLabel => '安全問題答案';

  @override
  String get profileSecurityAnswerHelper => '用於找回密碼的密保，隨意填寫並記住即可';

  @override
  String get profileReloadSecurityQuestionsButton => '重新載入安全問題';

  @override
  String get profileOpenOfficialRegisterFailed => '無法開啟官網註冊頁';

  @override
  String get loginGoOfficialRegister => '前往官網註冊帳號';

  @override
  String get aboutMirrorPrefixTitle => '設定鏡像源';

  @override
  String get aboutMirrorPrefixLabel => '鏡像源地址';

  @override
  String get aboutMirrorPrefixHelper => '留空將恢復預設鏡像源';

  @override
  String get aboutInvalidMirrorPrefix => '請輸入有效的 http(s) 地址';

  @override
  String get aboutRestoreDefaultButton => '重置';

  @override
  String get aboutSaveButton => '儲存';

  @override
  String get aboutMirrorPrefixSavedToast => '鏡像源已儲存';

  @override
  String get aboutStableChannelShort => '穩定版';

  @override
  String get aboutBetaChannelConfirmTitle => '是否切換?';

  @override
  String get aboutBetaChannelNote => '預覽版更新更快，問題也可能更多';

  @override
  String get aboutBetaChannelArm64Only => '僅限 Android arm64 裝置。';

  @override
  String aboutBetaChannelDevice(String os, String arch) {
    return '目前裝置：$os $arch。';
  }

  @override
  String get aboutWebsiteLabel => '官網';

  @override
  String get aboutRepositoryLabel => '原始碼';

  @override
  String get aboutOpenLinkFailed => '無法開啟連結，請稍後重試';

  @override
  String get aboutFeedbackLabel => '回饋';

  @override
  String get aboutQqChannelLabel => '頻道';

  @override
  String get aboutCheckUpdateTitle => '檢查更新';

  @override
  String get aboutAutoCheckUpdateTitle => '自動檢查更新';

  @override
  String get updateCheckNever => '從不檢查';

  @override
  String get updateCheckStartup => '啟動時檢查';

  @override
  String get updateCheckDaily => '每天一次';

  @override
  String get updateCheckWeekly => '每週一次';

  @override
  String get updateCheckMonthly => '每月一次';

  @override
  String get aboutLogTitle => '日誌';

  @override
  String get aboutLicenseTitle => '開源授權';

  @override
  String get licenseMitSummary => '本專案採用 MIT 開源授權條款';

  @override
  String get licenseThirdPartyTitle => '第三方依賴';

  @override
  String get licenseFontsTitle => '字型';

  @override
  String get licenseThirdPartyEmpty => '未收集到第三方授權';

  @override
  String licenseCount(int count) {
    return '$count 份授權';
  }

  @override
  String get cacheDeleteEntryTitle => '刪除快取項';

  @override
  String cacheDeleteEntryContent(String key) {
    return '確定要刪除 $key 嗎？此操作無法復原。';
  }

  @override
  String cacheEntryDeletedToast(String key) {
    return '已刪除 $key';
  }

  @override
  String cacheDeleteFailedToast(String error) {
    return '刪除失敗：$error';
  }

  @override
  String cacheLocalDataTarget(int count) {
    return '$count 項本地資料';
  }

  @override
  String cacheImageDataTarget(int count, String size) {
    return '$count 個圖片快取（$size）';
  }

  @override
  String get cacheDeleteSelectedTitle => '刪除選中快取';

  @override
  String cacheDeleteSelectedContent(String targets) {
    return '確定要刪除選中卡片中的 $targets 嗎？此操作無法復原。';
  }

  @override
  String get cacheSelectedDeletedToast => '已刪除選中快取';

  @override
  String get cacheNoImageCacheToClear => '暫無可清理的圖片快取';

  @override
  String get cacheClearImageCacheTitle => '清空圖片快取';

  @override
  String cacheClearImageCacheContent(String label, int fileCount, String size) {
    return '確定要清空 $label 嗎？將刪除 $fileCount 個檔案，釋放約 $size。';
  }

  @override
  String get cacheClearButton => '清空';

  @override
  String cacheClearDataSectionContent(String sectionLabel) {
    return '確定要清空 $sectionLabel 中的所有資料嗎？';
  }

  @override
  String cacheImageCacheClearedToast(String label) {
    return '已清空 $label';
  }

  @override
  String cacheCleanFailedToast(String error) {
    return '清理失敗：$error';
  }

  @override
  String get cacheReaderImageLabel => '漫畫閱讀器';

  @override
  String get cacheReaderImageDesc => '漫畫章節圖片快取。再次開啟讀過的章節時，圖片會優先從這裡讀取。';

  @override
  String get cacheNovelIllustrationLabel => '小說插圖';

  @override
  String get cacheNovelIllustrationDesc => '看過的小說插圖快取 7 天，重開時優先讀取。清理不影響已下載的卷。';

  @override
  String get cacheDefaultImageLabel => '封面與頭像';

  @override
  String get cacheDefaultImageDesc => '封面、頭像等 CachedNetworkImage 預設使用的圖片快取。';

  @override
  String get commentSettingsEditBuiltInPromptTitle => '編輯內建提示詞';

  @override
  String get commentSettingsEditPromptTitle => '編輯提示詞';

  @override
  String get commentSettingsAddPromptTitle => '新增提示詞';

  @override
  String get commentSettingsNameLabel => '名稱';

  @override
  String get commentSettingsPromptLabel => '提示詞';

  @override
  String get commentSettingsResetButton => '重設';

  @override
  String get commentSettingsSaveButton => '儲存';

  @override
  String get commentSettingsAddButton => '新增';

  @override
  String get commentSettingsTitle => '評論區設定';

  @override
  String get commentSettingsLayoutSection => '版面配置';

  @override
  String get commentSettingsCompactLayout => '緊湊版面';

  @override
  String get commentSettingsListLayout => '列表版面';

  @override
  String get commentSettingsShowAvatar => '顯示頭像';

  @override
  String get commentSettingsShowUserName => '顯示使用者名稱';

  @override
  String get commentSettingsShowCommentTime => '顯示評論時間';

  @override
  String get commentSettingsPreloadTitle => '預載評論';

  @override
  String get commentSettingsPreloadDesc => '進入章節時提前載入評論並顯示數量';

  @override
  String get commentSettingsDisplaySection => '評論區版面';

  @override
  String get commentSettingsLoadingSection => '載入';

  @override
  String get commentSettingsFilteringSection => '封鎖';

  @override
  String commentSettingsInitialCountTitle(int count) {
    return '初始載入$count則評論';
  }

  @override
  String get commentSettingsFontSizeTitle => '評論內容字型大小';

  @override
  String get chapterCommentsNoSummaryComments => '目前沒有可總結的評論';

  @override
  String get chapterCommentsEnableAiSummaryFirst => '請先在評論區設定中啟用 AI 總結';

  @override
  String chapterCommentsPromptComicLine(String comicName) {
    return '漫畫：$comicName\n';
  }

  @override
  String chapterCommentsPromptUser(
    String comicLine,
    String chapterName,
    int count,
    String snippets,
  ) {
    return '$comicLine章節：$chapterName\n共 $count 條不同評論（相同內容已合併）。每條行首數字為該評論的 id：\n\n$snippets';
  }

  @override
  String chapterCommentsMergedSnippet(int id, int count, String text) {
    return '$id. [$count人] $text\n';
  }

  @override
  String chapterCommentsSingleSnippet(int id, String userName, String text) {
    return '$id. $userName: $text\n';
  }

  @override
  String chapterCommentsSnippetsTruncated(int count) {
    return '…（已截斷，共 $count 條不同評論）';
  }

  @override
  String get chapterCommentsDioException => 'Dio 異常';

  @override
  String get chapterCommentsCopyLog => '複製日誌';

  @override
  String get chapterCommentsLoginRequiredToPost => '請先登入後再發表評論';

  @override
  String get chapterCommentsLengthRange => '評論字數需在 3-200 之間';

  @override
  String get chapterCommentsPosted => '評論已發布';

  @override
  String get chapterCommentsPostTitle => '發表評論';

  @override
  String get chapterCommentsPostHint => '吐槽一下';

  @override
  String get chapterCommentsLengthHelper => '評論字數 3-200';

  @override
  String get chapterCommentsLogCopied => '日誌已複製';

  @override
  String get chapterCommentsPublish => '發布';

  @override
  String get chapterCommentsActionTitle => '評論操作';

  @override
  String get chapterCommentsPlusOneSubtitle => '傳送一條相同評論';

  @override
  String get chapterCommentsBlockUser => '封鎖使用者';

  @override
  String chapterCommentsHideUserComments(String userName) {
    return '隱藏 $userName 的評論';
  }

  @override
  String get chapterCommentsCopied => '已複製';

  @override
  String get chapterCommentsUserBlocked => '已封鎖該使用者';

  @override
  String get chapterCommentsBlockUnnamedConfirm => '確定封鎖該使用者嗎？封鎖後將不再顯示其評論。';

  @override
  String chapterCommentsBlockNamedConfirm(String name) {
    return '確定封鎖「$name」嗎？封鎖後將不再顯示其評論。\n可在評論區設定 → 黑名單中解除。';
  }

  @override
  String get chapterCommentsNoRemindAgain => '不再提醒';

  @override
  String get chapterCommentsBlock => '封鎖';

  @override
  String get chapterCommentsPlusOneLengthInvalid => '評論字數需在 3-200 之間，無法 +1';

  @override
  String get chapterCommentsPlusOneSent => '+1 已傳送';

  @override
  String get chapterCommentsPostFailed => '發表評論失敗';

  @override
  String get chapterCommentsTitle => '章節評論';

  @override
  String get chapterCommentsAiSummaryTooltip => 'AI 總結評論';

  @override
  String get chapterCommentsRegenerateAiSummaryTooltip => '重新生成 AI 總結';

  @override
  String chapterCommentsTotalCount(int count) {
    return '$count 條';
  }

  @override
  String chapterCommentsCountWithBlocked(int shown, int total, int blocked) {
    return '$shown/$total|$blocked';
  }

  @override
  String get chapterCommentsComment => '評論';

  @override
  String get chapterCommentsCatalog => '目錄';

  @override
  String get chapterCommentsNext => '下一話';

  @override
  String get chapterCommentsLoadFailed => '評論載入失敗';

  @override
  String get chapterCommentsEmptyTitle => '還沒有評論';

  @override
  String get chapterCommentsEmptySubtitle => '這個章節暫時沒人發言';

  @override
  String get chapterCommentsSwitchModel => '切換模型';

  @override
  String get chapterCommentsCannotSwitchModelGenerating => '生成中無法切換模型';

  @override
  String chapterCommentsModelSummary(String model) {
    return '$model 總結';
  }

  @override
  String chapterCommentsActiveModel(String provider, String model) {
    return '目前模型：$provider / $model';
  }

  @override
  String get chapterCommentsReasoning => '思考過程';

  @override
  String get chapterCommentsGenerating => '正在生成中…';

  @override
  String get chapterCommentsCollapse => '收起';

  @override
  String get chapterCommentsExpand => '展開';

  @override
  String chapterCommentsSummaryFailed(String error) {
    return '生成失敗：$error';
  }

  @override
  String get chapterCommentsStop => '停止';

  @override
  String get chapterCommentsRegenerate => '重新生成';

  @override
  String get chapterCommentsClearSummary => '清除總結';

  @override
  String get comicCommentTitle => '漫畫評論';

  @override
  String get comicCommentSettingsTooltip => '評論設定';

  @override
  String get comicCommentLoadFailed => '評論載入失敗';

  @override
  String get comicCommentEmptySubtitle => '這部漫畫暫時沒人發言';

  @override
  String get comicCommentCollapseReplies => '收起回覆';

  @override
  String comicCommentExpandReplies(int count) {
    return '展開 $count 條回覆';
  }

  @override
  String get comicCommentReplyLoadFailed => '回覆載入失敗';

  @override
  String get comicCommentEmptyReplies => '暫無可顯示的回覆';

  @override
  String get comicCommentRetryLoadMoreReplies => '重試載入更多回覆';

  @override
  String comicCommentLoadMoreReplies(int loaded, int total) {
    return '載入更多回覆 ($loaded/$total)';
  }

  @override
  String get comicCommentCopied => '評論已複製';

  @override
  String comicCommentBlockNamedConfirm(String name) {
    return '確定封鎖「$name」嗎？封鎖後將不再顯示其評論。\n可在黑名單中解除。';
  }

  @override
  String comicCommentReplyTitle(String userName) {
    return '回覆 $userName';
  }

  @override
  String comicCommentReplyHint(String userName) {
    return '回覆 $userName…';
  }

  @override
  String get comicCommentPostHint => '說點什麼…';

  @override
  String get comicCommentReplyPosted => '回覆已發布';

  @override
  String get comicCommentReplyButton => '回覆';

  @override
  String get comicCommentExpandFullText => '展開全文';

  @override
  String get readerTapRegionsTitle => '點擊區域';

  @override
  String get readerTapActionNone => '無動作';

  @override
  String get readerTapActionToolbar => '顯示／隱藏工具列';

  @override
  String get readerTapActionBackward => '上一頁';

  @override
  String get readerTapActionForward => '下一頁';

  @override
  String get readerTapActionPreviousChapter => '上一話';

  @override
  String get readerTapActionNextChapter => '下一話';

  @override
  String get readerTapSplitHorizontal => '橫切';

  @override
  String get readerTapSplitVertical => '豎切';

  @override
  String get readerTapPresetVerticalThirds => '豎切三等分';

  @override
  String get readerTapPresetHorizontalThirds => '橫切三等分';

  @override
  String get readerTapPresetGrid => '九宮格';

  @override
  String get readerTapDeleteRegion => '刪除';

  @override
  String get readerTapDeleteUnavailable => '選中區域後可刪除；最後一個區域或同級鄰區已細分時不能刪除';

  @override
  String get readerTapSave => '儲存';

  @override
  String get readerTapRestoreDefault => '恢復預設';

  @override
  String get readerTapRestoreDefaultQuestion => '恢復目前模式的預設點擊區域？';

  @override
  String get readerTapChooseAction => '區域動作';

  @override
  String readerTapRegionNumber(int number) {
    return '區域 $number';
  }

  @override
  String get readerTapFullCanvas => '全螢幕畫布';

  @override
  String get readerTapShowTools => '顯示工具列（可拖動）';

  @override
  String get readerTapToolbarRequired => '每種模式至少保留一個顯示／隱藏工具列的區域';

  @override
  String get readerTapDiscardQuestion => '放棄尚未儲存的點擊區域修改？';

  @override
  String readerTapSaveFailed(String error) {
    return '儲存失敗：$error';
  }

  @override
  String readerTapActionFailed(String error) {
    return '操作失敗：$error';
  }

  @override
  String get readerSettingsTitle => '閱讀設定';

  @override
  String get readerScrollMode => '捲動';

  @override
  String get readerPageMode => '翻頁';

  @override
  String get readerLeftToRight => '左到右';

  @override
  String get readerRightToLeft => '右到左';

  @override
  String get readerTopToBottom => '上到下';

  @override
  String get readerImageGap => '圖片間距';

  @override
  String get readerContinuousReading => '連續閱讀';

  @override
  String get readerContinuousReadingDesc => '到末頁後直接拼接下一話，上滑到頂拼接上一話，不重新載入';

  @override
  String get readerHorizontalImageScale => '橫向圖片大小';

  @override
  String get readerDesktopScrollWidth => '漫畫欄寬';

  @override
  String get readerDesktopPageScale => '翻頁畫面大小';

  @override
  String get readerDesktopFollowWindow => '跟隨視窗';

  @override
  String get readerDesktopSizeReset => '恢復預設';

  @override
  String readerImageSizeSaveFailed(String error) {
    return '儲存畫面大小失敗：$error';
  }

  @override
  String get readerAutoScroll => '自動捲動';

  @override
  String get readerAutoScrollDesc => '開啟後在導覽列顯示自動捲動按鈕';

  @override
  String get readerAutoScrollDistance => '捲動幅度';

  @override
  String get readerAutoScrollPause => '停頓時長';

  @override
  String readerSeconds(String seconds) {
    return '$seconds 秒';
  }

  @override
  String get readerAutoResume => '自動恢復';

  @override
  String get readerAutoResumeDesc => '一段時間無動作後自動恢復捲動';

  @override
  String get readerAutoResumeDelay => '恢復延遲';

  @override
  String get readerPageSection => '翻頁';

  @override
  String get readerVolumeKeyPageTurn => '音量鍵翻頁';

  @override
  String get readerVolumeKeyPageTurnDesc => '音量+上一頁，音量-下一頁';

  @override
  String get readerInstantPageTurn => '無動畫翻頁';

  @override
  String get readerDoublePage => '雙頁模式';

  @override
  String get readerDoublePageCoverAlone => '首頁單獨顯示';

  @override
  String get readerNextPageLandscapeHint => '下一頁是橫圖';

  @override
  String get readerLongPressZoom => '長按縮放';

  @override
  String get readerLongPressZoomDesc => '長按圖片放大，按住移動可查看細節，放開後恢復';

  @override
  String get readerLongPressZoomPanSensitivity => '拖動靈敏度';

  @override
  String get readerLongPressZoomHoldDuration => '觸發時長';

  @override
  String get readerDoubleTapViewer => '雙擊進入檢視器模式';

  @override
  String get readerStatusOverlay => '狀態顯示';

  @override
  String get readerStatusTime => '時間';

  @override
  String get readerStatusNetwork => '網路';

  @override
  String get readerStatusBattery => '電量';

  @override
  String get readerStatusChapter => '章節名';

  @override
  String get readerStatusPage => '頁碼';

  @override
  String get readerStatusProgress => '進度';

  @override
  String get readerStatusFps => '幀率';

  @override
  String get readerStatusOverlayPosition => '顯示位置';

  @override
  String get readerStatusOverlayTopLeft => '左上';

  @override
  String get readerStatusOverlayTopCenter => '頂部中間';

  @override
  String get readerStatusOverlayTopRight => '右上';

  @override
  String get readerStatusOverlayBottomRight => '右下';

  @override
  String get readerStatusOverlayBottomCenter => '底部中間';

  @override
  String get readerStatusOverlayBottomLeft => '左下';

  @override
  String get readerStatusOverlayOpacity => '背景不透明度';

  @override
  String get readerStatusOverlayForeground => '前景色';

  @override
  String get readerStatusOverlayBackground => '背景色';

  @override
  String get readerStatusOverlayFollowTheme => '跟隨閱讀主題';

  @override
  String get readerStatusOverlayDefaultColor => '預設';

  @override
  String get readerStatusOverlayColorPicker => '選擇顏色';

  @override
  String get readerDimming => '降低亮度';

  @override
  String get readerImageLoadingSection => '圖片載入';

  @override
  String get readerTimeout => '逾時時間';

  @override
  String get readerTimeoutDesc => '設定太小可能導致圖片載入失敗，太大可能導致長時間轉圈';

  @override
  String readerRecentLoadStats(int count, String seconds) {
    return '最近10分鐘內載入了 $count 張，平均 $seconds s';
  }

  @override
  String get readerRetryCount => '重試次數';

  @override
  String get offButton => '關閉';

  @override
  String readerTimes(int count) {
    return '$count 次';
  }

  @override
  String get browseHistoryClearTitle => '清空瀏覽紀錄';

  @override
  String browseHistoryClearContent(String mode) {
    return '確定要清空所有$mode瀏覽紀錄嗎？此操作不可復原。';
  }

  @override
  String browseHistoryCleared(String mode) {
    return '已清空$mode瀏覽紀錄';
  }

  @override
  String browseHistoryClearFailed(String error) {
    return '清空失敗：$error';
  }

  @override
  String get browseHistoryLoginExpiredContent => '瀏覽紀錄需要登入後才能繼續查看，是否現在重新登入？';

  @override
  String get browseHistoryLoginToView => '登入後可繼續查看瀏覽紀錄';

  @override
  String get browseHistoryLoginHintComicOnly => '瀏覽過的漫畫會同步顯示在這裡';

  @override
  String browseHistoryLoadFailed(String detail) {
    return '瀏覽紀錄載入失敗：$detail';
  }

  @override
  String browseHistoryEmptyTitle(String mode) {
    return '還沒有$mode瀏覽紀錄';
  }

  @override
  String browseHistoryEmptySubtitle(String mode) {
    return '去看幾部$mode後，這裡會顯示最近瀏覽內容';
  }

  @override
  String browseHistoryTotal(int count, String mode) {
    return '共 $count 條$mode瀏覽紀錄';
  }

  @override
  String hundredMillionUnit(String value) {
    return '$value億';
  }

  @override
  String tenThousandUnit(String value) {
    return '$value萬';
  }

  @override
  String get browseHistoryLatestLabel => '最新';

  @override
  String cacheSelectedCards(int count) {
    return '已選 $count 個卡片';
  }

  @override
  String get cacheDeleteSelectedCardsTooltip => '刪除選中卡片';

  @override
  String get cacheExitMultiSelectTooltip => '退出多選';

  @override
  String get cacheMultiSelectTooltip => '多選卡片';

  @override
  String cacheSummary(int localTotal, String size) {
    return '共 $localTotal 項本地資料 · $size';
  }

  @override
  String get cacheImageCacheSection => '圖片快取';

  @override
  String get cacheNovelTextSection => '輕小說快取';

  @override
  String get cacheDataCacheSection => '資料快取';

  @override
  String get cacheDataCacheWarning => '資料快取包含書架、設定與閱讀歷史，刪除會遺失。';

  @override
  String get cacheNoLocalKeyValueData => '沒有可顯示的本地鍵值資料';

  @override
  String cacheEntryCountSize(int count, String size) {
    return '$count 項 · $size';
  }

  @override
  String get cacheHideSensitiveTooltip => '隱藏敏感內容';

  @override
  String get cacheShowSensitiveTooltip => '顯示敏感內容';

  @override
  String get cacheEntryDataTitle => '快取項資料';

  @override
  String get cacheDataCopiedToast => '快取資料已複製';

  @override
  String cacheFileCountSize(int count, String size) {
    return '$count 個檔案 · $size';
  }

  @override
  String get cacheCategoryPersistentCache => '業務快取';

  @override
  String get cacheCategoryAccount => '帳號資料';

  @override
  String get cacheCategoryAppSettings => '應用設定';

  @override
  String get cacheCategoryMangaHistory => '漫畫閱讀歷史';

  @override
  String get cacheCategoryAiSummaryCache => 'AI 總結快取';

  @override
  String get cacheCategoryOther => '其他資料';

  @override
  String get themeColorBlueGrey => '藍灰';

  @override
  String get themeColorTeal => '青綠';

  @override
  String get themeColorIndigo => '靛藍';

  @override
  String get themeColorGreen => '森綠';

  @override
  String get themeColorOrange => '橙金';

  @override
  String get themeColorPink => '粉色';

  @override
  String get themeColorBrightBlue => '亮藍';

  @override
  String get themeColorViolet => '紫羅蘭';

  @override
  String get themeColorOrchid => '蘭紫';

  @override
  String get themeColorCyan => '湖青';

  @override
  String get themeColorEmerald => '翡翠';

  @override
  String get themeColorLime => '青檸';

  @override
  String get themeColorAmber => '琥珀';

  @override
  String get themeColorCoral => '珊瑚';

  @override
  String get themeColorCustom => '自定';

  @override
  String get themeVariantTonalSpot => '柔和';

  @override
  String get themeVariantTonalSpotDesc => 'Material 預設風格，低飽和、耐看。';

  @override
  String get themeVariantVibrant => '鮮明';

  @override
  String get themeVariantVibrantDesc => '提高主色飽和度，整體更醒目。';

  @override
  String get themeVariantExpressive => '表現';

  @override
  String get themeVariantExpressiveDesc => '會偏移主色相，風格更有個性。';

  @override
  String get themeVariantFidelity => '準確';

  @override
  String get themeVariantFidelityDesc => '盡量貼近所選主色的原始觀感。';

  @override
  String get themeVariantContent => '內容';

  @override
  String get themeVariantContentDesc => '容器顏色更貼近主色，強調層次。';

  @override
  String get themeVariantNeutral => '中性';

  @override
  String get themeVariantNeutralDesc => '接近灰階，適合更克制的介面。';

  @override
  String get themeVariantMonochrome => '黑白';

  @override
  String get themeVariantMonochromeDesc => '完全灰階，只保留明暗關係。';

  @override
  String get themeVariantRainbow => '彩虹';

  @override
  String get themeVariantRainbowDesc => '跳脫主色限制，整體更活潑。';

  @override
  String get appLogEmpty => '暫無錯誤日誌';

  @override
  String get appLogDisabledTitle => '日誌記錄已關閉';

  @override
  String get appLogCopied => '日誌已複製';

  @override
  String appLogCopyFailed(String error) {
    return '複製失敗：$error';
  }

  @override
  String get appLogClearTitle => '清空錯誤日誌';

  @override
  String get appLogClearContent => '確定要刪除本地保存的錯誤日誌嗎？';

  @override
  String get appLogCleared => '錯誤日誌已清空';

  @override
  String appLogClearFailed(String error) {
    return '清空失敗：$error';
  }

  @override
  String get settingsTooltip => '設定';

  @override
  String get appLogSettingsTitle => '日誌設定';

  @override
  String get appLogRecordLogs => '記錄日誌';

  @override
  String get appLogLevel => '日誌級別';

  @override
  String get appLogLevelDebug => '調試';

  @override
  String get appLogLevelInfo => '資訊';

  @override
  String get appLogLevelWarning => '警告';

  @override
  String get appLogLevelError => '錯誤';

  @override
  String get appLogExportTooltip => '匯出日誌檔案';

  @override
  String get appLogExported => '日誌已匯出';

  @override
  String appLogExportFailed(String error) {
    return '匯出失敗：$error';
  }

  @override
  String get appLogClearLogsTooltip => '清空日誌';

  @override
  String get appLogAllLevels => '全部';

  @override
  String get appLogCopyThisLogTooltip => '複製此日誌';

  @override
  String get appLogContextTitle => '上下文';

  @override
  String get appLogStackTitle => '堆疊';

  @override
  String get relativeTimeJustNow => '剛剛';

  @override
  String relativeTimeMinutesAgo(int minutes) {
    return '$minutes分鐘前';
  }

  @override
  String relativeTimeHoursAgo(int hours) {
    return '$hours小時前';
  }

  @override
  String relativeTimeDaysAgo(int days) {
    return '$days天前';
  }

  @override
  String relativeTimeMonthsAgo(int months) {
    return '$months個月前';
  }

  @override
  String relativeTimeYearsAgo(int years) {
    return '$years年前';
  }

  @override
  String get comicDetailEmptyChapters => '暫無章節';

  @override
  String get timelineTitle => '更新時間軸';

  @override
  String timelineChapterRange(String first, String last, int count) {
    return '$first – $last，共 $count 話';
  }

  @override
  String timelineDateRange(String start, String end, int days) {
    return '$start – $end，歷經 $days 天';
  }

  @override
  String get timelineUnnamed => '未命名章節';

  @override
  String timelineChapters(int count) {
    return '$count 話';
  }

  @override
  String timelineSinceLatest(int days) {
    return '已 $days 天未更新';
  }

  @override
  String timelineInterval(int days) {
    return '間隔 $days 天';
  }

  @override
  String get timelineUnavailable => '日期暫不可用';

  @override
  String get timelineNoDates => '目前來源未提供可用日期';

  @override
  String get timelineUnknown => '日期未知';

  @override
  String get timelinePageAverage => '平均';

  @override
  String timelineFinishedAt(String date) {
    return '已完結於 $date';
  }

  @override
  String timelineDaysPerChapter(String days) {
    return '$days 天/話';
  }

  @override
  String get timelineIntervalAxis => '更新間隔（天）';

  @override
  String get timelineMinPages => '每話最少頁數';

  @override
  String get timelineMinPagesHint => '僅影響所有漫畫的長條圖。設為 1 不篩選。';

  @override
  String get timelineNotEnoughDays => '符合條件的更新日不足兩天';

  @override
  String get timelineUntilNow => '至今';

  @override
  String timelineExpected(String date, int days) {
    return '預計下次更新 $date（還有 $days 天）';
  }

  @override
  String timelineExpectedToday(String date) {
    return '預計今天更新（$date）';
  }

  @override
  String timelineOverdue(String date, int days) {
    return '原預計 $date 更新，已過 $days 天';
  }

  @override
  String get comicDetailCommentsUnavailable => '目前漫畫暫時無法查看評論';

  @override
  String get comicDetailAuthorUnavailable => '目前作者暫時無法查看作品';

  @override
  String get comicDetailThemeUnavailable => '目前主題暫時無法查看作品';

  @override
  String get comicDetailSelectUndownloadedChapters => '請選擇未下載的章節';

  @override
  String get comicDetailShare => '分享漫畫';

  @override
  String comicDetailShareContent(String name, String url) {
    return '《$name》 $url';
  }

  @override
  String sharedLinkDetected(String name) {
    return '檢測到分享的漫畫《$name》';
  }

  @override
  String get sharedLinkOpen => '打開';

  @override
  String comicDetailAddedToDownloadQueue(int count) {
    return '已加入下載佇列：$count 章';
  }

  @override
  String get comicDetailSelectedAlreadyDownloadedOrQueued => '所選章節已下載或已在佇列中';

  @override
  String comicDetailDownloadSelectedCount(int count) {
    return '下載$count話';
  }

  @override
  String get downloadSettingsTitle => '設定';

  @override
  String get downloadImageConcurrency => '並行執行緒數';

  @override
  String get downloadImageConcurrencyDesc => '並行設定過大有 IP 被限流或封禁的風險，後果自負';

  @override
  String get downloadChapterComments => '下載章節評論';

  @override
  String get comicDownloadSection => '漫畫下載設定';

  @override
  String get novelDownloadSection => '輕小說下載設定';

  @override
  String get novelDownloadDirectoryOverlap => '輕小說與漫畫下載目錄不能相同或互相包含';

  @override
  String novelDownloadMigrateConfirmContent(int count) {
    return '將把已下載的 $count 部輕小說移動到新目錄，遷移期間請勿退出應用。';
  }

  @override
  String get downloadSaveLocation => '儲存位置';

  @override
  String get downloadSaveLocationDefault => '應用內部目錄（預設）';

  @override
  String get downloadSaveLocationPickerTitle => '選擇下載儲存目錄';

  @override
  String get downloadSaveLocationPermissionDenied => '未授予儲存權限，無法自訂儲存目錄';

  @override
  String get downloadSaveLocationNotWritable => '所選目錄不可寫入，請更換其他目錄';

  @override
  String get downloadSaveLocationReset => '恢復預設目錄';

  @override
  String get downloadSaveLocationChanged => '儲存目錄已更新';

  @override
  String get downloadMigrateConfirmTitle => '遷移已有下載？';

  @override
  String get downloadTargetNotEmpty => '目標目錄不為空，請選擇空目錄。已有檔案不會被覆寫。';

  @override
  String get downloadRootOverlap => '新舊下載目錄不能互相包含，請選擇其他目錄';

  @override
  String get downloadDirectoryWriteFailed => '儲存目錄設定失敗，原下載檔案已保留';

  @override
  String downloadMigrateConfirmContent(int count) {
    return '將把 $count 部漫畫遷移到空目錄。請預留一份副本所需的空間，遷移期間請勿退出應用。';
  }

  @override
  String get downloadMigratingTitle => '正在遷移下載內容';

  @override
  String downloadMigratingProgress(int current, int total) {
    return '$current / $total';
  }

  @override
  String get downloadQueueBusy => '有下載任務進行中，請等待完成後再更改儲存目錄';

  @override
  String downloadSaveLocationFailed(String reason) {
    return '更改儲存目錄失敗：$reason';
  }

  @override
  String comicDetailSequentialDownloading(int count) {
    return '下載中 $count 章';
  }

  @override
  String comicDetailDownloadProgress(int completed, int total) {
    return '下載 $completed/$total';
  }

  @override
  String get comicDetailQueued => '排隊中';

  @override
  String get collectButton => '收藏';

  @override
  String get downloadQueueTab => '佇列';

  @override
  String get downloadQueueEmpty => '下載佇列為空';

  @override
  String get downloadQueueEmptyComicHint => '去漫畫詳情頁新增下載任務';

  @override
  String get downloadingStatus => '下載中';

  @override
  String get waitingStatus => '等待中';

  @override
  String get pausedStatus => '已暫停';

  @override
  String get novelDownloadCompleted => '已完成';

  @override
  String get novelDownloadPartial => '正文已下載，部分插圖缺失';

  @override
  String get novelDownloadFailed => '下載失敗';

  @override
  String get novelDownloadUnauthorized => '登入後重試';

  @override
  String get novelDownloadLocked => '內容受限';

  @override
  String get novelDownloadNeedsRepair => '檔案待修復';

  @override
  String novelDownloadDeleteConfirm(String volume) {
    return '確定刪除「$volume」的輕小說下載嗎？本機卷檔案也會刪除。';
  }

  @override
  String get downloadPauseButton => '暫停下載';

  @override
  String get downloadResumeButton => '繼續下載';

  @override
  String get downloadQueuePause => '暫停';

  @override
  String get downloadQueueResume => '繼續';

  @override
  String get downloadQueueDeleteTitle => '刪除下載任務';

  @override
  String downloadQueueDeleteContent(String chapter, int count) {
    return '確定刪除「$chapter」的下載任務嗎？已下載的 $count 頁檔案將一併刪除。';
  }

  @override
  String downloadQueueDeleteBatchTitle(int count) {
    return '刪除 $count 個下載任務';
  }

  @override
  String get downloadQueueDeleteSelectedConfirm => '所選下載任務及已儲存的相關檔案都會被刪除。';

  @override
  String get downloadDeleteFailed => '刪除失敗，請檢查檔案權限後重試';

  @override
  String get downloadQueueTaskChanged => '任務已完成或已變更，已跳過';

  @override
  String downloadQueueDeleteResult(int removed, int failed, String reason) {
    return '已刪除 $removed 個下載任務，$failed 個未刪除：$reason';
  }

  @override
  String get downloadQueueSelect => '多選';

  @override
  String get downloadQueueSelectAll => '全選';

  @override
  String get downloadQueueDeselectAll => '取消全選';

  @override
  String get downloadQueueFilterAll => '全部';

  @override
  String get downloadQueueFilterDownloading => '下載中';

  @override
  String get downloadQueueFilterPaused => '已暫停';

  @override
  String get downloadQueueDeleteSelected => '刪除所選';

  @override
  String downloadProgressCount(String percent, int completed, int total) {
    return '$percent% ($completed/$total)';
  }

  @override
  String get commentSettingsAiSummarySection => 'AI 總結';

  @override
  String downloadChapterPartialFailed(int count) {
    return '缺 $count 頁';
  }

  @override
  String downloadProgressPartial(
    String percent,
    int completed,
    int total,
    int failed,
  ) {
    return '$percent% ($completed/$total)，失敗 $failed';
  }

  @override
  String downloadBatchFailedCount(int count) {
    return '有 $count 章下載失敗（自動重試後仍未成功）';
  }

  @override
  String get downloadBatchRetryAll => '重試失敗章節';

  @override
  String downloadBatchRequeued(int count) {
    return '已重新加入下載佇列 $count 章';
  }

  @override
  String get commentSettingsEnableAiSummary => '啟用 AI 總結';

  @override
  String get commentSettingsAiSummaryEnabledDesc => '評論頂部顯示 AI 總結按鈕';

  @override
  String get commentSettingsAiSummaryDisabled => '未啟用';

  @override
  String get commentSettingsConfigureAiFirst => '請先在「我的 → AI配置」中配置 API 密鑰';

  @override
  String get commentSettingsCollapseAiComment => '折疊 AI 評論';

  @override
  String get commentSettingsCollapseAiCommentDesc => '開啟後 AI 評論預設折疊，生成中也保持折疊';

  @override
  String get commentSettingsAutoAiSummary => '自動 AI 總結';

  @override
  String commentSettingsAutoAiSummaryDesc(int count) {
    return '評論數 ≥ $count 條時自動生成';
  }

  @override
  String get commentSettingsMinCommentCount => '最少已載入評論數';

  @override
  String get commentSettingsTriggerTiming => '呼叫時機';

  @override
  String get commentSettingsTimingOnOpen => '打開評論區時';

  @override
  String get commentSettingsTimingAfterPreload => '預載完成後';

  @override
  String get commentSettingsPreloadRequiredForTiming => '選擇「預載完成後」需要先開啟預載評論。';

  @override
  String get commentSettingsSpoilerAnalysis => '劇透分析';

  @override
  String get commentSettingsSpoilerAnalysisDesc => '開啟後會在目前提示詞後自動追加劇透分析要求';

  @override
  String get commentSettingsSpoilerWarn => '打開劇透評論彈出提醒';

  @override
  String get commentSettingsPromptPresets => '提示詞預設';

  @override
  String get commentSettingsBlacklistSection => '黑名單';

  @override
  String get commentSettingsBlacklistDesc => '長按評論可選擇「屏蔽用戶」，被屏蔽的評論將不再顯示。';

  @override
  String get commentSettingsClearBlacklist => '清空黑名單';

  @override
  String get commentSettingsAnonymousUser => '匿名用戶';

  @override
  String get commentSettingsRemoveFromBlacklist => '移出黑名單';

  @override
  String get commentSettingsBlockwordsSection => '屏蔽詞';

  @override
  String get commentSettingsBlockwordsDesc => '包含屏蔽詞的評論將被自動過濾，大小寫不敏感。';

  @override
  String get commentSettingsBlockwordsHint => '輸入屏蔽詞';

  @override
  String get commentSettingsClearBlockwords => '清空屏蔽詞';

  @override
  String get commentSettingsBlockGroupSpam => '屏蔽群號廣告';

  @override
  String get commentSettingsBlockGroupSpamDesc => '同時包含「群」和 8~12 位數字的評論將被自動過濾';

  @override
  String get readerImageLinksRefreshed => '圖片連結已重新整理';

  @override
  String refreshFailedWithError(String error) {
    return '重新整理失敗：$error';
  }

  @override
  String get readerLocalChapterNoRefresh => '本地章節無需重新整理';

  @override
  String readerAutoSummaryFailed(String error) {
    return '背景自動總結失敗：$error';
  }

  @override
  String readerChainChapterFailedDetail(String detail) {
    return '載入相鄰章節失敗：$detail';
  }

  @override
  String get readerNoPreviousChapter => '目前已無上一話';

  @override
  String get readerPreviousChapter => '上一章';

  @override
  String get readerPauseAutoScroll => '暫停自動滾動';

  @override
  String get readerAutoScrollWillResume => '自動滾動即將恢復';

  @override
  String get readerEnableAutoScroll => '開啟自動滾動';

  @override
  String get readerLoadingNextChapter => '正在載入下一話…';

  @override
  String get readerLoadingPrevChapter => '正在載入上一話…';

  @override
  String get readerScrollUpPrevChapter => '上滑載入上一話';

  @override
  String get readerRefresh => '重新整理本話';

  @override
  String get readerAlreadyFirstChapter => '夢開始的地方';

  @override
  String get readerContinuePageNextChapter => '繼續翻頁進入下一話';

  @override
  String get readerAlreadyLastChapter => '當前已無下一話';

  @override
  String get readerContinueScrollOrTapNextChapter => '繼續下滑或點擊按鈕進入下一話';

  @override
  String get readerImagePathCopied => '圖片路徑已複製';

  @override
  String get readerImageUrlCopied => '圖片連結已複製';

  @override
  String get readerLocalImageMissing => '本地圖片損壞或缺失';

  @override
  String get readerCopyImagePath => '複製圖片路徑';

  @override
  String readerImageRetrying(int attempt, int total) {
    return '載入失敗，正在重試 $attempt/$total';
  }

  @override
  String get readerReloadImage => '重新載入';

  @override
  String get readerCopyImageUrl => '複製圖片連結';

  @override
  String get readerSaveImage => '儲存圖片';

  @override
  String get readerImageSaved => '圖片已儲存到相簿';

  @override
  String readerSaveImageFailedDetail(String detail) {
    return '圖片儲存失敗：$detail';
  }

  @override
  String get readerSaveImagePermissionDenied => '沒有相簿寫入權限，儲存失敗';

  @override
  String get updateAlreadyLatest => '目前已是最新版本';

  @override
  String get updateNoPackageForPlatform => '目前平台暫無安裝包';

  @override
  String get updateOpenDownloadFailed => '無法開啟下載連結';

  @override
  String get updateViewNotes => '更新說明';

  @override
  String get updateNoReleaseNotes => '暫無更新說明';

  @override
  String get updateCurrentVersionNotes => '目前版本';

  @override
  String get updateCiBuildUnstable => 'CI 自動構建版本，不保證穩定性。';

  @override
  String get updateOpenReleasePage => '開啟發布頁';

  @override
  String updateOtherPackages(int count) {
    return '其他安裝包（$count）';
  }

  @override
  String get updateSkipVersion => '跳過此版本';

  @override
  String get updateDisableAutoCheck => '取消自動檢查更新';

  @override
  String updateDownloading(int percent) {
    return '下載中 $percent%';
  }

  @override
  String get updateDownloadFailed => '下載失敗，請稍後重試';

  @override
  String updateDownloadFailedDetail(String detail) {
    return '下載失敗：$detail';
  }

  @override
  String updateDownloadFallback(int count) {
    return '下載源切換中（第 $count 個備用源）';
  }

  @override
  String get updateInstallFailed => '無法啟動安裝，請改用瀏覽器下載';

  @override
  String updateInstallFailedDetail(String detail) {
    return '無法啟動安裝：$detail';
  }

  @override
  String get updateInstallPermissionNeeded => '需要「安裝未知應用」權限才能安裝更新';

  @override
  String get updateDownloadPreparing => '準備下載…';

  @override
  String get updateInstalling => '正在安裝…';

  @override
  String get updateVerifying => '正在校驗安裝包…';

  @override
  String get updateInstallNow => '立即安裝';

  @override
  String get updateReadyTitle => '更新已就緒';

  @override
  String get updateReadyBody => '是否立即關閉 Kira 並安裝更新？安裝完成後將自動重新啟動。';

  @override
  String get updateCardChecking => '正在檢查更新…';

  @override
  String get updateCardFailed => '檢查更新失敗，點擊重試';

  @override
  String get updateCardRetry => '重試';

  @override
  String get updateButtonUpdate => '更新';

  @override
  String get updateManualDownload => '手動下載';

  @override
  String get updateUseMirror => '使用鏡像';

  @override
  String get totalRank => '總榜';

  @override
  String get maleAudience => '男生';

  @override
  String get femaleAudience => '女生';

  @override
  String get noticeRefreshFailed => '重新整理通知失敗，請稍後重試';

  @override
  String noticeRefreshFailedDetail(String detail) {
    return '重新整理通知失敗：$detail';
  }

  @override
  String get noticeReadFailed => '讀取通知失敗';

  @override
  String noticeReadFailedDetail(String detail) {
    return '讀取通知失敗：$detail';
  }

  @override
  String get noticeAllMarkedRead => '所有通知已標記為已讀';

  @override
  String get noticeMarkAllReadTooltip => '全部已讀';

  @override
  String get noticeRefreshTooltip => '重新整理通知';

  @override
  String get noticeEmptyTitle => '暫無通知';

  @override
  String get noticeExpiredTitle => '過期通知';

  @override
  String get noticePinnedNodeSemantics => '置頂通知節點';

  @override
  String get noticeNodeSemantics => '通知節點';

  @override
  String get noticeOpenLink => '開啟連結';

  @override
  String get noticeUnreadSemantics => '未讀通知';

  @override
  String get noticeExpiredBadge => '已過期';

  @override
  String get readerImageViewerSettingsTooltip => '檢視器設定';

  @override
  String get resetButton => '重置';

  @override
  String get readerRotateLeft => '向左旋轉';

  @override
  String get readerRotateRight => '向右旋轉';

  @override
  String get readerImageViewerSettingsTitle => '圖片檢視器設定';

  @override
  String get readerAutoRotateLandscape => '橫向圖片自動旋轉';

  @override
  String get readerAutoRotateLandscapeDesc => '打開寬圖時自動旋轉 90 度';

  @override
  String get readerRotationDirection => '旋轉方向';

  @override
  String get readerRotateLeftShort => '向左';

  @override
  String get readerRotateRightShort => '向右';

  @override
  String get spoilerWarningTitle => '劇透警告';

  @override
  String get spoilerWarningContent => '真的要打開嗎？前方是地獄啊！';

  @override
  String get openButton => '打開';

  @override
  String get spoilerSuspectedComment => '這是一條高度劇透嫌疑的評論';

  @override
  String get spoilerTapToView => '含劇透，點擊查看';

  @override
  String get alreadyCollectedLabel => '已收藏';

  @override
  String get downloadActionButton => '下載';

  @override
  String get downloadForegroundTitle => '正在下載漫畫';

  @override
  String get downloadForegroundChannel => '漫畫下載';

  @override
  String downloadForegroundBody(int active, int pending) {
    return '下載中 $active 章 · 等待 $pending 章';
  }

  @override
  String get downloadForegroundGenericTitle => '正在下載內容';

  @override
  String get downloadForegroundGenericChannel => '內容下載';

  @override
  String downloadForegroundGenericBody(int active, int pending) {
    return '下載中 $active 項 · 等待 $pending 項';
  }

  @override
  String downloadForegroundFiles(int done, int total) {
    return '檔案 $done/$total';
  }

  @override
  String downloadForegroundImages(int done, int total) {
    return '圖片 $done/$total';
  }

  @override
  String get backupTitle => '備份與同步';

  @override
  String get backupContent => '備份內容';

  @override
  String get backupCategorySettings => '應用程式設定';

  @override
  String get backupCategoryHistory => '閱讀歷史';

  @override
  String get backupCategoryStatistics => '閱讀統計';

  @override
  String get backupCategoryBookmarks => '書籤';

  @override
  String get backupCategoryAccount => '帳號資訊';

  @override
  String get backupCategoryAiConnection => 'AI 設定';

  @override
  String get backupEncryption => '備份檔案加密';

  @override
  String get backupEncryptedFormat => '備份檔案已加密';

  @override
  String get backupUnencryptedFormat => '備份檔案未加密';

  @override
  String get backupPassword => '備份密碼';

  @override
  String get backupPasswordNotSet => '未設定';

  @override
  String get backupPasswordRemembered => '已記住';

  @override
  String get backupPasswordSessionOnly => '已設定';

  @override
  String get backupPasswordExplanation => '請記好密碼，舊備份仍需使用原來的密碼。';

  @override
  String get backupConfirmPassword => '再次輸入密碼';

  @override
  String get backupPasswordMismatch => '兩次輸入的密碼不一致';

  @override
  String get backupRememberPassword => '記住密碼';

  @override
  String get backupDecryptPassword => '輸入此備份的密碼';

  @override
  String get backupLocal => '本機檔案';

  @override
  String get backupWebDav => 'WebDAV';

  @override
  String get backupSaveLocal => '匯出';

  @override
  String get backupImportLocal => '匯入';

  @override
  String get backupPreview => '備份預覽';

  @override
  String backupCategorySize(int count, String bytes, String percent) {
    return '$count 項 · $bytes · $percent%';
  }

  @override
  String backupFinalSize(String size) {
    return '檔案大小：$size';
  }

  @override
  String get backupSensitiveWarningTitle => '備份檔案未加密？';

  @override
  String get backupSensitiveWarning =>
      '這份備份包含帳號或 AI 連線資訊，拿到檔案的人和伺服器管理員都能讀取其中的帳號和金鑰。仍要繼續嗎？';

  @override
  String get backupAcceptRisk => '仍然繼續';

  @override
  String get backupRestoreTitle => '選擇還原內容';

  @override
  String get backupRestoreWarning => '將覆蓋所選內容，其他資料保持不變。';

  @override
  String backupCategoryCountSize(int count, String bytes) {
    return '$count 項 · $bytes';
  }

  @override
  String backupLegacyWarning(int count) {
    return '已略過 $count 項不適用的資料。';
  }

  @override
  String get backupRestore => '還原';

  @override
  String get backupRestored => '還原完成';

  @override
  String get backupSaved => '備份檔案已儲存';

  @override
  String get backupUploaded => '備份已上傳';

  @override
  String get backupDeleted => '遠端備份已刪除';

  @override
  String get backupSelectFiles => '多選';

  @override
  String backupSelectedCount(int count) {
    return '已選 $count 份';
  }

  @override
  String backupDeleteSelectedWarning(int count) {
    return '確定刪除選取的 $count 份遠端備份？刪除後無法復原。';
  }

  @override
  String get backupRetentionTitle => '備份數量上限';

  @override
  String get backupRetentionUnlimited => '不限';

  @override
  String backupRetentionCount(int count) {
    return '$count 份';
  }

  @override
  String get backupRetentionHint => '上傳成功後，若超過上限，自動刪除最舊的遠端備份。';

  @override
  String get backupRetentionInvalid => '請輸入正整數';

  @override
  String backupRetentionFailed(String reason) {
    return '新備份已上傳，舊備份未清理完：$reason';
  }

  @override
  String get backupWebDavConfiguration => '連線設定';

  @override
  String get backupWebDavServer => '伺服器位址';

  @override
  String get backupWebDavServerRequired => '請填寫伺服器位址';

  @override
  String get backupWebDavPresetTitle => '常用伺服器';

  @override
  String get backupWebDavPresetJianguoyun => '堅果雲';

  @override
  String get backupWebDavDirectory => '備份資料夾（選填）';

  @override
  String get backupWebDavDirectoryHint => '留空則儲存到伺服器根目錄';

  @override
  String get backupWebDavUsername => '使用者名稱';

  @override
  String get backupWebDavUsernameRequired => '請填寫使用者名稱';

  @override
  String get backupWebDavPassword => '密碼';

  @override
  String get backupWebDavPasswordRequired => '請填寫密碼';

  @override
  String get backupSaveConfiguration => '儲存';

  @override
  String get backupWebDavNotConfigured => '未設定伺服器';

  @override
  String get backupWebDavCleared => '連線設定已清除';

  @override
  String get backupSchedule => '定時備份';

  @override
  String get backupSchedulePasswordRequired => '請先設定備份密碼';

  @override
  String get backupScheduleCategoryRequired => '請先至少選擇一項備份內容';

  @override
  String get backupScheduleEmptyHint => '未選擇備份內容，定時備份將略過直到重新選擇';

  @override
  String get backupScheduleSensitiveWarningTitle => '允許定時明文備份敏感資訊？';

  @override
  String get backupScheduleSensitiveWarning =>
      '定時備份未加密且包含帳號資訊或 AI 設定，取得檔案的人與伺服器管理員都能讀取其中的帳號與金鑰。確認後，本機後續定時備份將不再提示。';

  @override
  String get backupScheduleUnencryptedSensitiveHint =>
      '未加密定時備份目前會略過敏感項目，點擊確認允許';

  @override
  String get backupScheduleInterval => '備份間隔';

  @override
  String get backupScheduleMinutes => '分鐘';

  @override
  String get backupScheduleHours => '小時';

  @override
  String get backupScheduleDays => '天';

  @override
  String get backupTestConnection => '測試';

  @override
  String get backupTestSucceeded => '連線正常';

  @override
  String get backupUpload => '上傳';

  @override
  String get backupNoRemoteFiles => '暫無備份';

  @override
  String get backupRemoteFilesHint => '下拉重新整理以查看備份';

  @override
  String get backupDeleteTitle => '刪除遠端備份？';

  @override
  String backupDeleteWarning(String name) {
    return '確定刪除「$name」？刪除後無法找回。';
  }

  @override
  String get backupHttpWarningTitle => '繼續使用此位址？';

  @override
  String get backupHttpWarning => '此連線無法保護你的帳號和密碼，仍要繼續嗎？';

  @override
  String get backupReading => '正在讀取…';

  @override
  String get backupCompressing => '正在準備備份…';

  @override
  String get backupEncrypting => '正在加密備份…';

  @override
  String get backupDecoding => '正在讀取備份…';

  @override
  String get backupTesting => '正在測試連線…';

  @override
  String get backupListing => '正在讀取備份清單…';

  @override
  String get backupUploading => '正在上傳…';

  @override
  String get backupDownloading => '正在下載…';

  @override
  String get backupRestoring => '正在還原，請勿關閉應用程式…';

  @override
  String get backupDeleting => '正在刪除…';

  @override
  String get backupCancelling => '正在取消…';

  @override
  String get backupCancelled => '操作已取消';

  @override
  String get backupTooLarge => '備份檔案不得超過 16 MiB，解壓內容不得超過 64 MiB。';

  @override
  String get backupPasswordRequired => '請輸入備份密碼';

  @override
  String get backupAuthenticationFailed => '密碼不正確，或檔案已損壞。';

  @override
  String get backupInvalidEncryptionParameters => '無法讀取這份備份，請檢查檔案是否完整。';

  @override
  String get backupSelectCategory => '請選擇要備份或還原的內容';

  @override
  String get backupBusy => '已有備份操作正在進行';

  @override
  String get backupWriteFailed => '還原失敗，已回復原有資料。請檢查可用空間後重試。';

  @override
  String get backupRecoveryRequired => '資料還原尚未完成。請解鎖裝置、檢查可用空間後重試。';

  @override
  String get backupRecoveryTitle => '回復本機資料';

  @override
  String get backupOperationFailed => '操作失敗，請檢查檔案權限和可用空間後重試。';

  @override
  String backupOperationFailedDetail(String detail) {
    return '操作失敗：$detail';
  }

  @override
  String get backupWebDavInvalidConfig => '請檢查伺服器位址、使用者名稱和資料夾路徑。';

  @override
  String get backupWebDavAuthentication => '登入失敗，請檢查使用者名稱和密碼。';

  @override
  String get backupWebDavForbidden => '沒有操作權限，請檢查伺服器設定。';

  @override
  String get backupWebDavNotFound => '找不到備份，請重新整理後重試。';

  @override
  String get backupWebDavMoveUnsupported => '此伺服器暫不支援備份上傳，請更換伺服器。';

  @override
  String get backupWebDavMethodUnsupported => '此位址無法用於備份，請檢查伺服器設定。';

  @override
  String get backupWebDavRedirectRefused => '連線位址已變更，請填寫新的伺服器位址。';

  @override
  String get backupWebDavUnsafePath => '無法存取這份備份，請檢查資料夾設定。';

  @override
  String get backupWebDavInvalidResponse => '無法讀取伺服器上的備份，請檢查連線設定。';

  @override
  String get backupWebDavConnection => '無法連線伺服器，請檢查網路和連線設定。';

  @override
  String get backupWebDavTimeout => '連線逾時，請重試。';

  @override
  String get backupWebDavConflict => '無法儲存至此資料夾，原有備份未被覆蓋。';

  @override
  String get backupPreviewContents => '內容占比（壓縮前）';

  @override
  String get backupEmptyCategory => '沒有內容，還原後將清空';

  @override
  String get backupAutoSyncTitle => '自動同步最近設定變更';

  @override
  String get backupAutoSyncWindowTitle => '同步時間視窗';

  @override
  String get backupAutoSyncWindowDialogHint => '僅自動還原此時間內其他裝置上傳的最新備份。';

  @override
  String backupAutoSyncWindowMinutes(int minutes) {
    return '最近 $minutes 分鐘';
  }

  @override
  String backupAutoSyncWindowHours(int hours) {
    return '最近 $hours 小時';
  }

  @override
  String get backupAutoSyncWindowCustom => '自訂（分鐘）';

  @override
  String get backupAutoSyncWindowInvalid => '請輸入 1 到 10080 之間的整數';

  @override
  String get backupAutoSyncInProgress => '正在自動同步…';

  @override
  String backupAutoSyncRestored(String time) {
    return '已自動同步 $time 的設定';
  }

  @override
  String get backupAutoSyncSkippedNoPassword => '發現其他裝置的加密備份，但本機未儲存密碼，請前往備份頁處理';

  @override
  String get backupAutoSyncSkippedWrongPassword =>
      '發現其他裝置的加密備份，但本機密碼不符，請前往備份頁處理';

  @override
  String backupAutoSyncFailed(String reason) {
    return '自動同步失敗：$reason';
  }

  @override
  String backupAutoSyncStatusRestored(String time) {
    return '上次同步：$time（已還原）';
  }

  @override
  String backupAutoSyncStatusUpToDate(String time) {
    return '上次檢查：$time（已是最新）';
  }

  @override
  String backupAutoSyncStatusNoPassword(String time) {
    return '上次檢查：$time（加密備份缺少密碼）';
  }

  @override
  String backupAutoSyncStatusWrongPassword(String time) {
    return '上次檢查：$time（加密備份密碼不符）';
  }

  @override
  String backupAutoSyncStatusFailed(String time) {
    return '上次檢查：$time（失敗）';
  }

  @override
  String get backupRemoteFilesSection => '遠端備份';

  @override
  String get backupAutomationSection => '自動同步與定時備份';

  @override
  String get backupWebDavSettingsSection => 'WebDAV 設定';

  @override
  String get novelBookshelf => '小說書架';

  @override
  String get novelSearchHint => '搜尋輕小說';

  @override
  String get epubLibraryTitle => '本機書庫';

  @override
  String get epubMergeWorks => '合併';

  @override
  String get epubMergeWorksTitle => '合併為一本小說';

  @override
  String get epubMergeWorksSuccess => '已合併';

  @override
  String get epubGroupName => '書名';

  @override
  String get epubGroupNameRequired => '請輸入書名';

  @override
  String get epubChooseGroupName => '選擇已有書名';

  @override
  String get epubRenameGroup => '修改書名';

  @override
  String get epubReorderVolumes => '調整卷順序';

  @override
  String get epubMoveVolumeUp => '上移';

  @override
  String get epubMoveVolumeDown => '下移';

  @override
  String get epubDragVolume => '拖曳排序';

  @override
  String get epubDetachVolumes => '移出分組';

  @override
  String epubDetachVolumesConfirm(int count) {
    return '將選取的 $count 卷分別移為獨立書籍？檔案、閱讀進度和書籤不變。';
  }

  @override
  String epubDetachVolumesSuccess(int count) {
    return '已移出 $count 卷';
  }

  @override
  String get bookshelfLocalTab => '本機';

  @override
  String get bookshelfLocalImportedSection => '本機匯入';

  @override
  String bookshelfLocalStateFailed(String error) {
    return '摺疊狀態出錯：$error';
  }

  @override
  String epubVolumeNumber(String number) {
    return '第 $number 卷';
  }

  @override
  String get epubEmptyLibrary => '尚未匯入 EPUB';

  @override
  String get epubImportBook => '匯入 EPUB';

  @override
  String get epubImportMode => '匯入方式';

  @override
  String get epubImportCopy => '複製';

  @override
  String get epubImportCopyDetail => '在應用程式內儲存副本，不依賴原始檔案。';

  @override
  String get epubImportLink => '連結';

  @override
  String get epubImportLinkDetail => '不保留 EPUB 副本，閱讀時需要能存取原始檔案。';

  @override
  String epubDeleteLinkedContent(String title) {
    return '確定從本機書庫移除《$title》的連結嗎？';
  }

  @override
  String epubDeleteLinkedWorksContent(int count) {
    return '確定刪除選取的 $count 部作品嗎？系列的所有已匯入分卷都會移除。';
  }

  @override
  String get epubDeleteOriginal => '刪除原始檔案';

  @override
  String get epubErrorSourceDeleteDenied => '檔案提供方不允許刪除原始檔案，書庫連結已保留。';

  @override
  String get epubErrorOriginalDeleted => '原始檔案已刪除，但移除書庫連結失敗。請取消勾選後重試。';

  @override
  String get epubImportModeConflict => '此檔案已用另一種方式匯入。若要更換方式，請先移除書庫項目。';

  @override
  String get epubDeleteOriginalDetail => '僅刪除連結書籍的原始檔案，複製匯入的原始檔案不受影響。';

  @override
  String get epubErrorSourceChanged => '連結的原始檔案已變更，請重新匯入。';

  @override
  String get epubErrorSourceUnavailable => '無法存取連結的原始檔案，可能已移動、刪除或被撤銷授權。';

  @override
  String get epubImporting => '正在匯入 EPUB…';

  @override
  String epubImportBatchProgress(int current, int total) {
    return '正在匯入 EPUB（$current/$total）…';
  }

  @override
  String epubImportBatchFailure(int total, int failed) {
    return '已處理 $total 個檔案，$failed 個匯入失敗';
  }

  @override
  String get epubDeleting => '正在刪除書籍…';

  @override
  String get epubDeleteTitle => '刪除本機書籍';

  @override
  String epubDeleteBookTooltip(String title) {
    return '刪除《$title》';
  }

  @override
  String epubDeleteContent(String title) {
    return '確定從本機書庫刪除《$title》嗎？不會刪除原始檔案。';
  }

  @override
  String epubDeleteWorksContent(int count) {
    return '確定刪除選取的 $count 部作品嗎？系列的所有已匯入分卷都會刪除，原始檔案不受影響。';
  }

  @override
  String epubDeleteWorksSuccess(int count) {
    return '已刪除 $count 部作品';
  }

  @override
  String epubDeleteBatchFailure(int total, int failed) {
    return '所選 $total 個 EPUB 檔案中，$failed 個刪除失敗';
  }

  @override
  String epubDeleteVolumesContent(int count) {
    return '確定刪除選取的 $count 卷嗎？不會刪除原始檔案。';
  }

  @override
  String epubDeleteLinkedVolumesContent(int count) {
    return '確定刪除選取的 $count 卷嗎？連結書籍的原始檔案預設保留。';
  }

  @override
  String epubDeleteVolumesSuccess(int count) {
    return '已刪除 $count 卷';
  }

  @override
  String epubDeleteVolumesBatchFailure(int total, int failed) {
    return '所選 $total 卷中，$failed 卷刪除失敗';
  }

  @override
  String epubPublisher(String publisher) {
    return '出版社：$publisher';
  }

  @override
  String get epubDescriptionTitle => '簡介';

  @override
  String get epubSelectDescriptionVolume => '選擇簡介分卷';

  @override
  String epubVolumeDescription(String volume) {
    return '$volume · 簡介';
  }

  @override
  String get epubUnread => '未讀';

  @override
  String get epubRead => '有閱讀紀錄';

  @override
  String epubReadingProgress(String percent) {
    return '讀至 $percent%';
  }

  @override
  String get epubSourceFileUnavailable => '無法讀取所選檔案，請選擇可存取的本機 EPUB 檔案。';

  @override
  String get epubUnsupportedFile => '請選擇 .epub 檔案。';

  @override
  String get epubErrorDrm => '此 EPUB 受 DRM 保護，無法匯入或閱讀。';

  @override
  String get epubErrorTooLarge => '此 EPUB 或其中的內容超出大小限制。';

  @override
  String get epubErrorCorrupted => 'EPUB 格式無效或檔案已損毀。';

  @override
  String get epubErrorNotFound => '本機書籍檔案不存在，請重新匯入。';

  @override
  String get epubErrorIo => '無法讀取或寫入本機書籍檔案。';

  @override
  String epubErrorIoDetail(String detail) {
    return '無法讀取或寫入本機書籍檔案：$detail';
  }

  @override
  String get epubReturnToText => '返回原文';

  @override
  String get epubImageUnavailable => '插圖無法顯示';

  @override
  String get epubOriginalLayout => '原書排版';

  @override
  String get epubPreviousPage => '上一頁';

  @override
  String get epubNextPage => '下一頁';

  @override
  String get epubPreviousChapter => '上一章';

  @override
  String get epubNextChapter => '下一章';

  @override
  String get epubOriginalLayoutUnavailable => '目前平台無法顯示原書排版';

  @override
  String get epubPageSizeUnavailable => '無法確定固定版面配置頁面尺寸';

  @override
  String get novelSearchEmpty => '沒有找到相關輕小說，換個關鍵字試試';

  @override
  String get novelSearchFailed => '搜尋失敗，請重試';

  @override
  String get continueReadingComic => '繼續閱讀漫畫';

  @override
  String get continueReadingNovel => '繼續閱讀輕小說';

  @override
  String get historyTabComic => '漫畫';

  @override
  String get historyTabNovel => '輕小說';

  @override
  String get novelHistory => '閱讀記錄';

  @override
  String get novelCopyLoginRequired => '登入拷貝帳戶後查看書架、收藏';

  @override
  String get novelCopyLogin => '登入拷貝帳戶';

  @override
  String get novelContinueReading => '繼續閱讀';

  @override
  String get novelStartReading => '開始閱讀';

  @override
  String get novelAllThemes => '全部';

  @override
  String get novelThemes => '題材';

  @override
  String get novelEmptyBooks => '暫無書籍，試試其他題材';

  @override
  String get novelLoadMoreFailed => '載入失敗，點擊重試';

  @override
  String get novelLoadFailed => '書籍載入失敗';

  @override
  String get novelThemesFailed => '題材載入失敗';

  @override
  String get novelVolumes => '分卷目錄';

  @override
  String get novelNoVolumes => '暫無可閱讀的分卷';

  @override
  String get novelVolumesFailed => '目錄載入失敗';

  @override
  String get novelLocalTitle => '輕小說本機';

  @override
  String get novelNoLocalTitle => '還沒有本機輕小說';

  @override
  String get novelNoLocalSubtitle => '去輕小說詳情頁下載分卷後，這裡會顯示離線內容';

  @override
  String get novelDeleteLocalTitle => '刪除本機輕小說';

  @override
  String novelDeleteLocalContent(int count) {
    return '確定刪除選中的 $count 部本機輕小說嗎？已下載分卷和封面都會被刪除。';
  }

  @override
  String novelLocalVolumesTitle(int count) {
    return '本機分卷 ($count)';
  }

  @override
  String get novelDeleteLocalVolumesTitle => '刪除本機分卷';

  @override
  String novelDeleteLocalVolumesContent(int count) {
    return '確定刪除選中的 $count 卷嗎？對應的正文與插圖都會被刪除。';
  }

  @override
  String novelDeletedVolumesToast(int count) {
    return '已刪除 $count 卷';
  }

  @override
  String novelDeletedVolumesResult(int removed, int failed, String reason) {
    return '已刪除 $removed 卷，$failed 卷失敗：$reason';
  }

  @override
  String get novelManageVolumes => '管理分卷';

  @override
  String get novelVolumeUnit => '卷';

  @override
  String get novelDeleteToastSuffix => ' 部本機輕小說';

  @override
  String get novelNoBrief => '暫無簡介';

  @override
  String get novelUncollect => '取消收藏';

  @override
  String get novelCollectFailed => '收藏操作失敗，請重試';

  @override
  String novelCollectFailedDetail(String detail) {
    return '收藏操作失敗：$detail';
  }

  @override
  String novelDownloadEnqueueFailed(String detail) {
    return '加入下載失敗：$detail';
  }

  @override
  String get novelQueryFailed => '閱讀與收藏狀態載入失敗';

  @override
  String get novelEmptyShelf => '書架還是空的，去發現喜歡的小說吧';

  @override
  String get novelEmptyHistory => '開始閱讀後，進度會儲存在這裡';

  @override
  String get novelHistoryFailed => '閱讀記錄載入失敗';

  @override
  String get novelClearHistory => '清空閱讀記錄';

  @override
  String get novelRemoveHistory => '移除閱讀記錄';

  @override
  String novelHistoryDeleteFailedDetail(String detail) {
    return '移除失敗：$detail';
  }

  @override
  String get novelBookDetails => '查看詳情';

  @override
  String get novelNoComments => '暫無評論';

  @override
  String get novelCommentsFailed => '評論載入失敗';

  @override
  String get novelCommentsClosed => '本書已關閉評論';

  @override
  String get novelWriteComment => '寫下你的評論';

  @override
  String get novelPostComment => '發表評論';

  @override
  String get novelCommentPosted => '評論已發表';

  @override
  String get novelCommentFailed => '發表失敗，內容已保留，請重試';

  @override
  String get novelReply => '回覆';

  @override
  String get novelReplyTitle => '評論回覆';

  @override
  String get novelCommentCollapseReplies => '收起回覆';

  @override
  String novelCommentExpandReplies(Object count) {
    return '展開 $count 條回覆';
  }

  @override
  String get novelCommentReplyLoadFailed => '回覆載入失敗';

  @override
  String get novelCommentRetryLoadMoreReplies => '重試載入更多回覆';

  @override
  String get novelCommentEmptyReplies => '暫無可顯示的回覆';

  @override
  String novelCommentLoadMoreReplies(Object loaded, Object total) {
    return '載入更多回覆 ($loaded/$total)';
  }

  @override
  String novelCommentReplyTitle(Object userName) {
    return '回覆 $userName';
  }

  @override
  String novelCommentReplyHint(Object userName) {
    return '回覆 $userName…';
  }

  @override
  String get novelSerializing => '連載中';

  @override
  String get novelCompleted => '已完結';

  @override
  String get novelReaderTitle => '輕小說閱讀器';

  @override
  String get novelReaderBack => '返回';

  @override
  String get novelReaderShowToolbar => '展開工具列';

  @override
  String get novelReaderContents => '目錄';

  @override
  String get novelReaderCatalog => '總目錄';

  @override
  String get novelReaderVolume => '卷冊';

  @override
  String get novelReaderBookmark => '書籤';

  @override
  String get novelReaderVolumesRetry => '卷冊載入失敗，重試';

  @override
  String novelReaderVolumesRetryDetail(String detail) {
    return '卷冊載入失敗：$detail（點擊重試）';
  }

  @override
  String get novelReaderPrevious => '上一卷';

  @override
  String get novelReaderNext => '下一卷';

  @override
  String get novelReaderSettings => '閱讀設定';

  @override
  String get novelReaderRealisticPageTurn => '仿真翻頁';

  @override
  String get novelReaderTypography => '排版';

  @override
  String get novelReaderFontSize => '字級';

  @override
  String get novelReaderLineHeight => '行距';

  @override
  String get novelReaderParagraphSpacing => '段距';

  @override
  String get novelReaderContentWidth => '正文寬度';

  @override
  String get novelReaderTheme => '閱讀主題';

  @override
  String get novelReaderFontFamily => '正文字型';

  @override
  String get novelReaderFontFollowApp => '跟隨應用程式字型';

  @override
  String novelReaderFontUnavailable(String name) {
    return '$name（不可用）';
  }

  @override
  String get novelReaderThemePaper => '紙張';

  @override
  String get novelReaderThemeDark => '夜間';

  @override
  String get novelReaderThemeWhite => '白底';

  @override
  String get novelReaderThemeGreen => '護眼綠';

  @override
  String get novelReaderThemeGray => '灰';

  @override
  String get novelReaderThemeCustom => '自訂主題';

  @override
  String get novelReaderThemeLightMode => '淺色模式';

  @override
  String get novelReaderThemeDarkMode => '深色模式';

  @override
  String get novelReaderThemeAdd => '新增配色方案';

  @override
  String get novelReaderThemeNameTitle => '方案名稱';

  @override
  String novelReaderThemeEditTitle(String name) {
    return '編輯「$name」';
  }

  @override
  String get novelReaderThemeEdit => '編輯方案';

  @override
  String get novelReaderThemeDeleteTitle => '刪除配色方案';

  @override
  String novelReaderThemeDeleteContent(String name) {
    return '確定刪除「$name」？綁定它的模式會回退到預設方案。';
  }

  @override
  String get novelReaderBackgroundColor => '背景顏色';

  @override
  String get novelReaderTextColor => '文字顏色';

  @override
  String get novelReaderPreviewText => '夜色溫柔，街燈次第亮起，故事從這一頁開始。';

  @override
  String get novelReaderColorScheme => '配色方案';

  @override
  String get novelReaderDialogueStyle => '對白樣式';

  @override
  String get novelReaderDialogueQuoteCorner => '單層直角引號';

  @override
  String get novelReaderDialogueQuoteDoubleCorner => '雙層直角引號';

  @override
  String get novelReaderDialogueQuoteCurlyDouble => '彎雙引號';

  @override
  String get novelReaderDialogueQuoteStraightDouble => '英文直雙引號';

  @override
  String get novelReaderDialogueAutomatic => '自動適配';

  @override
  String get novelReaderDialogueFollowBody => '跟隨正文';

  @override
  String get novelReaderDialogueCustom => '自選顏色';

  @override
  String get novelReaderDialogueWeight => '字重';

  @override
  String get novelReaderDialogueMedium => '中等';

  @override
  String get novelReaderDialogueBold => '加粗';

  @override
  String get novelReaderDialogueBackground => '對白底色';

  @override
  String get novelReaderDialogueBackgroundStrength => '底色強度';

  @override
  String get novelReaderDialogueLowContrast => '對白與背景對比度較低';

  @override
  String get novelReaderDialoguePreviewText =>
      '「聽。」她推開窗。『是風嗎？』“是汽笛。”樓下有人喊：\"末班車來了！\"\n「故事裡還有『未說完的話』，我們繼續吧。」\n街燈亮起，遠處傳來列車經過的聲音，像一段熟悉的旋律。\n『等到天亮，我們就一起出發。』\n「如果路上迷失方向，\n就記住窗邊這盞燈，我會在這裡等你回來。」\n她合上書，笑著望向窗外。她說：「這一句尚未結束……';

  @override
  String get novelReaderKeepScreenOn => '閱讀時螢幕常亮';

  @override
  String get novelReaderIgnoreBlankParagraphs => '隱藏空白段落';

  @override
  String get novelReaderIgnoreBlankParagraphsDenseHint => '可以適當增大段距以免文字過於密集';

  @override
  String get novelReaderFocusMode => '專注模式';

  @override
  String get novelReaderFocusKeepStatusVisible => '不遮擋狀態元件';

  @override
  String get novelReaderFocusTopBound => '上邊界';

  @override
  String get novelReaderFocusBottomBound => '下邊界';

  @override
  String get novelReaderFocusOpacity => '遮罩濃度';

  @override
  String get novelReaderIllustration => '插圖';

  @override
  String get novelReaderImageFailed => '插圖載入失敗';

  @override
  String get novelReaderEmptyChapter => '本章節暫無正文';

  @override
  String get novelReaderEmptyVolume => '本卷暫無可閱讀的正文';

  @override
  String get novelReaderLoadFailed => '正文載入失敗，請重試或開啟本機快取';

  @override
  String get novelReaderLocked => '本卷暫不可存取，請確認拷貝帳號的閱讀權限';

  @override
  String get novelReaderLoginRequired => '請登入拷貝帳號後重試';

  @override
  String get novelReaderCopyLogin => '登入拷貝帳號';

  @override
  String get novelReaderOpenCache => '開啟本機快取';

  @override
  String get novelReaderNoCache => '本卷沒有可用的本機快取';

  @override
  String novelReaderUnnamedChapter(int number) {
    return '章節 $number';
  }

  @override
  String get copyAccountLoginTitle => '登入拷貝帳號';

  @override
  String get copyAccountIndependentHint => '僅用於拷貝輕小說。登入、切換或登出此帳號都不會改變目前主帳號。';

  @override
  String get copyAccountStorageFailed => '無法儲存拷貝帳號，請稍後重試；原帳號保持不變。';

  @override
  String get copyAccountLoginSuperseded => '帳號狀態已改變，本次登入已取消，請重試。';

  @override
  String get accountCenterTitle => '帳號中心';

  @override
  String get accountCenterActiveLabel => '使用中的帳號';

  @override
  String get accountCenterSavedLabel => '登入過的帳號';

  @override
  String get accountCenterComicAccount => '漫畫帳號';

  @override
  String get accountCenterNovelAccount => '輕小說帳號';

  @override
  String get accountCenterNovelCopyOnlyHint => '輕小說僅支援使用拷貝帳號';

  @override
  String get accountCenterNotLoggedIn => '未登入';

  @override
  String get accountProfileMissing => '已登入（未取得資料）';

  @override
  String accountCenterRemoveConfirm(String name) {
    return '確定移除「$name」嗎？僅刪除本機儲存的登入狀態。';
  }

  @override
  String accountCenterNovelBoundToast(String name) {
    return '輕小說已切換到 $name';
  }

  @override
  String get accountViewTitle => '檢視帳號';

  @override
  String get accountViewUsernameLabel => '使用者名稱';

  @override
  String get accountViewPasswordLabel => '密碼';

  @override
  String get accountViewPasswordUnavailable => '未儲存密碼（該帳號未勾選「記住帳號」或使用權杖登入）';

  @override
  String get accountViewTokenLabel => '權杖 (Token)';

  @override
  String get accountViewCopiedToast => '已複製';

  @override
  String get novelTtsTitle => '聽書';

  @override
  String get novelTtsPlay => '播放';

  @override
  String get novelTtsPause => '暫停';

  @override
  String get novelTtsPrevious => '上一句';

  @override
  String get novelTtsNext => '下一句';

  @override
  String get novelTtsClose => '關閉聽書';

  @override
  String get novelTtsSettings => '聽書設定';

  @override
  String get novelTtsVoice => '聲音';

  @override
  String get novelTtsRate => '語速';

  @override
  String get novelTtsPitch => '音調';

  @override
  String get novelTtsRateAndPitch => '語速與音調';

  @override
  String get novelTtsSleepTimer => '定時關閉';

  @override
  String get novelTtsSleepOff => '關閉';

  @override
  String novelTtsSleepMinutes(int minutes) {
    return '$minutes 分鐘';
  }

  @override
  String get novelTtsSleepEndOfChapter => '播完本章';

  @override
  String get novelTtsAutoNextVolume => '卷末自動連播下一卷';

  @override
  String get novelTtsReturnToReading => '回到朗讀位置';

  @override
  String get novelTtsReadFromHere => '從此處朗讀';

  @override
  String get novelTtsLoading => '正在合成語音…';

  @override
  String get novelTtsPaused => '已暫停';

  @override
  String get novelTtsOriginalLayoutUnsupported => '原書排版暫不支援聽書，請先在閱讀設定中關閉原書排版';

  @override
  String get novelTtsRetry => '重試';

  @override
  String get novelTtsPreview => '聲音試聽';

  @override
  String get novelTtsPreviewHint => '點擊聲音使用目前語速與音調試聽';

  @override
  String get novelTtsPreviewStop => '停止試聽';

  @override
  String get novelTtsVoiceFemale => '女聲';

  @override
  String get novelTtsVoiceMale => '男聲';

  @override
  String get novelTtsNarrationVoice => '旁白';

  @override
  String get novelTtsSeparateDialogueVoices => '區分旁白與對話';

  @override
  String get novelTtsSeparateDialogueVoicesDesc => '僅對單獨成行的對話生效，相鄰對話在甲/乙間交替';

  @override
  String get novelTtsDialogueVoiceA => '甲';

  @override
  String get novelTtsDialogueVoiceB => '乙';

  @override
  String get novelTtsPreviewDialogueA => '「聽到了嗎？風好像停了。」';

  @override
  String get novelTtsPreviewDialogueB => '「嗯，我們出發吧。」';

  @override
  String get novelTtsHideBar => '隱藏聽書狀態列';

  @override
  String get novelTtsShowBar => '顯示聽書狀態列';
}
