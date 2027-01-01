import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/saved_credential.dart' show SavedCredentialMetadata;
import 'package:kira/models/user_manager.dart' show SavedCredential;

void main() {
  test(
    'legacy fields are coerced but token and account id require strings',
    () {
      final credential = SavedCredential.fromJson({
        'username': 123,
        'password': null,
        'token': 456,
        'login_source': 'unknown',
        'user_id': 789,
        'account_id': 42,
      });

      expect(credential.source, 'hotmanga');
      expect(credential.toJson(), {
        'username': 123.toString(),
        'password': '',
        'login_source': 'unknown',
        'user_id': '789',
      });
    },
  );

  test('copyWith keeps unknown fields unless explicitly replaced', () {
    final credential = SavedCredential.fromJson({
      'username': 'reader',
      'password': 'old',
      'account_id': '  local:a  ',
      'future': {'version': 2},
    });
    final edited = credential.copyWith(password: 'new');
    expect(edited.toJson(), {
      'username': 'reader',
      'password': 'new',
      'account_id': 'local:a',
      'future': {'version': 2},
    });
    expect(edited.copyWith(extraFields: const {}).toJson(), {
      'username': 'reader',
      'password': 'new',
      'account_id': 'local:a',
    });
  });

  test('reconciliation cannot mutate caller-supplied extra fields', () {
    final fields = <String, dynamic>{'future': 2};
    final credential = SavedCredential(
      username: 'reader',
      password: '',
      extraFields: fields,
    );

    expect(() => credential.extraFields.clear(), throwsUnsupportedError);
    expect(fields, {'future': 2});
  });

  test('anonymous credentials need a COPY handle and a nonblank token', () {
    const credential = SavedCredential(
      username: ' ',
      password: '',
      loginSource: 'copy',
      token: '10013',
      accountId: 'local:a',
    );
    expect(credential.hasIdentity, isFalse);
    expect(credential.hasAccountKey, isTrue);
    expect(credential.copyWith(token: ' ').hasAccountKey, isFalse);
    expect(credential.copyWith(accountId: ' ').hasAccountKey, isFalse);
    expect(credential.copyWith(loginSource: 'hotmanga').hasAccountKey, isFalse);
  });

  test('account matches respect source and prefer nonempty login names', () {
    const credential = SavedCredential(
      username: 'reader',
      password: '',
      loginSource: 'copy',
      userId: '42',
    );
    expect(credential.sameAccount(credential.copyWith(username: '')), isTrue);
    expect(
      credential.sameAccount(credential.copyWith(username: 'other')),
      isFalse,
    );
    expect(
      credential.sameAccount(credential.copyWith(loginSource: 'hotmanga')),
      isFalse,
    );
  });
}
