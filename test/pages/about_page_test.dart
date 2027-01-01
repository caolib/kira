import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/about_page.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/app_status_colors.dart';
import 'package:kira/utils/app_logger.dart';
import 'package:kira/utils/app_update.dart';
import 'package:kira/widgets/select_tile.dart';
import 'package:kira/widgets/setting_action_tile.dart';
import 'package:kira/widgets/setting_tile_group.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

Map<String, Object> _release({bool beta = false}) => {
  'tag_name': beta ? 'CI' : 'v1.1.0',
  'name': beta ? 'Beta build' : 'Stable release',
  'body': 'Release notes',
  'html_url': 'https://example.com/releases',
  'assets': [
    for (final suffix in [
      'windows.exe',
      'arm64-v8a.apk',
      'macos.dmg',
      'linux.AppImage',
      'ios.ipa',
    ])
      {
        'name': 'kira-1.1.0+2-$suffix',
        'browser_download_url': 'https://example.com/kira-1.1.0+2-$suffix',
        'size': 1024,
      },
  ],
};

Map<String, Object> _manifestAsset(Map<String, Object> asset, String tag) {
  final name = asset['name']! as String;
  final (String platform, String arch) = switch (name) {
    _ when name.endsWith('.exe') => ('windows', 'x64'),
    _ when name.endsWith('.apk') => (
      'android',
      name.contains('armeabi-v7a')
          ? 'armeabi-v7a'
          : name.contains('x86_64')
          ? 'x86_64'
          : 'arm64-v8a',
    ),
    _ when name.endsWith('.dmg') => ('macos', 'universal'),
    _ when name.endsWith('.AppImage') => ('linux', 'x64'),
    _ when name.endsWith('.ipa') => ('ios', 'arm64'),
    _ => throw ArgumentError('Unknown fixture asset: $name'),
  };
  return {
    'name': name,
    'platform': platform,
    'arch': arch,
    'size': asset['size'] ?? 1024,
    'download_url':
        'https://github.com/caolib/kira/releases/download/$tag/$name',
    'sha256': List.filled(64, 'a').join(),
  };
}

/// Stable checks now read `release.json`; adapt legacy API-style fixtures.
Map<String, Object> _manifestFromRelease(Map<String, Object> release) {
  final tag = release['tag_name']! as String;
  final version = tag.replaceFirst(RegExp(r'^v'), '');
  final assets = (release['assets'] as List<Object?>? ?? const [])
      .cast<Map<String, Object>>()
      .where((asset) => !(asset['name']! as String).endsWith('.sha256'))
      .toList();
  return {
    'schema_version': 1,
    'version': version,
    'build_number': 2,
    'tag': tag,
    'name': release['name'] ?? 'Stable release',
    'published_at': '2026-12-20T10:00:00+08:00',
    'release_url': 'https://github.com/caolib/kira/releases/tag/$tag',
    'release_notes': release['body'] ?? '',
    'assets': [for (final asset in assets) _manifestAsset(asset, tag)],
  };
}

