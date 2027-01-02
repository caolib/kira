import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/app_logger.dart';
import 'prefs_store.dart';
import 'reader_status_prefs.dart';
import 'reader_tap_layout.dart';

enum ReaderDesktopImageSize {
  scrollWidth(400, 2400, 50),
  pageScale(50, 100, 5);

  const ReaderDesktopImageSize(this.min, this.max, this.step);

  static const defaultPageScale = 100;

  final int min;
  final int max;
  final int step;

  int get divisions => (max - min) ~/ step;

  int snap(double value) =>
      ((value.clamp(min, max) / step).round() * step).clamp(min, max);

  int stepFrom(double value, {required bool increase}) {
    final units = value / step;
    final next = increase ? units.floor() + 1 : units.ceil() - 1;
    return (next * step).clamp(min, max);
  }
}

/// Reader-specific settings, extracted from UserManager.
///
/// Each field change notifies only the listeners of *this* store,
/// not the entire app — enabling fine-grained rebuilds.
class ReaderSettings extends ReaderStatusStore {
  static ReaderSettings _instance = ReaderSettings._();
  factory ReaderSettings() => _instance;
  ReaderSettings._();

  /// 模拟冷启动，丢弃单例的内存状态和 prefs 缓存；仅供隔离测试使用。
  @visibleForTesting
  static void resetForTest() => _instance = ReaderSettings._();

  // ── Preference keys ────────────────────────────────────────────────

  static const _keyMode = 'reader_mode';
  static const _keyScrollDirection = 'reader_scroll_direction';
  static const tapLayoutsKey = 'reader_tap_layouts_v1';
  static const _keyImageGap = 'reader_image_gap';
  static const _keyHorizontalImageScale = 'reader_horizontal_image_scale';
  static const _keyDesktopScrollImageWidth =
      'reader_desktop_scroll_image_width';
  static const _keyDesktopPageImageScale = 'reader_desktop_page_image_scale';
  static const _keyVolumeKey = 'reader_volume_key';
  static const _keyKeepScreenOn = 'reader_keep_screen_on';
  static const _keyInstantPageTurn = 'reader_instant_page_turn';
  static const _keyDoublePage = 'reader_double_page';
  static const doublePageDefaultDirection = 1; // 右到左
  static const _keyDoublePageCoverAlone = 'reader_double_page_cover_alone';
  static const _keyLongPressZoomEnabled = 'reader_long_press_zoom_enabled';
  static const _keyDoubleTapViewerEnabled = 'reader_double_tap_viewer_enabled';
  static const longPressZoomHoldDurationKey =
      'reader_long_press_zoom_hold_duration_ms';
  static const defaultLongPressZoomHoldDurationMs = 250;
  static const minLongPressZoomHoldDurationMs = 100;
  static const maxLongPressZoomHoldDurationMs = 1500;
  static const longPressZoomHoldDurationStepMs = 50;
  static const _keyLongPressZoomPanSensitivity =
      'reader_long_press_zoom_pan_sensitivity';
  static const _keyPageRTL = 'reader_page_rtl';
  static const _keyPageVertical = 'reader_page_vertical';
  static const _keyDimming = 'reader_dimming';
  static const _keyAutoScrollEnabled = 'reader_auto_scroll_enabled';
  static const _keyAutoScrollPause = 'reader_auto_scroll_pause';
  static const _keyAutoScrollResume = 'reader_auto_scroll_resume';
  static const _keyAutoScrollResumeDelay = 'reader_auto_scroll_resume_delay';
  static const _keyAutoScrollDistance = 'reader_auto_scroll_distance';
  static const _keyContinuousReading = 'reader_continuous_reading';
  static const _keyAutoLocateLastReadChapter =
      'reader_auto_locate_last_read_chapter';
  static const _keyTimelineMinPages = 'reader_timeline_min_pages';
  static const defaultTimelineMinPages = 4;
  static const _keyNovelDetailListLayout = 'reader_novel_detail_list_layout';
  static const _keyNovelAutoLocateLastReadChapter =
      'reader_novel_auto_locate_last_read_chapter';
  static const _keyViewerAutoRotateLandscape =
      'image_viewer_auto_rotate_landscape';
  static const _keyViewerLandscapeRotation = 'image_viewer_landscape_rotation';
  static const _keyImageLoadTimeout = 'image_load_timeout';
  static const _keyImageRetryCount = 'image_retry_count';
  static const _keyStatusOverlay = 'reader_status_overlay';
  static const _keyStatusOverlayTime = 'reader_status_overlay_time';
  static const _keyStatusOverlayBattery = 'reader_status_overlay_battery';
  static const _keyStatusOverlayNetwork = 'reader_status_overlay_network';
  static const _keyStatusOverlayPage = 'reader_status_overlay_page';
  static const _keyStatusOverlayFps = 'reader_status_overlay_fps';
  static const _keyStatusOverlayOrder = 'reader_status_overlay_order';
  static const _keyStatusOverlayPosition = 'reader_status_overlay_position';
  static const _keyStatusOverlayOpacity = 'reader_status_overlay_opacity';
  static const _keyStatusOverlayForeground = 'reader_status_overlay_foreground';
  static const _keyStatusOverlayBackground = 'reader_status_overlay_background';
  static const _keyReadingStatsEnabled = 'reader_reading_stats_enabled';
  static const _keyReadingStatsChartStyle = 'reader_reading_stats_chart_style';
  static const _keyReadingStatsShowOverview =
      'reader_reading_stats_show_overview';
  static const _keyReadingStatsShowTags = 'reader_reading_stats_show_tags';
  static const _keyReadingStatsShowActivityChart =
      'reader_reading_stats_show_activity_chart';
  static const _keyReadingStatsSectionOrder =
      'reader_reading_stats_section_order';
  static const _keyReadingStatsShowComics = 'reader_reading_stats_show_comics';
  static const _keyReadingStatsShowNovels = 'reader_reading_stats_show_novels';
  static const _keyNovelReadingStatsChartStyle =
      'reader_reading_stats_novel_chart_style';
  static const _keyNovelReadingStatsShowOverview =
      'reader_reading_stats_novel_show_overview';
  static const _keyNovelReadingStatsShowTags =
      'reader_reading_stats_novel_show_tags';
  static const _keyNovelReadingStatsShowActivityChart =
      'reader_reading_stats_novel_show_activity_chart';
  static const _keyNovelReadingStatsSectionOrder =
      'reader_reading_stats_novel_section_order';

