import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart'
    show ValueListenable, listEquals, setEquals;
import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerDeviceKind,
        PointerScrollEvent,
        PointerSignalEvent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:go_router/go_router.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../api/ai_api.dart';
import '../api/api_client.dart';
import '../l10n/app_localizations.dart';
import '../models/chapter.dart';
import '../models/chapter_comment.dart';
import '../models/reader_settings.dart';
import '../models/reader_tap_layout.dart';
import '../models/user_manager.dart';
import '../repositories/comic_detail_repository.dart';
import '../routing/route_contracts.dart';
import '../theme/app_glyph.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../theme/ink_theme.dart';
import '../theme/reader_chrome.dart';
import '../utils/adaptive_motion.dart';
import '../utils/app_logger.dart';
import '../utils/app_platform.dart';
import '../utils/bookmark_store.dart';
import '../utils/chapter_summary_cache.dart';
import '../utils/double_page_layout.dart';
import '../utils/download_manager.dart';
import '../utils/fling_brake_tap_guard.dart';
import '../utils/image_load_stats.dart';
import '../utils/network_error.dart';
import '../utils/reader_system_ui.dart';
import '../utils/reading_history.dart';
import '../utils/reading_stats.dart';
import '../utils/toast.dart';
import '../widgets/app_loading_indicator.dart';
import '../widgets/app_sheet.dart';
import '../widgets/collapsible_content.dart';
import '../widgets/collapsible_switch_tile.dart';
import '../widgets/image_reveal_hold.dart';
import '../widgets/pinch_zoomable.dart';
import '../widgets/reader_settings_fold.dart';
import '../widgets/reader_status_overlay.dart';
import '../widgets/reader_status_settings.dart';
import '../widgets/reader_tap_region_editor.dart';
import '../widgets/reader_toolbar.dart';
import '../widgets/settings_section.dart';
import 'chapter_comment_display.dart';
import 'chapter_comments_sheet.dart';
import 'reader/chain_scroll_layout.dart';
import 'reader/reader_image_preload.dart';
import 'reader/reader_image_viewer.dart';
import 'reader/reader_long_press_zoom.dart';
import 'reader/reader_settings_controls.dart';

part 'reader/reader_auto_scroll.dart';
part 'reader/reader_bottom_bar.dart';
part 'reader/reader_chain.dart';
part 'reader/reader_chapter_data.dart';
part 'reader/reader_chapter_widgets.dart';
part 'reader/reader_comments_data.dart';
part 'reader/reader_desktop_input.dart';
part 'reader/reader_desktop_page_viewport.dart';
part 'reader/reader_double_page.dart';
part 'reader/reader_image_cache.dart';
part 'reader/reader_image_pipeline.dart';
part 'reader/reader_page_mode.dart';
part 'reader/reader_scroll_mode.dart';
part 'reader/reader_settings_panel.dart';
part 'reader/reader_top_bar.dart';
part 'reader/reader_tap_regions.dart';
part 'reader/reader_widgets.dart';

/// 阅读统计：图片 URL → 归属（漫画 + 章节）。章节加载时登记，图片网络加载
/// 完成时（`_ReaderImageFileService`）按 URL 反查归属计数。命中缓存不会走到
/// 请求层，天然不计入。每次整章加载时清空重建，长度有界。
final Map<String, ({String pathWord, String chapterUuid})>
_statsImageOwnerByUrl = {};

/// 阅读统计：漫画 pathWord → 漫画名/标签（懒填充），供图片加载埋点复用，
/// 避免埋点时再读一次漫画详情缓存。
final Map<String, ({String name, List<String> tags})> _statsComicMetaByPath =
    {};

class ReaderPage extends StatefulWidget {
  final String pathWord;
  final String? comicName;
  final String? group;
  final String chapterUuid;
  final String chapterName;
  final int? chapterListPage;
  final int initialPage;

  /// 栈底没有本漫画目录页（章节列表）时为 true，「我的」继续阅读、书签等
  /// 直入入口使用；详情页入口保持 false。「返回目录」统一出口
  /// [_ReaderPageState._exitToCatalog] 据此决定 pop 还是原地替换详情页。
  final bool noCatalogBelow;

