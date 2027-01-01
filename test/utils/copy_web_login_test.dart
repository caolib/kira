import 'package:flutter_test/flutter_test.dart';
import 'package:kira/utils/copy_web_login.dart';

void main() {
  group('parseCopyWebStorage', () {
    test('separate token and profile keys do not establish identity', () {
      final credentials = parseCopyWebStorage({
        'ls': {
          'token': '20088',
          'userInfo':
              '{"user_id":"storage-id","username":"storage-user","nickname":"昵称","avatar":"user/cover/avatar.png"}',
        },
        'ss': <String, Object>{},
      });
      expect(credentials?.token, '20088');
      expect(credentials?.userId, isEmpty);
      expect(credentials?.username, isEmpty);
      expect(credentials?.nickname, isEmpty);
      expect(credentials?.avatar, isEmpty);
      expect(credentials?.profileBoundToToken, isFalse);
    });

    test('raw storage fields are not one authentication object', () {
      final credentials = parseCopyWebStorage({
        'ls': {
          'token': '67890',
          'user_id': 'old-id',
          'username': 'old-user',
          'nickname': 'old-name',
          'avatar': 'old-avatar',
        },
      });
      expect(credentials?.token, '67890');
      expect(credentials?.userId, isEmpty);
      expect(credentials?.username, isEmpty);
      expect(credentials?.nickname, isEmpty);
      expect(credentials?.avatar, isEmpty);
      expect(credentials?.profileBoundToToken, isFalse);
    });

    test('accepts profile fields in the same JSON object as the token', () {
      final credentials = parseCopyWebStorage({
        'ls': {
          'auth':
              '{"token":"20088","user_id":"storage-id","username":"storage-user","nickname":"昵称","avatar":"user/cover/avatar.png"}',
        },
      });
      expect(credentials?.token, '20088');
      expect(credentials?.userId, 'storage-id');
      expect(credentials?.username, 'storage-user');
      expect(credentials?.nickname, '昵称');
      expect(credentials?.avatar, 'user/cover/avatar.png');
      expect(credentials?.profileBoundToToken, isTrue);
    });

    test('h5 localStorage uses userid, not user_id', () {
      // 官网 h5 站写的是 localStorage["user"] = {"token":..,"userid":..}
      // （无下划线）。漏掉这个键名会丢掉唯一身份，同一账号每次登录（官网
      // 每次轮换 token）都被当成新账号，账号中心就堆出重复卡片。
      final credentials = parseCopyWebStorage({
        'ls': {'user': '{"token":"20047","userid":"h5-user-id"}'},
        'ss': {'init': 'true'},
      });
      expect(credentials?.token, '20047');
      expect(credentials?.userId, 'h5-user-id');
      expect(credentials?.profileBoundToToken, isTrue);
    });

    test('accepts profile nested inside its token authentication object', () {
      final credentials = parseCopyWebStorage({
        'ss': {
          'auth':
              '{"token":"20088","profile":{"user_id":"storage-id","username":"storage-user"}}',
        },
      });
      expect(credentials?.token, '20088');
      expect(credentials?.userId, 'storage-id');
      expect(credentials?.username, 'storage-user');
      expect(credentials?.profileBoundToToken, isTrue);
    });

    test('a profile sibling outside the token object is not associated', () {
      final credentials = parseCopyWebStorage({
        'ls': {
          'state': {
            'auth': {'token': '67890'},
            'profile': {'user_id': 'old-id'},
          },
        },
      });
      expect(credentials?.token, '67890');
      expect(credentials?.userId, isEmpty);
      expect(credentials?.profileBoundToToken, isFalse);
    });

    test('arbitrary hex storage values are not treated as account tokens', () {
      expect(
        parseCopyWebStorage({
          'ls': {'password_hash': '0123456789abcdef0123456789abcdef'},
        }),
        isNull,
      );
    });

    test('does not borrow a conflicting token account from the same scope', () {
      final credentials = parseCopyWebStorage({
        'ls': {
          'token': '20098',
          'userInfo': {
            'token': '20097',
            'user_id': 'id-a',
            'username': 'user-a',
            'nickname': 'name-a',
            'avatar': 'avatar-a',
          },
        },
      });
      expect(credentials?.token, '20098');
      expect(credentials?.userId, isEmpty);
      expect(credentials?.username, isEmpty);
      expect(credentials?.nickname, isEmpty);
      expect(credentials?.avatar, isEmpty);
    });

    test('skips conflicting JSON subtrees and accepts matching token profiles', () {
      final credentials = parseCopyWebStorage({
        'ls': {
          'token': '"20098"',
          'old':
              '{"token":"20097","profile":{"user_id":"id-a","nickname":"name-a"}}',
          'current':
              '[{"token":"20098","profile":{"user_id":"id-b","nickname":"name-b"}}]',
        },
      });
      expect(credentials?.token, '20098');
      expect(credentials?.userId, 'id-b');
      expect(credentials?.nickname, 'name-b');
    });

    test('rejects conflicting account subtrees below an auth object', () {
      final credentials = parseCopyWebStorage({
        'ls': {
          'auth': {
            'token': '20098',
            'old': {
              'token': '20097',
              'profile': {'user_id': 'id-a'},
            },
          },
        },
      });
      expect(credentials?.token, '20098');
      expect(credentials?.userId, isEmpty);
      expect(credentials?.profileBoundToToken, isFalse);
    });

    test('matching token selects a bound profile from the matching scope', () {
      final credentials = parseCopyWebStorage({
        'ls': {'auth': '{"token":"20071","user_id":"old-id"}'},
        'ss': {'auth': '{"token":"67890","user_id":"new-id"}'},
      }, matchingToken: '67890');
      expect(credentials?.token, '67890');
      expect(credentials?.userId, 'new-id');
      expect(credentials?.profileBoundToToken, isTrue);
    });

    test('matching token cannot fabricate a candidate from bare profile', () {
      expect(
        parseCopyWebStorage({
          'ls': {'profile': '{"user_id":"old-id"}'},
        }, matchingToken: '67890'),
        isNull,
      );
    });

    test('a scope with a conflicting current token is skipped', () {
      expect(
        parseCopyWebStorage({
          'ls': {
            'token': '20071',
            'auth': '{"token":"67890","user_id":"new-id"}',
          },
        }, matchingToken: '67890'),
        isNull,
      );
    });

    test('token-only JSON remains a login candidate', () {
      final credentials = parseCopyWebStorage({
        'ls': {'auth': '{"token":"67890"}'},
      });
      expect(credentials?.token, '67890');
      expect(credentials?.userId, isEmpty);
      expect(credentials?.username, isEmpty);
      expect(credentials?.profileBoundToToken, isFalse);
    });

    test('does not borrow an identity from a different storage scope', () {
      final credentials = parseCopyWebStorage({
        'ls': {'token': '20104'},
        'ss': {'user_id': 'other-id'},
      });
      expect(credentials?.token, '20104');
      expect(credentials?.userId, isEmpty);
    });
  });

  group('parseCopyWebCookies', () {
    test('解析拷贝官网完整 cookie', () {
      final credentials = parseCopyWebCookies({
        'webp': '1',
        '_ga': 'GA1.1.000000000.0000000000',
        'name': '%E6%B5%8B%E8%AF%95%E7%94%A8%E6%88%B7',
        'token': '20094',
        'user_id': '00000000-0000-0000-0000-000000000001',
        'avatar':
            '"user/cover/00000000000000000000000000000001/0000000000.jpg"',
        'email': '""',
        'csrftoken': '20092',
        'sessionid': '20093',
      });

      expect(credentials, isNotNull);
      expect(credentials!.token, '20094');
      expect(credentials.userId, '00000000-0000-0000-0000-000000000001');
      expect(credentials.nickname, '测试用户');
      expect(credentials.profileBoundToToken, isFalse);
      expect(
        credentials.avatar,
        'user/cover/00000000000000000000000000000001/0000000000.jpg',
      );
    });

    test('缺少 token 时返回 null（未登录）', () {
      expect(parseCopyWebCookies({'webp': '1', '_ga': 'x'}), isNull);
      expect(parseCopyWebCookies({}), isNull);
    });

    test('token 为空字符串时返回 null', () {
      expect(parseCopyWebCookies({'token': ''}), isNull);
      expect(parseCopyWebCookies({'token': '""'}), isNull);
    });

    test('可选字段缺失时回退为空字符串', () {
      final credentials = parseCopyWebCookies({'token': 'abc'});

      expect(credentials, isNotNull);
      expect(credentials!.token, 'abc');
      expect(credentials.userId, '');
      expect(credentials.nickname, '');
      expect(credentials.avatar, '');
    });

    test('name 非法编码时不影响 token 解析', () {
      final credentials = parseCopyWebCookies({
        'token': 'abc',
        'name': '%E4%B8%AD%', // 截断的编码
      });

      expect(credentials, isNotNull);
      expect(credentials!.token, 'abc');
      expect(credentials.nickname, '');
    });

    test('带引号的 token 会去引号', () {
      final credentials = parseCopyWebCookies({'token': '"20015"'});

      expect(credentials, isNotNull);
      expect(credentials!.token, '20015');
    });
  });

  group('登录表单密码', () {
    test('用户名一致时允许写入', () {
      expect(
        canApplyLoginForm(
          accountUsername: 'user-a',
          accountNickname: 'nick-a',
          formUsername: 'user-a',
          password: 'pass-a',
        ),
        isTrue,
      );
    });

    test('官网 cookie 只有昵称时按昵称匹配', () {
      // 拷贝官网把登录名写进 cookie 的 name 字段，本机存成昵称。
      expect(
        canApplyLoginForm(
          accountUsername: '',
          accountNickname: 'user-a',
          formUsername: 'user-a',
          password: 'pass-a',
        ),
        isTrue,
      );
    });

    test('用户名和昵称都对不上时不写入', () {
      expect(
        canApplyLoginForm(
          accountUsername: 'user-a',
          accountNickname: 'nick-a',
          formUsername: 'wrong-user',
          password: 'pass-a',
        ),
        isFalse,
      );
      // 空用户名 + 空昵称同样不匹配，避免把密码写到任意账号上。
      expect(
        canApplyLoginForm(
          accountUsername: '',
          accountNickname: '',
          formUsername: 'user-a',
          password: 'pass-a',
        ),
        isFalse,
      );
    });

    test('密码或用户名缺失时不写入', () {
      expect(
        canApplyLoginForm(
          accountUsername: 'user-a',
          accountNickname: '',
          formUsername: 'user-a',
          password: '',
        ),
        isFalse,
      );
      expect(
        canApplyLoginForm(
          accountUsername: 'user-a',
          accountNickname: '',
          formUsername: '   ',
          password: 'pass-a',
        ),
        isFalse,
      );
    });
  });
}
