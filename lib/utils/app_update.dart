import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../l10n/app_localizations.dart';
import '../models/user_manager.dart';
import '../theme/app_glyph.dart';
import 'app_dio.dart';
import 'app_logger.dart';
import 'app_platform.dart';
import 'json_helpers.dart';
import 'reading_history.dart';
import 'reading_stats.dart';
import 'time_format.dart';
import 'toast.dart';
import 'update_package_cache.dart';

part 'app_update_parts/release_manifest.dart';

enum AssetPlatform {
  android('Android', AppGlyph.android),
  windows('Windows', AppGlyph.desktop),
  macos('macOS', AppGlyph.laptopMac),
  ios('iOS', AppGlyph.phone),
  linux('Linux', AppGlyph.desktop),
  web('Web', AppGlyph.region),
  unknown('Other', AppGlyph.insertDriveFile);

  final String label;
  final IconData icon;
  const AssetPlatform(this.label, this.icon);
}

/// 当前 Android 设备的主 ABI，读自 Dart VM 版本串里的 host 标识
/// （形如 `on "android_arm64"`），返回与发布物文件名一致的写法
/// （arm64-v8a / armeabi-v7a / x86_64）；非 Android 或无对应发布包
/// （如 32 位 x86，CI 不出包）时为 null。
String? deviceAndroidAbi() {
  if (!Platform.isAndroid) return null;
  final v = Platform.version;
  if (v.contains('android_arm64')) return 'arm64-v8a';
  if (v.contains('android_arm')) return 'armeabi-v7a';
  if (v.contains('android_x64')) return 'x86_64';
  return null;
}

/// Beta 分别提供 iOS IPA 与 Android arm64-v8a APK。
/// 其余平台没有对应的 beta 安装包，保留渠道警示。
bool isBetaChannelSupported() =>
    AppPlatform.isIOS ||
    (Platform.isAndroid && deviceAndroidAbi() == 'arm64-v8a');

class ReleaseAsset {
  final String name;
  final String downloadUrl;
  final String mirrorUrl;
  final int size;
  final AssetPlatform platform;
  final String? arch;
  final String? sha256;
  final String? version;
  final DateTime createdAt;
  // Version parts parsed from filename, e.g. 1.1.3+205 -> [1,1,3,205].
  // Empty when parsing fails; sorting falls back to build time.
  final List<int> versionParts;

  const ReleaseAsset({
    required this.name,
    required this.downloadUrl,
    required this.mirrorUrl,
    required this.size,
    required this.platform,
    required this.createdAt,
    this.arch,
    this.sha256,
    this.version,
    this.versionParts = const [],
  });

  String get sizeLabel {
    if (size <= 0) return '';
    const kb = 1024;
    const mb = 1024 * 1024;
    const gb = 1024 * 1024 * 1024;
    if (size >= gb) return '${(size / gb).toStringAsFixed(2)} GB';
    if (size >= mb) return '${(size / mb).toStringAsFixed(1)} MB';
    if (size >= kb) return '${(size / kb).toStringAsFixed(1)} KB';
    return '$size B';
  }

  /// Relative description of build time. Falls back to "just now" when
  /// no [AppLocalizations] is provided (e.g. tests).
  String relativeCreatedLabel(AppLocalizations? l10n) {
    if (l10n == null) return TimeFormat.relativeFallback(createdAt);
    return TimeFormat.relative(createdAt, l10n);
  }

  /// 文件名是否带 [abi] 标识（如 arm64-v8a / x86_64）。
  bool matchesAbi(String abi) => name.toLowerCase().contains(abi.toLowerCase());

  /// 用 [mirrorPrefix] 拼出的镜像下载地址。下载时的兜底链需要按前缀
  /// 现场拼，不能只用解析资产时定下的 [mirrorUrl]（那一个绑死了当时
  /// 选中的前缀）。
  String mirrorUrlFor(String mirrorPrefix) =>
      '${UserManager.normalizeUpdateMirrorPrefix(mirrorPrefix)}$downloadUrl';
}

class AppUpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final String releaseName;
  final String releaseNotes;
  final String releasePageUrl;
  final List<ReleaseAsset> assets;
  final bool isBetaChannel;

  /// True when [latestVersion] equals the installed version — i.e. there is
  /// no update, but the info still carries the current release's notes/page
  /// so the About page can show "what's in this version".
  final bool isCurrentVersion;

  /// True when a newer release exists but ships no installable asset for the
  /// running platform (e.g. an APK-only release checked from Windows).
  /// Callers must not prompt an update; [checkAndPrompt] stays silent.
  final bool noAssetForPlatform;

  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseName,
    required this.releaseNotes,
    required this.releasePageUrl,
    required this.assets,
    this.isBetaChannel = false,
    this.isCurrentVersion = false,
    this.noAssetForPlatform = false,
  });
}

