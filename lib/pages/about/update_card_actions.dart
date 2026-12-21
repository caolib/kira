part of '../about_page.dart';

extension _UpdateCardActions on _UpdateCardState {
  void _onStateChanged() {
    if (mounted) _setState(() {});
  }

  void _onInstallStateChanged() {
    final s = InAppInstaller.instance.state.value;
    // Surface a toast exactly once when entering the error/done states.
    if (_lastSurfacedInstallStatus != s.status) {
      _lastSurfacedInstallStatus = s.status;
      if (s.status == InstallStatus.error && mounted) {
        final l10n = AppLocalizations.of(context)!;
        final detail = s.errorDetail?.trim() ?? '';
        showToast(
          context,
          s.needsPermission
              ? l10n.updateInstallPermissionNeeded
              : (s.assetName != null && s.assetName!.isNotEmpty
                    ? (detail.isEmpty
                          ? l10n.updateInstallFailed
                          : l10n.updateInstallFailedDetail(detail))
                    : (detail.isEmpty
                          ? l10n.updateDownloadFailed
                          : l10n.updateDownloadFailedDetail(detail))),
          isError: true,
        );
      }
    }
    if (mounted) _setState(() {});
  }

  bool get _isInstalling => InAppInstaller.instance.state.value.isBusy;

  Future<void> _openUrl(String url) async {
    try {
      final launched = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!mounted) return;
      if (!launched) {
        showToast(
          context,
          AppLocalizations.of(context)!.updateOpenDownloadFailed,
          isError: true,
        );
      }
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'about.open_download',
        ),
      );
      if (mounted) showToast(context, error.toString(), isError: true);
    }
  }

  Future<void> _installInApp(ReleaseAsset asset) async {
    if (_isInstalling) return;
    _lastSurfacedInstallStatus = null;
    await InAppInstaller.instance.downloadAndInstall(
      asset,
      useMirror: _useMirror,
    );
  }

  bool _canInstallInApp(ReleaseAsset asset) =>
      (AppPlatform.isAndroid &&
          asset.platform == AssetPlatform.android &&
          asset.name.toLowerCase().endsWith('.apk')) ||
      (AppPlatform.isWindows &&
          asset.platform == AssetPlatform.windows &&
          asset.name.toLowerCase().endsWith('-setup.exe'));

  /// Beta / single-asset releases render their newest (or only) asset inline:
  /// install buttons for an Android APK, the regular asset tile (with
  /// GitHub/mirror browser-download buttons) otherwise.
  Widget _buildInlineAsset(ReleaseAsset asset, ColorScheme cs, TextTheme tt) {
    return _canInstallInApp(asset)
        ? _buildInstallButtons(asset, cs, tt)
        : _buildAssetTile(asset, cs, tt);
  }

  Future<void> _skipVersion() async {
    final info = AppUpdateService.state.value.info;
    if (info == null) return;
    if (info.isBetaChannel) {
      try {
        await UserManager().setUpdateCheckFrequency(UpdateCheckFrequency.never);
      } catch (error, stack) {
        await AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'about.disable_update_check',
        );
        if (mounted) showToast(context, error.toString(), isError: true);
        return;
      }
    } else {
      await UserManager().setSkippedUpdateVersion(info.latestVersion);
    }
    if (!identical(AppUpdateService.state.value.info, info)) return;
    // Clear so the card disappears and any entry dots stay off.
    AppUpdateService.state.value = const AppUpdateState.latest();
    AppUpdateService.markUpdateBadgeSeen();
  }

  void _setMirror(bool value) {
    if (_useMirror == value) return;
    _setState(() => _useMirror = value);
    UserManager().setUseUpdateMirror(value);
  }

  /// 全屏弹窗查看完整更新说明（不设内层限高，整页滚动）。
  void _showNotesFullscreen(ColorScheme cs, String notes) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog.fullscreen(
        backgroundColor: Theme.of(dialogContext).colorScheme.surface,
        child: Scaffold(
          appBar: AppBar(
            title: Text(AppLocalizations.of(context)!.updateViewNotes),
            leading: IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ),
          body: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: _buildReleaseNotes(notes, cs),
            ),
          ),
        ),
      ),
    );
  }
}