  /// 横向滚动图片占视口高度的范围；100% 为原有默认值。
  static const horizontalImageScaleMin = 0.5;
  static const horizontalImageScaleMax = 1.0;

  /// 统计页三个组件的默认显示顺序（与开关独立）。
  static const List<String> defaultReadingStatsSectionOrder = [
    'overview',
    'tags',
    'activity',
  ];

  /// 状态显示各段位的默认显示顺序（时间/网络/电量/页码/帧率）。
  static const List<String> defaultStatusOverlayOrder = [
    'time',
    'network',
    'battery',
    'page',
    'fps',
  ];

  // ── Fields ─────────────────────────────────────────────────────────

  int _mode = 0;
  int _scrollDirection = 2;
  ReaderTapLayouts _tapLayouts = const ReaderTapLayouts();
  double _imageGap = 0.0;
  double _horizontalImageScale = horizontalImageScaleMax;
  int? _desktopScrollImageWidth;
  int _desktopPageImageScale = ReaderDesktopImageSize.defaultPageScale;
  bool _volumeKey = true;
  bool _keepScreenOn = true;
  bool _instantPageTurn = false;
  bool _doublePage = false;
  bool _doublePageCoverAlone = true;
  bool _longPressZoomEnabled = true;
  bool _doubleTapViewerEnabled = true;
  int _longPressZoomHoldDurationMs = defaultLongPressZoomHoldDurationMs;
  double _longPressZoomPanSensitivity = 2.0;
  bool _pageRTL = false;
  bool _pageVertical = false;
  double _dimming = 0.3;
  bool _autoScrollEnabled = false;
  double _autoScrollPause = 3.0;
  bool _autoScrollResume = false;
  double _autoScrollResumeDelay = 2.0;
  double _autoScrollDistance = 0.8;
  bool _continuousReading = true;
  bool _autoLocateLastReadChapter = false;
  int _timelineMinPages = defaultTimelineMinPages;
  bool _novelDetailListLayout = true;
  bool _novelAutoLocateLastReadChapter = false;
  bool _viewerAutoRotateLandscape = false;
  int _viewerLandscapeRotation = 1;
  int _imageLoadTimeout = 15;
  int _imageRetryCount = 1;
  bool _statusOverlay = false;
  bool _statusOverlayTime = true;
  bool _statusOverlayBattery = true;
  bool _statusOverlayNetwork = true;
  bool _statusOverlayPage = false;
  bool _statusOverlayFps = false;
  List<String> _statusOverlayOrder = List.of(defaultStatusOverlayOrder);
  // 0=左上 1=顶部中间 2=右上(默认) 3=右下 4=底部中间 5=左下
  int _statusOverlayPosition = 2;
  // 0.0(透明)~1.0(全黑)，默认即原 Color(0xB3000000) 的 alpha≈0.7
  double _statusOverlayOpacity = 0.7;

  /// null=默认配色（白字黑底）；手动指定后以 ARGB 覆盖。
  int? _statusOverlayForeground;
  int? _statusOverlayBackground;
  bool _readingStatsEnabled = false;

  /// 阅读活跃度图表样式：0=热力图（默认），1=条形图。
  /// 见 [readingStatsChartStyle] / [setReadingStatsChartStyle]。
  int _readingStatsChartStyle = 0;

  /// 统计页三个组件是否显示，默认全开。至少保留一个由 UI 层强制。
  bool _readingStatsShowOverview = true;
  bool _readingStatsShowTags = true;
  bool _readingStatsShowActivityChart = true;
  List<String> _readingStatsSectionOrder = List.of(
    defaultReadingStatsSectionOrder,
  );

  // 两类显示开关只控制展示，不改变共用的记录闸门。
  bool _readingStatsShowComics = true;
  bool _readingStatsShowNovels = true;
  int _novelReadingStatsChartStyle = 0;
  bool _novelReadingStatsShowOverview = true;
  bool _novelReadingStatsShowTags = true;
  bool _novelReadingStatsShowActivityChart = true;
  List<String> _novelReadingStatsSectionOrder = List.of(
    defaultReadingStatsSectionOrder,
  );