/// Observable state for the update flow. The About page listens to
/// [AppUpdateService.state] to render an inline update card.
/// Entry dots use [AppUpdateService.hasUnseenUpdate] instead, so visiting
/// About can dismiss the badge without clearing the update card.
class AppUpdateState {
  final AppUpdateStatus status;
  final AppUpdateInfo? info;

  /// Human-readable failure cause (already localized) for the
  /// [AppUpdateStatus.failed] state. Null when the failure reason is unknown
  /// or when the state is not a failure.
  final String? errorDetail;
  const AppUpdateState._({required this.status, this.info, this.errorDetail});
  const AppUpdateState.idle() : this._(status: AppUpdateStatus.idle);
  const AppUpdateState.checking() : this._(status: AppUpdateStatus.checking);
  const AppUpdateState.available(AppUpdateInfo info)
    : this._(status: AppUpdateStatus.available, info: info);

  /// "Already latest" — [info] optionally carries the current installed
  /// version's release notes so the About page can show them.
  const AppUpdateState.latest([AppUpdateInfo? info])
    : this._(status: AppUpdateStatus.latest, info: info);
  const AppUpdateState.failed([this.errorDetail])
    : status = AppUpdateStatus.failed,
      info = null;
}

enum AppUpdateStatus { idle, checking, available, latest, failed }

class AppUpdateService {
  static const stableManifestUrl =
      'https://github.com/caolib/kira/releases/latest/download/release.json';
  static const _latestReleaseUrl =
      'https://api.github.com/repos/caolib/kira/releases/latest';
  static const _ciReleaseUrl =
      'https://api.github.com/repos/caolib/kira/releases/tags/CI';
  static const _iosBetaReleaseUrl =
      'https://api.github.com/repos/caolib/kira/releases/tags/ios-build';
  static final Dio _dio = AppDio.create(
    source: 'app_update',
    options: BaseOptions(
      headers: {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'Kira-App',
      },
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );

  @visibleForTesting
  static Dio get dioForTesting => _dio;

  // Only the most recently started check may publish a result. In particular,
  // an old channel's slow response must not overwrite a channel switch.
  static int _checkId = 0;

  /// App-wide observable update state. About page update card listens here.
  static final ValueNotifier<AppUpdateState> state = ValueNotifier(
    const AppUpdateState.idle(),
  );

  /// Profile "About" entry / bottom-nav badge. Set when an update becomes
  /// available; cleared when the user opens the About page (or update is gone).
  static final ValueNotifier<bool> hasUnseenUpdate = ValueNotifier(false);

  static AppUpdateInfo? get availableUpdate => state.value.info;

  /// Dismiss entry dots without clearing [state] (update card stays visible).
  ///
  /// Deferred to the next frame so callers (e.g. AboutPage.initState) do not
  /// notify [ValueListenableBuilder]s while the tree is still building.
  static void markUpdateBadgeSeen() {
    if (!hasUnseenUpdate.value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (hasUnseenUpdate.value) {
        hasUnseenUpdate.value = false;
      }
    });
  }

  static Future<AppUpdateInfo?> checkForUpdate({
    bool respectSkippedVersion = true,
  }) async {
    final user = UserManager();
    final isBeta = user.isBetaUpdateChannel;
    final packageInfo = await PackageInfo.fromPlatform();
    final currentVersion = packageInfo.version;
    final currentPlatform = _currentPlatform();
    if (!isBeta) {
      try {
        final manifest = await _fetchStableManifest(
          useMirror: user.useUpdateMirror,
        );
        return buildStableUpdateInfo(
          currentVersion: currentVersion,
          tagName: manifest.tag,
          releaseName: manifest.name,
          releaseNotes: manifest.notes,
          releasePageUrl: manifest.releaseUrl,
          assets: manifest.assets,
          currentPlatform: currentPlatform,
          currentArch: _deviceReleaseArch(currentPlatform),
          skippedVersion: respectSkippedVersion
              ? user.skippedUpdateVersion
              : null,
        );
      } catch (error, stack) {
        // Only a missing/unsupported manifest may downgrade to the old API.
        if (error is! FormatException &&
            !(error is DioException && error.response?.statusCode == 404)) {
          rethrow;
        }
        await AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'app_update.manifest_fallback',
        );
      }
    }
    final betaUrl = currentPlatform == AssetPlatform.ios
        ? _iosBetaReleaseUrl
        : _ciReleaseUrl;
    final url = isBeta ? betaUrl : _latestReleaseUrl;
    final response = await _dio.get(url);
    final data = jsonMap({'value': response.data}, 'value');
    if (data == null) {
      throw const FormatException('Invalid GitHub release response');
    }