  const ReaderPage({
    super.key,
    required this.pathWord,
    this.comicName,
    this.group,
    required this.chapterUuid,
    required this.chapterName,
    this.chapterListPage,
    this.initialPage = 1,
    this.noCatalogBelow = false,
  });

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> with WidgetsBindingObserver {
  static const _volumeChannel = MethodChannel('io.github.caolib.kira/volume');
  final _systemUi = ReaderSystemUi();
  static const _hiddenToolbarSlideOffset = 1.05;

  /// 滚动模式整视图缩放上限。放大的是整个阅读视图（图片、间隙、分隔条
  /// 一起变），太大会导致可视内容过少，3x 足够看清细节。
  static const _scrollZoomMaxScale = 3.0;
  static CacheManager? _cachedImageManager;
  static int _cachedImageManagerTimeout = -1;

  /// 滚动模式整视图缩放控制器。放大后的单指横向平移由原始指针事件驱动
  /// （见 _handleScrollPointerPan），纵向滚动仍由列表负责；惯性滑行在
  /// 控制器内部实现。
  final _scrollZoomController = PinchZoomController(
    maxScale: _scrollZoomMaxScale,
  );

  /// 滚动模式放大后的单指/单笔跨轴平移与松手惯性追踪器。
  late final _scrollPanTracker = PinchZoomPanTracker(_scrollZoomController);

  final _api = ApiClient();
  final _aiSettings = AiSettings();
  final _aiApi = AiApi();
  final _downloads = DownloadManager();
  final _user = UserManager();
  final _bookmarks = BookmarkStore();
  final _itemScrollController = ItemScrollController();
  final _itemPositionsListener = ItemPositionsListener.create();
  final _scrollOffsetController = ScrollOffsetController();
  Future<void>? _wakeQueue;
  bool _autoScrollEnabled = false;
  bool _autoScrollActive = false;
  Timer? _autoScrollResumeTimer;
  // 每次重启/打断滚动时自增，用于丢弃在途的旧滚动回调，避免章节切换后多条链并行。
  int _autoScrollGeneration = 0;
  // 覆盖层（设置面板/评论面板）打开期间暂停自动滚动
  bool _autoScrollPausedForOverlay = false;
  PageController _pageController = PageController();
  ChapterDetail? _detail;
  bool _loading = true;
  bool _refreshingChapter = false;
  int _chapterRequest = 0;
  int _chainGeneration = 0;
  bool _showToolbar = false;
  bool _editingTapRegions = false;
  final _readingViewportKey = GlobalKey();
  final _tapEditorKey = GlobalKey<ReaderTapRegionEditorState>();

  final _desktopReaderFocus = FocusNode(debugLabel: 'Comic reader');
  ScrollableState? _desktopListScrollable;
  bool _desktopTurnInFlight = false;
  Timer? _desktopWheelCooldown;
  final _desktopSizeRevision = ValueNotifier<int>(0);
  final _desktopSizeEdits = <ReaderDesktopImageSize, _DesktopSizeEdit>{};
  final _desktopSizeSaveTimers = <ReaderDesktopImageSize, Timer>{};
  Offset? _desktopPageScaleFocal;
  bool _desktopPageBoundsRebuildPending = false;
  ({double width, Offset? focal, int version})? _desktopScrollResize;
  bool _restoringDesktopScrollAnchor = false;
  String? _loadError;

  /// extension part 文件里的成员不是 State 子类成员，不能直接调用受保护的
  /// [setState]，统一经由这个转发方法。
  void _setState(VoidCallback fn) => setState(fn);

  void _toggleToolbar() {
    _showToolbar = !_showToolbar;
    _systemUi.setToolbarVisible(_showToolbar);
    setState(() {});
  }

  void _hideToolbar() {
    _showToolbar = false;
    _systemUi.setToolbarVisible(false);
    setState(() {});
  }

  /// 猛滑后点一下只是给惯性刹车，这种点击不切换工具栏。
  final _flingBrakeGuard = FlingBrakeTapGuard();

  /// 阅读区域（图片、图片间空白）的单击入口。
  void _handleReadingSurfaceTap(Offset globalPosition) {
    _dispatchReaderTap(globalPosition);
  }

  void _recordFlingBrakeScroll(ScrollNotification notification) {
    if (notification case ScrollUpdateNotification(
      :final scrollDelta,
      :final dragDetails,
    ) when (scrollDelta ?? 0) != 0) {
      _flingBrakeGuard.recordScroll(
        isDrag: dragDetails != null,
        at: DateTime.now(),
      );
    }
  }

  Widget _buildLongPressZoomSurface(Widget child, {bool active = true}) {
    return ReaderLongPressZoomSurface(
      enabled: _user.reader.longPressZoomEnabled && active,
      holdDuration: Duration(
        milliseconds: _user.reader.longPressZoomHoldDurationMs,
      ),
      panSensitivity: _user.reader.longPressZoomPanSensitivity,
      contentScrollAxis: _isPageMode
          ? null
          : (_isHorizontalScrollMode ? Axis.horizontal : Axis.vertical),
      // 已捏合放大时继续沿用原有平移，避免两套缩放叠加位移。
      canStart: () =>
          !(_isPageMode ? _pageImageZoomed : _scrollZoomController.zoomed) &&
          !_flingBrakeGuard.consumeTap(),
      onZoomStarted: _pauseAutoScrollForOverlay,
      onZoomEnded: _resumeAutoScrollAfterOverlay,
      child: child,
    );
  }

  late String _currentUuid;
  int _currentPage = 1;
  bool _isDraggingSlider = false;
  bool _autoAdvancingChapter = false;

  /// 滚动模式尾部的 item 索引（-1 表示无尾部/有下一话）。
  int _scrollTailIndex = -1;
  // 无动画翻页：拖动过程中的累计位移与是否已翻页标记。
  double _instantTurnDragDelta = 0;
  bool _instantTurnCommitted = false;
  bool _volumeChannelAvailable = true;
  int _scrollModeInitialIndex = 0;
  // 列表因裁剪重建时保留当前可见项在视口中的相对位置，避免突然顶对齐。
  double _scrollModeInitialAlignment = 0.0;
  int _scrollWidgetVersion = 0;

  // 翻页模式：当前页图片处于捏合放大状态。放大期间单指拖动用于平移图片，
  // 需暂时禁用翻页手势（PageView 滑动/无动画翻页拖拽），否则翻页手势会因
  // slop 更小（18px < 36px）抢先接管拖动。
  bool _pageImageZoomed = false;

  // 连续阅读：按阅读顺序拼接的章节链。首项为用户进入时打开的章节。
  // _chainIndex 指向当前"所在章节"（用于导航栏显示与历史记录）。
  // 加载下一话时追加到链尾，不重建视图，从而避免闪屏与状态丢失。
  // 为避免长会话内存与主线程开销无限增长，仅保留「前1后1」窗口：
  // 当前章 + 前一话 + 后一话（最多 3 章）。
  static const int _maxChainChaptersBehind = 1;
  static const int _maxChainChaptersAhead = 1;
  static const int _maxImageNaturalSizes = 120;

  final List<ChapterDetail> _chain = [];
  int _chainIndex = 0;
  bool _loadingNextChainChapter = false;
  bool _loadingPrevChainChapter = false;

  // 双页阅读：跨页分组缓存。链结构、宽图集合、锚点或「首图单页」变化时重建，
  // 见 reader_double_page.dart 的 _doublePageLayout。
  DoublePageLayout? _doublePageLayoutCache;
  _DoublePageLayoutKey? _doublePageLayoutKey;

  /// 续读锚点：上次停留的章节 uuid 与该章内的图片索引。
  ///
  /// 进场时保存的页码必须是「某个跨页的首页」，否则当这一页本身是尚未
  /// 解码的横向大图时，它会先被并进相邻跨页、随后重排就落错位置。
  String? _doublePageAnchorChapterUuid;
  int? _doublePageAnchorImageIndex;

  /// 已确认是横向大图的图片源（宽高比 ≥ [DoublePageLayout.wideAspectThreshold]）。
  ///
  /// 单独成集、不与 [_imageNaturalSizes] 的 120 条 LRU 绑定：尺寸缓存淘汰
  /// 掉旧图后，宽图集合若跟着变化，跨页编号会在长会话里悄悄漂移。
  /// 只在整章重载或章节被窗口裁剪时清理。
  final Set<String> _wideImageSources = {};

  /// 上一次实际生效的双页状态。用于识别「外部把双页开关改了」：
  /// 开→关时 PageController 的索引口径要从跨页序号换回全局页序号。
  bool? _lastAppliedDoublePageMode;

  /// 上一次实际生效的「首图单独成页」设置。用于识别用户切换该开关时
  /// 清除续读锚点，避免旧锚点锁定奇偶导致开关失效。
  bool? _lastAppliedDoublePageCoverAlone;

  /// 翻页拖动/动画进行中收到的重排请求，挂起到静止后再执行。
  bool _spreadReanchorPending = false;

  /// 正在异步解析真实尺寸的跨页图片（避免重复 resolve 与重复重建）。
  final Set<String> _spreadSizePending = {};

  /// 解析失败过的跨页图片：沿用兜底宽高比，直到用户手动重试。
  /// 失败若不清除就重建，会变成「重建 → 重新请求 → 再失败」的无界循环。
  final Set<String> _spreadSizeFailures = {};

  /// 跨页尺寸解析完成后已排入一次帧末重建（合并同帧内的多次通知）。
  bool _spreadSizeRebuildScheduled = false;

  /// 跨页 PageView 是否正在滚动（拖动或惯性），由双页跨页的
  /// ScrollStart/EndNotification 维护。滚动途中重建列表会打断翻页手势，
  /// 跨页重排与链首裁剪因此推迟到静止时执行。
  bool _spreadScrollInProgress = false;

  /// 仅在正文滚动期间持有，用于原位停止自动滚动，并推迟链首裁剪。
  ScrollPosition? _scrollingPosition;

  /// 有待补做的链首裁剪（滚动途中被推迟）。
  bool _chainPrunePending = false;

  final Map<int, int> _imageReloadVersions = {};
  final Map<int, int> _imageRetryCounts = {};
  final Map<int, String> _imageRetryTokens = {};

  // 图片原始尺寸缓存：key 为图片 URL / 本地路径。
  // 用于在竖向滚动模式下为占位符和错误 Widget 提供与真实图片一致的预估高度，
  // 避免 placeholder → 真图尺寸不同导致的页面跳动。
  // Map 保持插入序，超限时淘汰最早写入的项。
  final Map<String, Size> _imageNaturalSizes = {};

  // 评论缓存按章节 uuid 存放，连续阅读链中各章均可独立缓存，
  // 供分隔区评论按钮显示数量并避免重复打开时重新加载。
  final Map<String, List<ChapterComment>> _commentCache = {};
  final Map<String, int> _commentTotalCache = {};

  // 滚动列表结构缓存：仅在章节链变化时重建，避免每次 setState 全量 new 列表。
  List<ChainScrollItem> _scrollItems = const [];
  // 每章第一张图的全局图片索引 / 滚动 item 索引，支持 O(log n) 定位。
  final List<int> _chapterImageStarts = [];
  final List<int> _chapterScrollStarts = [];
  int _cachedChainImageCount = 0;

  bool get _isPageMode => _user.readerMode == 1;
  bool get _isVerticalPageMode =>
      _isPageMode && _user.readerScrollDirection == 2;
  // 状态组件位置：0左上 1顶中 2右上 3右下 4底中 5左下
  bool get _statusOverlayIsTop => _user.reader.statusOverlayPosition < 3;
  bool get _statusOverlayIsLeft =>
      {
        0: true,
        5: true,
        2: false,
        3: false,
      }[_user.reader.statusOverlayPosition] ??
      false;
  // 顶中/底中时水平铺满（left+right 都为 0）。
  bool get _statusOverlayIsCenter =>
      _user.reader.statusOverlayPosition == 1 ||
      _user.reader.statusOverlayPosition == 4;

  /// 状态组件置顶且为竖向滚动模式时，首图上方预留与组件等高的留白，
  /// 避免状态组件遮挡第一页顶部；横滚/翻页/置底/关闭时留白为 0。
  double get _statusOverlayTopInset =>
      (_user.reader.statusOverlay &&
          _statusOverlayIsTop &&
          !_isHorizontalScrollMode &&
          !_isPageMode)
      ? ReaderStatusOverlay.reservedHeightFor(context)
      : 0.0;
  bool get _isDarkMode => Theme.of(context).brightness == Brightness.dark;
  bool get _isHorizontalScrollMode =>
      !_isPageMode && _user.readerScrollDirection != 2;
  bool get _isReversedScrollMode =>
      !_isPageMode && _user.readerScrollDirection == 1;

  /// 图片加载过渡时长：fadeIn/fadeOut 与过渡撑块的保持时长共用同一个
  /// 值，撑块在占位符淡出结束的同一时刻移除，item 尺寸只回落一次。
  /// 250ms 在保留柔和淡入的同时缩短灰罩停留，尺寸纠正也更及时。
  static const _imageTransitionDuration = Duration(milliseconds: 250);

  /// 过渡期间真图的对齐方向：贴住已读侧边缘（RTL 横向=右缘，
  /// LTR 横向=左缘，竖向=顶缘）。占位尺寸估算失误时，真图与占位区域
  /// 的差值全部落在未读侧，列表跳动只影响尚未阅读的内容。
  Alignment get _imageRevealAlignment {
    if (_isHorizontalScrollMode) {
      return _isReversedScrollMode
          ? Alignment.centerRight
          : Alignment.centerLeft;
    }
    return Alignment.topCenter;
  }

  bool get _continuousReading => _isPageMode || _user.readerContinuousReading;

  bool _isFirstLoad = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _user.reader.addListener(_onScreenOnSettingsChanged);
    _setScreenOn(_user.reader.keepScreenOn);
    _currentUuid = widget.chapterUuid;
    ReadingHistory.restored.addListener(_onReadingHistoryRestored);
    _bookmarks.addListener(_onBookmarksChanged);
    unawaited(_bookmarks.ensureLoaded());
    // 书签入口不传 group：提前读取详情缓存的分组供历史记录回退。
    if (widget.group == null || widget.group!.trim().isEmpty) {
      unawaited(_loadCachedSelectedGroup());
    }
    _itemPositionsListener.itemPositions.addListener(_onItemPositionsChanged);
    // 放大后平移/惯性滑行期间喂给刹车守卫，让紧跟着的点击视为刹车，
    // 否则横向惯性滑动时点击屏幕会误触工具栏（纵向列表惯性已有此处理）。
    _scrollZoomController.addListener(_onScrollZoomControllerChanged);
    // 阅读器读了 readerMode / 滚动方向 / 音量翻页 / 评论预载等一批设置，
    // 此前只靠设置面板手动回调刷新——从其他入口改设置时阅读页不会更新。
    _user.addListener(_onUserSettingsChanged);
    _lastAppliedDoublePageMode = _isDoublePageMode;
    _lastAppliedDoublePageCoverAlone = _user.readerDoublePageCoverAlone;
    _loadChapter();
    _systemUi.enter();
    _systemUi.setToolbarVisible(_showToolbar);
    _volumeChannel.setMethodCallHandler(_handleVolumeMethod);
    _updateVolumeIntercept();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _user.reader.removeListener(_onScreenOnSettingsChanged);
    _setScreenOn(false);
    // 进度保存是防抖的，离开阅读页必须立刻落盘，否则最后几页会丢。
    unawaited(ReadingHistory.flush());
    _setVolumeIntercept(false);
    _systemUi.restore();
    _volumeChannel.setMethodCallHandler(null);
    ReadingHistory.restored.removeListener(_onReadingHistoryRestored);
    _bookmarks.removeListener(_onBookmarksChanged);
    _user.removeListener(_onUserSettingsChanged);
    _scrollZoomController.removeListener(_onScrollZoomControllerChanged);
    _itemPositionsListener.itemPositions.removeListener(
      _onItemPositionsChanged,
    );
    _autoScrollGeneration++;
    _autoScrollResumeTimer?.cancel();
    _desktopWheelCooldown?.cancel();
    _flushDesktopSizeEdits();
    _desktopSizeRevision.dispose();
    _desktopReaderFocus.dispose();
    _pageController.dispose();
    _scrollZoomController.dispose();
    super.dispose();
  }