  // ── Getters ────────────────────────────────────────────────────────

  int get mode => _mode;
  // 旧偏好或恢复的备份可能同时启用双页和纵向，面板与实际排版共用同一方向。
  int get scrollDirection => _mode == 1 && _doublePage && _scrollDirection == 2
      ? doublePageDefaultDirection
      : _scrollDirection;
  ReaderTapLayouts get tapLayouts => _tapLayouts;
  double get imageGap => _imageGap;
  double get horizontalImageScale => _horizontalImageScale;
  int? get desktopScrollImageWidth => _desktopScrollImageWidth;
  int get desktopPageImageScale => _desktopPageImageScale;
  bool get volumeKey => _volumeKey;
  bool get keepScreenOn => _keepScreenOn;
  bool get instantPageTurn => _instantPageTurn;
  bool get doublePage => _doublePage;
  bool get doublePageCoverAlone => _doublePageCoverAlone;
  bool get longPressZoomEnabled => _longPressZoomEnabled;
  bool get doubleTapViewerEnabled => _doubleTapViewerEnabled;
  int get longPressZoomHoldDurationMs => _longPressZoomHoldDurationMs;
  double get longPressZoomPanSensitivity => _longPressZoomPanSensitivity;
  bool get pageRTL => _pageRTL;
  bool get pageVertical => _pageVertical;
  double get dimming => _dimming;
  bool get autoScrollEnabled => _autoScrollEnabled;
  double get autoScrollPause => _autoScrollPause;
  bool get autoScrollResume => _autoScrollResume;
  double get autoScrollResumeDelay => _autoScrollResumeDelay;
  double get autoScrollDistance => _autoScrollDistance;
  bool get continuousReading => _continuousReading;
  bool get autoLocateLastReadChapter => _autoLocateLastReadChapter;
  int get timelineMinPages => _timelineMinPages;
  bool get novelDetailListLayout => _novelDetailListLayout;
  bool get novelAutoLocateLastReadChapter => _novelAutoLocateLastReadChapter;
  bool get viewerAutoRotateLandscape => _viewerAutoRotateLandscape;
  int get viewerLandscapeRotation => _viewerLandscapeRotation;
  int get imageLoadTimeout => _imageLoadTimeout;
  int get imageRetryCount => _imageRetryCount;
  @override
  bool get statusOverlay => _statusOverlay;
  @override
  bool get statusOverlayTime => _statusOverlayTime;
  @override
  bool get statusOverlayBattery => _statusOverlayBattery;
  @override
  bool get statusOverlayNetwork => _statusOverlayNetwork;
  @override
  bool get statusOverlayPage => _statusOverlayPage;
  @override
  bool get statusOverlayFps => _statusOverlayFps;
  @override
  int get statusOverlayPosition => _statusOverlayPosition;
  @override
  double get statusOverlayOpacity => _statusOverlayOpacity;
  @override
  int? get statusOverlayForeground => _statusOverlayForeground;
  @override
  int? get statusOverlayBackground => _statusOverlayBackground;
  bool get readingStatsEnabled => _readingStatsEnabled;

  /// 漫画侧无章节名段位。
  @override
  bool get statusOverlayChapter => false;

  /// 漫画侧固定黑白配色，不提供「跟随主题」。
  @override
  bool get statusOverlayFollowTheme => false;

  @override
  bool get supportsStatusOverlayFollowTheme => false;

  /// 阅读活跃度图表样式：0=热力图（默认），1=条形图。
  int get readingStatsChartStyle => _readingStatsChartStyle;

  bool get readingStatsShowOverview => _readingStatsShowOverview;
  bool get readingStatsShowTags => _readingStatsShowTags;
  bool get readingStatsShowActivityChart => _readingStatsShowActivityChart;

  /// 统计组件显示顺序（未知 id 剔除、去重，缺失的按默认顺序补到末尾）。
  List<String> get readingStatsSectionOrder =>
      List.unmodifiable(_readingStatsSectionOrder);

  bool get readingStatsShowComics => _readingStatsShowComics;
  bool get readingStatsShowNovels => _readingStatsShowNovels;

  /// 小说独立图表样式：0=热力图（默认），1=条形图，不继承漫画偏好。
  int get novelReadingStatsChartStyle => _novelReadingStatsChartStyle;
  bool get novelReadingStatsShowOverview => _novelReadingStatsShowOverview;
  bool get novelReadingStatsShowTags => _novelReadingStatsShowTags;
  bool get novelReadingStatsShowActivityChart =>
      _novelReadingStatsShowActivityChart;
  List<String> get novelReadingStatsSectionOrder =>
      List.unmodifiable(_novelReadingStatsSectionOrder);

  /// 状态显示段位顺序（未知 id 会被剔除，缺失的段位按默认顺序补到末尾）。
  @override
  List<String> get statusOverlayOrder => List.unmodifiable(_statusOverlayOrder);

  /// 漫画侧段位集合与默认顺序（不含轻小说专属的 `chapter`）。
  @override
  List<String> get statusOverlaySegmentIds => defaultStatusOverlayOrder;

  // ── Init (called from UserManager.init) ────────────────────────────

