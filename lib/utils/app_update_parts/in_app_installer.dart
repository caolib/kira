part of '../app_update.dart';

/// Native bridge + downloader for in-app APK self-update (Android only).
/// Downloads the release APK to the app cache dir and asks the system
/// PackageInstaller to install it. Non-Android platforms throw on use;
/// callers gate the UI behind `Platform.isAndroid`.
class ApkInstaller {
  static const _channel = MethodChannel('io.github.caolib.kira/install_apk');

  /// Downloads [url] into the temp cache as [fileName], reporting progress.
  /// Returns the absolute path of the downloaded file.
  static Future<String> downloadToCache(
    String url,
    String fileName, {
    void Function(int received, int total)? onProgress,
  }) async {
    final dir = await getTemporaryDirectory();
    final savePath = '${dir.path}/$fileName';
    final file = File(savePath);
    if (await file.exists()) {
      await file.delete();
    }
    await _updateDio.download(
      url,
      savePath,
      onReceiveProgress: (received, total) => onProgress?.call(received, total),
    );
    return savePath;
  }

  /// Returns true if the app is allowed to request package installs
  /// (Android O+ "install unknown apps"). False on non-Android.
  static Future<bool> canRequestInstallPackages() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('canRequestInstallPackages') ==
          true;
    } on PlatformException {
      return false;
    }
  }

  /// Like [canRequestInstallPackages], but jumps to the system
  /// "install unknown apps" settings page when not granted yet.
  static Future<bool> ensureInstallPermission() async {
    if (!Platform.isAndroid) return false;
    try {
      if (await canRequestInstallPackages()) return true;
      await _channel.invokeMethod<void>('openInstallPermissionSettings');
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Hands the downloaded APK at [path] to the system installer.
  static Future<void> install(String path) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('In-app install is Android-only');
    }
    await _channel.invokeMethod<void>('installApk', {'path': path});
  }
}

/// State of an in-app package update, decoupled from widget lifecycle.
/// Lives in [InAppInstaller.state] so the download survives leaving the
/// About page; re-entering the page re-binds to the same progress.
class InstallState {
  final InstallStatus status;
  final String? assetName;
  final int received; // bytes
  final int total; // bytes, -1 when unknown
  final bool needsPermission; // true when the failure is a missing install perm

  /// Raw failure cause for the error state, so the UI can show what actually
  /// failed instead of only a generic label. Null when unknown.
  final String? errorDetail;

  const InstallState._({
    required this.status,
    this.assetName,
    this.received = 0,
    this.total = -1,
    this.needsPermission = false,
    this.errorDetail,
  });

  const InstallState.idle() : this._(status: InstallStatus.idle);
  const InstallState.preparing(String name)
    : this._(status: InstallStatus.preparing, assetName: name);
  const InstallState.downloading(
    String name, {
    int received = 0,
    int total = -1,
  }) : this._(
         status: InstallStatus.downloading,
         assetName: name,
         received: received,
         total: total,
       );
  const InstallState.verifying(String name)
    : this._(status: InstallStatus.verifying, assetName: name);
  const InstallState.ready(String name)
    : this._(status: InstallStatus.ready, assetName: name);
  const InstallState.installing(String name)
    : this._(status: InstallStatus.installing, assetName: name);
  const InstallState.done() : this._(status: InstallStatus.done);
  const InstallState.error(
    String name, {
    bool needsPermission = false,
    String? errorDetail,
  }) : this._(
         status: InstallStatus.error,
         assetName: name,
         needsPermission: needsPermission,
         errorDetail: errorDetail,
       );

  bool get isBusy =>
      status == InstallStatus.preparing ||
      status == InstallStatus.downloading ||
      status == InstallStatus.verifying ||
      status == InstallStatus.installing;
}

enum InstallStatus {
  idle,
  preparing,
  downloading,
  verifying,
  ready,
  installing,
  done,
  error,
}

/// App-wide singleton driving the in-app update install flow. Decoupled from
/// widget lifecycle — download continues if the user leaves the About page,
/// and platform-specific installation follows after verification.
class InAppInstaller with WidgetsBindingObserver {
  InAppInstaller._() : _cache = UpdatePackageCache.instance {
    WidgetsBinding.instance.addObserver(this);
  }

