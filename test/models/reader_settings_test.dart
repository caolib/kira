import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/reader_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _FailingPreferences extends SharedPreferencesStorePlatform {
  final values = <String, Object>{};
  bool failWrite = false;

  @override
  Future<Map<String, Object>> getAll() async => {...values};

  @override
  Future<bool> setValue(String type, String key, Object value) async {
    if (failWrite) return false;
    values[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    values.remove(key);
    return true;
  }

  @override
  Future<bool> clear() async {
    values.clear();
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ReaderSettings settings;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = ReaderSettings();
    settings.resetPrefsCache();
    await settings.initFromPrefs(await SharedPreferences.getInstance());
  });

  // ── Default values ────────────────────────────────────────────────────

  group('default values', () {
    test('mode defaults to 0', () {
      expect(settings.mode, 0);
    });

    test('scrollDirection defaults to 2', () {
      expect(settings.scrollDirection, 2);
    });

    test('volumeKey defaults to true', () {
      expect(settings.volumeKey, true);
    });

    test('keepScreenOn defaults to true', () {
      expect(settings.keepScreenOn, isTrue);
    });

    test('instantPageTurn defaults to false', () {
      expect(settings.instantPageTurn, false);
    });

    test('longPressZoomEnabled defaults to true', () {
      expect(settings.longPressZoomEnabled, true);
    });

    test('longPressZoomPanSensitivity defaults to 2.0', () {
      expect(settings.longPressZoomPanSensitivity, 2.0);
    });

    test('pageRTL defaults to false', () {
      expect(settings.pageRTL, false);
    });

    test('dimming defaults to 0.3', () {
      expect(settings.dimming, 0.3);
    });

    test('autoScrollEnabled defaults to false', () {
      expect(settings.autoScrollEnabled, false);
    });

    test('continuousReading defaults to true', () {
      expect(settings.continuousReading, true);
    });

    test('imageLoadTimeout defaults to 15', () {
      expect(settings.imageLoadTimeout, 15);
    });

    test('imageRetryCount defaults to 1', () {
      expect(settings.imageRetryCount, 1);
    });

    test('statusOverlayFps defaults to false', () {
      expect(settings.statusOverlayFps, false);
    });

    test('statusOverlayOrder defaults to time/network/battery/page/fps', () {
      expect(settings.statusOverlayOrder, [
        'time',
        'network',
        'battery',
        'page',
        'fps',
      ]);
    });

    test('novelDetailListLayout defaults to true', () {
      expect(settings.novelDetailListLayout, isTrue);
    });

    test('novelAutoLocateLastReadChapter defaults to false', () {
      expect(settings.novelAutoLocateLastReadChapter, isFalse);
    });
  });

  // ── Persistence ──────────────────────────────────────────────────────

  group('persistence', () {
    test('mode persists after re-init', () async {
      await settings.setMode(2);
      expect(settings.mode, 2);

      // Re-init from a fresh prefs instance
      settings.resetPrefsCache();
      final prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      expect(settings.mode, 2);
    });

    test('scrollDirection persists after re-init', () async {
      await settings.setScrollDirection(0);
      expect(settings.scrollDirection, 0);

      settings.resetPrefsCache();
      final prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      expect(settings.scrollDirection, 0);
    });

    test('旧偏好只有双页翻页与纵向冲突时才回退到右到左', () async {
      for (final (mode, doublePage, direction, expected) in [
        (1, true, 2, 1),
        (1, true, 0, 0),
        (1, true, 1, 1),
        (1, false, 2, 2),
        (0, true, 2, 2),
      ]) {
        SharedPreferences.setMockInitialValues({
          'reader_mode': mode,
          'reader_double_page': doublePage,
          'reader_scroll_direction': direction,
        });
        final prefs = await SharedPreferences.getInstance();
        await settings.initFromPrefs(prefs);
        expect(settings.scrollDirection, expected);
        expect(prefs.getInt('reader_scroll_direction'), direction);
      }
    });

    test('volumeKey persists after re-init', () async {
      await settings.setVolumeKey(false);
      expect(settings.volumeKey, false);

      settings.resetPrefsCache();
      final prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      expect(settings.volumeKey, false);
    });

    test('keepScreenOn persists and notifies only once per change', () async {
      var notifications = 0;
      void listener() => notifications++;
      settings.addListener(listener);
      addTearDown(() => settings.removeListener(listener));

      await settings.setKeepScreenOn(false);
      await settings.setKeepScreenOn(false);
      expect(notifications, 1);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('reader_keep_screen_on'), isFalse);

      for (var boot = 0; boot < 3; boot++) {
        settings.resetPrefsCache();
        await settings.initFromPrefs(await SharedPreferences.getInstance());
        expect(settings.keepScreenOn, isFalse);
      }

      await settings.setKeepScreenOn(true);
      settings.resetPrefsCache();
      await settings.initFromPrefs(await SharedPreferences.getInstance());
      expect(settings.keepScreenOn, isTrue);
      expect(prefs.getBool('reader_keep_screen_on'), isTrue);
      expect(notifications, 2);
    });

    test('instantPageTurn persists after re-init', () async {
      await settings.setInstantPageTurn(true);
      expect(settings.instantPageTurn, true);

      settings.resetPrefsCache();
      final prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      expect(settings.instantPageTurn, true);
    });

    test('disabled longPressZoomEnabled persists after re-init', () async {
      await settings.setLongPressZoomEnabled(false);
      expect(settings.longPressZoomEnabled, false);

      settings.resetPrefsCache();
      final prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      expect(settings.longPressZoomEnabled, false);
    });

    test('longPressZoomPanSensitivity persists after re-init', () async {
      await settings.setLongPressZoomPanSensitivity(2.5);
      expect(settings.longPressZoomPanSensitivity, 2.5);

      settings.resetPrefsCache();
      final prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      expect(settings.longPressZoomPanSensitivity, 2.5);
    });

    test('longPressZoomPanSensitivity clamps to the supported range', () async {
      await settings.setLongPressZoomPanSensitivity(9);
      expect(settings.longPressZoomPanSensitivity, 3.0);

      await settings.setLongPressZoomPanSensitivity(0);
      expect(settings.longPressZoomPanSensitivity, 1.0);
    });

    test('dimming persists after re-init', () async {
      await settings.setDimming(0.7);
      expect(settings.dimming, 0.7);

      settings.resetPrefsCache();
      final prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      expect(settings.dimming, 0.7);
    });

    test('autoScrollEnabled persists after re-init', () async {
      await settings.setAutoScrollEnabled(true);
      expect(settings.autoScrollEnabled, true);

      settings.resetPrefsCache();
      final prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      expect(settings.autoScrollEnabled, true);
    });

    test('statusOverlayFps persists after re-init', () async {
      await settings.setStatusOverlayFps(true);
      expect(settings.statusOverlayFps, true);

      settings.resetPrefsCache();
      final prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      expect(settings.statusOverlayFps, true);
    });

    test('statusOverlayOrder persists after re-init', () async {
      await settings.setStatusOverlayOrder(['fps', 'time', 'page']);
      expect(settings.statusOverlayOrder, [
        'fps',
        'time',
        'page',
        'network',
        'battery',
      ]);

      settings.resetPrefsCache();
      final prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      expect(settings.statusOverlayOrder, [
        'fps',
        'time',
        'page',
        'network',
        'battery',
      ]);
    });

    test(
      'statusOverlayOrder drops unknown ids and appends missing ones',
      () async {
        await settings.setStatusOverlayOrder(['bogus', 'battery', 'time']);
        expect(settings.statusOverlayOrder, [
          'battery',
          'time',
          'network',
          'page',
          'fps',
        ]);
      },
    );

    test('statusOverlayOrder ignores a no-op reorder', () async {
      var callCount = 0;
      settings.addListener(() => callCount++);
      await settings.setStatusOverlayOrder([
        'time',
        'network',
        'battery',
        'page',
        'fps',
      ]);
      expect(callCount, 0);
    });

    test(
      'explicit grid layout and auto locate persist after re-init',
      () async {
        await settings.setNovelDetailListLayout(false);
        await settings.setNovelAutoLocateLastReadChapter(true);
        expect(settings.novelDetailListLayout, isFalse);
        expect(settings.novelAutoLocateLastReadChapter, isTrue);

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('reader_novel_detail_list_layout'), isFalse);
        expect(
          prefs.getBool('reader_novel_auto_locate_last_read_chapter'),
          isTrue,
        );

        settings.resetPrefsCache();
        await settings.initFromPrefs(await SharedPreferences.getInstance());
        expect(settings.novelDetailListLayout, isFalse);
        expect(settings.novelAutoLocateLastReadChapter, isTrue);
      },
    );

    test('更新时间线门槛默认 4 页，只持久化正整数，重建实例保留选择', () async {
      const key = 'reader_timeline_min_pages';
      final prefs = await SharedPreferences.getInstance();
      expect(settings.timelineMinPages, 4);
      await expectLater(settings.setTimelineMinPages(0), throwsRangeError);
      expect(prefs.containsKey(key), isFalse);
      await settings.setTimelineMinPages(8);
      expect(prefs.getInt(key), 8);
      ReaderSettings.resetForTest();
      final fresh = ReaderSettings();
      await fresh.initFromPrefs(await SharedPreferences.getInstance());
      expect(fresh.timelineMinPages, 8);
      await prefs.setInt(key, -1);
      await fresh.initFromPrefs(prefs);
      expect(fresh.timelineMinPages, 4);
      await prefs.setString(key, 'bad');
      await fresh.initFromPrefs(prefs);
      expect(fresh.timelineMinPages, 4);
    });

    test('更新时间线门槛写入失败回滚，重试成功只通知一次', () async {
      const key = 'reader_timeline_min_pages';
      final backend = _FailingPreferences();
      SharedPreferencesStorePlatform.instance = backend;
      SharedPreferences.resetStatic();
      final prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      await settings.setTimelineMinPages(6);
      var notifications = 0;
      void listener() => notifications++;
      settings.addListener(listener);
      addTearDown(() => settings.removeListener(listener));
      backend.failWrite = true;
      await expectLater(settings.setTimelineMinPages(1), throwsStateError);
      expect(notifications, 0);
      expect(settings.timelineMinPages, 6);
      expect(prefs.getInt(key), 6);
      backend.failWrite = false;
      await settings.setTimelineMinPages(1);
      await settings.setTimelineMinPages(1);
      expect(settings.timelineMinPages, 1);
      expect(notifications, 1);
    });

    test('novel auto locate is independent of comic auto locate', () async {
      await settings.setNovelAutoLocateLastReadChapter(true);
      expect(settings.autoLocateLastReadChapter, isFalse);

      await settings.setAutoLocateLastReadChapter(true);
      await settings.setNovelAutoLocateLastReadChapter(false);
      expect(settings.autoLocateLastReadChapter, isTrue);
      expect(settings.novelAutoLocateLastReadChapter, isFalse);

      settings.resetPrefsCache();
      await settings.initFromPrefs(await SharedPreferences.getInstance());
      expect(settings.autoLocateLastReadChapter, isTrue);
      expect(settings.novelAutoLocateLastReadChapter, isFalse);
    });

    test('failed writes keep novel toggles unchanged and retryable', () async {
      final backend = _FailingPreferences()..failWrite = true;
      SharedPreferencesStorePlatform.instance = backend;
      settings.resetPrefsCache();
      final prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      var notifications = 0;
      void listener() => notifications++;
      settings.addListener(listener);
      addTearDown(() => settings.removeListener(listener));

      await expectLater(
        settings.setNovelDetailListLayout(false),
        throwsStateError,
      );
      await expectLater(
        settings.setNovelAutoLocateLastReadChapter(true),
        throwsStateError,
      );
      expect(settings.novelDetailListLayout, isTrue);
      expect(settings.novelAutoLocateLastReadChapter, isFalse);
      expect(notifications, 0);
      expect(prefs.getBool('reader_novel_detail_list_layout'), isNull);
      expect(
        prefs.getBool('reader_novel_auto_locate_last_read_chapter'),
        isNull,
      );

      backend.failWrite = false;
      await settings.setNovelDetailListLayout(false);
      await settings.setNovelAutoLocateLastReadChapter(true);
      expect(settings.novelDetailListLayout, isFalse);
      expect(settings.novelAutoLocateLastReadChapter, isTrue);
      expect(notifications, 2);
    });
  });

  // ── notifyListeners ──────────────────────────────────────────────────

  group('notifyListeners', () {
    test('setMode notifies listeners', () async {
      var callCount = 0;
      settings.addListener(() => callCount++);
      await settings.setMode(1);
      expect(callCount, 1);
    });

    test('setScrollDirection notifies listeners', () async {
      var callCount = 0;
      settings.addListener(() => callCount++);
      await settings.setScrollDirection(1);
      expect(callCount, 1);
    });

    test('setVolumeKey notifies listeners', () async {
      var callCount = 0;
      settings.addListener(() => callCount++);
      await settings.setVolumeKey(false);
      expect(callCount, 1);
    });

    test('setLongPressZoomEnabled notifies listeners', () async {
      var callCount = 0;
      settings.addListener(() => callCount++);
      await settings.setLongPressZoomEnabled(false);
      expect(callCount, 1);
    });

    test('setLongPressZoomPanSensitivity notifies listeners', () async {
      var callCount = 0;
      settings.addListener(() => callCount++);
      await settings.setLongPressZoomPanSensitivity(2.5);
      expect(callCount, 1);
    });

    test('setDimming notifies listeners', () async {
      var callCount = 0;
      settings.addListener(() => callCount++);
      await settings.setDimming(0.5);
      expect(callCount, 1);
    });

    test('setAutoScrollEnabled notifies listeners', () async {
      var callCount = 0;
      settings.addListener(() => callCount++);
      await settings.setAutoScrollEnabled(true);
      expect(callCount, 1);
    });

    test('setStatusOverlayFps notifies listeners', () async {
      var callCount = 0;
      settings.addListener(() => callCount++);
      await settings.setStatusOverlayFps(true);
      expect(callCount, 1);
    });
  });
}
