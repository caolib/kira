import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

import '../../l10n/app_localizations.dart';
import '../../models/user_manager.dart';
import '../../utils/app_dio.dart';
import '../../utils/json_helpers.dart';
import '../../utils/network_error.dart';
import '../../utils/network_proxy.dart';
import '../api_transport.dart';
import '../copy_settings_remote.dart';

class NetworkApi {
  final ApiTransport _t;

  NetworkApi(this._t);

  // ── 线路延迟测试 ──

  /// 获取指定线路的所有 host
  List<String> getRouteHosts(int routeIndex) => routes[routeIndex];

  /// 预览下一次请求将使用的热辣 API 节点（与实际请求同一选择逻辑，
  /// 但不推进轮询序号），登录页状态卡展示用。
  String previewRouteHost() => _t.previewNextHost();

  /// 获取线路以外的固定 host（COPY API / 拷贝网页 / 热辣网页），去重后用于
  /// 延迟测试展示。
  List<String> getExtraApiHosts() {
    final hosts = <String>[];
    for (final host in <String>[
      _t.user.copyApiHost,
      _t.user.copyLoginHost,
      _t.user.hotWebHost,
    ]) {
      if (!hosts.contains(host)) hosts.add(host);
    }
    return hosts;
  }

  /// 获取固定 host 在诊断结果中的展示名称。
  String getExtraApiHostLabel(String host, AppLocalizations l10n) {
    if (host == _t.user.copyApiHost || host == defaultCopyApiHost) {
      return l10n.networkCopyApiHost;
    }
    if (host == _t.user.hotWebHost || host == defaultHotWebHost) {
      return l10n.networkHotWebHost;
    }
    return l10n.networkCopyLoginHost;
  }

  /// 测试指定线路所有 host 的延迟，返回 {host: 毫秒数，超时为 null}
  ///
  /// 遵循应用代理设置：测得的是「按当前网络设置实际到达该节点的延迟」，
  /// 与 API 实际请求路径一致，避免代理用户被直连测速误导。
  Future<Map<String, int?>> testRouteLatency(
    int routeIndex, {
    void Function(String host, int? latency)? onHostResult,
  }) async {
    final results = await testHostsConnectivity(
      getRouteHosts(routeIndex),
      onHostResult: onHostResult,
    );

    for (final entry in results.entries) {
      _t.recordNodeProbe(entry.key, entry.value);
    }

    return results;
  }

  /// 测试固定 API / Web host 的延迟，仅用于诊断展示，不参与线路权重。
  ///
  /// 同样遵循应用代理设置（见 [testHostsConnectivity]）。
  Future<Map<String, int?>> testExtraApiLatency({
    void Function(String host, int? latency)? onHostResult,
  }) {
    return testHostsConnectivity(
      getExtraApiHosts(),
      onHostResult: onHostResult,
    );
  }

  /// 测试给定 host 列表的连通延迟（所有诊断测速共用），不涉及业务请求。
  ///
  /// 通过 [HttpClient] 建立连接，遵循应用代理设置（系统/手动/直连）——
  /// 代理模式下先完成 CONNECT 隧道再做 TLS 握手，测得的是「按当前网络
  /// 设置实际到达该 host 的延迟」，与 API 实际请求路径一致；直连测速
  /// 会误导开了代理的用户（浏览器能打开官网、诊断却显示超时）。
  /// `openUrl` 在连接建立后完成，随即 `abort`，不发送任何请求。
  Future<Map<String, int?>> testHostsConnectivity(
    List<String> hosts, {
    void Function(String host, int? latency)? onHostResult,
  }) async {
    final results = <String, int?>{};
    await Future.wait(
      hosts.map((host) async {
        int? latency;
        final client = NetworkProxy.createHttpClient(
          connectionTimeout: const Duration(seconds: 3),
        );
        try {
          final sw = Stopwatch()..start();
          // openUrl 在连接建立（含代理隧道与 TLS 握手）后完成；
          // 随即 abort，不发送任何请求，测得纯连通耗时。
          final request = await client.openUrl(
            'HEAD',
            Uri.parse('https://$host'),
          );
          sw.stop();
          latency = sw.elapsedMilliseconds;
          request.abort();
        } catch (_) {
          latency = null;
        } finally {
          client.close(force: true);
        }
        results[host] = latency;
        onHostResult?.call(host, latency);
      }),
    );
    return results;
  }

  /// 两个版本字段由 notice 维护，独立于 API 地址的发现接口。
  Future<CopyVersions?> fetchCopyVersions() =>
      CopySettingsRemote().fetchVersions();

  /// network2 按线路分组返回 API 地址，保持原顺序并合并重复项。
  static List<String> parseCopyApiHosts(Object? data) {
    if (data is! Map<String, dynamic> || jsonInt(data, 'code') != 200) {
      return const [];
    }
    final routes = jsonList(jsonMap(data, 'results'), 'api');
    final hosts = <String>{};
    for (final route in routes) {
      for (final value in route is List ? route : [route]) {
        if (value is! String) continue;
        final host = UserManager.tryNormalizeCopyApiHost(value);
        if (host != null) hosts.add(host);
      }
    }
    return hosts.toList(growable: false);
  }

  Future<List<String>> fetchCopyApiHosts() async {
    final version = _t.user.copyAppVersion;
    final dio = AppDio.create(
      source: 'copy_api',
      options: BaseOptions(
        validateStatus: (_) => true,
        headers: {
          'User-Agent': 'COPY/$version',
          'Accept': 'application/json',
          'source': 'copyApp',
          'platform': '3',
          'version': version,
        },
      ),
    );
    try {
      final resp = await dio.get(
        'https://${_t.user.copyApiHost}/api/v3/system/network2',
        queryParameters: {'platform': 3},
      );
      final body = resp.data;
      final data = body is String && body.isNotEmpty ? jsonDecode(body) : body;
      final hosts = parseCopyApiHosts(data);
      if (hosts.isNotEmpty) return hosts;
      final message = data is Map
          ? (data['message']?.toString() ?? 'Failed to fetch COPY API host')
          : 'Failed to fetch COPY API host';
      NetworkError.throwBadResponse(
        response: resp,
        message: message,
        source: 'copy_api',
      );
    } finally {
      dio.close();
    }
  }
}