  Future<void> initFromPrefs(SharedPreferences prefs) async {
    syncPrefs(prefs);
    _mode = prefs.getInt(_keyMode) ?? 0;
    _scrollDirection = prefs.getInt(_keyScrollDirection) ?? 2;
    _tapLayouts = _readTapLayouts(prefs);
    _imageGap = prefs.getDouble(_keyImageGap) ?? 0.0;
    final horizontalScale = prefs.get(_keyHorizontalImageScale);
    _horizontalImageScale = horizontalScale is double
        ? _clampHorizontalImageScale(horizontalScale)
        : horizontalImageScaleMax;
    final savedWidth = prefs.get(_keyDesktopScrollImageWidth);
    _desktopScrollImageWidth = savedWidth is int
        ? ReaderDesktopImageSize.scrollWidth.snap(savedWidth.toDouble())
        : null;
    final savedScale = prefs.get(_keyDesktopPageImageScale);
    _desktopPageImageScale = savedScale is int
        ? ReaderDesktopImageSize.pageScale.snap(savedScale.toDouble())
        : ReaderDesktopImageSize.defaultPageScale;
    _volumeKey = prefs.getBool(_keyVolumeKey) ?? true;
    _keepScreenOn = prefs.getBool(_keyKeepScreenOn) ?? true;
    _instantPageTurn = prefs.getBool(_keyInstantPageTurn) ?? false;
    _doublePage = prefs.getBool(_keyDoublePage) ?? false;
    _doublePageCoverAlone = prefs.getBool(_keyDoublePageCoverAlone) ?? true;
    _longPressZoomEnabled = prefs.getBool(_keyLongPressZoomEnabled) ?? true;
    _doubleTapViewerEnabled = prefs.getBool(_keyDoubleTapViewerEnabled) ?? true;
    final savedHoldDuration = prefs.get(longPressZoomHoldDurationKey);
    _longPressZoomHoldDurationMs = savedHoldDuration is int
        ? savedHoldDuration.clamp(
            minLongPressZoomHoldDurationMs,
            maxLongPressZoomHoldDurationMs,
          )
        : defaultLongPressZoomHoldDurationMs;
    _longPressZoomPanSensitivity =
        (prefs.getDouble(_keyLongPressZoomPanSensitivity) ?? 2.0).clamp(
          1.0,
          3.0,
        );
    _pageRTL = prefs.getBool(_keyPageRTL) ?? false;
    _pageVertical = prefs.getBool(_keyPageVertical) ?? false;
    _dimming = prefs.getDouble(_keyDimming) ?? 0.3;
    _autoScrollEnabled = prefs.getBool(_keyAutoScrollEnabled) ?? false;
    _autoScrollPause = (prefs.getDouble(_keyAutoScrollPause) ?? 3.0).clamp(
      0.5,
      8.0,
    );
    _autoScrollResume = prefs.getBool(_keyAutoScrollResume) ?? false;
    _autoScrollResumeDelay = (prefs.getDouble(_keyAutoScrollResumeDelay) ?? 2.0)
        .clamp(1.0, 5.0);
    _autoScrollDistance = (prefs.getDouble(_keyAutoScrollDistance) ?? 0.8)
        .clamp(0.2, 1.0);
    _continuousReading = prefs.getBool(_keyContinuousReading) ?? true;
    _autoLocateLastReadChapter =
        prefs.getBool(_keyAutoLocateLastReadChapter) ?? false;
    final minPages = prefs.get(_keyTimelineMinPages);
    _timelineMinPages = minPages is int && minPages > 0
        ? minPages
        : defaultTimelineMinPages;
    _novelDetailListLayout = prefs.getBool(_keyNovelDetailListLayout) ?? true;
    _novelAutoLocateLastReadChapter =
        prefs.getBool(_keyNovelAutoLocateLastReadChapter) ?? false;
    _viewerAutoRotateLandscape =
        prefs.getBool(_keyViewerAutoRotateLandscape) ?? false;
    final savedRotation = prefs.getInt(_keyViewerLandscapeRotation) ?? 1;
    _viewerLandscapeRotation = savedRotation < 0 ? -1 : 1;
    _imageLoadTimeout = prefs.getInt(_keyImageLoadTimeout) ?? 15;
    _imageRetryCount = prefs.getInt(_keyImageRetryCount) ?? 1;
    _statusOverlay = prefs.getBool(_keyStatusOverlay) ?? false;
    _statusOverlayTime = prefs.getBool(_keyStatusOverlayTime) ?? true;
    _statusOverlayBattery = prefs.getBool(_keyStatusOverlayBattery) ?? true;
    _statusOverlayNetwork = prefs.getBool(_keyStatusOverlayNetwork) ?? true;
    _statusOverlayPage = prefs.getBool(_keyStatusOverlayPage) ?? false;
    _statusOverlayFps = prefs.getBool(_keyStatusOverlayFps) ?? false;
    _statusOverlayPosition = (prefs.getInt(_keyStatusOverlayPosition) ?? 2)
        .clamp(0, 5);
    _statusOverlayOpacity = (prefs.getDouble(_keyStatusOverlayOpacity) ?? 0.7)
        .clamp(0.0, 1.0);
    _statusOverlayForeground = prefs.getInt(_keyStatusOverlayForeground);
    _statusOverlayBackground = prefs.getInt(_keyStatusOverlayBackground);
    final savedOrder = prefs.getStringList(_keyStatusOverlayOrder) ?? const [];
    _statusOverlayOrder = _sanitizeStatusOverlayOrder(savedOrder);
    _readingStatsEnabled = prefs.getBool(_keyReadingStatsEnabled) ?? false;
    _readingStatsChartStyle = prefs.getInt(_keyReadingStatsChartStyle) ?? 0;
    _readingStatsShowOverview =
        prefs.getBool(_keyReadingStatsShowOverview) ?? true;
    _readingStatsShowTags = prefs.getBool(_keyReadingStatsShowTags) ?? true;
    _readingStatsShowActivityChart =
        prefs.getBool(_keyReadingStatsShowActivityChart) ?? true;
    final savedSectionOrder =
        prefs.getStringList(_keyReadingStatsSectionOrder) ?? const [];
    _readingStatsSectionOrder = _sanitizeReadingStatsSectionOrder(
      savedSectionOrder,
    );
    _readingStatsShowComics = prefs.getBool(_keyReadingStatsShowComics) ?? true;
    _readingStatsShowNovels = prefs.getBool(_keyReadingStatsShowNovels) ?? true;
    // 旧备份或异常值不能让整页消失；加载只兜底内存，不改写持久化。
    if (!_readingStatsShowComics && !_readingStatsShowNovels) {
      _readingStatsShowComics = true;
    }
    _novelReadingStatsChartStyle =
        prefs.getInt(_keyNovelReadingStatsChartStyle) ?? 0;
    _novelReadingStatsShowOverview =
        prefs.getBool(_keyNovelReadingStatsShowOverview) ?? true;
    _novelReadingStatsShowTags =
        prefs.getBool(_keyNovelReadingStatsShowTags) ?? true;
    _novelReadingStatsShowActivityChart =
        prefs.getBool(_keyNovelReadingStatsShowActivityChart) ?? true;
    _novelReadingStatsSectionOrder = _sanitizeReadingStatsSectionOrder(
      prefs.getStringList(_keyNovelReadingStatsSectionOrder) ?? const [],
    );
  }

