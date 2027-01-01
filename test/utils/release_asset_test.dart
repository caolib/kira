import 'package:flutter_test/flutter_test.dart';
import 'package:kira/l10n/app_localizations_zh.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/utils/app_update.dart'
    show AssetPlatform, ReleaseAsset, selectDeviceReleaseAsset;

void main() {
  ReleaseAsset apk({int size = 0, String? arch}) => ReleaseAsset(
    name: 'kira-ARM64-V8A.apk',
    downloadUrl: 'https://example.com/kira.apk',
    mirrorUrl: 'https://old.example/https://example.com/kira.apk',
    size: size,
    platform: AssetPlatform.android,
    arch: arch,
    createdAt: DateTime.utc(2100),
  );

  test('platform labels and icons remain available through app_update', () {
    expect(AssetPlatform.values.map((p) => (p.label, p.icon)), [
      ('Android', AppGlyph.android),
      ('Windows', AppGlyph.desktop),
      ('macOS', AppGlyph.laptopMac),
      ('iOS', AppGlyph.phone),
      ('Linux', AppGlyph.desktop),
      ('Web', AppGlyph.region),
      ('Other', AppGlyph.insertDriveFile),
    ]);
  });

  test('unknown sizes stay hidden and binary unit labels retain precision', () {
    expect(apk(size: -1).sizeLabel, isEmpty);
    expect(apk().sizeLabel, isEmpty);
    expect(apk(size: 1023).sizeLabel, '1023 B');
    expect(apk(size: 1024).sizeLabel, '1.0 KB');
    expect(apk(size: 1536 * 1024).sizeLabel, '1.5 MB');
    expect(apk(size: 1024 * 1024 * 1024).sizeLabel, '1.00 GB');
  });

  test('build time supports localized and context-free labels', () {
    final asset = apk();
    final l10n = AppLocalizationsZh();
    expect(asset.relativeCreatedLabel(null), 'just now');
    expect(asset.relativeCreatedLabel(l10n), l10n.relativeTimeJustNow);
  });

  test('mirror rebasing uses the original URL and normalizes the prefix', () {
    final asset = apk();
    expect(
      asset.mirrorUrlFor(' https://new.example '),
      'https://new.example/${asset.downloadUrl}',
    );
    expect(
      asset.mirrorUrlFor('invalid'),
      'https://gh-proxy.org/${asset.downloadUrl}',
    );
    expect(asset.mirrorUrl, 'https://old.example/${asset.downloadUrl}');
  });

  test(
    'only legacy assets without arch match ABI by case-insensitive name',
    () {
      final legacy = apk();
      final explicit = apk(arch: 'x86_64');
      expect(legacy.versionParts, isEmpty);
      expect(legacy.matchesAbi('arm64-v8a'), isTrue);
      expect(legacy.matchesAbi('armeabi-v7a'), isFalse);
      expect(
        selectDeviceReleaseAsset(
          [explicit, legacy],
          AssetPlatform.android,
          'arm64-v8a',
        ),
        same(legacy),
      );
    },
  );
}