  @visibleForTesting
  InAppInstaller.forTesting({
    required UpdatePackageCache cache,
    required AssetPlatform platform,
    required Future<void> Function(
      String url,
      String path,
      void Function(int, int) onProgress,
    )
    download,
    required Future<void> Function(String path) install,
  }) : _cache = cache,
       _platformOverride = platform,
       _downloadOverride = download,
       _installOverride = install {
    WidgetsBinding.instance.addObserver(this);
  }

  static final instance = InAppInstaller._();
  final UpdatePackageCache _cache;
  AssetPlatform? _platformOverride;
  Future<void> Function(String, String, void Function(int, int))?
  _downloadOverride;
  Future<void> Function(String)? _installOverride;
  ReleaseAsset? _readyAsset;
  File? _readyFile;

  /// App-level coordinator: true in About, otherwise asks before closing Kira.
  Future<bool> Function()? confirmWindowsInstall;

  bool hasReadyPackage(ReleaseAsset asset) =>
      _readyFile != null &&
      _readyAsset?.name == asset.name &&
      _readyAsset?.downloadUrl == asset.downloadUrl &&
      _readyAsset?.sha256 == asset.sha256 &&
      _readyAsset?.size == asset.size;

  AssetPlatform get _platform => _platformOverride ?? _currentPlatform();

  final ValueNotifier<InstallState> state = ValueNotifier(
    const InstallState.idle(),
  );

  /// 已发生的镜像回退次数（0 = 选中的源直接成功）。更新卡片据此提示
  /// 「已切换备用源」，而不是让用户以为下载毫无波折。
  final ValueNotifier<int> mirrorFallbackCount = ValueNotifier(0);

  bool _busy = false;

  /// 记在权限跳设置页期间的待装任务：用户授权返回后自动续跑，
  /// 避免下载完才被权限打断、需要重新下载。
  ReleaseAsset? _pendingPermissionAsset;
  bool _pendingPermissionUseMirror = false;

  /// 应用内下载的候选地址，按尝试顺序排列。
  ///
  /// 勾选镜像：选中的镜像 → 其余已添加镜像 → GitHub 直链兜底；
  /// 未勾选：只有直链。纯函数，便于测试。
  @visibleForTesting
  static List<String> downloadCandidates(
    ReleaseAsset asset, {
    required bool useMirror,
  }) {
    return urlCandidates(asset.downloadUrl, useMirror: useMirror);
  }

  static List<String> urlCandidates(
    String downloadUrl, {
    required bool useMirror,
  }) => _updateUrlCandidates(downloadUrl, useMirror: useMirror);

