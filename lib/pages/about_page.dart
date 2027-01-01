import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/hitokoto_api.dart';
import '../l10n/app_localizations.dart';
import '../models/user_manager.dart';
import '../routing/route_contracts.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_status_colors.dart';
import '../theme/ink_theme.dart';
import '../utils/app_logger.dart';
import '../utils/app_platform.dart';
import '../utils/app_update.dart';
import '../utils/device_environment.dart';
import '../utils/kira_links.dart';
import '../utils/screen_layout.dart';
import '../utils/toast.dart';
import '../widgets/app_back_button.dart';
import '../widgets/github_markdown.dart';
import '../widgets/select_tile.dart';
import '../widgets/setting_action_tile.dart';
import '../widgets/setting_search_target.dart';
import '../widgets/setting_tile_group.dart';
import '../widgets/text_controller_scope.dart';

part 'about/update_card_actions.dart';
part 'about/update_card_builders.dart';
part 'about/update_settings.dart';
part 'about/widgets.dart';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  final _user = UserManager();

  static const _repoUrl = 'https://github.com/caolib/kira';

  static const _qqChannelUrl = 'https://pd.qq.com/s/63qy59nir2';

  @override
  void initState() {
    super.initState();
    _user.addListener(_onChanged);
    AppUpdateService.hasUnseenUpdate.addListener(
      AppUpdateService.markUpdateBadgeSeen,
    );
    // Clear entry dots on open without clearing the update card.
    AppUpdateService.markUpdateBadgeSeen();
  }

  @override
  void dispose() {
    _user.removeListener(_onChanged);
    AppUpdateService.hasUnseenUpdate.removeListener(
      AppUpdateService.markUpdateBadgeSeen,
    );
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _openExternalLink(String url) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      final opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        showToast(context, l10n.aboutOpenLinkFailed, isError: true);
      }
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'about.open_link',
          context: {'url': url},
        ),
      );
      if (!mounted) return;
      final detail = error.toString().trim();
      showToast(
        context,
        detail.isEmpty ? l10n.aboutOpenLinkFailed : detail,
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(l10n.aboutTitle),
      ),
      body: FutureBuilder<PackageInfo>(
        future: PackageInfo.fromPlatform(),
        builder: (context, snapshot) {
          final version = snapshot.hasData
              ? '${snapshot.data!.version}+${snapshot.data!.buildNumber}'
              : '...';

          return Column(
            children: [
              Expanded(
                child: SettingsListView(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
                  children: [
                    // Compact horizontal brand header: logo + name/version/tagline.
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: AppRadius.lgR,
                          child: Image.asset(
                            _user.appLogoPath,
                            width: 52,
                            height: 52,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Kira',
                                style: tt.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                  height: 1.15,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                version,
                                style: tt.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                l10n.aboutBrandTagline,
                                style: tt.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                  height: 1.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    _UpdateCard(
                      onCheckUpdate: () =>
                          AppUpdateService.checkAndPrompt(context),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    SettingTileGroup(
                      axis: Axis.horizontal,
                      children: [
                        SettingActionTile(
                          icon: const Icon(AppGlyph.region),
                          label: l10n.aboutWebsiteLabel,
                          onTap: () =>
                              _openExternalLink('https://${KiraLinks.webHost}'),
                        ),
                        SettingActionTile(
                          icon: SvgPicture.asset(
                            'assets/qq.svg',
                            width: AppIconSize.xl,
                            height: AppIconSize.xl,
                            colorFilter: ColorFilter.mode(
                              InkTheme.maybeOf(context)?.ink ??
                                  const Color(0xFF1EBAFC),
                              BlendMode.srcIn,
                            ),
                          ),
                          label: l10n.aboutQqChannelLabel,
                          onTap: () => _openExternalLink(_qqChannelUrl),
                        ),
                        SettingAnchor(
                          id: 'about.aboutLogTitle',
                          child: SettingActionTile(
                            icon: const Icon(AppGlyph.bugReportOutlined),
                            label: l10n.aboutLogTitle,
                            onTap: () => context.pushNamed(AppRoutes.appLog),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    // 宽屏双列并排，窄屏纵向堆叠。
                    if (ScreenLayout.contentWidth(
                          MediaQuery.sizeOf(context).width,
                        ) >=
                        ScreenLayout.wideBreakpoint)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _buildUpdateSettingsCard(cs, l10n)),
                          const SizedBox(width: AppSpacing.lg),
                          Expanded(child: _buildLegalCard(cs, l10n)),
                        ],
                      )
                    else ...[
                      _buildUpdateSettingsCard(cs, l10n),
                      const SizedBox(height: AppSpacing.lg),
                      _buildLegalCard(cs, l10n),
                    ],
                  ],
                ),
              ),
              // 一言固定在页面底部，不随内容滚动。
              const _HitokotoFooter(),
            ],
          );
        },
      ),
    );
  }
}

