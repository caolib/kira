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
import 'app_dio.dart';
import 'app_logger.dart';
import 'app_platform.dart';
import 'json_helpers.dart';
import 'reading_history.dart';
import 'reading_stats.dart';
import 'release_asset.dart';
import 'toast.dart';
import 'update_package_cache.dart';

export 'release_asset.dart' show AssetPlatform, ReleaseAsset;

part 'app_update_parts/in_app_installer.dart';
part 'app_update_parts/release_manifest.dart';
part 'app_update_parts/version_selection.dart';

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

AssetPlatform _currentPlatform() {
  if (Platform.isAndroid) return AssetPlatform.android;
  if (AppPlatform.isIOS) return AssetPlatform.ios;
  if (Platform.isWindows) return AssetPlatform.windows;
  if (Platform.isMacOS) return AssetPlatform.macos;
  if (Platform.isLinux) return AssetPlatform.linux;
  return AssetPlatform.unknown;
}

final Dio _updateDio = AppDio.create(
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

List<String> _updateUrlCandidates(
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

  @visibleForTesting
  static Dio get dioForTesting => _updateDio;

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
    final response = await _updateDio.get(url);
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
    final candidates = _updateUrlCandidates(
      stableManifestUrl,
      useMirror: useMirror,
    );
    for (var i = 0; i < candidates.length; i++) {
      try {
        final response = await _updateDio.get<Object?>(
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
  }) =>
      _UpdateRelease(
        tagName: tagName,
        name: releaseName,
        notes: releaseNotes,
        pageUrl: releasePageUrl,
        assets: assets,
      ).stable(
        currentVersion: currentVersion,
        currentPlatform: currentPlatform,
        currentArch: currentArch,
        skippedVersion: skippedVersion,
      );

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
  }) =>
      _UpdateRelease(
        tagName: tagName,
        name: releaseName,
        notes: releaseNotes,
        pageUrl: releasePageUrl,
        assets: assets,
      ).beta(
        currentVersion: currentVersion,
        currentBuildNumber: currentBuildNumber,
        currentPlatform: currentPlatform,
      );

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
      // A newer release may ship nothing installable on this platform
      // (e.g. APK-only release checked from Windows). Never prompt for it.
      final noAsset = updateInfo?.noAssetForPlatform ?? false;
      if (updateInfo == null || noAsset || updateInfo.isCurrentVersion) {
        // Only surface the current version's release notes via the "latest"
        // state, without lighting the badge.
        state.value = updateInfo == null || noAsset
            ? const AppUpdateState.latest()
            : AppUpdateState.latest(updateInfo);
        hasUnseenUpdate.value = false;
        if (!auto && context.mounted) {
          final l10n = AppLocalizations.of(context)!;
          showToast(
            context,
            noAsset
                ? l10n.updateNoPackageForPlatform
                : l10n.updateAlreadyLatest,
          );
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
}
