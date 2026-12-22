import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_transport.dart';
import 'package:kira/api/user/user_api.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/utils/app_storage.dart';
import 'package:kira/utils/data_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

class _FakeAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  Future<ResponseBody> Function(RequestOptions)? respond;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final handler = respond;
    if (handler != null) return handler(options);
    return ResponseBody.fromString(
      jsonEncode({'code': 200, 'results': {}}),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonBody(Map<String, dynamic> body, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _FakeAdapter adapter;
  late UserApi api;

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    await UserManager().init();
    adapter = _FakeAdapter();
    final dio = Dio()..httpClientAdapter = adapter;
    final commentDio = Dio()..httpClientAdapter = adapter;
    api = UserApi(
      ApiTransport(
        dio: dio,
        commentDio: commentDio,
        user: UserManager(),
        cache: DataCache(),
      ),
    );
  });

  tearDown(teardownSecureCredentialStoreForTest);

  group('UserApi.getSecurityQuestions', () {
    test('fetches from hotmanga app API and caches for 6 hours', () async {
      adapter.respond = (_) async => _jsonBody({
        'code': 200,
        'results': [
          {'code': '我的老婆叫什麼？'},
          {'code': '我的基友叫啥？'},
          {'code': ''},
        ],
      });

      final first = await api.getSecurityQuestions();
      expect(first, ['我的老婆叫什麼？', '我的基友叫啥？']);
      expect(adapter.requests, hasLength(1));
      expect(
        adapter.requests.single.uri.path,
        '/api/v3/member/securityquestionall/',
      );
      expect(
        routes.expand((group) => group),
        contains(adapter.requests.single.uri.host),
      );

      // 第二次命中 6 小时缓存，不再发网络请求。
      final second = await api.getSecurityQuestions();
      expect(second, first);
      expect(adapter.requests, hasLength(1));

      // forceRefresh 绕过缓存重新请求。
      final refreshed = await api.getSecurityQuestions(forceRefresh: true);
      expect(refreshed, first);
      expect(adapter.requests, hasLength(2));
    });

    test('does not cache empty question list', () async {
      adapter.respond = (_) async => _jsonBody({'code': 200, 'results': []});

      expect(await api.getSecurityQuestions(), isEmpty);
      expect(
        await AppStorage.cache.get(UserApi.securityQuestionsCacheKey),
        isNull,
      );
    });

    test('uses 6-hour cache TTL constant', () {
      expect(UserApi.securityQuestionsCacheTtl, const Duration(hours: 6));
    });
  });

  group('UserApi.register', () {
    test('posts URL-encoded form payload to /api/v3/register', () async {
      adapter.respond = (_) async => _jsonBody({
        'code': 200,
        'message': '请求成功',
        'results': {
          'user_id': 'u-123',
          'uuid': 'u-123',
          'token': null,
          'nickname': 'new_user',
          'invite_code': '4E9XJ',
        },
      });

      final results = await api.register(
        username: 'new_user',
        password: 'p@ss&word=1',
        question: '我的基友叫啥？',
        answer: 'test ans',
      );

      expect(results['user_id'], 'u-123');
      expect(results['nickname'], 'new_user');
      expect(adapter.requests, hasLength(1));
      final req = adapter.requests.single;
      expect(req.method, 'POST');
      expect(req.uri.path, '/api/v3/register');
      expect(routes.expand((group) => group), contains(req.uri.host));
      expect(req.contentType, contains('application/x-www-form-urlencoded'));

      final form = Uri.splitQueryString(req.data as String);
      expect(form, {
        'username': 'new_user',
        'password': 'p@ss&word=1',
        'mobile': '',
        'region': '',
        'code': '',
        'source': 'Offical',
        'version': '3.0.5',
        'platform': '3',
        'invite_code': '',
        'question': '我的基友叫啥？',
        'answer': 'test ans',
      });
    });

    test('throws DioException on business error code 210', () async {
      adapter.respond = (_) async => _jsonBody({
        'code': 210,
        'message': 'Error: 用戶名已存在.',
        'results': {'detail': 'Error: 用戶名已存在.'},
      });

      await expectLater(
        api.register(
          username: 'taken',
          password: 'password123',
          question: '我的基友叫啥？',
          answer: 'ans',
        ),
        throwsA(
          isA<DioException>().having(
            (e) => e.message,
            'message',
            contains('用戶名已存在'),
          ),
        ),
      );
    });
  });
}
