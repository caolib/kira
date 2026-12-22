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

      expect(api.getExtraApiHostLabel(user.copyApiHost, l10n), '拷贝节点');
      expect(api.getExtraApiHostLabel(user.copyLoginHost, l10n), '拷贝网页');
      expect(api.getExtraApiHostLabel(defaultHotWebHost, l10n), '热辣网页');

      await user.addCustomHotWebHost('hot.custom.test');
      await user.setHotWebHost('hot.custom.test');

      expect(api.getExtraApiHosts(), [
        user.copyApiHost,
        user.copyLoginHost,
        'hot.custom.test',
      ]);
      expect(api.getExtraApiHostLabel('hot.custom.test', l10n), '热辣网页');
    },
  );
}
