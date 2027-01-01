part of '../app_update.dart';

/// Release metadata shared by both channels. Version decisions need neither
/// user preferences nor network access; the caller supplies the device inputs.
class _UpdateRelease {
  final String tagName;
  final String name;
  final String notes;
  final String pageUrl;
  final List<ReleaseAsset> assets;

  const _UpdateRelease({
    required this.tagName,
    required this.name,
    required this.notes,
    required this.pageUrl,
    required this.assets,
  });

  /// Shared title for a release without a package for this platform — never
  /// rendered as an update card.
  String _title(String fallback, {required bool noAsset}) {
    if (name.isNotEmpty) return name;
    return noAsset ? 'New version' : fallback;
  }

  AppUpdateInfo? stable({
    required String currentVersion,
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
    final isCurrent = _compareVersions(latestVersion, currentVersion) <= 0;

    // Newer release, but nothing installable here (APK-only checked from
    // Windows, etc.) — never prompt an update for another platform's package.
    final noAsset = !isCurrent && selected == null;
    if (!isCurrent && !noAsset && skippedVersion == latestVersion) return null;

    return AppUpdateInfo(
      currentVersion: currentVersion,
      latestVersion: isCurrent ? currentVersion : latestVersion,
      releaseName: _title(
        isCurrent ? 'Current version' : 'New version available',
        noAsset: noAsset,
      ),
      releaseNotes: notes,
      releasePageUrl: pageUrl,
      assets: noAsset ? assets : deviceAssets,
      isCurrentVersion: isCurrent,
      noAssetForPlatform: noAsset,
    );
  }

  AppUpdateInfo beta({
    required String currentVersion,
    required String currentBuildNumber,
    required AssetPlatform currentPlatform,
  }) {
    final platformAssets = assets
        .where((asset) => asset.platform == currentPlatform)
        .toList();

    // Highest version is the latest build for comparison.
    final newest = platformAssets.isEmpty
        ? null
        : _maxByVersion(platformAssets);

    // Compare internal build number: current >= latest means no update.
    // Still surface the current CI build's notes for the About page.
    final isCurrent =
        newest != null &&
        newest.versionParts.isNotEmpty &&
        (int.tryParse(currentBuildNumber) ?? 0) >= newest.versionParts.last;
    if (newest != null && !isCurrent) {
      assets.sort((a, b) {
        final aMatch = a.platform == currentPlatform ? 0 : 1;
        final bMatch = b.platform == currentPlatform ? 0 : 1;
        if (aMatch != bMatch) return aMatch - bMatch;
        return _compareByVersionDesc(a, b);
      });
    }

    return AppUpdateInfo(
      currentVersion: currentVersion,
      latestVersion: tagName.isNotEmpty ? tagName : 'CI',
      releaseName: _title('CI build', noAsset: newest == null),
      releaseNotes: notes,
      releasePageUrl: pageUrl,
      assets: assets,
      isBetaChannel: true,
      isCurrentVersion: isCurrent,
      noAssetForPlatform: newest == null,
    );
  }
}

/// Parses internal version like `1.1.3+205` into [major, minor, patch, build].
List<int> _parseVersionFromName(String name) {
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
int _compareByVersionDesc(ReleaseAsset a, ReleaseAsset b) {
  if (a.versionParts.isEmpty && b.versionParts.isEmpty) {
    return b.createdAt.compareTo(a.createdAt);
  }
  if (a.versionParts.isEmpty) return 1;
  if (b.versionParts.isEmpty) return -1;
  return _compareVersionParts(b.versionParts, a.versionParts); // Descending
}

/// Returns the newest asset by version, falling back to build time.
ReleaseAsset _maxByVersion(List<ReleaseAsset> assets) {
  return assets.reduce((a, b) => _compareByVersionDesc(a, b) <= 0 ? a : b);
}

String _normalizeVersion(String value) {
  return value.trim().replaceFirst(RegExp(r'^[vV]'), '');
}

int _compareVersions(String a, String b) {
  final aParts = a.split(RegExp(r'[.+-]')).map(int.tryParse).toList();
  final bParts = b.split(RegExp(r'[.+-]')).map(int.tryParse).toList();
  return _compareVersionParts(aParts, bParts);
}

int _compareVersionParts(List<int?> aParts, List<int?> bParts) {
  final length = aParts.length > bParts.length ? aParts.length : bParts.length;
  for (var i = 0; i < length; i++) {
    final av = i < aParts.length ? (aParts[i] ?? 0) : 0;
    final bv = i < bParts.length ? (bParts[i] ?? 0) : 0;
    if (av != bv) return av.compareTo(bv);
  }
  return 0;
}
