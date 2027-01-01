import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/secure_credential_store.dart';
import 'package:kira/models/user_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../account_storage_test_support.dart';
import '../../test_helpers.dart';

const _first = SavedCredential(username: 'first', password: 'first-password');
const _second = SavedCredential(
  username: 'second',
  password: 'second-password',
);
const _slots = ['saved_credentials', 'saved_username', 'saved_password'];
const _opaque = {'future_record': true};
final _platformError = throwsA(
  isA<PlatformException>().having((e) => e.code, 'code', 'injected'),
);
final _writeError = throwsA(
  isA<StateError>().having(
    (e) => e.message,
    'message',
    'Credential preferences write failed',
  ),
);

// 旧记录没有 login_source，回滚时不能用初始化后的列表重新编码。
final _original = jsonEncode([_first.toJson(), _opaque, _second.toJson()]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final user = UserManager();
  late AccountPreferencesPlatform platform;
  var notifications = 0;
  void onChange() => notifications++;

  Future<void> reload() async {
    SharedPreferences.resetStatic();
    SecureCredentialStore.resetInstance();
    await user.init();
    notifications = 0;
  }

  void expectSaved(List<SavedCredential> accounts) {
    expect(
      (user.savedUsername, user.savedPassword),
      (accounts.firstOrNull?.username, accounts.firstOrNull?.password),
    );
    expect(
      user.savedCredentials.map((item) => (item.username, item.password)),
      accounts.map((item) => (item.username, item.password)),
    );
  }

  setUp(() async {
    setupSecureCredentialStoreForTest();
    platform = AccountPreferencesPlatform()..install();
    SecureCredentialStore.resetInstance();
    final store = SecureCredentialStore();
    await store.writeCredentialsRecord(_original);
    await store.writeUsername(_first.username);
    await store.writePassword(_first.password);
    await reload();
    user.addListener(onChange);
  });

  tearDown(() {
    user.removeListener(onChange);
    platform.dispose();
    teardownSecureCredentialStoreForTest();
  });

  for (final slot in _slots) {
    for (final throws in [false, true]) {
      test(
        'remove: $slot failure (throws=$throws) rolls back and allows retry',
        () async {
          final key = '${SecureCredentialStore.preferencePrefix}$slot';
          platform.throwOnFailure = throws;
          platform.failKey = key;
          platform.beforeWrite = (target, value) async {
            if (target == 'flutter.$key') platform.failValue = value;
          };
          await expectLater(
            user.removeSavedCredential(_first.username),
            throws ? _platformError : _writeError,
          );
          expect(platform.failKey, isNull);
          expect(notifications, 0);
          expectSaved([_first, _second]);
          await reload();
          expectSaved([_first, _second]);
          expect(
            await SecureCredentialStore().readCredentialsRecord(),
            _original,
          );

          await user.removeSavedCredential(_first.username);
          expect(notifications, 1);
          expectSaved([_second]);
          await reload();
          expectSaved([_second]);
          final raw = await SecureCredentialStore().readCredentialsRecord();
          expect(jsonDecode(raw!), contains(equals(_opaque)));
        },
      );
    }
  }

  test(
    'legacy cleanup failure does not publish or leave partial writes',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_credentials', '[]');
      await prefs.setString('saved_username', 'old');
      await prefs.setStringList('saved_password', ['old-password']);
      final before = Map.of(platform.values);
      platform.failRemoveKey = 'saved_password';
      platform.throwOnFailure = true;
      await expectLater(
        user.removeSavedCredential(_first.username),
        _platformError,
      );
      expect(platform.failRemoveKey, isNull);
      expect(notifications, 0);
      expectSaved([_first, _second]);
      expect(platform.values, before);

      await user.removeSavedCredential(_first.username);
      expect(notifications, 1);
      for (final key in _slots) {
        expect(platform.values, isNot(contains('flutter.$key')));
      }
      await reload();
      expectSaved([_second]);
    },
  );

  test(
    'a rollback error neither masks the write error nor skips other slots',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_username', 'old');
      platform.failRemoveKey = 'saved_password';
      var rollbackFailed = false;
      platform.beforeWrite = (key, value) async {
        if (key == 'flutter.saved_username' && value == 'old') {
          rollbackFailed = true;
          throw PlatformException(code: 'rollback');
        }
      };
      await expectLater(
        user.removeSavedCredential(_first.username),
        _writeError,
      );
      expect(rollbackFailed, isTrue);
      expect(notifications, 0);
      expectSaved([_first, _second]);
      await reload();
      expectSaved([_first, _second]);
      expect(await SecureCredentialStore().readCredentialsRecord(), _original);
    },
  );

  test(
    'removing the last account restores deleted slots on failure, then clears them on retry',
    () async {
      await user.removeSavedCredential(_first.username);
      expect(notifications, 1);
      await reload();
      expectSaved([_second]);
      platform.failRemoveKey = 'secure_mirror_saved_password';
      await expectLater(
        user.removeSavedCredential(_second.username),
        throwsStateError,
      );
      expect(platform.failRemoveKey, isNull);
      expect(notifications, 0);
      expectSaved([_second]);
      await reload();
      expectSaved([_second]);

      await user.removeSavedCredential(_second.username);
      expect(notifications, 1);
      expectSaved([]);
      await reload();
      expectSaved([]);
      expect(await SecureCredentialStore().readCredentialsRecord(), '[]');
    },
  );
}
