import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_preferences.dart';
import 'package:kira/models/copy_account_store.dart';
import 'package:kira/models/secure_credential_store.dart';
import 'package:kira/models/user_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account_storage_test_support.dart';

const _accountA = SavedCredential(
  username: 'account-a',
  password: 'password-a',
  token: '20097',
  loginSource: 'hotmanga',
  userId: 'id-a',
  nickname: 'name-a',
  avatar: 'avatar-a',
);
const _accountB = SavedCredential(
  username: 'account-b',
  password: 'password-b',
  token: '20098',
  loginSource: 'copy',
  userId: 'id-b',
  nickname: 'name-b',
  avatar: 'avatar-b',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final user = UserManager();
  late FailingAccountSecureStore secure;
  late AccountPreferencesPlatform platform;
  late SharedBackupPreferences backend;
  const secureChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );
  final secureCalls = <MethodCall>[];

  setUp(() async {
    secureCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureChannel, (call) async {
          secureCalls.add(call);
          throw PlatformException(code: 'unexpected_secure_storage_call');
        });
    platform = AccountPreferencesPlatform()..install();
    secure = FailingAccountSecureStore();
    SecureCredentialStore.setInstance(secure);
    backend = SharedBackupPreferences(secure: secure);
    user.resumeAccountMutationsAfterRestore();
    await user.init();
    await user.switchToCredential(_accountB);
    await user.switchToCredential(_accountA);
    await user.copyAccount.saveSession(
      const CopyAccountSession(token: '20068', userId: 'novel-id'),
    );
  });

  tearDown(() {
    user.resumeAccountMutationsAfterRestore();
    platform.dispose();
    SecureCredentialStore.resetInstance();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureChannel, null);
    expect(secureCalls, isEmpty, reason: 'Credentials must only use prefs');
  });

  test(
    'comic selection reuses transaction without switching novel account',
    () async {
      final copyRecord = await secure.readCopyAccountRecord();
      expect(
        await user.switchToCredential(_accountB.copyWith(password: '')),
        isTrue,
      );
      expect(user.token, '20098');
      expect(user.userId, 'id-b');
      expect(user.savedPassword, 'password-b');
      expect(user.savedCredentials.last.token, '20097');
      expect(user.copyToken, '20068');
      expect(await secure.readCopyAccountRecord(), copyRecord);
      await user.init();
      expect(user.token, '20098');
      expect(user.userId, 'id-b');
      expect(user.copyToken, '20068');
    },
  );

  for (final failure in ['secure-token', 'profile-false', 'profile-throw']) {
    test(
      '$failure after partial writes restores both backends and memory',
      () async {
        final before = await backend.readAll();
        final copyRecord = await secure.readCopyAccountRecord();
        var notifications = 0;
        void changed() => notifications++;
        user.addListener(changed);
        addTearDown(() => user.removeListener(changed));
        if (failure == 'secure-token') {
          secure.failKey = 'user_token';
          secure.failValue = '20098';
        } else {
          platform.failKey = 'user_nickname';
          platform.failValue = 'name-b';
          platform.throwOnFailure = failure == 'profile-throw';
        }
        await expectLater(
          user.switchToCredential(_accountB),
          throwsA(isA<CopyAccountStorageException>()),
        );
        expect(notifications, 0);
        expect(user.token, '20097');
        expect(user.userId, 'id-a');
        expect(user.savedPassword, 'password-a');
        expect(await backend.readAll(), before);
        expect(await secure.readCopyAccountRecord(), copyRecord);
        await (await SharedPreferences.getInstance()).reload();
        await user.init();
        expect(user.token, '20097');
        expect(user.userId, 'id-a');
        expect(user.nickname, 'name-a');
        expect(user.copyToken, '20068');
      },
    );
  }

  for (final failure in ['token', 'profile', 'copy-record']) {
    for (final throwsOnFailure in [false, true]) {
      test(
        'default prefs $failure failure (throws=$throwsOnFailure) rolls back login',
        () async {
          SecureCredentialStore.resetInstance();
          await user.init();
          await user.switchToCredential(_accountB);
          await user.switchToCredential(_accountA);
          await user.copyAccount.saveSession(
            const CopyAccountSession(token: '20068', userId: 'novel-id'),
          );
          // 漫画账号为空时登录才会接管主账号，也才会写主账号的令牌/资料，
          // 这正是这三个失败注入点要覆盖的提交路径。
          await user.logout();
          final before = Map.of(platform.values);
          var notifications = 0;
          void changed() => notifications++;
          user.addListener(changed);
          addTearDown(() => user.removeListener(changed));
          platform.throwOnFailure = throwsOnFailure;
          if (failure == 'token') {
            platform.failKey = 'secure_mirror_user_token';
            platform.failValue = _accountB.token;
          } else if (failure == 'profile') {
            platform.failKey = 'user_nickname';
            platform.failValue = _accountB.nickname;
          } else {
            final next = user.copyAccount.resolveSession(
              CopyAccountSession(
                token: _accountB.token!,
                userId: _accountB.userId!,
                username: _accountB.username,
                nickname: _accountB.nickname!,
                avatar: _accountB.avatar!,
              ),
            );
            platform.failKey = 'secure_mirror_copy_account_v1';
            platform.failValue = jsonEncode({
              'migrationHandled': true,
              // 轻小说已选中，登录只入库不接管，写回的仍是原 activeId。
              'activeId': user.copyAccount.activeId,
              'accounts': [
                next.toJson(),
                ...user.copyAccount.accounts.map((item) => item.toJson()),
              ],
            });
          }
          await expectLater(
            user.authenticateAndLogin(
              source: 'copy',
              authenticate: () async => _accountB.toJson(),
            ),
            throwsA(isA<CopyAccountStorageException>()),
          );
          expect(
            platform.failKey,
            isNull,
            reason: 'The intended write must fail',
          );
          expect(notifications, 0);
          expect(user.token, isNull);
          expect(user.copyToken, '20068');
          expect(platform.values, before);
          SharedPreferences.resetStatic();
          SecureCredentialStore.resetInstance();
          await user.init();
          expect(user.token, isNull);
          // logout 只清主账号身份，自动重登的账密槽位保持不变。
          expect(user.savedPassword, _accountA.password);
          expect(user.copyToken, '20068');
        },
      );
    }
  }

  test(
    'init waits for a superseded login rollback before reading accounts',
    () async {
      final started = Completer<void>();
      final release = Completer<void>();
      secure.beforeWrite = (key, value) async {
        if (key == 'user_token' && value == '20098') {
          started.complete();
          await release.future;
        }
      };
      final switching = user.switchToCredential(_accountB);
      await started.future;
      final initializing = user.init();
      release.complete();
      expect(await switching, isFalse);
      await initializing;
      expect(user.token, _accountA.token);
      expect(user.userId, _accountA.userId);
      expect(await secure.readToken(), _accountA.token);
      expect(user.copyToken, '20068');
    },
  );

  test('backup snapshot waits for all account writes', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    secure.beforeWrite = (key, value) async {
      if (key == 'user_token' && value == '20098') {
        started.complete();
        await release.future;
      }
    };
    final switching = user.switchToCredential(_accountB);
    await started.future;
    var captured = false;
    final snapshot = backend.readAll().then((value) {
      captured = true;
      return value;
    });
    await Future<void>.delayed(Duration.zero);
    expect(captured, isFalse);
    release.complete();
    expect(await switching, isTrue);
    final values = await snapshot;
    expect(values['user_token'], '20098');
    expect(values['user_id'], 'id-b');
  });

  test('newer comic selection wins while an older commit is blocked', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    secure.beforeWrite = (key, value) async {
      if (key == 'user_token' && value == '20098') {
        started.complete();
        await release.future;
      }
    };
    final older = user.switchToCredential(_accountB);
    await started.future;
    final newer = user.switchToCredential(_accountA);
    release.complete();
    expect(await older, isFalse);
    expect(await newer, isTrue);
    expect(await secure.readToken(), '20097');
    expect(user.userId, 'id-a');
    expect(user.copyToken, '20068');
  });

  test('restore pause rejects new account writes until resumed', () async {
    await user.pauseAccountMutationsForRestore();
    await expectLater(
      user.switchToCredential(_accountB),
      throwsA(isA<CopyAccountStorageException>()),
    );
    expect(await secure.readToken(), '20097');
    user.resumeAccountMutationsAfterRestore();
    expect(await user.switchToCredential(_accountB), isTrue);
  });
}
