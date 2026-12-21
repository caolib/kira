part of '../app_update.dart';

/// The stable-channel protocol; metadata comes from the manifest, not filenames.
class ReleaseManifest {
  final String version;
  final String tag;
  final String name;
  final String notes;
  final String releaseUrl;
  final List<ReleaseAsset> assets;

  const ReleaseManifest._({
    required this.version,
    required this.tag,
    required this.name,
    required this.notes,
    required this.releaseUrl,
    required this.assets,
  });

  factory ReleaseManifest.parse(Object? response) {
    final decoded = response is String ? jsonDecode(response) : response;
    final data = jsonMap({'value': decoded}, 'value');
    if (data == null || data['schema_version'] != 1) {
      throw const FormatException('Unsupported release.json schema_version');
    }
    String text(Map<String, dynamic> map, String key) {
      if (map[key] is! String) {
        throw FormatException('Invalid release.json $key');
      }
      return jsonString(map, key);
    }

    final version = text(data, 'version');
    final tag = text(data, 'tag');
    final build = data['build_number'];
    final publishedAt = DateTime.tryParse(text(data, 'published_at'));
    if (!RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version) ||
        tag != 'v$version' ||
        build is! int ||
        build < 0 ||
        publishedAt == null ||
        data['assets'] is! List) {
      throw const FormatException('Invalid release.json release metadata');
    }
    final releaseUrl = text(data, 'release_url');
    if (releaseUrl != 'https://github.com/caolib/kira/releases/tag/$tag') {
      throw const FormatException('Invalid release.json release_url');
    }
    final assets = <ReleaseAsset>[];
    final names = <String>{};
    for (final raw in jsonList(data, 'assets')) {
      final asset = jsonMap({'value': raw}, 'value');
      if (asset == null) {
        throw const FormatException('Invalid release.json asset');
      }
      final name = text(asset, 'name');
      final url = text(asset, 'download_url');
      final hash = text(asset, 'sha256');
      final arch = text(asset, 'arch');
      final platformName = text(asset, 'platform');
      final platform = AssetPlatform.values.firstWhere(
        (value) => value.name == platformName,
        orElse: () => AssetPlatform.unknown,
      );
      final uri = Uri.tryParse(url);
      final size = asset['size'];
      if (!UpdatePackageCache.isSafeFileName(name) ||
          !names.add(name) ||
          size is! int ||
          size <= 0 ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash) ||
          !RegExp(r'^[a-z0-9][a-z0-9_-]*$').hasMatch(arch) ||
          platform == AssetPlatform.unknown ||
          uri == null ||
          uri.scheme != 'https' ||
          uri.host != 'github.com' ||
          uri.userInfo.isNotEmpty ||
          uri.hasPort ||
          uri.hasQuery ||
          uri.hasFragment ||
          uri.pathSegments.join('/') !=
              'caolib/kira/releases/download/$tag/$name') {
        throw const FormatException('Invalid release.json asset metadata');
      }
      assets.add(
        ReleaseAsset(
          name: name,
          downloadUrl: url,
          mirrorUrl: '${UserManager().updateMirrorPrefix}$url',
          size: size,
          platform: platform,
          arch: arch,
          sha256: hash,
          version: version,
          createdAt: publishedAt,
          versionParts: [...version.split('.').map(int.parse), build],
        ),
      );
    }
    return ReleaseManifest._(
      version: version,
      tag: tag,
      name: text(data, 'name'),
      notes: text(data, 'release_notes'),
      releaseUrl: releaseUrl,
      assets: List.unmodifiable(assets),
    );
  }
}

/// Match by protocol architecture first. Legacy API assets infer arch once.
ReleaseAsset? selectDeviceReleaseAsset(
  List<ReleaseAsset> assets,
  AssetPlatform platform,
  String? arch,
) {
  final candidates = assets
      .where((asset) => asset.platform == platform)
      .toList();
  if (candidates.isEmpty) return null;
  if (arch != null) {
    for (final asset in candidates) {
      if (asset.arch == arch ||
          (asset.arch == null && asset.matchesAbi(arch))) {
        return asset;
      }
    }
  }
  return candidates.length == 1 ? candidates.single : null;
}

String? _deviceReleaseArch(AssetPlatform platform) {
  if (platform == AssetPlatform.android) return deviceAndroidAbi();
  if (platform == AssetPlatform.ios) return 'arm64';
  final host = RegExp(
    r'on "([a-z0-9_]+)"',
  ).firstMatch(Platform.version)?.group(1);
  if (host == null) return null;
  return switch (host.split('_').last) {
    'x64' => 'x64',
    'arm64' => 'arm64',
    'ia32' => 'x86',
    'arm' => 'arm',
    _ => null,
  };
}
