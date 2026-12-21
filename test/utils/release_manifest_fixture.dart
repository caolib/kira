Map<String, Object?> releaseManifestFixture({
  String version = '1.7.11',
  List<Map<String, Object?>>? assets,
}) => {
  'schema_version': 1,
  'version': version,
  'build_number': 729,
  'tag': 'v$version',
  'name': 'Kira v$version',
  'published_at': '2026-12-20T10:00:00+08:00',
  'release_url': 'https://github.com/caolib/kira/releases/tag/v$version',
  'release_notes': '# 更新\n\n完整说明',
  'assets': assets ?? [manifestAssetFixture(version: version)],
};

Map<String, Object?> manifestAssetFixture({
  String version = '1.7.11',
  String platform = 'windows',
  String arch = 'x64',
  String? name,
}) {
  name ??= 'kira-v$version-729-windows-x64-setup.exe';
  return {
    'name': name,
    'platform': platform,
    'arch': arch,
    'size': 1024,
    'download_url':
        'https://github.com/caolib/kira/releases/download/v$version/$name',
    'sha256': List.filled(64, 'a').join(),
  };
}