void _setInstalledBuild(String build) {
  PackageInfo.setMockInitialValues(
    appName: 'Kira',
    packageName: 'com.example.kira',
    version: '1.0.0',
    buildNumber: build,
    buildSignature: '',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final requests = <(RequestOptions, RequestInterceptorHandler)>[];
  late Interceptor interceptor;

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    await UserManager().init();
    // Initialize platform-backed logging outside the widget test's fake clock.
    await AppLogger.instance.init();
    _setInstalledBuild('1');
    AppUpdateService.state.value = const AppUpdateState.idle();
    AppUpdateService.hasUnseenUpdate.value = false;
    requests.clear();
    interceptor = InterceptorsWrapper(
      onRequest: (options, handler) => requests.add((options, handler)),
    );
    AppUpdateService.dioForTesting.interceptors.insert(0, interceptor);
  });

  tearDown(() {
    AppUpdateService.dioForTesting.interceptors.remove(interceptor);
    AppUpdateService.state.value = const AppUpdateState.idle();
    AppUpdateService.hasUnseenUpdate.value = false;
    teardownSecureCredentialStoreForTest();
  });

  void respond(int index, {bool beta = false, Map<String, Object>? release}) {
    final (options, handler) = requests[index];
    final payload = release ?? _release(beta: beta);
    handler.resolve(
      Response<Object?>(
        requestOptions: options,
        statusCode: 200,
        data: options.uri.path.endsWith('/download/release.json')
            ? _manifestFromRelease(payload)
            : payload,
      ),
    );
  }

  /// checkForUpdate 先等 PackageInfo.fromPlatform() 再发请求，单次 pump
  /// 不足以让请求到达拦截器；有界轮询直到第 index 个请求被捕获。
  /// 轮询用的是普通 pump（不能用 pumpAndSettle：checking 状态的
  /// CircularProgressIndicator 是常驻动画）。
  Future<void> waitForRequest(WidgetTester tester, int index) async {
    var attempts = 0;
    while (requests.length <= index) {
      await tester.pump(const Duration(milliseconds: 10));
      if (attempts++ > 200) {
        fail('update request #$index never reached the interceptor');
      }
    }
  }

  Future<void> pumpAbout(WidgetTester tester, {double width = 800}) async {
    tester.view.physicalSize = Size(width, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      wrapWithApp(const AboutPage(), wrapInScaffold: false),
    );
    await tester.pump();
  }

  Future<BuildContext> pumpHost(WidgetTester tester) async {
    const key = ValueKey('update-host');
    await tester.pumpWidget(wrapWithApp(const SizedBox(key: key)));
    return tester.element(find.byKey(key));
  }

  group('关于页外链', () {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final calls = <MethodCall>[];
    Future<bool> Function() launch = () async => true;

    setUp(() {
      calls.clear();
      launch = () async => true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return launch();
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    for (final width in [320.0, 375.0, 800.0, 1200.0]) {
      testWidgets('官网与频道为快捷入口，反馈在源代码下方：$width', (tester) async {
        await pumpAbout(tester, width: width);
        await tester.pumpAndSettle();

        expect(
          tester
              .widgetList<SettingActionTile>(find.byType(SettingActionTile))
              .map((tile) => tile.label),
          ['官网', '频道', '日志'],
        );
        expect(find.text('仓库'), findsNothing);
        expect(
          find.widgetWithIcon(SettingActionTile, AppGlyph.region),
          findsOneWidget,
        );
        final source = find.widgetWithText(ListTile, '源代码');
        await tester.ensureVisible(source);
        await tester.pumpAndSettle();
        final group = find.ancestor(
          of: source,
          matching: find.byType(SettingTileGroup),
        );
        expect(group, findsOneWidget);
        expect(
          find.descendant(of: group, matching: find.text('开源许可')),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(source).dy,
          greaterThan(
            tester.getTopLeft(find.widgetWithText(ListTile, '开源许可')).dy,
          ),
        );
        final feedback = find.widgetWithText(ListTile, '反馈');
        await tester.ensureVisible(feedback);
        await tester.pumpAndSettle();
        expect(feedback, findsOneWidget);
        expect(
          tester.getTopLeft(feedback).dy,
          greaterThan(tester.getTopLeft(source).dy),
        );
        expect(tester.takeException(), isNull);
      });
    }

    for (final (label, url) in [
      ('官网', 'https://kira.caolib.qzz.io'),
      ('源代码', 'https://github.com/caolib/kira'),
      ('反馈', 'https://github.com/caolib/kira/issues/new/choose'),
      ('频道', 'https://pd.qq.com/s/63qy59nir2'),
    ]) {
      testWidgets('$label直接通过外部浏览器打开正确地址', (tester) async {
        await pumpAbout(tester, width: 375);
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();

        expect(calls, hasLength(1));
        expect(calls.single.method, 'launch');
        expect(calls.single.arguments, containsPair('url', url));
        expect(calls.single.arguments, containsPair('useWebView', false));
        expect(calls.single.arguments, containsPair('useSafariVC', false));
        expect(
          calls.single.arguments,
          containsPair('universalLinksOnly', false),
        );
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(AboutPage), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('当前版本标题和说明按钮都直接打开说明，已安装的 Beta 空说明不补 CI 提示', (tester) async {
      const info = AppUpdateInfo(
        currentVersion: '1.0.0',
        latestVersion: 'CI',
        releaseName: 'Beta build',
        releaseNotes: '',
        releasePageUrl: 'https://example.com/releases',
        assets: [],
        isBetaChannel: true,
        isCurrentVersion: true,
      );
      AppUpdateService.state.value = const AppUpdateState.latest(info);
      await pumpAbout(tester, width: 375);
      await tester.pumpAndSettle();
      expect(find.text('当前版本'), findsOneWidget);
      expect(find.text('使用镜像'), findsNothing);
      await tester.tap(find.byTooltip('打开发布页'));
      await tester.pumpAndSettle();
      expect(calls.single.arguments, containsPair('url', info.releasePageUrl));
      expect(find.byType(Dialog), findsNothing);

      final install = InAppInstaller.instance.state;
      final previous = install.value;
      addTearDown(() => install.value = previous);
      install.value = const InstallState.installing('update.apk');
      await tester.pump();
      final link = find.widgetWithIcon(IconButton, AppGlyph.openInNew);
      expect(tester.widget<IconButton>(link).onPressed, isNull);
      for (final label in [info.latestVersion, '更新说明']) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(Dialog, '暂无更新说明'), findsOneWidget);
        await tester.tap(find.byIcon(AppGlyph.close));
        await tester.pumpAndSettle();
      }
    });

    for (final channel in ['stable', 'beta']) {
      for (final useMirror in [false, true]) {
        testWidgets(
          'iOS $channel IPA download opens the ${useMirror ? 'mirror' : 'direct'} URL without installing',
          (tester) async {
            await UserManager().setUpdateChannel(channel);
            await UserManager().setUseUpdateMirror(useMirror);
            await UserManager().setUpdateMirrorPrefix(
              'https://mirror.example.com/',
            );
            final installCalls = <MethodCall>[];
            const installChannel = MethodChannel(
              'io.github.caolib.kira/install_apk',
            );
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
                .setMockMethodCallHandler(installChannel, (call) async {
                  installCalls.add(call);
                  return true;
                });
            addTearDown(() {
              TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
                  .setMockMethodCallHandler(installChannel, null);
            });
            final previousInstallState = InAppInstaller.instance.state.value;
            await pumpAbout(tester, width: 375);
            await tester.tap(find.text('检查更新'));
            await waitForRequest(tester, 0);
            expect(
              requests.single.$1.uri.path,
              channel == 'beta'
                  ? '/repos/caolib/kira/releases/tags/ios-build'
                  : endsWith(
                      '/caolib/kira/releases/latest/download/release.json',
                    ),
            );
            respond(
              0,
              release: {
                'tag_name': channel == 'beta' ? 'ios-build' : 'v1.1.0',
                'name': 'Release',
                'html_url': 'https://example.com/releases',
                'assets': [
                  for (final suffix in [
                    'ios-unsigned.ipa',
                    'ios-unsigned.ipa.sha256',
                    'arm64-v8a.apk',
                  ])
                    {
                      'name': 'kira-1.1.0+2-$suffix',
                      'browser_download_url':
                          'https://example.com/kira-1.1.0+2-$suffix',
                      'size': 1024,
                    },
                ],
              },
            );
            await tester.pumpAndSettle();
            expect(find.text('kira-1.1.0+2-ios-unsigned.ipa'), findsOneWidget);
            expect(find.textContaining('.apk'), findsNothing);
            expect(find.textContaining('.sha256'), findsNothing);
            expect(find.text('更新'), findsNothing);
            expect(find.text('手动下载'), findsOneWidget);
            await tester.ensureVisible(find.text('手动下载'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('手动下载'));
            await tester.pumpAndSettle();

            expect(calls, hasLength(1));
            expect(calls.single.method, 'launch');
            final downloadUrl = channel == 'beta'
                ? 'https://example.com/kira-1.1.0+2-ios-unsigned.ipa'
                : 'https://github.com/caolib/kira/releases/download/v1.1.0/kira-1.1.0+2-ios-unsigned.ipa';
            expect(
              calls.single.arguments,
              containsPair(
                'url',
                '${useMirror ? 'https://mirror.example.com/' : ''}$downloadUrl',
              ),
            );
            expect(calls.single.arguments, containsPair('useSafariVC', false));
            expect(installCalls, isEmpty);
            expect(
              InAppInstaller.instance.state.value,
              same(previousInstallState),
            );
            expect(
              AppUpdateService.state.value.status,
              AppUpdateStatus.available,
            );
            expect(AppUpdateService.hasUnseenUpdate.value, isFalse);
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(wrapWithApp(const SizedBox.shrink()));
          },
          variant: const TargetPlatformVariant({TargetPlatform.iOS}),
        );
      }
    }

    for (final throwsError in [false, true]) {
      testWidgets('官网打开${throwsError ? '异常显示原始原因' : '返回失败时提示重试'}', (
        tester,
      ) async {
        launch = () async {
          if (throwsError) {
            throw PlatformException(code: 'launch_failed', message: '浏览器被系统限制');
          }
          return false;
        };
        await pumpAbout(tester);
        await tester.tap(find.text('官网'));
        await tester.pumpAndSettle();

        expect(
          throwsError
              ? find.textContaining('浏览器被系统限制')
              : find.text('无法打开链接，请稍后重试'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      });

      testWidgets('离开关于页后忽略迟到的${throwsError ? '异常' : '失败'}提示', (tester) async {
        final result = Completer<bool>();
        launch = () => result.future;
        await pumpAbout(tester);
        await tester.tap(find.text('官网'));
        await tester.pump();
        expect(calls, hasLength(1));
        await tester.pumpWidget(wrapWithApp(const SizedBox()));
        await tester.pumpAndSettle();

        if (throwsError) {
          result.completeError(
            PlatformException(code: 'launch_failed', message: '浏览器被系统限制'),
          );
        } else {
          result.complete(false);
        }
        await tester.pumpAndSettle();
        expect(find.textContaining('浏览器被系统限制'), findsNothing);
        expect(find.text('无法打开链接，请稍后重试'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });

  for (final width in [375.0, 800.0]) {
    testWidgets('frequency dropdown saves without checking at width $width', (
      tester,
    ) async {
      await pumpAbout(tester, width: width);
      final select = find.byType(SelectTile<UpdateCheckFrequency>);
      await tester.ensureVisible(select);
      await tester.pumpAndSettle();
      expect(find.byType(SwitchListTile), findsNothing);
      const labels = ['从不检查', '启动时检查', '每天一次', '每周一次', '每月一次'];
      expect(
        tester
            .widget<SelectTile<UpdateCheckFrequency>>(select)
            .items
            .map((item) => item.label),
        labels,
      );
      for (final (index, frequency) in UpdateCheckFrequency.values.indexed) {
        await tester.tap(select);
        await tester.pumpAndSettle();
        await tester.tap(find.text(labels[index]).last);
        await tester.pumpAndSettle();
        expect(UserManager().updateCheckFrequency, frequency);
        expect(
          (await SharedPreferences.getInstance()).getString(
            'auto_check_update_frequency',
          ),
          frequency.name,
        );
        expect(requests, isEmpty);
        expect(tester.takeException(), isNull);
      }
      await UserManager().init();
      expect(UserManager().updateCheckFrequency, UpdateCheckFrequency.monthly);
    });
  }

  testWidgets('never and unexpired periods skip startup requests', (
    tester,
  ) async {
    final user = UserManager();
    final context = await pumpHost(tester);
    await user.setUpdateCheckFrequency(UpdateCheckFrequency.never);
    await AppUpdateService.checkOnStartup(context);
    for (final frequency in [
      UpdateCheckFrequency.daily,
      UpdateCheckFrequency.weekly,
      UpdateCheckFrequency.monthly,
    ]) {
      await user.setUpdateCheckFrequency(frequency);
      await user.recordUpdateCheckSuccess('stable');
      await AppUpdateService.checkOnStartup(context);
    }
    await tester.pumpAndSettle();
    expect(requests, isEmpty);
    expect(AppUpdateService.state.value.status, AppUpdateStatus.idle);
  });

  testWidgets(
    'expired startup check records success and suppresses next startup',
    (tester) async {
      final user = UserManager();
      await user.setUpdateCheckFrequency(UpdateCheckFrequency.daily);
      await user.recordUpdateCheckSuccess(
        'stable',
        at: DateTime.now().subtract(const Duration(days: 2)),
      );
      final context = await pumpHost(tester);
      final check = AppUpdateService.checkOnStartup(context);
      await waitForRequest(tester, 0);
      await AppUpdateService.checkOnStartup(context);
      expect(
        requests,
        hasLength(1),
        reason: 'an in-flight check must not be duplicated',
      );
      respond(0);
      await check;
      expect(user.isUpdateCheckDue(), isFalse);
      expect(AppUpdateService.hasUnseenUpdate.value, isTrue);
      await user.init();
      AppUpdateService.state.value = const AppUpdateState.idle();
      await AppUpdateService.checkOnStartup(context);
      expect(requests, hasLength(1));
      expect(AppUpdateService.state.value.status, AppUpdateStatus.idle);
    },
  );

  for (final result in ['available', 'latest', 'skipped', 'no-assets']) {
    testWidgets('successful $result check advances frequency clock', (
      tester,
    ) async {
      final user = UserManager();
      await user.setUpdateCheckFrequency(UpdateCheckFrequency.monthly);
      if (result == 'skipped') await user.setSkippedUpdateVersion('1.1.0');
      final context = await pumpHost(tester);
      // Manual checks count too, while automatic checks respect skipped versions.
      final check = AppUpdateService.checkAndPrompt(
        context,
        auto: result == 'skipped',
      );
      await waitForRequest(tester, 0);
      final release = _release();
      if (result == 'latest') release['tag_name'] = 'v1.0.0';
      if (result == 'no-assets') release['assets'] = <Object>[];
      respond(0, release: release);
      await check;
      await tester.pumpAndSettle();
      expect(user.isUpdateCheckDue(), isFalse);
      expect(
        AppUpdateService.state.value.status,
        result == 'available'
            ? AppUpdateStatus.available
            : AppUpdateStatus.latest,
      );
      await AppUpdateService.checkOnStartup(context);
      expect(requests, hasLength(1));
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('startup frequency checks again after a successful check', (
    tester,
  ) async {
    final context = await pumpHost(tester);
    for (var i = 0; i < 2; i++) {
      final check = AppUpdateService.checkOnStartup(context);
      await waitForRequest(tester, i);
      respond(i);
      await check;
    }
    expect(requests, hasLength(2));
  });

  for (final (channel, notes, expected) in [
    ('stable', '修复下载', '修复下载'),
    ('stable', '', '暂无更新说明'),
    ('beta', '', 'CI 自动构建版本，不保证稳定性。'),
  ]) {
    testWidgets('可用更新标题只折叠安装包，说明按钮单独展示 $channel：$expected', (tester) async {
      final beta = channel == 'beta';
      await UserManager().setUpdateChannel(channel);
      await pumpAbout(tester, width: 375);
      await tester.tap(find.text('检查更新'));
      await waitForRequest(tester, 0);
      respond(
        0,
        release: {
          ..._release(beta: beta),
          'body': notes,
        },
      );
      await tester.pumpAndSettle();

      final title = find.text(beta ? 'CI' : '1.1.0');
      final download = find.text('手动下载').hitTestable();
      expect(find.text('当前版本'), findsNothing);
      expect(download, findsOneWidget);
      await tester.tap(title);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(download, findsNothing);
      expect(find.text('使用镜像').hitTestable(), findsOneWidget);
      await tester.tap(find.text('更新说明'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(Dialog, expected), findsOneWidget);
      await tester.tap(find.byIcon(AppGlyph.close));
      await tester.pumpAndSettle();
      expect(download, findsNothing);
      await tester.tap(title);
      await tester.pumpAndSettle();
      expect(download, findsOneWidget);
    });
  }

  testWidgets('Beta cancel disables and persists startup checks', (
    tester,
  ) async {
    await UserManager().setUpdateChannel('beta');
    await UserManager().setUpdateCheckFrequency(UpdateCheckFrequency.weekly);
    await pumpAbout(tester);
    await tester.tap(find.text('检查更新'));
    await waitForRequest(tester, 0);
    respond(0, beta: true);
    await tester.pumpAndSettle();

    await tester.tap(find.text('取消自动检查更新'));
    await tester.pumpAndSettle();

    expect(UserManager().updateCheckFrequency, UpdateCheckFrequency.never);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('auto_check_update_frequency'), 'never');
    expect(prefs.getString('skipped_update_version'), isNull);
    expect(
      tester
          .widget<SelectTile<UpdateCheckFrequency>>(
            find.byType(SelectTile<UpdateCheckFrequency>),
          )
          .value,
      UpdateCheckFrequency.never,
    );

    // Turning off startup checks must not prevent an explicit manual check.
    await tester.tap(find.text('检查更新'));
    await waitForRequest(tester, 1);
    respond(1, beta: true);
    await tester.pumpAndSettle();
    expect(AppUpdateService.state.value.status, AppUpdateStatus.available);
    expect(UserManager().updateCheckFrequency, UpdateCheckFrequency.never);
    expect(AppUpdateService.hasUnseenUpdate.value, isFalse);
  });

  for (final width in [375.0, 1200.0]) {
    for (final channel in ['stable', 'beta']) {
      testWidgets(
        'iOS $channel keeps update controls and the IPA card at width $width',
        (tester) async {
          await UserManager().setUpdateChannel(channel);
          await pumpAbout(tester, width: width);
          await tester.pumpAndSettle();
          expect(find.text('检查更新'), findsOneWidget);
          expect(find.text('自动检查更新'), findsOneWidget);
          expect(
            find.widgetWithIcon(
              SelectTile<UpdateCheckFrequency>,
              AppGlyph.expand,
            ),
            findsOneWidget,
          );
          expect(find.byTooltip('设置镜像源'), findsOneWidget);
          expect(
            tester
                .widget<SelectTile<String>>(find.byType(SelectTile<String>))
                .value,
            channel,
          );
          expect(requests, isEmpty);
          await tester.ensureVisible(find.text('检查更新'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('检查更新'));
          await waitForRequest(tester, 0);
          final release = _release(beta: channel == 'beta');
          if (channel == 'beta') release['tag_name'] = 'ios-build';
          respond(0, release: release);
          await tester.pumpAndSettle();
          expect(
            AppUpdateService.state.value.status,
            AppUpdateStatus.available,
          );
          expect(
            AppUpdateService.state.value.info!.assets.single.platform,
            AssetPlatform.ios,
          );
          expect(find.text('kira-1.1.0+2-ios.ipa'), findsOneWidget);
          expect(find.byIcon(AppGlyph.phone), findsOneWidget);
          expect(find.textContaining('.apk'), findsNothing);
          expect(find.textContaining('.exe'), findsNothing);
          expect(find.text('更新'), findsNothing);
          expect(find.text('手动下载'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(wrapWithApp(const SizedBox.shrink()));
        },
        variant: const TargetPlatformVariant({TargetPlatform.iOS}),
      );
    }
  }

  for (final oldRequestFails in [false, true]) {
    testWidgets(
      'iOS channel switch uses ios-build and ignores stale ${oldRequestFails ? 'failure' : 'success'}',
      (tester) async {
        await pumpAbout(tester, width: 375);
        await tester.tap(find.text('检查更新'));
        await waitForRequest(tester, 0);
        expect(
          requests.single.$1.uri.path,
          endsWith('/releases/latest/download/release.json'),
        );
        await tester.tap(find.text('稳定版'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('beta'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('是否切换?'), findsOneWidget);
        expect(find.text('仅限 Android arm64 设备。'), findsNothing);
        expect(find.textContaining('当前设备：'), findsNothing);
        await tester.tap(find.text('取消'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(UserManager().updateChannel, 'stable');
        expect(requests, hasLength(1));

        await tester.tap(find.text('稳定版'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('beta'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('确认'));
        await waitForRequest(tester, 1);
        expect(requests.last.$1.uri.path, endsWith('/releases/tags/ios-build'));
        respond(1, release: {..._release(beta: true), 'tag_name': 'ios-build'});
        await tester.pumpAndSettle();
        expect(AppUpdateService.state.value.info!.isBetaChannel, isTrue);
        expect(find.text('ios-build'), findsOneWidget);
        expect(
          find.widgetWithIcon(SelectTile<String>, AppGlyph.errorOutline),
          findsNothing,
        );
        expect(find.text('更新'), findsNothing);
        if (oldRequestFails) {
          final (options, handler) = requests.first;
          handler.reject(
            DioException(requestOptions: options, error: 'offline'),
          );
        } else {
          respond(0);
        }
        await tester.pumpAndSettle();
        expect(AppUpdateService.state.value.info!.isBetaChannel, isTrue);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('update_channel'), 'beta');
        expect(prefs.getInt('auto_check_update_last_success_beta'), isNotNull);
        expect(prefs.getInt('auto_check_update_last_success_stable'), isNull);

        await tester.ensureVisible(find.byType(SelectTile<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('beta'));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('稳定版'));
        await waitForRequest(tester, 2);
        expect(
          requests.last.$1.uri.path,
          endsWith('/releases/latest/download/release.json'),
        );
        respond(2);
        await tester.pumpAndSettle();
        expect(AppUpdateService.state.value.info!.isBetaChannel, isFalse);
        expect(
          AppUpdateService.state.value.info!.assets.single.platform,
          AssetPlatform.ios,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(wrapWithApp(const SizedBox.shrink()));
      },
      variant: const TargetPlatformVariant({TargetPlatform.iOS}),
    );
  }

  testWidgets('stable skip persists only the selected version', (tester) async {
    await pumpAbout(tester);
    await tester.tap(find.text('检查更新'));
    await waitForRequest(tester, 0);
    respond(0);
    await tester.pumpAndSettle();
    await tester.tap(find.text('跳过此版本'));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('skipped_update_version'), '1.1.0');
    expect(UserManager().updateCheckFrequency, UpdateCheckFrequency.startup);
    expect(AppUpdateService.state.value.status, AppUpdateStatus.latest);

    // Auto checks stay quiet for the skipped version…
    final context = tester.element(find.byType(AboutPage));
    final autoCheck = AppUpdateService.checkAndPrompt(context, auto: true);
    await waitForRequest(tester, 1);
    respond(1);
    await autoCheck;
    await tester.pumpAndSettle();
    expect(AppUpdateService.state.value.status, AppUpdateStatus.latest);

    // …while a manual check still surfaces the update.
    await tester.tap(find.text('检查更新'));
    await waitForRequest(tester, 2);
    respond(2);
    await tester.pumpAndSettle();
    expect(AppUpdateService.state.value.status, AppUpdateStatus.available);
  });

  testWidgets('Beta remains available across restart with legacy seen record', (
    tester,
  ) async {
    await UserManager().setUpdateChannel('beta');
    final context = await pumpHost(tester);
    final firstCheck = AppUpdateService.checkAndPrompt(context, auto: true);
    await waitForRequest(tester, 0);
    respond(0, beta: true);
    await firstCheck;
    final info = AppUpdateService.state.value.info!;
    expect(AppUpdateService.state.value.status, AppUpdateStatus.available);
    expect(AppUpdateService.hasUnseenUpdate.value, isTrue);

    // An old installation may still carry a "seen build" record; merely
    // discovering the build must never hide it before it is installed.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('last_beta_asset_name', info.assets.first.name);
    await UserManager().init();
    AppUpdateService.state.value = const AppUpdateState.idle();
    AppUpdateService.hasUnseenUpdate.value = false;
    final secondCheck = AppUpdateService.checkAndPrompt(context, auto: true);
    await waitForRequest(tester, 1);
    respond(1, beta: true);
    await secondCheck;
    expect(AppUpdateService.state.value.status, AppUpdateStatus.available);
    expect(AppUpdateService.hasUnseenUpdate.value, isTrue);

    // Only installing the new build clears the update.
    _setInstalledBuild('2');
    final installedCheck = AppUpdateService.checkAndPrompt(context, auto: true);
    await waitForRequest(tester, 2);
    respond(2, beta: true);
    await installedCheck;
    expect(AppUpdateService.state.value.status, AppUpdateStatus.latest);
    expect(AppUpdateService.hasUnseenUpdate.value, isFalse);
  });

  testWidgets('About opens without checking and manual check keeps badge off', (
    tester,
  ) async {
    await UserManager().setUpdateCheckFrequency(UpdateCheckFrequency.never);
    await pumpAbout(tester);
    await tester.pumpAndSettle();
    expect(requests, isEmpty);
    expect(AppUpdateService.state.value.status, AppUpdateStatus.idle);
    await tester.tap(find.text('检查更新'));
    await waitForRequest(tester, 0);
    expect(
      requests.single.$1.path,
      endsWith('/releases/latest/download/release.json'),
    );
    respond(0);
    await tester.pumpAndSettle();

    expect(find.text('跳过此版本'), findsOneWidget);
    expect(AppUpdateService.state.value.status, AppUpdateStatus.available);
    expect(AppUpdateService.hasUnseenUpdate.value, isFalse);
    await tester.pumpWidget(wrapWithApp(const SizedBox()));
    await tester.pumpAndSettle();
    expect(AppUpdateService.hasUnseenUpdate.value, isFalse);
  });

  testWidgets('startup result arriving after About opens is marked seen', (
    tester,
  ) async {
    final context = await pumpHost(tester);
    final check = AppUpdateService.checkAndPrompt(context, auto: true);
    await waitForRequest(tester, 0);
    await pumpAbout(tester);
    expect(requests, hasLength(1));
    respond(0);
    await tester.pumpAndSettle();
    await check;

    expect(AppUpdateService.state.value.status, AppUpdateStatus.available);
    expect(AppUpdateService.hasUnseenUpdate.value, isFalse);
  });

  testWidgets('result arriving after leaving About still lights the badge', (
    tester,
  ) async {
    final context = await pumpHost(tester);
    final check = AppUpdateService.checkOnStartup(context);
    await waitForRequest(tester, 0);
    await pumpAbout(tester);
    await tester.pumpWidget(wrapWithApp(const SizedBox()));
    await tester.pumpAndSettle();
    respond(0);
    await tester.pumpAndSettle();
    await check;

    expect(AppUpdateService.state.value.status, AppUpdateStatus.available);
    expect(AppUpdateService.hasUnseenUpdate.value, isTrue);
  });

  for (final oldRequestFails in [false, true]) {
    testWidgets('channel switch refreshes immediately and ignores old '
        '${oldRequestFails ? 'failure' : 'success'}', (tester) async {
      await UserManager().setUpdateCheckFrequency(UpdateCheckFrequency.never);
      await pumpAbout(tester);
      await tester.tap(find.text('检查更新'));
      await waitForRequest(tester, 0);
      expect(
        requests.single.$1.path,
        endsWith('/releases/latest/download/release.json'),
      );

      await tester.tap(find.text('稳定版'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('beta'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('是否切换?'), findsOneWidget);
      expect(find.text('预览版更新更快，问题也可能更多'), findsOneWidget);
      // 测试宿主是 Windows(非 Android arm64),arm64 提示应标成警告色。
      final danger = AppStatusColors.danger(
        Theme.of(tester.element(find.byType(AboutPage))).colorScheme,
      );
      expect(
        tester.widget<Text>(find.text('仅限 Android arm64 设备。')).style?.color,
        danger,
      );
      // 探测到设备环境时补一行「当前设备：...」,同样是警示色。
      final deviceLine = find.byWidgetPredicate(
        (w) => w is Text && (w.data ?? '').startsWith('当前设备：'),
      );
      expect(deviceLine, findsOneWidget);
      expect(tester.widget<Text>(deviceLine).style?.color, danger);
      await tester.tap(find.text('确认'));
      await tester.pump(const Duration(milliseconds: 300));
      await waitForRequest(tester, 1);
      expect(requests.last.$1.path, endsWith('/releases/tags/CI'));
      respond(1, beta: true);
      await tester.pumpAndSettle();
      expect(AppUpdateService.state.value.info!.isBetaChannel, isTrue);
      await tester.pumpAndSettle();
      expect(AppUpdateService.state.value.info!.isBetaChannel, isTrue);
      // 不支持的设备上,Beta 徽标换成警告图标(与红色提示一致)。
      expect(
        find.widgetWithIcon(SelectTile<String>, AppGlyph.errorOutline),
        findsOneWidget,
      );

      // The stale stable-channel response completes late; it must not
      // replace the fresh beta result — success or failure alike.
      if (oldRequestFails) {
        final (options, handler) = requests.first;
        handler.reject(DioException(requestOptions: options, error: 'offline'));
      } else {
        respond(0);
      }
      await tester.pumpAndSettle();
      expect(AppUpdateService.state.value.status, AppUpdateStatus.available);
      expect(AppUpdateService.state.value.info!.isBetaChannel, isTrue);
      expect(AppUpdateService.hasUnseenUpdate.value, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('auto_check_update_last_success_beta'), isNotNull);
      expect(prefs.getInt('auto_check_update_last_success_stable'), isNull);

      // The reverse switch also replaces the old card and rechecks at once.
      await tester.tap(find.text('beta'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('稳定版'));
      await tester.pump(const Duration(milliseconds: 400));
      await waitForRequest(tester, 2);
      expect(AppUpdateService.state.value.status, AppUpdateStatus.checking);
      expect(AppUpdateService.state.value.info, isNull);
      respond(2);
      await tester.pumpAndSettle();
      expect(AppUpdateService.state.value.info!.isBetaChannel, isFalse);
      expect(find.text('跳过此版本'), findsOneWidget);
    });
  }

  group('更新镜像源', () {
    // 弹出菜单的收起动画比 300ms 长，多给一轮以确保菜单从树上移除。
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    testWidgets('自定义镜像在下拉里可删除，删除后回落默认', (tester) async {
      final user = UserManager();
      await user.addCustomUpdateMirrorPrefix('https://my.mirror');
      await user.setUpdateMirrorPrefix('https://my.mirror');

      await pumpAbout(tester);
      final mirrorRow = find.byTooltip('设置镜像源');
      await tester.ensureVisible(mirrorRow);
      await settle(tester);
      // 按钮上显示当前镜像的主机名。
      expect(find.text('my.mirror'), findsOneWidget);

      await tester.tap(mirrorRow);
      await settle(tester);
      expect(find.text('https://my.mirror/'), findsOneWidget);

      await tester.tap(find.byTooltip('删除'));
      await settle(tester);

      expect(user.customUpdateMirrorPrefixes, isEmpty);
      expect(user.updateMirrorPrefix, UserManager.defaultUpdateMirrorPrefix);
      // 删除后菜单立即收起，按钮回落到默认镜像主机名。
      expect(find.byType(AboutPage), findsOneWidget, reason: 'about 页不应被 pop');
      expect(find.byType(PopupMenuItem<String>), findsNothing);
      expect(find.text('gh-proxy.org'), findsOneWidget);
      // 再打开下拉，已删除的自定义项不再出现。
      await tester.tap(mirrorRow);
      await settle(tester);
      expect(find.text('https://my.mirror/'), findsNothing);
    });

    testWidgets('切换内置镜像后自定义项仍留在下拉里', (tester) async {
      final user = UserManager();
      await user.addCustomUpdateMirrorPrefix('https://my.mirror');

      await pumpAbout(tester);
      final mirrorRow = find.byTooltip('设置镜像源');
      await tester.ensureVisible(mirrorRow);
      await settle(tester);

      await tester.tap(mirrorRow);
      await settle(tester);
      await tester.tap(find.text('https://my.mirror/'));
      await settle(tester);
      expect(user.updateMirrorPrefix, 'https://my.mirror/');

      await tester.tap(mirrorRow);
      await settle(tester);
      await tester.tap(find.text('https://ghproxy.net/'));
      await settle(tester);

      expect(user.updateMirrorPrefix, 'https://ghproxy.net/');
      expect(user.customUpdateMirrorPrefixes, ['https://my.mirror/']);
      await tester.tap(mirrorRow);
      await settle(tester);
      expect(find.text('https://my.mirror/'), findsOneWidget);
    });
  });
}
