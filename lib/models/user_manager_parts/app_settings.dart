part of '../user_manager.dart';

extension UserManagerAppSettingsPart on UserManager {
  Future<void> setUpdateCheckFrequency(UpdateCheckFrequency frequency) async {
    await _writeUpdatePreference(
      (prefs) =>
          prefs.setString(UserManager._keyUpdateCheckFrequency, frequency.name),
    );
    _updateCheckFrequency = frequency;
    _notifyListeners();
  }

  Future<void> recordUpdateCheckSuccess(String channel, {DateTime? at}) async {
    final milliseconds = (at ?? DateTime.now()).millisecondsSinceEpoch;
    await _writeUpdatePreference(
      (prefs) => prefs.setInt(
        '${UserManager._keyUpdateLastSuccessPrefix}$channel',
        milliseconds,
      ),
    );
    _updateLastSuccess[channel] = milliseconds;
  }

  Future<void> _writeUpdatePreference(
    Future<bool> Function(SharedPreferences prefs) write,
  ) async {
    final prefs = await AppStorage.sharedPreferences();
    try {
      if (!await write(prefs)) {
        throw StateError('Failed to save update preference');
      }
    } catch (error, stack) {
      await AppLogger.instance.recordWarning(
        error,
        stackTrace: stack,
        source: 'user_manager.update_settings',
      );
      // The plugin updates its memory cache even when the platform write fails.
      await prefs.reload();
      rethrow;
    }
  }

  Future<void> setSkippedUpdateVersion(String? version) async {
    _skippedUpdateVersion = version;
    final prefs = await SharedPreferences.getInstance();
    if (version == null || version.isEmpty) {
      await prefs.remove(UserManager._keySkippedUpdateVersion);
    } else {
      await prefs.setString(UserManager._keySkippedUpdateVersion, version);
    }
    _notifyListeners();
  }

  Future<void> setUpdateMirrorPrefix(String value) async {
    final normalized = UserManager.normalizeUpdateMirrorPrefix(value);
    if (_updateMirrorPrefix == normalized) return;

    _updateMirrorPrefix = normalized;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(UserManager._keyUpdateMirrorPrefix, normalized);
    _notifyListeners();
  }

