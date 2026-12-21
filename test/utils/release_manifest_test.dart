import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/utils/app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';
import 'release_manifest_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    await UserManager().init();
    await UserManager().setUseUpdateMirror(false);
    PackageInfo.setMockInitialValues(
      appName: 'Kira',
      packageName: 'kira',
      version: '1.7.10',
      buildNumber: '999',
      buildSignature: '',
    );
  });
  tearDown(teardownSecureCredentialStoreForTest);

  test('parses plain JSON using platform and arch rather than filenames', () {
    final manifest = ReleaseManifest.parse(
      jsonEncode(
        releaseManifestFixture(
          assets: [manifestAssetFixture(name: 'installer.exe')],
        ),
      ),
    );
    expect(manifest.version, '1.7.11');
    expect(manifest.assets.single.platform, AssetPlatform.windows);
    expect(manifest.assets.single.arch, 'x64');
    expect(manifest.assets.single.sha256, List.filled(64, 'a').join());
    expect(manifest.notes, '# 更新\n\n完整说明');
  });

  for (final field in [
    'schema_version',
    'version',
    'build_number',
    'tag',
    'published_at',
    'assets',
  ]) {
    test('rejects invalid top-level $field', () {
      final data = releaseManifestFixture();
      data[field] = null;
      expect(() => ReleaseManifest.parse(data), throwsFormatException);
    });
  }
  for (final field in [
    'size',
    'sha256',
    'platform',
    'arch',
    'download_url',
    'name',
  ]) {
    test('rejects invalid asset $field', () {
      final asset = manifestAssetFixture();
      asset[field] = field == 'size' ? 0 : '../invalid';
      expect(
        () => ReleaseManifest.parse(releaseManifestFixture(assets: [asset])),
        throwsFormatException,
      );
    });
  }
  test(
    'does not accept an installer URL outside the official tag/repository',
    () {
      final asset = manifestAssetFixture();
      asset['download_url'] = 'https://example.com/installer.exe';
      expect(
        () => ReleaseManifest.parse(releaseManifestFixture(assets: [asset])),
        throwsFormatException,
      );
    },
  );

  test(
    'matches exact arch, permits unique platform fallback and hides other platforms',
    () {
      final manifest = ReleaseManifest.parse(
        releaseManifestFixture(
          assets: [
            manifestAssetFixture(),
            manifestAssetFixture(
              platform: 'android',
              arch: 'arm64-v8a',
              name: 'android.apk',
            ),
          ],
        ),
      );
      final info = AppUpdateService.buildStableUpdateInfo(
        currentVersion: '1.7.10',
        tagName: manifest.tag,
        releaseName: manifest.name,
        releaseNotes: manifest.notes,
        releasePageUrl: manifest.releaseUrl,
        assets: manifest.assets,
        currentPlatform: AssetPlatform.windows,
        currentArch: 'arm64',
      )!;
      expect(info.assets, hasLength(1));
      expect(info.assets.single.platform, AssetPlatform.windows);
      expect(info.noAssetForPlatform, isFalse);
      expect(
        selectDeviceReleaseAsset(manifest.assets, AssetPlatform.linux, 'x64'),
        isNull,
      );
    },
  );
  test('ambiguous architectures do not offer an arbitrary installer', () {
    final manifest = ReleaseManifest.parse(
      releaseManifestFixture(
        assets: [
          manifestAssetFixture(),
          manifestAssetFixture(arch: 'arm64', name: 'arm64.exe'),
        ],
      ),
    );
    expect(
      selectDeviceReleaseAsset(manifest.assets, AssetPlatform.windows, 'x86'),
      isNull,
    );
    expect(
      selectDeviceReleaseAsset(
        manifest.assets,
        AssetPlatform.windows,
        'arm64',
      )?.name,
      'arm64.exe',
    );
  });

  Future<AppUpdateInfo?> checkWith(
    void Function(RequestOptions options, RequestInterceptorHandler handler)
    respond,
  ) async {
    final interceptor = InterceptorsWrapper(onRequest: respond);
    AppUpdateService.dioForTesting.interceptors.insert(0, interceptor);
    try {
      return await AppUpdateService.checkForUpdate();
    } finally {
      AppUpdateService.dioForTesting.interceptors.remove(interceptor);
    }
  }

  test(
    'stable only requests release.json and ignores installed build number',
    () async {
      final requests = <String>[];
      final info = await checkWith((options, handler) {
        requests.add(options.uri.toString());
        handler.resolve(
          Response<Object?>(
            requestOptions: options,
            statusCode: 200,
            data: jsonEncode(releaseManifestFixture()),
          ),
        );
      });
      expect(requests, [AppUpdateService.stableManifestUrl]);
      expect(info?.latestVersion, '1.7.11');
      expect(info?.isCurrentVersion, isFalse);
    },
  );
  for (final failure in ['404', 'malformed']) {
    test(
      '$failure falls back to GitHub API without other-platform assets',
      () async {
        final requests = <String>[];
        final info = await checkWith((options, handler) {
          requests.add(options.uri.toString());
          if (options.uri.host != 'api.github.com') {
            if (failure == '404') {
              handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.badResponse,
                  response: Response<Object?>(
                    requestOptions: options,
                    statusCode: 404,
                  ),
                ),
              );
            } else {
              handler.resolve(
                Response<Object?>(
                  requestOptions: options,
                  statusCode: 200,
                  data: '{broken',
                ),
              );
            }
          } else {
            handler.resolve(
              Response<Object?>(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'tag_name': 'v1.7.11',
                  'assets': [
                    {
                      'name': 'kira-v1.7.11-windows-x64-setup.exe',
                      'browser_download_url':
                          'https://github.com/caolib/kira/releases/download/v1.7.11/setup.exe',
                      'size': 1024,
                      'digest': 'sha256:${List.filled(64, 'a').join()}',
                    },
                  ],
                },
              ),
            );
          }
        });
        expect(requests, hasLength(2));
        expect(requests.last, contains('api.github.com'));
        expect(info?.assets.single.sha256, List.filled(64, 'a').join());
      },
    );
  }
  for (final status in [null, 500]) {
    test('connection/HTTP $status failure does not downgrade to API', () async {
      var requests = 0;
      await expectLater(
        checkWith((options, handler) {
          requests++;
          handler.reject(
            DioException(
              requestOptions: options,
              response: status == null
                  ? null
                  : Response<Object?>(
                      requestOptions: options,
                      statusCode: status,
                    ),
              error: 'offline',
            ),
          );
        }),
        throwsA(isA<DioException>()),
      );
      expect(requests, 1);
    });
  }
  test(
    'mirror parsing failure retries next mirror before direct/API',
    () async {
      await UserManager().setUseUpdateMirror(true);
      final requests = <String>[];
      await checkWith((options, handler) {
        requests.add(options.uri.toString());
        handler.resolve(
          Response<Object?>(
            requestOptions: options,
            statusCode: 200,
            data: requests.length == 1
                ? '<html>bad gateway</html>'
                : jsonEncode(releaseManifestFixture()),
          ),
        );
      });
      expect(requests, hasLength(2));
      expect(requests.first, startsWith('https://gh-proxy.org/'));
      expect(requests.last, startsWith('https://ghproxy.net/'));
    },
  );
}
