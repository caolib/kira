import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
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

  group('热辣账号请求逐节点重试', () {
    test('从固定节点开始，六个节点各试一次后抛出最后的错误', () async {
      final fixed = routes.last.last;
      await UserManager().setFixedNodeHost(fixed);
      await UserManager().setNetworkSelectionMode(
        NetworkSelectionMode.fixedNode,
      );
      adapter.respond = (options) async => throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline ${adapter.requests.length}',
      );

      await expectLater(
        api.login('user', 'password'),
        throwsA(
          isA<DioException>().having(
            (e) => e.message,
            'message',
            contains('offline 6'),
          ),
        ),
      );
      final hosts = adapter.requests.map((r) => r.uri.host);
      expect(hosts.first, fixed);
      expect(hosts, unorderedEquals(routes.expand((group) => group)));
      expect(UserManager().fixedNodeHost, fixed);
    });

    test('单节点总耗时达到 10 秒时取消旧请求，下一节点成功即停止', () {
      fakeAsync((clock) {
        adapter.respond = (options) async {
          if (adapter.requests.length == 1) {
            return Completer<ResponseBody>().future;
          }
          return _jsonBody({
            'code': 200,
            'results': {'token': 'ok'},
          });
        };
        Map<String, dynamic>? result;
        api.login('a+b&c', 'password').then((value) => result = value);
        clock.elapse(const Duration(milliseconds: 9999));
        final first = adapter.requests.single;
        expect(first.cancelToken!.isCancelled, isFalse);
        expect(first.uri.path, '/api/v3/login');
        expect(first.connectTimeout, const Duration(seconds: 10));
        expect(first.sendTimeout, const Duration(seconds: 10));
        expect(first.receiveTimeout, const Duration(seconds: 10));
        clock.elapse(const Duration(milliseconds: 1));
        expect(first.cancelToken!.isCancelled, isTrue);
        expect(adapter.requests, hasLength(2));
        final second = adapter.requests.last;
        expect(second.uri.host, isNot(first.uri.host));
        expect(second.data, first.data);
        expect(Uri.splitQueryString(second.data)['username'], 'a+b&c');
        expect(result, {'token': 'ok'});
      });
    });

    test('注册连续超时，直到第六次超时才返回失败', () {
      fakeAsync((clock) {
        adapter.respond = (_) => Completer<ResponseBody>().future;
        Object? failure;
        api
            .register(
              username: 'user',
              password: 'password',
              question: '问题',
              answer: '答案',
            )
            .then<void>(
              (_) => fail('超时不应注册成功'),
              onError: (Object error) {
                failure = error;
              },
            );
        clock.elapse(const Duration(milliseconds: 59999));
        expect(failure, isNull);
        expect(adapter.requests, hasLength(6));
        clock.elapse(const Duration(milliseconds: 1));
        expect(
          failure,
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.receiveTimeout,
          ),
        );
        expect(
          adapter.requests.every((r) => r.cancelToken!.isCancelled),
          isTrue,
        );
      });
    });

    test('网关 503 可切换节点，限流 429 不再重试', () async {
      adapter.respond = (_) async => adapter.requests.length == 1
          ? _jsonBody({'code': 503}, status: 503)
          : ResponseBody.fromString('Too many requests', 429);
      await expectLater(
        api.getSecurityQuestions(forceRefresh: true),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'status',
            429,
          ),
        ),
      );
      expect(adapter.requests, hasLength(2));
    });

    test('切换后收到密码错误立即停止，不尝试剩余节点', () async {
      adapter.respond = (options) async => adapter.requests.length == 1
          ? ResponseBody.fromString('Bad Gateway', 502)
          : _jsonBody({'code': 210, 'message': '密码错误'});
      await expectLater(
        api.login('user', 'wrong'),
        throwsA(
          isA<DioException>().having(
            (e) => e.message,
            'message',
            contains('密码错误'),
          ),
        ),
      );
      expect(adapter.requests, hasLength(2));
    });

    test('安全问题切换节点成功后仍写入缓存', () async {
      adapter.respond = (options) async {
        if (adapter.requests.length == 1) {
          throw DioException.connectionError(
            requestOptions: options,
            reason: 'offline',
          );
        }
        return _jsonBody({
          'code': 200,
          'results': [
            {'code': '问题'},
          ],
        });
      };
      expect(await api.getSecurityQuestions(forceRefresh: true), ['问题']);
      expect(await api.getSecurityQuestions(), ['问题']);
      expect(adapter.requests, hasLength(2));
      expect(adapter.requests.every((r) => r.method == 'GET'), isTrue);
    });

    test('注册跳过错误页，纯文本 JSON 中的业务拒绝不算成功也不重试', () async {
      adapter.respond = (options) async => adapter.requests.length == 1
          ? ResponseBody.fromString('<html>Bad Gateway</html>', 200)
          : ResponseBody.fromString(
              jsonEncode({'code': 210, 'message': '用户名已存在', 'results': {}}),
              200,
            );
      await expectLater(
        api.register(
          username: 'taken',
          password: 'password',
          question: '问题',
          answer: '答案',
        ),
        throwsA(
          isA<DioException>().having(
            (e) => e.message,
            'message',
            contains('用户名已存在'),
          ),
        ),
      );
      expect(adapter.requests, hasLength(2));
      expect(adapter.requests.last.data, adapter.requests.first.data);
    });
  });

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
      expect(adapter.requests, hasLength(1));
    });
  });
}
