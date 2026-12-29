import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_transport.dart';
import 'package:kira/api/network/network_api.dart';
import 'package:kira/l10n/app_localizations.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/utils/data_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    await UserManager().init();
  });

  tearDown(teardownSecureCredentialStoreForTest);

  test('network2 merges routes, normalizes and deduplicates in order', () {
    expect(
      NetworkApi.parseCopyApiHosts({
        'code': 200,
        'results': {
          'api': [
            [],
            ['  API.first.test ', 'https://api.second.test:8443/path', null],
            [
              'api.first.test',
              '  ',
              'bad host',
              'https://',
              42,
              {},
              'api.third.test',
            ],
            'api.fourth.test',
          ],
        },
      }),
      [
        'api.first.test',
        'api.second.test:8443',
        'api.third.test',
        'api.fourth.test',
      ],
    );
  });

  test(
    'network2 rejects failed or malformed replies without adding defaults',
    () {
      for (final payload in [
        null,
        {'code': 200},
        {
          'code': 200,
          'results': {
            'api': [
              null,
              [],
              [' ', 'https://'],
            ],
          },
        },
        {
          'code': 500,
          'results': {
            'api': [
              ['unused.test'],
            ],
          },
        },
      ]) {
        expect(NetworkApi.parseCopyApiHosts(payload), isEmpty);
      }
    },
  );

  test('getExtraApiHosts includes copy API, copy web, and hot web hosts', () {
    final user = UserManager();
    final api = NetworkApi(
      ApiTransport(
        dio: Dio(),
        commentDio: Dio(),
        user: user,
        cache: DataCache(),
      ),
    );

    expect(api.getExtraApiHosts(), [
      user.copyApiHost,
      user.copyLoginHost,
      defaultHotWebHost,
    ]);
    expect(defaultHotWebHost, 'manga2026.online');
  });

  test(
    'getExtraApiHostLabel reflects default and custom hot web host',
    () async {
      final user = UserManager();
      final api = NetworkApi(
        ApiTransport(
          dio: Dio(),
          commentDio: Dio(),
          user: user,
          cache: DataCache(),
        ),
      );
      final l10n = await AppLocalizations.delegate.load(const Locale('zh'));

      expect(api.getExtraApiHostLabel(user.copyApiHost, l10n), '拷贝 API 链接');
      expect(api.getExtraApiHostLabel(user.copyLoginHost, l10n), '拷贝链接');
      expect(api.getExtraApiHostLabel(defaultHotWebHost, l10n), '热辣链接');

      await user.addCustomHotWebHost('hot.custom.test');
      await user.setHotWebHost('hot.custom.test');

      expect(api.getExtraApiHosts(), [
        user.copyApiHost,
        user.copyLoginHost,
        'hot.custom.test',
      ]);
      expect(api.getExtraApiHostLabel('hot.custom.test', l10n), '热辣链接');
    },
  );
}