class _UpdateCardState extends State<_UpdateCard> {
  /// Available-update body starts open so notes/actions are visible; user can fold to save space.
  bool _cardExpanded = true;

  late bool _useMirror;
  // Tracks the last install status we surfaced a toast for, so the error
  // toast fires once per failure instead of on every rebuild.
  InstallStatus? _lastSurfacedInstallStatus;

  /// extension part 文件里的成员不是 State 子类成员，不能直接调用受保护的
  /// [setState]，统一经由这个转发方法。
  void _setState(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    _useMirror = UserManager().useUpdateMirror;
    AppUpdateService.state.addListener(_onStateChanged);
    InAppInstaller.instance.state.addListener(_onInstallStateChanged);
    InAppInstaller.instance.mirrorFallbackCount.addListener(_onStateChanged);
  }

  @override
  void dispose() {
    AppUpdateService.state.removeListener(_onStateChanged);
    InAppInstaller.instance.state.removeListener(_onInstallStateChanged);
    InAppInstaller.instance.mirrorFallbackCount.removeListener(_onStateChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final state = AppUpdateService.state.value;

    // Idle: a silent fetch is triggered on entering About; render nothing
    // while it resolves (fast), then latest/available/failed cards appear.
    if (state.status == AppUpdateStatus.idle) {
      return const SizedBox.shrink();
    }

    // Latest with current-version release notes: show a compact changelog
    // card so the user can see what's in the version they're running.
    if (state.status == AppUpdateStatus.latest && state.info != null) {
      return _buildCurrentVersionCard(cs, tt, state.info!);
    }

    // Latest without info (e.g. assets empty) or other non-available states
    // below fall through to the checking/failed/available branches.
    if (state.status == AppUpdateStatus.latest) {
      return const SizedBox.shrink();
    }

    if (state.status == AppUpdateStatus.checking) {
      return Card(
        color: cs.surfaceBright,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: cs.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Text(l10n.updateCardChecking, style: tt.bodyMedium),
            ],
          ),
        ),
      );
    }

    if (state.status == AppUpdateStatus.failed) {
      final detail = state.errorDetail;
      return Card(
        color: cs.surfaceBright,
        child: InkWell(
          onTap: widget.onCheckUpdate,
          borderRadius: AppRadius.mdR,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(AppGlyph.errorOutline, size: 20, color: cs.error),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.updateCardFailed, style: tt.bodyMedium),
                      if (detail != null && detail.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            detail,
                            style: tt.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: widget.onCheckUpdate,
                  child: Text(l10n.updateCardRetry),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final info = state.info!;
    final isBeta = info.isBetaChannel;
    final notes = info.releaseNotes.isEmpty
        ? (isBeta ? l10n.updateCiBuildUnstable : l10n.updateNoReleaseNotes)
        : info.releaseNotes;
    final assets = info.assets;

    return Card(
      color: cs.surfaceBright,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Tappable header: version + open release + expand/collapse.
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => setState(() => _cardExpanded = !_cardExpanded),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        info.latestVersion,
                        style: tt.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton(
                      onPressed: () => _showNotesFullscreen(cs, notes),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        textStyle: tt.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: Text(l10n.updateViewNotes),
                    ),
                    IconButton(
                      tooltip: l10n.updateOpenReleasePage,
                      iconSize: 20,
                      visualDensity: VisualDensity.compact,
                      onPressed: _isInstalling
                          ? null
                          : () => _openUrl(info.releasePageUrl),
                      icon: Icon(
                        AppGlyph.openInNew,
                        size: 20,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    Icon(
                      _cardExpanded ? AppGlyph.collapse : AppGlyph.expand,
                      color: cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                ),
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox(width: double.infinity),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (assets.isNotEmpty)
                    _buildInlineAsset(assets.first, cs, tt),
                ],
              ),
            ),
            crossFadeState: _cardExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 200),
            sizeCurve: Curves.easeInOut,
          ),
          // 底部操作行常驻在折叠区之外：镜像 / 跳过。
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
            child: Row(
              children: [
                _buildMirrorCheckbox(cs, tt),
                const Spacer(),
                TextButton(
                  onPressed: _isInstalling ? null : _skipVersion,
                  child: Text(
                    isBeta
                        ? l10n.updateDisableAutoCheck
                        : l10n.updateSkipVersion,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