    final tagName = jsonString(data, 'tag_name');
    final releaseName = jsonString(data, 'name').trim();
    final releaseNotes = jsonString(data, 'body').trim();
    final releasePageUrl = jsonString(data, 'html_url');

    final releaseAssets = _parseAssets(jsonList(data, 'assets'));
    if (isBeta && releaseAssets.isEmpty) return null;
    final assets = currentPlatform == AssetPlatform.ios
        ? releaseAssets
              .where((asset) => asset.platform == AssetPlatform.ios)
              .toList()
        : releaseAssets;

    if (isBeta) {
      return buildBetaUpdateInfo(
        currentVersion: currentVersion,
        currentBuildNumber: packageInfo.buildNumber,
        tagName: tagName,
        releaseName: releaseName,
        releaseNotes: releaseNotes,
        releasePageUrl: releasePageUrl,
        assets: assets,
        currentPlatform: currentPlatform,
      );
    }

    return buildStableUpdateInfo(
      currentVersion: currentVersion,
      tagName: tagName,
      releaseName: releaseName,
      releaseNotes: releaseNotes,
      releasePageUrl: releasePageUrl,
      assets: assets,
      currentPlatform: currentPlatform,
      currentArch: _deviceReleaseArch(currentPlatform),
      skippedVersion: respectSkippedVersion ? user.skippedUpdateVersion : null,
    );
  }

  static Future<ReleaseManifest> _fetchStableManifest({
    required bool useMirror,
  }) async {
    final candidates = InAppInstaller.urlCandidates(
      stableManifestUrl,
      useMirror: useMirror,
    );
    for (var i = 0; i < candidates.length; i++) {
      try {
        final response = await _dio.get<Object?>(
          candidates[i],
          options: Options(
            responseType: ResponseType.plain,
            headers: {
              'Accept': 'application/json',
              'Cache-Control': 'no-cache',
            },
          ),
        );
        return ReleaseManifest.parse(response.data);
      } catch (error, stack) {
        await AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'app_update.manifest_source',
        );
        if (i == candidates.length - 1) rethrow;
      }
    }
    throw StateError('No release manifest download source');
  }

  /// Stable channel: releases are tagged `vX.Y.Z` and compared against the
  /// installed version. An update only counts when the release ships an
  /// asset for [currentPlatform] — otherwise the returned info carries
  /// [AppUpdateInfo.noAssetForPlatform] so callers stay quiet instead of
  /// offering another platform's package.
  @visibleForTesting
  static AppUpdateInfo? buildStableUpdateInfo({
    required String currentVersion,
    required String tagName,
    required String releaseName,
    required String releaseNotes,
    required String releasePageUrl,
    required List<ReleaseAsset> assets,
    required AssetPlatform currentPlatform,
    String? currentArch,
    String? skippedVersion,
  }) {
    final selected = selectDeviceReleaseAsset(
      assets,
      currentPlatform,
      currentArch,
    );
    final deviceAssets = selected == null ? <ReleaseAsset>[] : [selected];
    final latestVersion = _normalizeVersion(tagName);
    if (latestVersion.isEmpty) return null;

    // No update available. Still surface the current release's notes so the
    // About page can show "what's in this version" — the GitHub "latest"
    // release mapped here corresponds to (or is older than) what's installed.
    if (_compareVersions(latestVersion, currentVersion) <= 0) {
      return AppUpdateInfo(
        currentVersion: currentVersion,
        latestVersion: currentVersion,
        releaseName: releaseName.isNotEmpty ? releaseName : 'Current version',
        releaseNotes: releaseNotes,
        releasePageUrl: releasePageUrl,
        assets: deviceAssets,
        isCurrentVersion: true,
      );
    }

    // Newer release, but nothing installable here (APK-only checked from
    // Windows, etc.) — never prompt an update for another platform's package.
    if (selected == null) {
      return _noAssetForPlatformInfo(
        currentVersion: currentVersion,
        latestVersion: latestVersion,
        releaseName: releaseName,
        releaseNotes: releaseNotes,
        releasePageUrl: releasePageUrl,
        assets: assets,
      );
    }

    if (skippedVersion == latestVersion) return null;

    return AppUpdateInfo(
      currentVersion: currentVersion,
      latestVersion: latestVersion,
      releaseName: releaseName.isNotEmpty
          ? releaseName
          : 'New version available',
      releaseNotes: releaseNotes,
      releasePageUrl: releasePageUrl,
      assets: deviceAssets,
    );
  }

  /// Beta uses CI on Android and ios-build on iOS; runs append assets.
  /// Assets are sorted by version descending, falling back to time.
  /// Update checks compare installed build numbers; merely discovering a build
  /// must not hide it on subsequent checks before the user installs it.
  ///
  /// Only assets matching [currentPlatform] decide "is there an update" — a
  /// Windows install must not be prompted because a newer APK CI build landed.
  @visibleForTesting
  static AppUpdateInfo? buildBetaUpdateInfo({
    required String currentVersion,
    required String currentBuildNumber,
    required String tagName,
    required String releaseName,
    required String releaseNotes,
    required String releasePageUrl,
    required List<ReleaseAsset> assets,
    required AssetPlatform currentPlatform,
  }) {
    final platformAssets = assets
        .where((asset) => asset.platform == currentPlatform)
        .toList();
    if (platformAssets.isEmpty) {
      return _noAssetForPlatformInfo(
        currentVersion: currentVersion,
        latestVersion: tagName.isNotEmpty ? tagName : 'CI',
        releaseName: releaseName,
        releaseNotes: releaseNotes,
        releasePageUrl: releasePageUrl,
        assets: assets,
        isBetaChannel: true,
      );
    }

    // Highest version is the latest build for comparison.
    final newest = _maxByVersion(platformAssets);

    // Compare internal build number: current >= latest means no update.
    // Still surface the current CI build's notes for the About page.
    if (newest.versionParts.isNotEmpty) {
      final latestBuild = newest.versionParts.last;
      final currentBuild = int.tryParse(currentBuildNumber) ?? 0;
      if (currentBuild >= latestBuild) {
        return AppUpdateInfo(
          currentVersion: currentVersion,
          latestVersion: tagName.isNotEmpty ? tagName : 'CI',
          releaseName: releaseName.isNotEmpty ? releaseName : 'CI build',
          releaseNotes: releaseNotes,
          releasePageUrl: releasePageUrl,
          assets: assets,
          isBetaChannel: true,
          isCurrentVersion: true,
        );
      }
    }

    assets.sort((a, b) {
      final aMatch = a.platform == currentPlatform ? 0 : 1;
      final bMatch = b.platform == currentPlatform ? 0 : 1;
      if (aMatch != bMatch) return aMatch - bMatch;
      return _compareByVersionDesc(a, b);
    });

    return AppUpdateInfo(
      currentVersion: currentVersion,
      latestVersion: tagName.isNotEmpty ? tagName : 'CI',
      releaseName: releaseName.isNotEmpty ? releaseName : 'CI build',
      releaseNotes: releaseNotes,
      releasePageUrl: releasePageUrl,
      assets: assets,
      isBetaChannel: true,
    );
  }

  /// Shared shape for "newer release exists, but no package for this
  /// platform" — never rendered as an update card.
  static AppUpdateInfo _noAssetForPlatformInfo({
    required String currentVersion,
    required String latestVersion,
    required String releaseName,
    required String releaseNotes,
    required String releasePageUrl,
    required List<ReleaseAsset> assets,
    bool isBetaChannel = false,
  }) {
    return AppUpdateInfo(
      currentVersion: currentVersion,
      latestVersion: latestVersion,
      releaseName: releaseName.isNotEmpty ? releaseName : 'New version',
      releaseNotes: releaseNotes,
      releasePageUrl: releasePageUrl,
      assets: assets,
      isBetaChannel: isBetaChannel,
      noAssetForPlatform: true,
    );
  }

  /// Parses internal version like `1.1.3+205` into [major, minor, patch, build].
  static List<int> _parseVersionFromName(String name) {
    final match = RegExp(
      r'(\d+)\.(\d+)\.(\d+)(?:-[0-9A-Za-z.-]+)?\+(\d+)',
    ).firstMatch(name);
    if (match == null) return const [];
    return [
      int.tryParse(match.group(1)!) ?? 0,
      int.tryParse(match.group(2)!) ?? 0,
      int.tryParse(match.group(3)!) ?? 0,
      int.tryParse(match.group(4)!) ?? 0,
    ];
  }

  /// Compares by internal version descending, falling back to build time.
  static int _compareByVersionDesc(ReleaseAsset a, ReleaseAsset b) {
    if (a.versionParts.isEmpty && b.versionParts.isEmpty) {
      return b.createdAt.compareTo(a.createdAt);
    }
    if (a.versionParts.isEmpty) return 1;
    if (b.versionParts.isEmpty) return -1;
    final length = a.versionParts.length > b.versionParts.length
        ? a.versionParts.length
        : b.versionParts.length;
    for (var i = 0; i < length; i++) {
      final av = i < a.versionParts.length ? a.versionParts[i] : 0;
      final bv = i < b.versionParts.length ? b.versionParts[i] : 0;
      if (av != bv) return bv.compareTo(av); // Descending
    }
    return 0;
  }

  /// Returns the newest asset by version, falling back to build time.
  static ReleaseAsset _maxByVersion(List<ReleaseAsset> assets) {
    return assets.reduce((a, b) => _compareByVersionDesc(a, b) <= 0 ? a : b);
  }

  static List<ReleaseAsset> _parseAssets(List rawAssets) {
    final user = UserManager();
    final assets = <ReleaseAsset>[];
    for (final item in rawAssets) {
      final asset = jsonMap({'value': item}, 'value');
      if (asset == null) continue;
      final name = jsonString(asset, 'name');
      final url = jsonString(asset, 'browser_download_url');
      if (name.isEmpty || url.isEmpty) continue;
      final createdAtStr = asset['created_at']?.toString() ?? '';
      final createdAt =
          DateTime.tryParse(createdAtStr) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      assets.add(
        ReleaseAsset(
          name: name,
          downloadUrl: url,
          mirrorUrl: '${user.updateMirrorPrefix}$url',
          size: jsonInt(asset, 'size'),
          platform: _detectPlatform(name),
          arch: _archFromAssetName(name),
          sha256: _apiSha256(asset),
          version: RegExp(r'\d+\.\d+\.\d+').firstMatch(name)?.group(0),
          versionParts: _parseVersionFromName(name),
          createdAt: createdAt,
        ),
      );
    }
    return assets;
  }

  static String? _archFromAssetName(String name) {
    final lower = name.toLowerCase();
    for (final arch in [
      'arm64-v8a',
      'armeabi-v7a',
      'x86_64',
      'arm64',
      'x64',
      'x86',
    ]) {
      if (lower.contains(arch)) return arch;
    }
    if (lower.endsWith('.ipa')) return 'arm64';
    return null;
  }

  static String? _apiSha256(Map<String, dynamic> asset) {
    final digest = jsonString(asset, 'digest');
    if (digest.isEmpty) return null;
    if (!RegExp(r'^sha256:[0-9a-fA-F]{64}$').hasMatch(digest)) {
      throw const FormatException('Invalid GitHub asset SHA-256 digest');
    }
    return digest.substring(7).toLowerCase();
  }

  static Future<void> checkOnStartup(BuildContext context) async {
    if (!UserManager().isUpdateCheckDue()) return;
    // Do not duplicate a manual/channel check already started during startup.
    if (state.value.status == AppUpdateStatus.checking) return;
    await checkAndPrompt(context, auto: true);
  }

  /// Checks for an update and writes the result to [state]. No dialog.
  /// [auto] = true: silent background check, only surfaces an available update.
  /// [auto] = false: manual check from the About page — shows a toast on
  /// latest/failed so the user gets feedback for their tap.
  static Future<void> checkAndPrompt(
    BuildContext context, {
    bool auto = false,
  }) async {
    final checkId = ++_checkId;
    final channel = UserManager().updateChannel;
    bool isCurrentCheck() =>
        checkId == _checkId && channel == UserManager().updateChannel;

    state.value = const AppUpdateState.checking();
    try {
      final updateInfo = await checkForUpdate(respectSkippedVersion: auto);
      if (!isCurrentCheck()) return;
      await UserManager().recordUpdateCheckSuccess(channel);
      if (!isCurrentCheck()) return;
      if (updateInfo == null) {
        state.value = const AppUpdateState.latest();
        hasUnseenUpdate.value = false;
        if (!auto && context.mounted) {
          showToast(context, AppLocalizations.of(context)!.updateAlreadyLatest);
        }
        return;
      }

      // A newer release exists but ships nothing installable on this
      // platform (e.g. APK-only release checked from Windows). Never prompt.
      if (updateInfo.noAssetForPlatform) {
        state.value = const AppUpdateState.latest();
        hasUnseenUpdate.value = false;
        if (!auto && context.mounted) {
          showToast(
            context,
            AppLocalizations.of(context)!.updateNoPackageForPlatform,
          );
        }
        return;
      }

      // No update, but we have the current version's release notes — surface
      // them via the "latest" state without lighting the badge.
      if (updateInfo.isCurrentVersion) {
        state.value = AppUpdateState.latest(updateInfo);
        hasUnseenUpdate.value = false;
        if (!auto && context.mounted) {
          showToast(context, AppLocalizations.of(context)!.updateAlreadyLatest);
        }
        return;
      }

      state.value = AppUpdateState.available(updateInfo);
      // Manual check is only triggered from About; keep the badge off so
      // leaving the page does not re-light a dot the user already saw.
      hasUnseenUpdate.value = auto;
    } catch (e, st) {
      await AppLogger.instance.recordWarning(
        e,
        stackTrace: st,
        source: 'app_update',
      );
      if (!isCurrentCheck()) return;
      // Open-source project: surface the raw error as-is. No need to dress
      // it up — the raw message (DioException includes status code, URL,
      // type) is the most useful thing to show.
      final detail = e.toString();
      state.value = AppUpdateState.failed(detail);
      hasUnseenUpdate.value = false;
      if (!context.mounted || auto) return;
      showToast(context, detail, isError: true);
    }
  }

  static AssetPlatform _detectPlatform(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.ipa')) return AssetPlatform.ios;
    if (lower.endsWith('.apk')) return AssetPlatform.android;
    if (lower.endsWith('.aab')) return AssetPlatform.android;
    if (lower.endsWith('.exe') || lower.endsWith('.msi')) {
      return AssetPlatform.windows;
    }
    if (lower.contains('windows') || lower.contains('win-')) {
      return AssetPlatform.windows;
    }
    if (lower.endsWith('.dmg') || lower.endsWith('.pkg')) {
      return AssetPlatform.macos;
    }
    if (lower.contains('macos') || lower.contains('darwin')) {
      return AssetPlatform.macos;
    }
    if (lower.endsWith('.deb') ||
        lower.endsWith('.rpm') ||
        lower.endsWith('.appimage')) {
      return AssetPlatform.linux;
    }
    if (lower.contains('linux')) return AssetPlatform.linux;
    if (lower.contains('web')) return AssetPlatform.web;
    return AssetPlatform.unknown;
  }

  static AssetPlatform _currentPlatform() {
    if (Platform.isAndroid) return AssetPlatform.android;
    if (AppPlatform.isIOS) return AssetPlatform.ios;
    if (Platform.isWindows) return AssetPlatform.windows;
    if (Platform.isMacOS) return AssetPlatform.macos;
    if (Platform.isLinux) return AssetPlatform.linux;
    return AssetPlatform.unknown;
  }

  static String _normalizeVersion(String value) {
    return value.trim().replaceFirst(RegExp(r'^[vV]'), '');
  }

  static int _compareVersions(String a, String b) {
    final aParts = a.split(RegExp(r'[.+-]')).map(int.tryParse).toList();
    final bParts = b.split(RegExp(r'[.+-]')).map(int.tryParse).toList();
    final length = aParts.length > bParts.length
        ? aParts.length
        : bParts.length;
    for (var i = 0; i < length; i++) {
      final av = i < aParts.length ? (aParts[i] ?? 0) : 0;
      final bv = i < bParts.length ? (bParts[i] ?? 0) : 0;
      if (av != bv) return av.compareTo(bv);
    }
    return 0;
  }
}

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
    await AppUpdateService._dio.download(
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

  AssetPlatform get _platform =>
      _platformOverride ?? AppUpdateService._currentPlatform();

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
  }) {
    if (!useMirror) return [downloadUrl];

    final urls = <String>[];
    final user = UserManager();
    for (final prefix in UserManager.updateMirrorFallbackChain(
      user.updateMirrorPrefix,
      user.customUpdateMirrorPrefixes,
    )) {
      final url =
          '${UserManager.normalizeUpdateMirrorPrefix(prefix)}$downloadUrl';
      if (!urls.contains(url)) urls.add(url);
    }
    // 镜像全挂时退回 GitHub 直链（走代理，见 NetworkProxy 的直连白名单）。
    if (!urls.contains(downloadUrl)) urls.add(downloadUrl);
    return urls;
  }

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
                await AppUpdateService._dio.download(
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
