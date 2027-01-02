import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../models/user_manager.dart';
import '../utils/app_dio.dart';
import '../utils/app_logger.dart';
import '../utils/data_cache.dart';
import '../utils/network_error.dart';
import 'network/hot_node_selector.dart';

export 'network_defaults.dart';

/// Shared HTTP transport used by all API service classes.
/// Wraps the Dio instances and provides common request methods.
class ApiTransport {
  final Dio dio;
  final Dio commentDio;
  final UserManager user;
  final DataCache cache;

  final HotNodeSelector nodes;
  // 手动管理 cookie: host → {name: value}
  final Map<String, Map<String, String>> _cookies = {};

  ApiTransport({
    required this.dio,
    required this.commentDio,
    required this.user,
    required this.cache,
    DateTime Function()? now,
  }) : nodes = HotNodeSelector(user.network, now: now) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.headers.addAll({
            'Accept': 'application/json',
            'Content-Encoding': 'gzip, compress, br',
            'platform': '3',
            'User-Agent':
                'Mozilla/5.0 (Linux; Android 15; 23113RKC6C Build/AQ3A.240812.002; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/131.0.6778.200 Mobile Safari/537.36',
            'webp': '1',
            'version': '2024.04.28',
            'X-Requested-With': 'com.manga2020.app',
          });

