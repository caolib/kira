import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_transport.dart';
import 'package:kira/api/user/user_api.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/pages/register_page.dart';
import 'package:kira/utils/data_cache.dart';
import 'package:kira/widgets/login_node_status.dart';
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
    return _json({'code': 200, 'results': {}});
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Map<String, dynamic> body, {int status = 200}) {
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
  late UserApi userApi;

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    await UserManager().init();
    LoginNodeStatusCard.probeOverride = (hosts, {onHostResult}) async {
      final results = <String, int?>{for (final host in hosts) host: 120};
      for (final entry in results.entries) {
        onHostResult?.call(entry.key, entry.value);
      }
      return results;
    };
    adapter = _FakeAdapter();
    final dio = Dio()..httpClientAdapter = adapter;
    final commentDio = Dio()..httpClientAdapter = adapter;
    userApi = UserApi(
      ApiTransport(
        dio: dio,
        commentDio: commentDio,
        user: UserManager(),
        cache: DataCache(),
      ),
    );
  });

  tearDown(() {
    LoginNodeStatusCard.probeOverride = null;
    teardownSecureCredentialStoreForTest();
  });

  Future<void> pumpRegister(WidgetTester tester) async {
    await tester.pumpWidget(
      wrapWithApp(RegisterPage(userApi: userApi), wrapInScaffold: false),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('loads security questions and falls back when API fails', (
    tester,
  ) async {
    adapter.respond = (options) async {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    };

    await pumpRegister(tester);

    expect(adapter.requests, hasLength(6));
    expect(find.byType(LoginNodeStatusCard), findsOneWidget);
    expect(find.text('我的老婆叫什麼？'), findsOneWidget);
    expect(find.text('用于找回密码的密保，随意填写并记住即可'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(4));
  });

  testWidgets('validates required fields and password mismatch', (
    tester,
  ) async {
    adapter.respond = (_) async => _json({
      'code': 200,
      'results': [
        {'code': '我的基友叫啥？'},
      ],
    });

    await pumpRegister(tester);

    final registerButton = find.widgetWithText(FilledButton, '注册');
    await tester.ensureVisible(registerButton);
    await tester.tap(registerButton);
    await tester.pump();
    expect(find.text('请填写完整注册信息'), findsOneWidget);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'new_user');
    await tester.enterText(fields.at(1), 'pass1234');
    await tester.enterText(fields.at(2), 'different');
    await tester.enterText(fields.at(3), 'ans');

    await tester.ensureVisible(registerButton);
    await tester.tap(registerButton);
    await tester.pump();
    expect(find.text('两次输入的密码不一致'), findsOneWidget);
    expect(
      adapter.requests.where((r) => r.uri.path == '/api/v3/register'),
      isEmpty,
    );
  });

  testWidgets('submits register and returns RegisterPrefill on success', (
    tester,
  ) async {
    adapter.respond = (options) async {
      if (options.uri.path == '/api/v3/member/securityquestionall/') {
        return _json({
          'code': 200,
          'results': [
            {'code': '我的基友叫啥？'},
          ],
        });
      }
      return _json({
        'code': 200,
        'results': {'user_id': 'uid-1', 'token': null},
      });
    };

    RegisterPrefill? popped;
    await tester.pumpWidget(
      wrapWithApp(
        Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () async {
                popped = await Navigator.of(context).push<RegisterPrefill>(
                  MaterialPageRoute(
                    builder: (_) => RegisterPage(userApi: userApi),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
        wrapInScaffold: false,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'new_user');
    await tester.enterText(fields.at(1), 'pass1234');
    await tester.enterText(fields.at(2), 'pass1234');
    await tester.enterText(fields.at(3), 'my_ans');

    await tester.tap(find.widgetWithText(FilledButton, '注册'));
    await tester.pumpAndSettle();

    expect(popped, isNotNull);
    expect(popped!.username, 'new_user');
    expect(popped!.password, 'pass1234');
  });

  testWidgets('displays upstream error message when register fails', (
    tester,
  ) async {
    adapter.respond = (options) async {
      if (options.uri.path == '/api/v3/member/securityquestionall/') {
        return _json({
          'code': 200,
          'results': [
            {'code': '我的基友叫啥？'},
          ],
        });
      }
      return _json({
        'code': 210,
        'message': 'Error: 用戶名已存在.',
        'results': {'detail': 'Error: 用戶名已存在.'},
      });
    };

    await pumpRegister(tester);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'taken_user');
    await tester.enterText(fields.at(1), 'pass1234');
    await tester.enterText(fields.at(2), 'pass1234');
    await tester.enterText(fields.at(3), 'my_ans');

    await tester.tap(find.widgetWithText(FilledButton, '注册'));
    await tester.pumpAndSettle();

    expect(find.textContaining('用戶名已存在'), findsOneWidget);
  });
}
