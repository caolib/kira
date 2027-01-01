import 'package:flutter/widgets.dart' show IconData;

import '../l10n/app_localizations.dart';
import '../models/user_manager.dart';
import '../theme/app_glyph.dart';
import 'time_format.dart';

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