  // ── Setters ────────────────────────────────────────────────────────

  Future<void> setMode(int value) async {
    _mode = value;
    await setInt(_keyMode, value);
  }

  Future<void> setScrollDirection(int value) async {
    _scrollDirection = value;
    await setInt(_keyScrollDirection, value);
  }

  Future<void> setTapLayouts(ReaderTapLayouts value) async {
    value.validateForSave();
    final json = value.toJson();
    // 保存的数据必须能通过冷启动的解析边界，不能落盘后才回退为默认布局。
    ReaderTapLayouts.fromJson(json);
    final encoded = jsonEncode(json);
    await _writeCheckedPreference(
      tapLayoutsKey,
      encoded,
      shouldWrite: () => jsonEncode(_tapLayouts.toJson()) != encoded,
      checkStoredValue: true,
      onSaved: () => _tapLayouts = value,
    );
  }

  ReaderTapLayouts _readTapLayouts(SharedPreferences prefs) {
    try {
      final raw = prefs.get(tapLayoutsKey);
      if (raw == null) return const ReaderTapLayouts();
      if (raw is! String) {
        throw const FormatException('Reader tap layouts must be JSON text');
      }
      return ReaderTapLayouts.fromJson(jsonDecode(raw));
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'reader.settings.tapLayouts',
        ),
      );
      // 坏备份/偏好只回退内存，不覆盖原记录，供用户后续排查或恢复。
      return const ReaderTapLayouts();
    }
  }

  Future<void> setImageGap(double value) async {
    _imageGap = value;
    await setDouble(_keyImageGap, value);
  }

  static double _clampHorizontalImageScale(double value) =>
      value.clamp(horizontalImageScaleMin, horizontalImageScaleMax);

  Future<void> setHorizontalImageScale(double value) {
    final scale = _clampHorizontalImageScale(value);
    return _writeCheckedPreference(
      _keyHorizontalImageScale,
      scale,
      shouldWrite: () => _horizontalImageScale != scale,
      checkStoredValue: true,
      onSaved: () => _horizontalImageScale = scale,
    );
  }

  Future<void> setDesktopScrollImageWidth(int? value) {
    final width = value == null
        ? null
        : ReaderDesktopImageSize.scrollWidth.snap(value.toDouble());
    return _writeCheckedPreference(
      _keyDesktopScrollImageWidth,
      width,
      shouldWrite: () => _desktopScrollImageWidth != width,
      checkStoredValue: true,
      onSaved: () => _desktopScrollImageWidth = width,
    );
  }

  Future<void> setDesktopPageImageScale(int value) {
    final scale = ReaderDesktopImageSize.pageScale.snap(value.toDouble());
    return _writeCheckedPreference(
      _keyDesktopPageImageScale,
      scale == ReaderDesktopImageSize.defaultPageScale ? null : scale,
      shouldWrite: () => _desktopPageImageScale != scale,
      checkStoredValue: true,
      onSaved: () => _desktopPageImageScale = scale,
    );
  }

  Future<void> setVolumeKey(bool value) async {
    _volumeKey = value;
    await setBool(_keyVolumeKey, value);
  }

  Future<void> setKeepScreenOn(bool value) async {
    if (_keepScreenOn == value) return;
    _keepScreenOn = value;
    await setBool(_keyKeepScreenOn, value);
  }

  Future<void> setInstantPageTurn(bool value) async {
    _instantPageTurn = value;
    await setBool(_keyInstantPageTurn, value);
  }

  Future<void> setDoublePage(bool value) async {
    if (_doublePage == value) return;
    _doublePage = value;
    await setBool(_keyDoublePage, value);
  }

  Future<void> setDoublePageCoverAlone(bool value) async {
    if (_doublePageCoverAlone == value) return;
    _doublePageCoverAlone = value;
    await setBool(_keyDoublePageCoverAlone, value);
  }

  Future<void> setLongPressZoomEnabled(bool value) async {
    if (_longPressZoomEnabled == value) return;
    _longPressZoomEnabled = value;
    await setBool(_keyLongPressZoomEnabled, value);
  }

  Future<void> setDoubleTapViewerEnabled(bool value) => _writeCheckedPreference(
    _keyDoubleTapViewerEnabled,
    value,
    shouldWrite: () => _doubleTapViewerEnabled != value,
    checkStoredValue: true,
    onSaved: () => _doubleTapViewerEnabled = value,
  );

  Future<void> setLongPressZoomHoldDurationMs(int value) {
    final duration = value.clamp(
      minLongPressZoomHoldDurationMs,
      maxLongPressZoomHoldDurationMs,
    );
    return _writeCheckedPreference(
      longPressZoomHoldDurationKey,
      duration,
      shouldWrite: () => _longPressZoomHoldDurationMs != duration,
      checkStoredValue: true,
      onSaved: () => _longPressZoomHoldDurationMs = duration,
    );
  }

  Future<void> setLongPressZoomPanSensitivity(double value) async {
    final clamped = value.clamp(1.0, 3.0);
    if (_longPressZoomPanSensitivity == clamped) return;
    _longPressZoomPanSensitivity = clamped;
    await setDouble(_keyLongPressZoomPanSensitivity, clamped);
  }

  Future<void> setPageRTL(bool value) async {
    _pageRTL = value;
    await setBool(_keyPageRTL, value);
  }

  Future<void> setPageVertical(bool value) async {
    _pageVertical = value;
    await setBool(_keyPageVertical, value);
  }

  Future<void> setDimming(double value) async {
    _dimming = value;
    await setDouble(_keyDimming, value);
  }

  Future<void> setAutoScrollEnabled(bool value) async {
    _autoScrollEnabled = value;
    await setBool(_keyAutoScrollEnabled, value);
  }

  Future<void> setAutoScrollPause(double value) async {
    _autoScrollPause = value;
    await setDouble(_keyAutoScrollPause, value);
  }

  Future<void> setAutoScrollResume(bool value) async {
    _autoScrollResume = value;
    await setBool(_keyAutoScrollResume, value);
  }

  Future<void> setAutoScrollResumeDelay(double value) async {
    _autoScrollResumeDelay = value;
    await setDouble(_keyAutoScrollResumeDelay, value);
  }

  Future<void> setAutoScrollDistance(double value) async {
    _autoScrollDistance = value;
    await setDouble(_keyAutoScrollDistance, value);
  }

  Future<void> setContinuousReading(bool value) async {
    _continuousReading = value;
    await setBool(_keyContinuousReading, value);
  }

  Future<void> setAutoLocateLastReadChapter(bool value) =>
      _writeCheckedPreference(
        _keyAutoLocateLastReadChapter,
        value,
        shouldWrite: () => _autoLocateLastReadChapter != value,
        onSaved: () => _autoLocateLastReadChapter = value,
      );

  Future<void> setTimelineMinPages(int value) async {
    if (value < 1) throw RangeError.range(value, 1, null, 'value');
    await _writeCheckedPreference(
      _keyTimelineMinPages,
      value,
      shouldWrite: () => _timelineMinPages != value,
      onSaved: () => _timelineMinPages = value,
    );
  }

  Future<void> setNovelDetailListLayout(bool value) => _writeCheckedPreference(
    _keyNovelDetailListLayout,
    value,
    shouldWrite: () => _novelDetailListLayout != value,
    onSaved: () => _novelDetailListLayout = value,
  );

  Future<void> setNovelAutoLocateLastReadChapter(bool value) =>
      _writeCheckedPreference(
        _keyNovelAutoLocateLastReadChapter,
        value,
        shouldWrite: () => _novelAutoLocateLastReadChapter != value,
        onSaved: () => _novelAutoLocateLastReadChapter = value,
      );

  Future<void> setViewerAutoRotateLandscape(bool value) async {
    if (_viewerAutoRotateLandscape == value) return;
    _viewerAutoRotateLandscape = value;
    await setBool(_keyViewerAutoRotateLandscape, value);
  }

  Future<void> setViewerLandscapeRotation(int value) async {
    final next = value < 0 ? -1 : 1;
    if (_viewerLandscapeRotation == next) return;
    _viewerLandscapeRotation = next;
    await setInt(_keyViewerLandscapeRotation, next);
  }

  Future<void> setImageLoadTimeout(int value) async {
    _imageLoadTimeout = value;
    await setInt(_keyImageLoadTimeout, value);
  }

  Future<void> setImageRetryCount(int value) async {
    _imageRetryCount = value;
    await setInt(_keyImageRetryCount, value);
  }

  @override
  Future<void> setStatusOverlay(bool value) async {
    _statusOverlay = value;
    await setBool(_keyStatusOverlay, value);
  }

  @override
  Future<void> setStatusOverlayTime(bool value) async {
    _statusOverlayTime = value;
    await setBool(_keyStatusOverlayTime, value);
  }

  @override
  Future<void> setStatusOverlayBattery(bool value) async {
    _statusOverlayBattery = value;
    await setBool(_keyStatusOverlayBattery, value);
  }

  @override
  Future<void> setStatusOverlayNetwork(bool value) async {
    _statusOverlayNetwork = value;
    await setBool(_keyStatusOverlayNetwork, value);
  }

  @override
  Future<void> setStatusOverlayPage(bool value) async {
    _statusOverlayPage = value;
    await setBool(_keyStatusOverlayPage, value);
  }

  @override
  Future<void> setStatusOverlayFps(bool value) async {
    _statusOverlayFps = value;
    await setBool(_keyStatusOverlayFps, value);
  }

  @override
  Future<void> setStatusOverlayOrder(List<String> value) =>
      saveStatusOverlayOrder(
        _keyStatusOverlayOrder,
        value,
        (order) => _statusOverlayOrder = order,
      );

  @override
  Future<void> setStatusOverlayPosition(int value) async {
    final clamped = value.clamp(0, 5);
    _statusOverlayPosition = clamped;
    await setInt(_keyStatusOverlayPosition, clamped);
  }

  @override
  Future<void> setStatusOverlayOpacity(double value) async {
    final clamped = value.clamp(0.0, 1.0);
    _statusOverlayOpacity = clamped;
    await setDouble(_keyStatusOverlayOpacity, clamped);
  }

  @override
  Future<void> setStatusOverlayForeground(int? value) async {
    if (_statusOverlayForeground == value) return;
    _statusOverlayForeground = value;
    if (value == null) {
      await remove(_keyStatusOverlayForeground);
    } else {
      await setInt(_keyStatusOverlayForeground, value);
    }
  }

  @override
  Future<void> setStatusOverlayBackground(int? value) async {
    if (_statusOverlayBackground == value) return;
    _statusOverlayBackground = value;
    if (value == null) {
      await remove(_keyStatusOverlayBackground);
    } else {
      await setInt(_keyStatusOverlayBackground, value);
    }
  }

  /// 漫画侧无章节名段位，恒为关闭。
  @override
  Future<void> setStatusOverlayChapter(bool value) async {}

  /// 漫画侧不支持跟随主题，为空实现。
  @override
  Future<void> setStatusOverlayFollowTheme(bool value) async {}

  Future<void> setReadingStatsEnabled(bool value) async {
    _readingStatsEnabled = value;
    await setBool(_keyReadingStatsEnabled, value);
  }

  Future<void> setReadingStatsChartStyle(int value) async {
    _readingStatsChartStyle = value;
    await setInt(_keyReadingStatsChartStyle, value);
  }

  Future<void> setReadingStatsShowOverview(bool value) async {
    _readingStatsShowOverview = value;
    await setBool(_keyReadingStatsShowOverview, value);
  }

  Future<void> setReadingStatsShowTags(bool value) async {
    _readingStatsShowTags = value;
    await setBool(_keyReadingStatsShowTags, value);
  }

  Future<void> setReadingStatsShowActivityChart(bool value) async {
    _readingStatsShowActivityChart = value;
    await setBool(_keyReadingStatsShowActivityChart, value);
  }

  Future<void> setReadingStatsSectionOrder(List<String> value) {
    final sanitized = _sanitizeReadingStatsSectionOrder(value);
    return _writeCheckedPreference(
      _keyReadingStatsSectionOrder,
      sanitized,
      shouldWrite: () => !listEquals(_readingStatsSectionOrder, sanitized),
      onSaved: () => _readingStatsSectionOrder = sanitized,
    );
  }

  /// 不允许关闭最后一类；拒绝时保持原值，由 UI 提示。
  Future<void> setReadingStatsShowComics(bool value) => _writeCheckedPreference(
    _keyReadingStatsShowComics,
    value,
    shouldWrite: () =>
        _readingStatsShowComics != value && (value || _readingStatsShowNovels),
    onSaved: () => _readingStatsShowComics = value,
  );

  Future<void> setReadingStatsShowNovels(bool value) => _writeCheckedPreference(
    _keyReadingStatsShowNovels,
    value,
    shouldWrite: () =>
        _readingStatsShowNovels != value && (value || _readingStatsShowComics),
    onSaved: () => _readingStatsShowNovels = value,
  );

  Future<void> setNovelReadingStatsChartStyle(int value) =>
      _writeCheckedPreference(
        _keyNovelReadingStatsChartStyle,
        value,
        shouldWrite: () => _novelReadingStatsChartStyle != value,
        onSaved: () => _novelReadingStatsChartStyle = value,
      );

  Future<void> setNovelReadingStatsShowOverview(bool value) =>
      _writeCheckedPreference(
        _keyNovelReadingStatsShowOverview,
        value,
        shouldWrite: () => _novelReadingStatsShowOverview != value,
        onSaved: () => _novelReadingStatsShowOverview = value,
      );

  Future<void> setNovelReadingStatsShowTags(bool value) =>
      _writeCheckedPreference(
        _keyNovelReadingStatsShowTags,
        value,
        shouldWrite: () => _novelReadingStatsShowTags != value,
        onSaved: () => _novelReadingStatsShowTags = value,
      );

  Future<void> setNovelReadingStatsShowActivityChart(bool value) =>
      _writeCheckedPreference(
        _keyNovelReadingStatsShowActivityChart,
        value,
        shouldWrite: () => _novelReadingStatsShowActivityChart != value,
        onSaved: () => _novelReadingStatsShowActivityChart = value,
      );

  Future<void> setNovelReadingStatsSectionOrder(List<String> value) {
    final sanitized = _sanitizeReadingStatsSectionOrder(value);
    return _writeCheckedPreference(
      _keyNovelReadingStatsSectionOrder,
      sanitized,
      shouldWrite: () => !listEquals(_novelReadingStatsSectionOrder, sanitized),
      onSaved: () => _novelReadingStatsSectionOrder = sanitized,
    );
  }
}

