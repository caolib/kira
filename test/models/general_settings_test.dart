import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_category.dart';
import 'package:kira/models/general_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _NoticePreferences extends SharedPreferencesStorePlatform {
  final values = <String, Object>{'flutter.app_logging_enabled': false};
  bool failWrite = false;
  Object? writeError;

  @override
  Future<Map<String, Object>> getAll() async => {...values};

  @override
  Future<bool> setValue(String type, String key, Object value) async {
    final error = writeError;
    if (error != null) throw error;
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

  late GeneralSettings settings;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    settings = GeneralSettings()..resetPrefsCache();
  });

  test('剪贴板分享链接自动识别默认关闭', () async {
    await settings.initFromPrefs(await SharedPreferences.getInstance());
    expect(settings.autoCheckClipboardSharedLinks, isFalse);
  });

  test('开关持久化，重载保留选择且每次修改只通知一次', () async {
    final prefs = await SharedPreferences.getInstance();
    await settings.initFromPrefs(prefs);
    var notifications = 0;
    void onChanged() => notifications++;
    settings.addListener(onChanged);
    addTearDown(() => settings.removeListener(onChanged));

    await settings.setAutoCheckClipboardSharedLinks(true);
    expect(settings.autoCheckClipboardSharedLinks, isTrue);
    expect(prefs.getBool('auto_check_clipboard_shared_links'), isTrue);
    expect(notifications, 1);

    settings.resetPrefsCache();
    await settings.initFromPrefs(await SharedPreferences.getInstance());
    expect(settings.autoCheckClipboardSharedLinks, isTrue);
    await settings.setAutoCheckClipboardSharedLinks(true);
    expect(notifications, 1);

    await settings.setAutoCheckClipboardSharedLinks(false);
    expect(prefs.getBool('auto_check_clipboard_shared_links'), isFalse);
    expect(notifications, 2);
    settings.resetPrefsCache();
    await settings.initFromPrefs(await SharedPreferences.getInstance());
    expect(settings.autoCheckClipboardSharedLinks, isFalse);
  });

  test('未设置时恢复默认值并重新绑定持久化后端', () async {
    await settings.initFromPrefs(await SharedPreferences.getInstance());
    await settings.setAutoCheckClipboardSharedLinks(true);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await settings.initFromPrefs(prefs);
    expect(settings.autoCheckClipboardSharedLinks, isFalse);
    await settings.setAutoCheckClipboardSharedLinks(true);
    expect(prefs.getBool('auto_check_clipboard_shared_links'), isTrue);
  });

  test('剪贴板开关按布尔型普通设置纳入备份', () {
    const key = 'auto_check_clipboard_shared_links';
    expect(BackupSchema.categoryOf(key), BackupCategory.settings);
    expect(BackupSchema.typeOf(key), 'bool');
  });

  group('启动通知', () {
    const key = GeneralSettings.startupNoticeStateKey;

    test('默认显示且需要首次阅读，本机状态不纳入设置备份', () async {
      final prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      expect(settings.showStartupNotice, isTrue);
      expect(settings.startupNoticeRead, isFalse);
      expect(prefs.containsKey(key), isFalse);
      expect(BackupSchema.categoryOf(key), isNull);
    });

    test('默认 prefs 后端保存与重载后不再自动显示', () async {
      final prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      await settings.completeStartupNotice();
      expect(prefs.getString(key), 'read');
      settings.resetPrefsCache();
      await settings.initFromPrefs(await SharedPreferences.getInstance());
      expect(settings.startupNoticeRead, isTrue);
      expect(settings.showStartupNotice, isFalse);
    });

    test('重建 prefs 后连续两次冷启动保留已读，重复确认只通知一次', () async {
      final backend = _NoticePreferences();
      SharedPreferencesStorePlatform.instance = backend;
      settings.resetPrefsCache();
      await settings.initFromPrefs(await SharedPreferences.getInstance());
      var notifications = 0;
      void listener() => notifications++;
      settings.addListener(listener);
      addTearDown(() => settings.removeListener(listener));
      await settings.completeStartupNotice();
      await settings.completeStartupNotice();
      expect(notifications, 1);
      for (var i = 0; i < 2; i++) {
        SharedPreferences.setMockInitialValues({});
        SharedPreferencesStorePlatform.instance = backend;
        settings.resetPrefsCache();
        await settings.initFromPrefs(await SharedPreferences.getInstance());
        expect(settings.startupNoticeRead, isTrue);
        expect(settings.showStartupNotice, isFalse);
      }
    });

    for (final state in ['read', 'hidden']) {
      test('已有记录不重新自动显示，也不改写 $state', () async {
        SharedPreferences.setMockInitialValues({key: state});
        final prefs = await SharedPreferences.getInstance();
        await settings.initFromPrefs(prefs);
        expect(settings.startupNoticeRead, isTrue);
        expect(settings.showStartupNotice, isFalse);
        await settings.completeStartupNotice();
        expect(prefs.getString(key), state);
      });
    }

    for (final original in [null, 'unknown']) {
      for (final throws in [false, true]) {
        test('写入失败不更改状态并可重试，原值=$original，抛错=$throws', () async {
          final error = Exception('通知写入失败');
          final backend = _NoticePreferences()
            ..failWrite = !throws
            ..writeError = throws ? error : null;
          if (original != null) backend.values['flutter.$key'] = original;
          SharedPreferencesStorePlatform.instance = backend;
          settings.resetPrefsCache();
          final prefs = await SharedPreferences.getInstance();
          await settings.initFromPrefs(prefs);
          var notifications = 0;
          void listener() => notifications++;
          settings.addListener(listener);
          addTearDown(() => settings.removeListener(listener));
          await expectLater(
            settings.completeStartupNotice(),
            throws ? throwsA(same(error)) : throwsStateError,
          );
          expect(settings.showStartupNotice, isTrue);
          expect(settings.startupNoticeRead, isFalse);
          expect(notifications, 0);
          expect(prefs.getString(key), original);
          backend.failWrite = false;
          backend.writeError = null;
          await settings.completeStartupNotice();
          expect(settings.showStartupNotice, isFalse);
          expect(notifications, 1);
        });
      }
    }

    test('无效状态按未读处理，清除记录并重载可重新显示', () async {
      SharedPreferences.setMockInitialValues({key: true});
      var prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      expect(settings.startupNoticeRead, isFalse);
      await settings.completeStartupNotice();
      expect(settings.showStartupNotice, isFalse);
      await prefs.remove(key);
      settings.resetPrefsCache();
      prefs = await SharedPreferences.getInstance();
      await settings.initFromPrefs(prefs);
      expect(settings.showStartupNotice, isTrue);
      expect(settings.startupNoticeRead, isFalse);
    });
  });
}
