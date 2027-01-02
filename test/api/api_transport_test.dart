import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_transport.dart';
import 'package:kira/api/manga/manga_api.dart';
import 'package:kira/api/network/hot_node_selector.dart';
import 'package:kira/api/user/user_api.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/utils/data_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  late Future<ResponseBody> Function(RequestOptions) respond;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _body([int status = 200, int? code]) => ResponseBody.fromString(
  jsonEncode({
    'code': code ?? status,
    'results': {'ok': true},
  }),
  status,
  headers: {
    Headers.contentTypeHeader: ['application/json'],
  },
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final user = UserManager();
  late ApiTransport transport;
  late _Adapter adapter;
  late DateTime now;
  final fixed = hotApiHosts.first;

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    await user.init();
    now = DateTime(2027);
    adapter = _Adapter();
    transport = ApiTransport(
      dio: Dio()..httpClientAdapter = adapter,
      commentDio: Dio(),
      user: user,
      cache: DataCache(),
      now: () => now,
    );
  });
  tearDown(teardownSecureCredentialStoreForTest);

  void prepareTrial() {
    final nodes = transport.nodes;
    nodes.applyProbes(
      {defaultHotApiHost: 80, hotApiHosts.first: 120},
      started: {for (final host in hotApiHosts) host: nodes.begin(host)},
    );
    for (var i = 0; i < 2; i++) {
      nodes.succeeded(nodes.beginRead(HotReadKind.keywords), 1500);
    }
  }

  test('只分配真实只读请求，不重复发包，不试探登录、收藏和账号查询', () async {
    prepareTrial();
    adapter.respond = (_) async => _body();
    final api = MangaApi(transport);
    await UserApi(transport).login('user', 'password');
    await api.toggleCollect('id', collect: true);
    await api.getComicQuery('id');
    await api.getHotKeywords();
    expect(adapter.requests.map((r) => r.uri.host), [
      defaultHotApiHost,
      defaultHotApiHost,
      defaultHotApiHost,
      hotApiHosts.first,
    ]);
    expect(adapter.requests.last.uri.path, '/api/v3/search/key');
    expect(transport.nodes.current, defaultHotApiHost);
  });

  test('试探失败回主节点，沿用原有重试预算和查询参数', () async {
    prepareTrial();
    adapter.respond = (_) async =>
        _body(adapter.requests.length == 1 ? 502 : 200);
    await MangaApi(transport).getHotKeywords();
    expect(adapter.requests.map((r) => r.uri.host), [
      hotApiHosts.first,
      defaultHotApiHost,
    ]);
    expect(adapter.requests.first.uri.query, adapter.requests.last.uri.query);
    expect(transport.nodes.current, defaultHotApiHost);
    expect(transport.nodes.requestHosts(), isNot(contains(hotApiHosts.first)));
  });

  test('试探遇到限流不重放、不惩罚候选，且释放在途试探名额', () async {
    prepareTrial();
    adapter.respond = (_) async => _body(429);
    await expectLater(
      MangaApi(transport).getHotKeywords(),
      throwsA(isA<DioException>()),
    );
    expect(adapter.requests.single.uri.host, hotApiHosts.first);
    expect(transport.nodes.requestHosts(), contains(hotApiHosts.first));
    prepareTrial();
    adapter.respond = (_) async => _body();
    await MangaApi(transport).getHotKeywords();
    expect(adapter.requests.last.uri.host, hotApiHosts.first);
  });

  test('优先固定：故障跨组切换、保持备用、到期再试并恢复，不改用户选择', () async {
    await user.setFixedNodeHost(fixed);
    await user.setNetworkSelectionMode(NetworkSelectionMode.fixedNode);
    expect(transport.nodes.current, fixed);
    adapter.respond = (options) async =>
        _body(adapter.requests.length == 1 ? 503 : 200);
    final result = await transport.get('/detail', params: {'page': 2});
    expect(result['ok'], isTrue);
    expect(adapter.requests.map((r) => r.uri.host), [fixed, defaultHotApiHost]);
    expect(adapter.requests.last.uri.queryParameters['page'], '2');
    expect(transport.nodes.current, defaultHotApiHost);
    await transport.get('/search');
    expect(adapter.requests.last.uri.host, defaultHotApiHost);
    now = now.add(const Duration(seconds: 30));
    await transport.get('/chapter');
    expect(adapter.requests.last.uri.host, fixed);
    expect(transport.nodes.current, fixed);
    await user.init();
    expect(user.fixedNodeHost, fixed);
    expect(user.networkSelectionMode, NetworkSelectionMode.fixedNode);
  });

  test('等待期间用户切换节点，重试采用新选择而不是旧候选顺序', () async {
    final target = hotApiHosts.last;
    adapter.respond = (options) async {
      if (adapter.requests.length == 1) {
        await user.setFixedNodeHost(target);
        await user.setNetworkSelectionMode(NetworkSelectionMode.fixedNode);
        return _body(408);
      }
      return _body();
    };
    await transport.get('/read');
    expect(adapter.requests.map((r) => r.uri.host), [
      defaultHotApiHost,
      target,
    ]);
    expect(transport.nodes.current, target);
  });

  test('失败最多尝试三个不同域名，最后错误原样抛出', () async {
    adapter.respond = (options) async => throw DioException.connectionError(
      requestOptions: options,
      reason: 'offline ${adapter.requests.length}',
    );
    await expectLater(
      transport.get('/read'),
      throwsA(
        isA<DioException>().having(
          (e) => e.message,
          'message',
          contains('offline 3'),
        ),
      ),
    );
    expect(adapter.requests, hasLength(3));
    expect(adapter.requests.map((r) => r.uri.host).toSet(), hasLength(3));
  });

  for (final status in [401, 403, 404, 429, 200]) {
    test('HTTP $status 或业务拒绝不重试、不计入故障', () async {
      adapter.respond = (_) async =>
          _body(status, status == 200 ? 210 : status);
      await expectLater(transport.get('/read'), throwsA(isA<DioException>()));
      expect(adapter.requests, hasLength(1));
      expect(transport.nodes.current, defaultHotApiHost);
    });
  }

  test('调用取消不切换节点', () async {
    adapter.respond = (options) async => throw DioException.requestCancelled(
      requestOptions: options,
      reason: 'stop',
    );
    await expectLater(transport.get('/read'), throwsA(isA<DioException>()));
    expect(adapter.requests, hasLength(1));
    expect(transport.nodes.current, defaultHotApiHost);
  });

  test('收藏、退出、清除历史各只提交一次，后续请求避开故障节点', () async {
    adapter.respond = (_) async => _body(502);
    final api = UserApi(transport);
    await expectLater(
      MangaApi(transport).toggleCollect('id', collect: true),
      throwsA(isA<DioException>()),
    );
    await expectLater(api.logout(), throwsA(isA<DioException>()));
    await expectLater(api.clearBrowseHistory(), throwsA(isA<DioException>()));
    expect(adapter.requests.map((r) => r.method), ['POST', 'POST', 'DELETE']);
    expect(adapter.requests.map((r) => r.uri.host).toSet(), hasLength(3));
  });

  test('每次总超时取消旧请求，30 秒内结束', () {
    fakeAsync((clock) {
      adapter.respond = (_) => Completer<ResponseBody>().future;
      Object? failure;
      transport
          .get('/slow')
          .then<void>(
            (_) => fail('unexpected success'),
            onError: (Object error) {
              failure = error;
            },
          );
      clock.elapse(const Duration(seconds: 10));
      expect(adapter.requests, hasLength(2));
      expect(adapter.requests.first.cancelToken!.isCancelled, isTrue);
      clock.elapse(const Duration(seconds: 20));
      expect(adapter.requests, hasLength(3));
      expect(adapter.requests.every((r) => r.cancelToken!.isCancelled), isTrue);
      expect(failure, isA<DioException>());
    });
  });
}