/// 漫画和小说共用排序的写入流程，各自维护独立的偏好、写入队列和通知。
abstract class ReaderStatusStore extends PrefsStore
    implements ReaderStatusPrefs {
  // 串行检查写入条件与落盘，避免并发修改读取旧值。
  Future<void>? _checkedPreferenceWrites;

  @protected
  Future<void> saveStatusOverlayOrder(
    String key,
    List<String> value,
    ValueChanged<List<String>> onSaved,
  ) {
    final order = sanitizeReaderStatusOrder(value, statusOverlaySegmentIds);
    return _writeCheckedPreference(
      key,
      order,
      shouldWrite: () => !listEquals(statusOverlayOrder, order),
      onSaved: () => onSaved(order),
    );
  }

  Future<void> _writeCheckedPreference(
    String key,
    Object? value, {
    required bool Function() shouldWrite,
    required void Function() onSaved,
    bool checkStoredValue = false,
  }) async {
    final previous = _checkedPreferenceWrites;
    final completed = Completer<void>();
    final pending = completed.future;
    _checkedPreferenceWrites = pending;
    try {
      if (previous != null) await previous;
      if (!shouldWrite()) {
        // 内存可能已回退到默认值；显式保存时仍需检查原始记录。
        if (!checkStoredValue || (await prefs).get(key) == value) return;
      }
      final storage = await prefs;
      // 冷启动后 get 可能返回 List<Object?>，按字符串列表读取才能原样回滚。
      final original = value is List<String>
          ? storage.getStringList(key)
          : storage.get(key);
      Future<bool> write(Object? data, String argument) => switch (data) {
        null => storage.remove(key),
        bool() => storage.setBool(key, data),
        int() => storage.setInt(key, data),
        double() => storage.setDouble(key, data),
        String() => storage.setString(key, data),
        List<String>() => storage.setStringList(key, data),
        _ => throw ArgumentError.value(data, argument),
      };

      try {
        // PrefsStore 的通用 helper 不检查 bool 结果，此处直接检查落盘成功。
        final saved = await write(value, 'value');
        if (!saved) throw StateError('Failed to save $key');
      } catch (error, stack) {
        unawaited(
          AppLogger.instance.recordWarning(
            error,
            stackTrace: stack,
            source: 'reader.settings',
          ),
        );
        // 原生 prefs 可能在写盘失败前更新自身缓存，单靠 reload 不能回滚。
        try {
          final restored = await write(original, 'original');
          if (!restored) throw StateError('Failed to restore $key');
        } catch (rollbackError, rollbackStack) {
          unawaited(
            AppLogger.instance.recordWarning(
              rollbackError,
              stackTrace: rollbackStack,
              source: 'reader.settings.rollback',
            ),
          );
        }
        try {
          await storage.reload();
        } catch (reloadError, reloadStack) {
          unawaited(
            AppLogger.instance.recordWarning(
              reloadError,
              stackTrace: reloadStack,
              source: 'reader.settings.reload',
            ),
          );
        }
        rethrow;
      }
      onSaved();
      notifyListeners();
    } finally {
      // 前一笔失败不阻塞后续修改，异常仍由原调用者接收。
      if (identical(_checkedPreferenceWrites, pending)) {
        _checkedPreferenceWrites = null;
      }
      completed.complete();
    }
  }
}

/// 保留输入顺序、剔除未知 id、去重，并把缺失的段位按默认顺序补到末尾。
List<String> _sanitizeStatusOverlayOrder(List<String> input) =>
    sanitizeReaderStatusOrder(input, ReaderSettings.defaultStatusOverlayOrder);

/// 保留输入顺序、剔除未知 id、去重，并把缺失的段位按默认顺序补到末尾。
List<String> _sanitizeReadingStatsSectionOrder(List<String> input) =>
    sanitizeReaderSectionOrder(
      input,
      ReaderSettings.defaultReadingStatsSectionOrder,
    );
