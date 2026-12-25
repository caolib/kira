import 'package:flutter/foundation.dart';

/// Shared capability checks for native integrations and their settings.
///
/// Uses Flutter's target platform so widget tests can exercise iOS without
/// pretending that the Windows test host implements iOS plugins.
abstract final class AppPlatform {
  static bool get isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get isMacOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  static bool get isDesktop =>
      !kIsWeb &&
      switch (defaultTargetPlatform) {
        TargetPlatform.windows ||
        TargetPlatform.macOS ||
        TargetPlatform.linux => true,
        _ => false,
      };

  static bool get supportsReaderVolumeKeys => isAndroid;
  static bool get supportsReaderCutout => isAndroid;

  static bool get supportsDesktopReaderInput => isDesktop;

  // iOS external folders need persisted security-scoped bookmarks, not just a
  // path string. Downloads stay in the app's own container until supported.
  static bool get supportsCustomDownloadDirectory => !kIsWeb && !isIOS;

  // The dynamic-color plugin only exposes getCorePalette on Android (and
  // accent-only on macOS); iOS/macOS have no CorePalette implementation.
  static bool get supportsDynamicColor => !kIsWeb && !isIOS && !isMacOS;

  // Update checks are cross-platform; automatic package installation is not.
  static bool get isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static bool get supportsAutomaticPackageInstall => isAndroid || isWindows;
}