  void _onScreenOnSettingsChanged() {
    _setScreenOn(_user.reader.keepScreenOn);
  }

  void _setScreenOn(bool enabled) {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final shouldEnable =
        enabled &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed);
    Future<void> toggle() async {
      try {
        await WakelockPlus.toggle(enable: shouldEnable);
      } catch (error, stack) {
        unawaited(
          AppLogger.instance.recordWarning(
            error,
            stackTrace: stack,
            source: 'reader.screen_on',
          ),
        );
      }
    }

    final operation = _wakeQueue?.then((_) => toggle()) ?? toggle();
    late final Future<void> tail;
    tail = operation.whenComplete(() {
      if (identical(_wakeQueue, tail)) _wakeQueue = null;
    });
    _wakeQueue = tail;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _flushDesktopSizeEdits();
    }
    _setScreenOn(
      state == AppLifecycleState.resumed && _user.reader.keepScreenOn,
    );
  }

  /// 「返回目录」统一出口：顶栏、章末按钮、末尾空白页、滚动回顶、
  /// 评论面板的返回目录全部收口到这里，新增触发点也应改此方法。
  ///
  /// 正常入口下目录（漫画详情页）在栈底，pop 即可；无目录页直入时 pop
  /// 只会落回来源列表页，不符「目录」语义，改为原地替换成详情页。替换会
  /// 触发本页 dispose 落盘阅读进度，详情页随后从本地历史恢复继续阅读位置。
  void _exitToCatalog() {
    if (!mounted) return;
    if (!widget.noCatalogBelow) {
      Navigator.pop(context);
      return;
    }
    // 替换路由不会触发 PopScope，必须在目标页面开始布局前恢复。
    _systemUi.restore();
    context.pushReplacementNamed(
      AppRoutes.comicDetail,
      pathParameters: {'pathWord': widget.pathWord},
      extra: ComicDetailExtra(
        lastBrowseId: widget.chapterUuid,
        lastBrowseName: widget.chapterName,
      ),
    );
  }

  /// 详情本地缓存中的选中分组（_comicMetaFromCache 顺带填充），
  /// 供 widget.group 为空时（书签入口）回退使用。
  String? _cachedSelectedGroup;

  /// 详情本地缓存中的漫画名（_comicMetaFromCache 顺带填充），
  /// 供阅读记录写入「继续阅读」副标题展示；widget.comicName 为空时回退。
  String? _cachedComicName;

  /// 详情本地缓存中的封面 URL，供本地阅读记录展示。
  String? _cachedComicCover;
  void _onSettingsChanged() {
    var page = _currentPage;
    _lastAppliedDoublePageMode = _isDoublePageMode;
    final coverAlone = _user.readerDoublePageCoverAlone;
    if (_lastAppliedDoublePageCoverAlone != coverAlone) {
      _lastAppliedDoublePageCoverAlone = coverAlone;
      _clearDoublePageAnchor();
    }
    _updateVolumeIntercept();
    if (_isPageMode && _autoScrollEnabled) {
      _setAutoScroll(false);
    }
    // 关闭连续阅读时丢弃已拼接的后续章节，仅保留当前章。
    if (!_continuousReading && _chain.length > 1 && _detail != null) {
      _invalidateChainLoads();
      _chain
        ..clear()
        ..add(_detail!);
      _chainIndex = 0;
    }
    _rebuildChainStructure();
    // 双页分组依赖「首图单页」设置：开关后跨页内容整体变化，
    // 页码必须同步换算成新跨页的首页锚点，否则书签/历史会记错位置。
    if (_isDoublePageMode && _detail != null && _detail!.contents.isNotEmpty) {
      final layout = _doublePageLayout();
      final spread = layout.spreadIndexOf(
        _chainIndex,
        (page - 1).clamp(0, _detail!.contents.length - 1),
      );
      page = layout.spreadStart(spread).imageIndex + 1;
      _currentPage = page;
    }
    if (_isPageMode) {
      final oldController = _pageController;
      final initialIndex = _pageControllerIndexFor(_chainIndex, page - 1);
      _pageController = PageController(initialPage: initialIndex);
      // PageView 的 key 带版本号：不递增就会复用旧的 ScrollPosition，
      // 新控制器的 initialPage 不会生效（切「首图单页」后画面与页码错位）。
      _bumpScrollWidgetVersion();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        oldController.dispose();
      });
    } else {
      // 滚动模式:让 ScrollablePositionedList 带新 initialScrollIndex 重建,保持当前页
      _scrollModeInitialIndex = _scrollItemIndexFor(
        chainIndex: _chainIndex,
        page: page,
      );
      _scrollModeInitialAlignment = 0.0;
      _bumpScrollWidgetVersion();
    }
    setState(() {});
    // 修改滚动设置会重建列表从而打断动画，重建后若仍开启则续滚
    if (_autoScrollEnabled && !_isPageMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _autoScrollEnabled && !_isPageMode) {
          _restartAutoScroll();
        }
      });
    }
  }

  void _showSettingsPanel() {
    // 打开设置面板期间暂停自动滚动，避免调整设置时画面继续滚动
    _pauseAutoScrollForOverlay();
    final dragPreview = ValueNotifier<bool>(false);
    showAppSheet<void>(
      context,
      title: AppLocalizations.of(context)!.readerSettingsTitle,
      barrierColor: Colors.transparent,
      fadeOutWhen: dragPreview,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      child: _ReaderSettingsPanel(
        onChanged: _onSettingsChanged,
        onAutoScrollVisibilityChanged: _onUserSettingsChanged,
        desktopSizeRevision: _desktopSizeRevision,
        desktopImageSize: _desktopImageSize,
        onDesktopSizePreview: _previewDesktopSize,
        onDesktopSizeSave: _saveDesktopSize,
        dragPreview: dragPreview,
      ),
    ).whenComplete(() {
      dragPreview.dispose();
      if (!mounted) return;
      _flushDesktopSizeEdits();
      _resumeAutoScrollAfterOverlay();
      if (AppPlatform.supportsDesktopReaderInput &&
          _isPageMode &&
          _desktopInputReady) {
        _desktopReaderFocus.requestFocus();
      }
    });
  }

  // ── 自动滚动（仅滚动模式） ──

  // 每段滚动时长：配合 easeOutCubic 实现"快速上滑后缓缓停稳"的手感。
  static const _autoScrollSegmentDuration = Duration(milliseconds: 700);

  @override
  Widget build(BuildContext context) {
    final bar = ReaderToolbarStyle.of(context);

    final content = AnnotatedRegion<SystemUiOverlayStyle>(
      value: !_showToolbar
          ? ReaderChrome.systemUiImmersive
          : _editingTapRegions
          ? ReaderChrome.systemUiToolbar
          : bar.systemUi(hasBottomBar: _detail != null),
      child: Scaffold(
        backgroundColor: ReaderChrome.surface,
        body: Stack(
          key: _readingViewportKey,
          children: [
            if (_loading)
              const Center(
                child: AppLoadingIndicator(
                  color: ReaderChrome.onSurface,
                  backgroundColor: ReaderChrome.surface,
                ),
              )
            else if (_detail != null)
              _buildDesktopReadingSurface(
                _isPageMode ? _buildPageMode() : _buildScrollMode(),
              )
            else
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        AppGlyph.cloudOff,
                        size: 64,
                        color: ReaderChrome.onSurfaceMuted,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        _loadError ??
                            AppLocalizations.of(context)!.loadingFailed,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: ReaderChrome.onSurface,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          foregroundColor: ReaderChrome.onSurface,
                          backgroundColor: ReaderChrome.actionPrimaryFill,
                        ),
                        onPressed: () => _loadChapter(),
                        child: Text(AppLocalizations.of(context)!.retryButton),
                      ),
                    ],
                  ),
                ),
              ),
            // 状态显示（时间/电量/网络/页码/帧率）：默认关闭，开启后按设置停在六位之一
            if (_user.reader.statusOverlay)
              Positioned(
                top: _statusOverlayIsTop ? 0 : null,
                bottom: _statusOverlayIsTop ? null : 0,
                left: _statusOverlayIsCenter || _statusOverlayIsLeft ? 0 : null,
                right: _statusOverlayIsCenter || !_statusOverlayIsLeft
                    ? 0
                    : null,
                child: _statusOverlayIsCenter
                    ? Align(
                        alignment: _statusOverlayIsTop
                            ? Alignment.topCenter
                            : Alignment.bottomCenter,
                        child: ReaderStatusOverlay(
                          currentPage: _currentPage,
                          totalPages: _detail?.contents.length ?? 0,
                        ),
                      )
                    : ReaderStatusOverlay(
                        currentPage: _currentPage,
                        totalPages: _detail?.contents.length ?? 0,
                      ),
              ),
            _ReaderTopBar(
              bar: bar,
              showToolbar: _showToolbar && !_editingTapRegions,
              chapterName: _detail?.name ?? widget.chapterName,
              slideOffset: _hiddenToolbarSlideOffset,
              onBack: () => Navigator.pop(context),
              isBookmarked: _bookmarks.isBookmarked(_currentUuid, _currentPage),
              onToggleBookmark: _detail == null ? null : _toggleBookmark,
              isRefreshing: _refreshingChapter,
              onRefresh: _detail == null ? null : _refreshChapter,
              onEditTapRegions: _detail == null || _loading
                  ? null
                  : _openTapRegionEditor,
            ),
            if (_detail != null)
              _ReaderBottomBar(
                showToolbar: _showToolbar && !_editingTapRegions,
                currentPage: _currentPage,
                totalPage: _detail!.contents.length,
                hasPrev: _detail!.prev != null,
                hasNext: _detail!.next != null,
                commentCount: _commentCount,
                isPageMode: _isPageMode,
                autoScrollEnabled: _autoScrollEnabled,
                autoScrollActive: _autoScrollActive,
                showAutoScrollButton:
                    !_isPageMode && _user.readerAutoScrollEnabled,
                slideOffset: _hiddenToolbarSlideOffset,
                bar: bar,
                onPageChanged: (page) {
                  if (_isPageMode) {
                    if (_isDoublePageMode) {
                      // 滑块给的是原始页码。先换算成所属跨页、把页码记成该
                      // 跨页首页：不然选了同一跨页的第二页时页码会记成 3，
                      // 而正常翻页记的是 2，书签与历史随之错位。
                      final layout = _doublePageLayout();
                      final spread = layout.spreadIndexOf(
                        _chainIndex,
                        (page - 1).clamp(0, _detail!.contents.length - 1),
                      );
                      final anchor = layout.spreadStart(spread);
                      _setState(() => _currentPage = anchor.imageIndex + 1);
                      if (_pageController.hasClients) {
                        _pageController.jumpToPage(spread);
                      }
                      _saveReadingHistory();
                      return;
                    }
                    setState(() => _currentPage = page);
                    // 翻页模式下控制器索引统一由 _pageControllerIndexFor 换算。
                    if (_pageController.hasClients) {
                      _pageController.jumpToPage(
                        _pageControllerIndexFor(_chainIndex, page - 1),
                      );
                    }
                    return;
                  }
                  setState(() => _currentPage = page);
                  _jumpToScrollPage(page, totalPages: _detail!.contents.length);
                },
                onDragStart: () => _isDraggingSlider = true,
                onDragEnd: () {
                  _isDraggingSlider = false;
                  // 拖进度条期间不允许重建列表，松手后补做被推迟的链首裁剪。
                  _flushPendingChainPrune();
                  // 同理：拖动期间若解码出横向大图改变了跨页分组，重定位会被
                  // 挂起；松手后立刻补做，别等到下一次滚动才纠正。
                  _flushPendingSpreadReanchor();
                },
                onPrevChapter: _detail!.prev != null
                    ? () => _goChapter(_detail!.prev)
                    : null,
                onCatalog: _exitToCatalog,
                onToggleAutoScroll: () => _setAutoScroll(!_autoScrollEnabled),
                onComments: _showChapterComments,
                onSettings: _showSettingsPanel,
                onNextChapter: _detail!.next != null
                    ? () => _goChapter(_detail!.next)
                    : null,
              ),
            if (_editingTapRegions)
              Positioned.fill(
                child: ReaderTapRegionEditor(
                  key: _tapEditorKey,
                  initialLayouts: _user.reader.tapLayouts,
                  isPageMode: _isPageMode,
                  direction: _user.readerScrollDirection,
                  onSave: _user.reader.setTapLayouts,
                  onClose: _closeTapRegionEditor,
                ),
              ),
          ],
        ),
      ),
    );
    return PopScope(
      canPop: !_editingTapRegions,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          _systemUi.restore();
        } else if (_editingTapRegions) {
          unawaited(_tapEditorKey.currentState?.requestClose());
        }
      },
      child: AppPlatform.supportsDesktopReaderInput
          ? Focus(
              focusNode: _desktopReaderFocus,
              autofocus: true,
              onKeyEvent: _handleDesktopPageKey,
              child: content,
            )
          : content,
    );
  }
}

// ── 设置面板 ──