          // 动态注入 token
          final token = user.token;
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Token $token';
          }

          // 注入已保存的 cookie
          final hostCookies = _cookies[options.uri.host];
          if (hostCookies != null && hostCookies.isNotEmpty) {
            options.headers['Cookie'] = hostCookies.entries
                .map((e) => '${e.key}=${e.value}')
                .join('; ');
          }

          handler.next(options);
        },
        onResponse: (response, handler) {
          // 宽松解析 set-cookie，避免 Dart 严格解析报错
          final setCookies = response.headers['set-cookie'];
          if (setCookies != null) {
            final host = response.requestOptions.uri.host;
            _cookies.putIfAbsent(host, () => {});
            for (final raw in setCookies) {
              final nameValue = raw.split(';').first.trim();
              final eqIdx = nameValue.indexOf('=');
              if (eqIdx > 0) {
                final name = nameValue.substring(0, eqIdx);
                final value = nameValue.substring(eqIdx + 1);
                if (value.isEmpty || value == '""') {
                  _cookies[host]!.remove(name);
                } else {
                  _cookies[host]![name] = value;
                }
              }
            }
          }
          // 业务错误码（如 210 账号密码错误）视为请求失败
          return rejectIfBusinessError(response, handler);
        },
        onError: (error, handler) {
          // 令牌过期不再自动重登：重登依赖本地保存的账号密码，密码一旦轮换
          // 或服务端风控就会静默失败，用户看到的是「一直登录不上又不说原因」。
          // 统一交给调用方弹「登录已过期」，让用户重新登录一次。
          handler.next(error);
        },
      ),
    );
    AppDio.attachCommonInterceptors(dio, source: 'api', enableRateLimit: false);

    // 评论接口走独立的 commentDio（自带一套浏览器请求头），但错误语义必须
    // 与主 dio 一致：否则服务端返回 HTTP 200 + 业务错误码时不会抛出可处理的
    // 网络异常，而是在调用点解析 results 时崩溃。
    commentDio.interceptors.add(
      InterceptorsWrapper(onResponse: rejectIfBusinessError),
    );
  }

  /// 把业务错误码（HTTP 200 但 `code != 200`）转成 [DioException]。
  ///
  /// 两个 Dio 实例共用，确保调用方只需处理一种失败形态。
  static void rejectIfBusinessError(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    final data = response.data;
    if (data is Map) {
      final code = data['code'];
      if (code != null && code != 200) {
        final results = data['results'];
        final message = code.toString() == '210'
            ? jsonEncode(data)
            : data['message']?.toString() ??
                  (results is Map ? results['detail']?.toString() : null) ??
                  'Request failed (code: $code)';
        // callFollowingErrorInterceptor: 让后续错误拦截器（统一网络日志）
        // 也能看到这次业务失败，否则 200 + 业务错误码的请求完全不留痕。
        return handler.reject(
          DioException(
            requestOptions: response.requestOptions,
            response: response,
            message: message,
            error: message,
            type: DioExceptionType.badResponse,
          ),
          true,
        );
      }
    }
    handler.next(response);
  }

  static const _attemptTimeout = Duration(seconds: 10);
  static const _readBudget = Duration(seconds: 30);

  static bool _nodeFailure(DioException error) {
    if (CancelToken.isCancel(error) || NetworkError.isRateLimited(error)) {
      return false;
    }
    final status = error.response?.statusCode;
    if (status != null) {
      if (status != 408 && (status < 500 || status >= 600)) return false;
      final data = error.response?.data;
      final code = data is Map ? data['code'] : null;
      return code == null || code == status || code == 200;
    }
    return switch (error.type) {
      DioExceptionType.connectionError ||
      DioExceptionType.connectionTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.sendTimeout => true,
      _ => false,
    };
  }

  /// 一次逻辑请求只走一层重试。账号接口保留独立的响应校验和六节点上限。
  Future<T> requestHot<T>(
    String path, {
    required T Function(Response<dynamic>) decode,
    Map<String, dynamic>? params,
    Dio? client,
    String method = 'GET',
    String? form,
    bool Function(DioException)? accountRetry,
    HotReadKind? kind,
  }) async {
    final account = accountRetry != null;
    final read = method == 'GET';
    final total = Stopwatch()..start();
    final tried = <String>{};
    String? nextHost() {
      if (!account &&
          (tried.length >= (read ? 3 : 1) || total.elapsed >= _readBudget)) {
        return null;
      }
      // 上一次请求等待期间，测速、并发请求或手动选点都可能改变顺序。
      return nodes
          .requestHosts(includeCooling: account)
          .where((host) => !tried.contains(host))
          .firstOrNull;
    }

    var nextAttempt = read && !account && client == null && kind != null
        ? nodes.beginRead(kind)
        : nodes.begin(nextHost()!);
    while (true) {
      final attempt = nextAttempt;
      final host = attempt.host;
      tried.add(host);
      final watch = Stopwatch()..start();
      try {
        final remaining = _readBudget - total.elapsed;
        final response = await _sendHot(
          client ?? dio,
          'https://$host$path',
          method,
          params,
          form,
          timeout: account
              ? _attemptTimeout
              : read
              ? (remaining < _attemptTimeout ? remaining : _attemptTimeout)
              : null,
          account: account,
        );
        final result = decode(response);
        nodes.succeeded(attempt, watch.elapsedMilliseconds);
        return result;
      } on DioException catch (error) {
        if (!(accountRetry ?? _nodeFailure)(error)) rethrow;
        nodes.failed(attempt, api: error.response != null);
        final next = nextHost();
        if (next == null) rethrow;
        nextAttempt = nodes.begin(next);
      } on FormatException catch (error, stack) {
        if (!account) rethrow;
        nodes.failed(attempt, api: true);
        final next = nextHost();
        if (next == null) rethrow;
        nextAttempt = nodes.begin(next);
        unawaited(
          AppLogger.instance.recordWarning(
            error,
            stackTrace: stack,
            source: 'api.hot_route',
          ),
        );
      } finally {
        // 取消或业务拒绝也必须释放试探名额，不计入节点故障。
        nodes.finish(attempt);
      }
    }
  }

  // Dio 的各阶段独立计时，额外限制单节点总耗时。普通写操作保留原超时。
  Future<Response<dynamic>> _sendHot(
    Dio client,
    String url,
    String method,
    Map<String, dynamic>? params,
    String? form, {
    required Duration? timeout,
    required bool account,
  }) {
    final token = CancelToken();
    final request = client.request<dynamic>(
      url,
      queryParameters: params,
      data: form,
      cancelToken: token,
      options: Options(
        method: method,
        contentType: method == 'GET'
            ? null
            : account
            ? 'application/x-www-form-urlencoded;charset=utf-8'
            : 'application/x-www-form-urlencoded',
        connectTimeout: timeout,
        sendTimeout: timeout,
        receiveTimeout: timeout,
      ),
    );
    if (timeout == null) return request;
    return request.timeout(
      timeout,
      onTimeout: () {
        token.cancel();
        final error = DioException.receiveTimeout(
          timeout: timeout,
          requestOptions: token.requestOptions!,
        );
        unawaited(
          NetworkError.recordDioException(error, source: 'api.hot_timeout'),
        );
        throw error;
      },
    );
  }

  Future<void> write(String path, {String method = 'POST', String? form}) =>
      requestHot<void>(path, method: method, form: form, decode: (_) {});

  Options browserRequestOptions(
    String host, {
    String secFetchSite = 'same-site',
    String? contentType,
    Map<String, dynamic>? headers,
  }) {
    return Options(
      contentType: contentType,
      headers: {
        'Host': host,
        'origin': 'https://${user.copyLoginHost}',
        'referer': 'https://${user.copyLoginHost}/',
        'sec-fetch-site': secFetchSite,
        ...?headers,
      },
    );
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? params,
    HotReadKind? kind,
  }) => requestHot(
    path,
    kind: kind,
    params: params,
    decode: (response) => response.data['results'],
  );

  void clearCookies() {
    _cookies.clear();
  }
}