  /// 添加自定义镜像源。地址先规范化（去空白 + 补尾斜杠），与内置项或已有
  /// 自定义项重复时返回 false 且不改动任何状态。
  Future<bool> addCustomUpdateMirrorPrefix(String value) async {
    final prefix = UserManager.normalizeUpdateMirrorPrefix(value);
    if (UserManager.updateMirrorPrefixOptions.contains(prefix) ||
        _customUpdateMirrorPrefixes.contains(prefix)) {
      return false;
    }

    _customUpdateMirrorPrefixes = [..._customUpdateMirrorPrefixes, prefix];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      UserManager._keyUpdateMirrorCustomPrefixes,
      _customUpdateMirrorPrefixes,
    );
    _notifyListeners();
    return true;
  }

  /// 删除自定义镜像源。若删的是当前启用项，回落到内置默认。
  /// 已启用的自定义项因此不会被删除后又复活。
  Future<void> removeCustomUpdateMirrorPrefix(String prefix) async {
    final normalized = UserManager.normalizeUpdateMirrorPrefix(prefix);
    if (!_customUpdateMirrorPrefixes.contains(normalized)) return;

    _customUpdateMirrorPrefixes = _customUpdateMirrorPrefixes
        .where((e) => e != normalized)
        .toList(growable: true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      UserManager._keyUpdateMirrorCustomPrefixes,
      _customUpdateMirrorPrefixes,
    );
    if (_updateMirrorPrefix == normalized) {
      _updateMirrorPrefix = UserManager.defaultUpdateMirrorPrefix;
      await prefs.setString(
        UserManager._keyUpdateMirrorPrefix,
        _updateMirrorPrefix,
      );
    }
    _notifyListeners();
  }

  Future<void> setUpdateChannel(String value) async {
    final next = value == 'beta' ? 'beta' : 'stable';
    if (_updateChannel == next) return;
    _updateChannel = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(UserManager._keyUpdateChannel, next);
    _notifyListeners();
  }

  Future<void> setUseUpdateMirror(bool value) async {
    if (_useUpdateMirror == value) return;
    _useUpdateMirror = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(UserManager._keyUseUpdateMirror, value);
    _notifyListeners();
  }

  Future<void> setDisclaimerAccepted(bool accepted) async {
    _disclaimerAccepted = accepted;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(UserManager._keyDisclaimerAccepted, accepted);
    _notifyListeners();
  }

  Future<void> setApiRoute(int route) => network.setApiRoute(route);

  Future<void> setNetworkSelectionMode(NetworkSelectionMode mode) async {
    await network.setSelectionMode(mode);
    _notifyListeners();
  }

  Future<void> setFixedNodeHost(String? host) async {
    await network.setFixedNodeHost(host);
    _notifyListeners();
  }

  Future<void> setNetworkProxyMode(NetworkProxyMode mode) =>
      network.setProxyMode(mode);

  Future<void> setManualProxy({
    required String host,
    required int port,
    required NetworkProxyType type,
    bool enable = true,
  }) => network.setManualProxy(
    host: host,
    port: port,
    type: type,
    enable: enable,
  );

  Future<void> setRemoteNoticeEnabled(bool enabled) async {
    if (_remoteNoticeEnabled == enabled) return;
    _remoteNoticeEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(UserManager._keyRemoteNoticeEnabled, enabled);
    _notifyListeners();
  }

  Future<void> setLocale(String locale) async {
    if (_locale == locale) return;
    _locale = locale;
    final prefs = await SharedPreferences.getInstance();
    if (locale.isEmpty) {
      await prefs.remove(UserManager._keyLocale);
    } else {
      await prefs.setString(UserManager._keyLocale, locale);
    }
    _notifyListeners();
  }

  Future<void> setBannerVisible(bool visible) =>
      theme.setBannerVisible(visible);

  Future<void> setMangaHomeSource(String source) async {
    if (_mangaHomeSource == source) return;
    _mangaHomeSource = source;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(UserManager._keyMangaHomeSource, source);
    _notifyListeners();
  }

  /// 「发现」页的数据源与首页独立：在发现页切源不改变首页。
  Future<void> setDiscoverSource(String source) async {
    if (_discoverSource == source) return;
    _discoverSource = source;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(UserManager._keyDiscoverSource, source);
    _notifyListeners();
  }

  /// 记住搜索页停留的标签，下次冷启动直接回到这一页。
  ///
  /// 不调 [_notifyListeners]：这个值只被 [SearchPage] 初次建
  /// [TabController] 时读一次，切 tab 时通知全体监听者重建没有意义。
  Future<void> setSearchTabIndex(int index) async {
    final next = index.clamp(0, 1);
    if (_searchTabIndex == next) return;
    _searchTabIndex = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(UserManager._keySearchTabIndex, next);
  }

  Future<void> setCopyApiHost(String value) async {
    final normalized = UserManager.normalizeCopyApiHost(value);
    if (_copyApiHost == normalized) return;

    _copyApiHost = normalized;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(UserManager._keyCopyApiHost, normalized);
    _notifyListeners();
  }

  /// 候选列表可重新获取，只进缓存。当前生效的地址仍由 setCopyApiHost 保存。
  Future<void> cacheCopyApiHosts(List<String> hosts) async {
    if (hosts.isEmpty) return;
    _copyApiHostChoices = List.unmodifiable(hosts);
    _notifyListeners();
    try {
      await AppStorage.cache.put(UserManager._copyApiHostsCacheKey, hosts);
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'copy_api_hosts.write',
        ),
      );
    }
  }

  Future<void> setCopyLoginHost(String value) async {
    final normalized = UserManager.normalizeCopyLoginHost(value);
    if (_copyLoginHost == normalized) return;

    _copyLoginHost = normalized;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(UserManager._keyCopyLoginHost, normalized);
    _notifyListeners();
  }

  Future<void> _persistCustomCopyLoginHosts(SharedPreferences prefs) =>
      prefs.setStringList(
        UserManager._keyCustomCopyLoginHosts,
        _customCopyLoginHosts,
      );

  /// 添加自定义登录域名（不做合法性校验，由用户自己负责）。
  /// 空值或与现有条目重复（含内置）返回 false。
  Future<bool> addCustomCopyLoginHost(String value) async {
    final host = value.trim();
    if (host.isEmpty ||
        deprecatedCopyLoginHosts.contains(host) ||
        copyLoginHostChoices.contains(host)) {
      return false;
    }

    _customCopyLoginHosts = [..._customCopyLoginHosts, host];
    final prefs = await SharedPreferences.getInstance();
    await _persistCustomCopyLoginHosts(prefs);
    _notifyListeners();
    return true;
  }

  /// 删除自定义登录域名。若删的是当前启用域名，回落到内置默认。
  Future<void> removeCustomCopyLoginHost(String host) async {
    if (!_customCopyLoginHosts.contains(host)) return;

    _customCopyLoginHosts = _customCopyLoginHosts
        .where((e) => e != host)
        .toList(growable: true);
    final prefs = await SharedPreferences.getInstance();
    await _persistCustomCopyLoginHosts(prefs);
    if (_copyLoginHost == host) {
      _copyLoginHost = defaultCopyLoginHost;
      await prefs.setString(
        UserManager._keyCopyLoginHost,
        defaultCopyLoginHost,
      );
    }
    _notifyListeners();
  }

  /// 修改自定义登录域名（不做合法性校验，由用户自己负责）。
  /// 新值为空或与现有条目重复（含内置）返回 false；
  /// 若旧值是当前启用域名，修改后同步切换到新值。
  Future<bool> updateCustomCopyLoginHost(String oldHost, String next) async {
    if (!_customCopyLoginHosts.contains(oldHost)) return false;
    final host = next.trim();
    if (host.isEmpty || deprecatedCopyLoginHosts.contains(host)) return false;
    if (host == oldHost) return true;
    if (copyLoginHostChoices.where((e) => e != oldHost).contains(host)) {
      return false;
    }

    _customCopyLoginHosts = [
      for (final h in _customCopyLoginHosts)
        if (h == oldHost) host else h,
    ];
    final prefs = await SharedPreferences.getInstance();
    await _persistCustomCopyLoginHosts(prefs);
    if (_copyLoginHost == oldHost) {
      _copyLoginHost = host;
      await prefs.setString(UserManager._keyCopyLoginHost, host);
    }
    _notifyListeners();
    return true;
  }

  Future<void> setHotWebHost(String value) async {
    final normalized = UserManager.normalizeHotWebHost(value);
    if (_hotWebHost == normalized) return;

    _hotWebHost = normalized;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(UserManager._keyHotWebHost, normalized);
    _notifyListeners();
  }

  Future<void> _persistCustomHotWebHosts(SharedPreferences prefs) => prefs
      .setStringList(UserManager._keyCustomHotWebHosts, _customHotWebHosts);

  /// 添加自定义热辣网页域名（不做合法性校验，由用户自己负责）。
  /// 空值或与现有条目重复（含内置）返回 false。
  Future<bool> addCustomHotWebHost(String value) async {
    final host = value.trim();
    if (host.isEmpty || hotWebHostChoices.contains(host)) return false;

    _customHotWebHosts = [..._customHotWebHosts, host];
    final prefs = await SharedPreferences.getInstance();
    await _persistCustomHotWebHosts(prefs);
    _notifyListeners();
    return true;
  }

  /// 删除自定义热辣网页域名。若删的是当前启用域名，回落到内置默认。
  Future<void> removeCustomHotWebHost(String host) async {
    if (!_customHotWebHosts.contains(host)) return;

    _customHotWebHosts = _customHotWebHosts
        .where((e) => e != host)
        .toList(growable: true);
    final prefs = await SharedPreferences.getInstance();
    await _persistCustomHotWebHosts(prefs);
    if (_hotWebHost == host) {
      _hotWebHost = defaultHotWebHost;
      await prefs.setString(UserManager._keyHotWebHost, defaultHotWebHost);
    }
    _notifyListeners();
  }

  /// 修改自定义热辣网页域名。新值为空或与现有条目重复（含内置）返回 false；
  /// 若旧值是当前启用域名，修改后同步切换到新值。
  Future<bool> updateCustomHotWebHost(String oldHost, String next) async {
    if (!_customHotWebHosts.contains(oldHost)) return false;
    final host = next.trim();
    if (host.isEmpty) return false;
    if (host == oldHost) return true;
    if (hotWebHostChoices.where((e) => e != oldHost).contains(host)) {
      return false;
    }

    _customHotWebHosts = [
      for (final h in _customHotWebHosts)
        if (h == oldHost) host else h,
    ];
    final prefs = await SharedPreferences.getInstance();
    await _persistCustomHotWebHosts(prefs);
    if (_hotWebHost == oldHost) {
      _hotWebHost = host;
      await prefs.setString(UserManager._keyHotWebHost, host);
    }
    _notifyListeners();
    return true;
  }

  Future<void> setCopyAppVersion(String value) async {
    final normalized = UserManager.normalizeCopyAppVersion(value);
    if (_copyAppVersion == normalized) return;

    _copyAppVersion = normalized;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(UserManager._keyCopyAppVersion, normalized);
    _notifyListeners();
  }

  Future<void> setCopyVersionCode(String value) async {
    final normalized = UserManager.normalizeCopyVersionCode(value);
    if (_copyVersionCode == normalized) return;

    _copyVersionCode = normalized;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(UserManager._keyCopyVersionCode, normalized);
    _notifyListeners();
  }

  Future<void> setCopyAutoUpdate(bool enabled) async {
    if (_copyAutoUpdate == enabled) return;
    _copyAutoUpdate = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(UserManager._keyCopyAutoUpdate, enabled);
    _notifyListeners();
  }

  /// 记录「本次启动已尝试自动更新 COPY 高级设置」，内部调用。
  Future<void> markCopySettingsUpdated() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _copySettingsUpdatedAt = now;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(UserManager._keyCopySettingsUpdatedAt, now);
    _notifyListeners();
  }

  Future<void> setCopyHomeSectionCollapsed(String key, bool collapsed) async {
    if (_copyHomeSectionCollapsed[key] == collapsed) return;
    _copyHomeSectionCollapsed = {..._copyHomeSectionCollapsed, key: collapsed};
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      UserManager._keyCopyHomeSectionCollapsed,
      jsonEncode(_copyHomeSectionCollapsed),
    );
  }
}
