part of '../network_page.dart';

extension _NetworkActions on _NetworkPageState {
  Color _latencyTone(double avg, ColorScheme cs) {
    if (avg <= 800) return AppStatusColors.successOf(context);
    if (avg <= 2000) return AppStatusColors.warningOf(context);
    return AppStatusColors.danger(cs);
  }

  double? _averageLatency(Map<String, int?>? results) =>
      NetworkLatencyTester.averageLatency(results);

  String _latencyHostKey(int index, String host) => '$index|$host';

  bool _isLatencyPending(int index, String host) {
    return _pendingLatencyHosts.contains(_latencyHostKey(index, host));
  }

  // ─────────────────────────────────────────────────────────────────────
  // 操作逻辑
  // ─────────────────────────────────────────────────────────────────────

  Future<void> _setSelectionMode(NetworkSelectionMode mode) async {
    if (mode == NetworkSelectionMode.fixedNode && _user.fixedNodeHost == null) {
      await _user.setFixedNodeHost(ApiClient().network.getRouteHosts(0).first);
    }
    await _user.setNetworkSelectionMode(mode);
  }

  Future<void> _testLatency() async {
    if (_manualLatencyTest) return;
    _setState(() {
      _manualLatencyTest = true;
      _testingLatency = true;
      _latencyResults[-1] = {
        for (final host in _networkApi.getExtraApiHosts()) host: null,
      };
      _pendingLatencyHosts.addAll(
        _networkApi.getExtraApiHosts().map((host) => _latencyHostKey(-1, host)),
      );
    });
    try {
      await Future.wait([
        _latencyTester.testAndSelect(),
        _networkApi
            .testExtraApiLatency(
              onHostResult: (host, latency) {
                if (!mounted) return;
                _setState(() {
                  _latencyResults[-1]?[host] = latency;
                  _pendingLatencyHosts.remove(_latencyHostKey(-1, host));
                });
              },
            )
            .then((result) {
              if (mounted) _setState(() => _latencyResults[-1] = result);
            }),
      ]);
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'network.test',
        ),
      );
      if (!mounted) return;
      _showToast(
        AppLocalizations.of(
          context,
        )!.networkSpeedTestFailedDetail(NetworkError.message(error)),
        isError: true,
      );
    } finally {
      if (mounted) {
        _setState(() {
          _manualLatencyTest = false;
          _pendingLatencyHosts.removeWhere((key) => key.startsWith('-1|'));
          _syncLatencyResults();
        });
      }
    }
  }

  Future<void> _refreshSystemProxy() async {
    _setState(() => _refreshingSystemProxy = true);
    final proxy = await NetworkProxy.refreshSystemProxy();
    if (!mounted) return;
    _setState(() => _refreshingSystemProxy = false);
    final l10n = AppLocalizations.of(context)!;
    _showToast(
      proxy == null
          ? l10n.networkNoSystemProxyDetected
          : l10n.networkSystemProxyDetected(proxy.label),
    );
  }

  Future<void> _setProxyMode(NetworkProxyMode mode) async {
    await _user.setNetworkProxyMode(mode);
    if (!mounted) return;
    _setState(() {});
  }

  Future<void> _setCopyLoginHost(String host) async {
    if (host == _user.copyLoginHost) return;
    await _user.setCopyLoginHost(host);
    if (!mounted) return;
    _resetLatencyResults();
  }

  Future<void> _setHotWebHost(String host) async {
    if (host == _user.hotWebHost) return;
    await _user.setHotWebHost(host);
    if (!mounted) return;
    _resetLatencyResults();
  }

  // 切换/删除/修改网页域名后，延迟结果里旧 host 的条目已失效，统一清空。
  void _resetLatencyResults() {
    _setState(() {
      _latencyResults = {};
      _pendingLatencyHosts = {};
    });
  }

  Future<void> _addCustomWebHost({
    required TextEditingController controller,
    required Future<bool> Function(String) add,
    required VoidCallback onAdded,
  }) async {
    final value = controller.text.trim();
    final ok = await add(value);
    if (!mounted) return;
    if (!ok) {
      _showToast(
        AppLocalizations.of(context)!.networkCopyLoginDomainDuplicate,
        isError: true,
      );
      return;
    }
    FocusScope.of(context).unfocus();
    controller.clear();
    onAdded();
    unawaited(_testLoginHostLatency([value]));
  }

  Future<void> _addCustomLoginHost() => _addCustomWebHost(
    controller: _customLoginHostController,
    add: _user.addCustomCopyLoginHost,
    onAdded: () => _setState(() => _addingLoginHost = false),
  );

  Future<void> _addCustomHotWebHost() => _addCustomWebHost(
    controller: _customHotWebHostController,
    add: _user.addCustomHotWebHost,
    onAdded: () => _setState(() => _addingHotWebHost = false),
  );

  Future<void> _removeCustomWebHost({
    required String host,
    required String Function() current,
    required Future<void> Function(String) remove,
  }) async {
    final wasCurrent = current() == host;
    await remove(host);
    if (!mounted) return;
    _clearWebHostLatency(host);
    if (wasCurrent) _resetLatencyResults();
  }

  Future<void> _removeCustomLoginHost(String host) => _removeCustomWebHost(
    host: host,
    current: () => _user.copyLoginHost,
    remove: _user.removeCustomCopyLoginHost,
  );

  Future<void> _removeCustomHotWebHost(String host) => _removeCustomWebHost(
    host: host,
    current: () => _user.hotWebHost,
    remove: _user.removeCustomHotWebHost,
  );

  Future<String?> _showEditWebHostDialog(String host) {
    final l10n = AppLocalizations.of(context)!;
    var editedHost = host;
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.networkCopyLoginDomainEditTitle),
        content: TextFormField(
          initialValue: host,
          onChanged: (value) => editedHost = value,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (value) => Navigator.pop(ctx, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancelButton),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, editedHost),
            child: Text(l10n.commentSettingsSaveButton),
          ),
        ],
      ),
    );
  }

  Future<void> _editCustomWebHost({
    required String host,
    required String Function() current,
    required Future<bool> Function(String, String) update,
  }) async {
    final result = await _showEditWebHostDialog(host);
    if (result == null || !mounted) return;

    final wasCurrent = current() == host;
    final ok = await update(host, result);
    if (!mounted) return;
    if (!ok) {
      _showToast(
        AppLocalizations.of(context)!.networkCopyLoginDomainDuplicate,
        isError: true,
      );
      return;
    }
    _clearWebHostLatency(host);
    if (wasCurrent) _resetLatencyResults();
    unawaited(_testLoginHostLatency([result.trim()]));
  }

  Future<void> _editCustomLoginHost(String host) => _editCustomWebHost(
    host: host,
    current: () => _user.copyLoginHost,
    update: _user.updateCustomCopyLoginHost,
  );

  Future<void> _editCustomHotWebHost(String host) => _editCustomWebHost(
    host: host,
    current: () => _user.hotWebHost,
    update: _user.updateCustomHotWebHost,
  );

  void _clearWebHostLatency(String host) {
    _setState(() {
      _loginHostLatency.remove(host);
      _pendingLoginHosts.remove(host);
    });
  }

  /// 测试拷贝网页域名与热辣网页域名连通性（展开高级设置、新增/修改域名时触发）。
  /// [hosts] 缺省为当前全部可选域名（去重）。
  Future<void> _testLoginHostLatency([List<String>? hosts]) async {
    final targets =
        hosts ??
        <String>{
          ..._user.copyLoginHostChoices,
          ..._user.hotWebHostChoices,
        }.toList();
    if (targets.isEmpty) return;

    _setState(() => _pendingLoginHosts.addAll(targets));
    await _networkApi.testHostsConnectivity(
      targets,
      onHostResult: (host, latency) {
        if (!mounted) return;
        _setState(() {
          _loginHostLatency[host] = latency;
          _pendingLoginHosts.remove(host);
        });
      },
    );
    if (!mounted) return;
    _setState(() => _pendingLoginHosts.removeAll(targets));
  }

  Future<void> _saveCopyAdvancedSettings({bool reset = false}) async {
    final host = reset
        ? defaultCopyApiHost
        : UserManager.normalizeCopyApiHost(_copyApiHostController.text);
    final version = reset
        ? defaultCopyAppVersion
        : UserManager.normalizeCopyAppVersion(_copyAppVersionController.text);
    final versionCode = reset
        ? defaultCopyVersionCode
        : UserManager.normalizeCopyVersionCode(_copyVersionCodeController.text);
    final hostChanged = host != _user.copyApiHost;

    _copyApiHostController.text = host;
    _copyAppVersionController.text = version;
    _copyVersionCodeController.text = versionCode;

    await _user.setCopyApiHost(host);
    await _user.setCopyAppVersion(version);
    await _user.setCopyVersionCode(versionCode);
    if (!mounted) return;

    if (hostChanged) _resetLatencyResults();
    final l10n = AppLocalizations.of(context)!;
    _showToast(
      reset ? l10n.networkCopyAdvancedReset : l10n.networkCopyAdvancedSaved,
    );
  }

  Future<void> _autoFillCopySettings() async {
    if (_autoFillingCopySettings) return;

    _setState(() => _autoFillingCopySettings = true);

    final l10n = AppLocalizations.of(context)!;
    try {
      // 两个来源独立填入草稿，单项失败时仍可保存另一项。
      final results = await Future.wait([
        _fillCopyHosts(),
        _fillCopyVersions(),
      ]);
      if (!mounted) return;
      if (results.contains(false)) {
        _showToast(l10n.networkCopyFillIncomplete, isError: true);
        return;
      }
      _showToast(
        l10n.networkCopyAutoFilled(
          _copyApiHostController.text,
          _copyAppVersionController.text,
        ),
      );
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'copy_settings.fill',
        ),
      );
      if (!mounted) return;
      _showToast(
        l10n.networkAutoFillFailed(NetworkError.message(e, l10n: l10n)),
        isError: true,
      );
    } finally {
      if (mounted) {
        _setState(() => _autoFillingCopySettings = false);
      }
    }
  }

  Future<bool> _fillCopyHosts() async {
    final hosts = await _networkApi.fetchCopyApiHosts();
    if (!mounted || hosts.isEmpty) return false;
    final current = UserManager.tryNormalizeCopyApiHost(
      _copyApiHostController.text,
    );
    _copyApiHostController.text = hosts.contains(current)
        ? current!
        : hosts.first;
    await _user.cacheCopyApiHosts(hosts);
    return true;
  }

  Future<bool> _fillCopyVersions() async {
    final versions = await _networkApi.fetchCopyVersions();
    if (!mounted || versions == null) return false;
    if (versions.versionName case final name?) {
      _copyAppVersionController.text = name;
    }
    if (versions.versionCode case final code?) {
      _copyVersionCodeController.text = code;
    }
    return versions.versionName != null && versions.versionCode != null;
  }

  Future<void> _saveManualProxy() async {
    final proxy = NetworkProxy.parseManualProxy(
      host: _proxyAddressController.text,
      port: '',
      type: _manualProxyType,
    );
    if (proxy == null) {
      _showToast(
        AppLocalizations.of(context)!.networkInvalidProxyAddress,
        isError: true,
      );
      return;
    }

    _proxyAddressController.text = proxy.host.contains(':')
        ? '[${proxy.host}]:${proxy.port}'
        : '${proxy.host}:${proxy.port}';
    _manualProxyType = proxy.type;

    await _user.setManualProxy(
      host: proxy.host,
      port: proxy.port,
      type: proxy.type,
    );
    if (!mounted) return;
    _setState(() {});
    _showToast(AppLocalizations.of(context)!.networkProxyEnabled(proxy.label));
  }

  void _showToast(String message, {bool isError = false}) {
    if (!mounted) return;
    showToast(context, message, isError: isError);
  }
}