  /// Formats a byte count as a human-readable size.
  static String formatSize(int bytes) {
    if (bytes <= 0) return '0 B';
    const kb = 1024;
    const mb = 1024 * 1024;
    const gb = 1024 * 1024 * 1024;
    if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} GB';
    if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
    if (bytes >= kb) return '${(bytes / kb).toStringAsFixed(1)} KB';
    return '$bytes B';
  }

  /// "received / total" progress label, or a plain "preparing" fallback when
  /// total size is still unknown.
  String progressLabel() {
    final s = state.value;
    if (s.total > 0) {
      return '${formatSize(s.received)} / ${formatSize(s.total)}';
    }
    return '';
  }

  /// 权限前置的安装入口：未授予「安装应用」权限时先跳系统设置，授权
  /// 返回后由生命周期回调自动续跑下载+安装；已授予则直接开始。
  Future<void> downloadAndInstall(
    ReleaseAsset asset, {
    bool useMirror = false,
  }) async {
    if (_busy) return;
    final isAndroid =
        _platform == AssetPlatform.android &&
        asset.platform == AssetPlatform.android &&
        asset.name.toLowerCase().endsWith('.apk');
    final isWindows =
        _platform == AssetPlatform.windows &&
        asset.platform == AssetPlatform.windows &&
        asset.name.toLowerCase().endsWith('-setup.exe');
    if (!isAndroid && !isWindows) {
      state.value = InstallState.error(
        asset.name,
        errorDetail: 'Unsupported update package for this platform',
      );
      return;
    }
    if (isAndroid &&
        _installOverride == null &&
        !await ApkInstaller.canRequestInstallPackages()) {
      _pendingPermissionAsset = asset;
      _pendingPermissionUseMirror = useMirror;
      await ApkInstaller.ensureInstallPermission();
      // 跳去系统设置后会被暂停；若授权，resumed 回调里续跑。
      state.value = InstallState.error(asset.name, needsPermission: true);
      return;
    }
    await _downloadAndInstallNow(asset, useMirror);
  }

  /// 授权后的实际 下载 → 安装 流水线。Re-entrant calls are ignored
  /// while a task is in flight.
  ///
  /// 勾选了「使用镜像」时按 [downloadCandidates] 依次尝试：选中的镜像 →
  /// 其余已添加镜像 → GitHub 直链，任一源成功即停止；全失败才报错。
  /// 未勾选镜像时只走直链，不做任何回退。
  Future<void> _downloadAndInstallNow(
    ReleaseAsset asset,
    bool useMirror,
  ) async {
    if (_busy) return;
    _busy = true;
    mirrorFallbackCount.value = 0;
    state.value = InstallState.preparing(asset.name);
    try {
      await _cache.initialize();
      File? file = await _cache.findVerified(asset);
      if (file == null) {
        final candidates = downloadCandidates(asset, useMirror: useMirror);
        for (var i = 0; i < candidates.length; i++) {
          try {
            file = await _cache.download(asset, candidates[i], (
              url,
              path,
            ) async {
              void progress(int received, int total) {
                state.value = InstallState.downloading(
                  asset.name,
                  received: received,
                  total: total,
                );
              }

              if (_downloadOverride case final download?) {
                await download(url, path, progress);
              } else {
                await _updateDio.download(
                  url,
                  path,
                  onReceiveProgress: progress,
                );
              }
              state.value = InstallState.verifying(asset.name);
            });
            break;
          } catch (error, stack) {
            await AppLogger.instance.recordWarning(
              error,
              stackTrace: stack,
              source: 'app_update.download_source',
            );
            if (i == candidates.length - 1) rethrow;
            mirrorFallbackCount.value = i + 1;
          }
        }
      }
      if (file == null) throw StateError('No downloaded update package');
      _readyAsset = asset;
      _readyFile = file;
      state.value = InstallState.ready(asset.name);
      if (_platform == AssetPlatform.windows) {
        if (await confirmWindowsInstall?.call() != true) return;
      }
      await _installReadyNow(asset, file);
    } catch (e, st) {
      await AppLogger.instance.recordWarning(
        e,
        stackTrace: st,
        source: 'app_update',
      );
      state.value = InstallState.error(asset.name, errorDetail: e.toString());
    } finally {
      _busy = false;
    }
  }

  Future<void> _installReadyNow(ReleaseAsset asset, File file) async {
    state.value = InstallState.verifying(asset.name);
    await _cache.verify(file, asset);
    state.value = InstallState.installing(asset.name);
    if (_installOverride case final install?) {
      await install(file.path);
    } else if (_platform == AssetPlatform.windows) {
      // The user may have been reading while the package downloaded.
      await ReadingHistory.flush();
      await ReadingStats.flush();
      await const MethodChannel(
        'io.github.caolib.kira/install_windows',
      ).invokeMethod<void>('installWindows', {'path': file.path});
    } else {
      await ApkInstaller.install(file.path);
    }
    _readyFile = null;
    _readyAsset = null;
    // The native installer owns completion from here; this means handed off.
    state.value = const InstallState.done();
  }

  /// Stop observing when a test-owned installer is disposed.
  @visibleForTesting
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    state.dispose();
    mirrorFallbackCount.dispose();
  }

  /// 从设置页授权返回：待装任务存在且已授权时自动续跑。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_pendingPermissionAsset == null) return;
    unawaited(_resumePendingInstall());
  }

  Future<void> _resumePendingInstall() async {
    final asset = _pendingPermissionAsset;
    if (asset == null) return;
    if (!await ApkInstaller.canRequestInstallPackages()) return; // 仍未授权
    _pendingPermissionAsset = null;
    await _downloadAndInstallNow(asset, _pendingPermissionUseMirror);
  }

  /// Resets to idle. Called when the user dismisses a finished/error state.
  void reset() {
    if (state.value.isBusy) return;
    _pendingPermissionAsset = null;
    mirrorFallbackCount.value = 0;
    state.value = const InstallState.idle();
  }
}
