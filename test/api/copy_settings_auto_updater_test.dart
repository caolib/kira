import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_client.dart';
import 'package:kira/api/copy_settings_auto_updater.dart';
import 'package:kira/api/copy_settings_remote.dart';
import 'package:kira/api/network/network_api.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/utils/app_logger.dart';
import 'package:kira/utils/app_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _Client extends Fake implements ApiClient {
  @override
  final _Network network = _Network();
}

class _Network extends Fake implements NetworkApi {
  bool failHosts = false;
  bool failVersions = false;
  int hostCalls = 0;
  int versionCalls = 0;
  CopyVersions? versions = (versionName: '3.1.2', versionCode: '86');

  @override
  Future<List<String>> fetchCopyApiHosts() async {
    hostCalls++;
    if (failHosts) throw StateError('network2 unavailable');
    return ['first.test', 'second.test'];
  }

  @override
  Future<CopyVersions?> fetchCopyVersions() async {
    versionCalls++;
    if (failVersions) throw StateError('notice unavailable');
    return versions;
  }
}

class _FailedCacheWrite extends InMemorySharedPreferencesStore {
  _FailedCacheWrite() : super.empty();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == 'flutter.cache_copy_api_hosts') {
      throw StateError('cache unavailable');
    }
    return super.setValue(valueType, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final user = UserManager();
  late ApiClient original;
  late _Network network;
  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory logDirectory;

  setUpAll(() async {
    logDirectory = await Directory.systemTemp.createTemp('kira-copy-settings-');
    messenger.setMockMethodCallHandler(
      pathChannel,
      (_) async => logDirectory.path,
    );
    SharedPreferences.setMockInitialValues({});
    await AppLogger.instance.init();
  });

  tearDownAll(() async {
    messenger.setMockMethodCallHandler(pathChannel, null);
    await logDirectory.delete(recursive: true);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'copy_api_host': 'second.test',
      'copy_app_version': '3.0.0',
      'copy_version_code': '80',
    });
    await user.init();
    original = ApiClient();
    final client = _Client();
    network = client.network;
    ApiClient.setTestInstance(client);
  });

  tearDown(() {
    ApiClient.setTestInstance(original);
  });

  test(
    'notice wins, a listed choice survives reload and the daily gate applies',
    () async {
      await CopySettingsAutoUpdater.maybeUpdateOnStartup();
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      await user.init();
      expect(user.copyApiHostChoices, ['first.test', 'second.test']);
      expect(user.copyApiHost, 'second.test');
      expect(user.copyAppVersion, '3.1.2');
      expect(user.copyVersionCode, '86');
      expect(user.copySettingsUpdatedAt, isNotNull);
      await CopySettingsAutoUpdater.maybeUpdateOnStartup();
      expect(network.hostCalls, 1);
      expect(network.versionCalls, 1);

      await AppStorage.cache.remove('copy_api_hosts');
      await user.init();
      expect(user.copyApiHostChoices, isEmpty);
      expect(user.copyApiHost, 'second.test');
    },
  );

  test(
    'a cache write failure leaves active settings usable after reload',
    () async {
      final originalStore = SharedPreferencesStorePlatform.instance;
      addTearDown(() {
        SharedPreferences.setMockInitialValues({});
        SharedPreferencesStorePlatform.instance = originalStore;
      });
      SharedPreferences.setMockInitialValues({});
      SharedPreferencesStorePlatform.instance = _FailedCacheWrite();
      await user.init();
      await CopySettingsAutoUpdater.maybeUpdateOnStartup();
      expect(user.copyApiHostChoices, ['first.test', 'second.test']);
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      await user.init();
      expect(user.copyApiHostChoices, isEmpty);
      expect(user.copyApiHost, 'first.test');
      expect(user.copyAppVersion, '3.1.2');
      expect(user.copyVersionCode, '86');
    },
  );

  test(
    'a failed notice request keeps saved versions and still replaces a retired host',
    () async {
      await user.setCopyApiHost('retired.test');
      network.failVersions = true;
      await CopySettingsAutoUpdater.maybeUpdateOnStartup();
      expect(user.copyApiHost, 'first.test');
      expect(user.copyAppVersion, '3.0.0');
      expect(user.copyVersionCode, '80');
    },
  );

  test(
    'a failed network2 lookup does not block notice or clear cached hosts',
    () async {
      await user.cacheCopyApiHosts(['second.test', 'other.test']);
      network.failHosts = true;
      await CopySettingsAutoUpdater.maybeUpdateOnStartup();
      expect(user.copyApiHostChoices, ['second.test', 'other.test']);
      expect(user.copyApiHost, 'second.test');
      expect(user.copyAppVersion, '3.1.2');
      expect(user.copyVersionCode, '86');
    },
  );

  test('a partial notice updates only the supplied version field', () async {
    network.versions = (versionName: '3.1.3', versionCode: null);
    await CopySettingsAutoUpdater.maybeUpdateOnStartup();
    expect(user.copyAppVersion, '3.1.3');
    expect(user.copyVersionCode, '80');
  });

  test('disabling automatic updates skips both sources', () async {
    await user.setCopyAutoUpdate(false);
    await CopySettingsAutoUpdater.maybeUpdateOnStartup();
    expect(network.hostCalls, 0);
    expect(network.versionCalls, 0);
    expect(user.copySettingsUpdatedAt, isNull);
  });
}
