import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../api/api_client.dart';
import '../l10n/app_localizations.dart';
import '../models/user_manager.dart';
import '../routing/app_router.dart';
import '../theme/app_glyph.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../utils/app_logger.dart';
import '../utils/dialog_width.dart';
import '../utils/screen_layout.dart';
import '../utils/settings_backup.dart';
import '../utils/settings_reload.dart';
import '../utils/toast.dart';
import '../widgets/ink_illustration.dart';
import '../widgets/ink_settings.dart';
import '../widgets/select_tile.dart';
import '../widgets/setting_search_target.dart';
import '../widgets/setting_tile_group.dart';

class GeneralPage extends StatefulWidget {
  const GeneralPage({super.key});

  @override
  State<GeneralPage> createState() => _GeneralPageState();
}

class _GeneralPageState extends State<GeneralPage> {
  final _user = UserManager();
  final _settingsBackup = SettingsBackupService();
  bool _resetting = false;

  @override
  void initState() {
    super.initState();
    _user.addListener(_onChanged);
  }

  @override
  void dispose() {
    _user.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _resetApp() async {
    if (_resetting) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => const _ResetAppDialog(),
    );
    if (confirmed != true) return;

    setState(() {
      _resetting = true;
    });

    try {
      final removedCount = await _settingsBackup.clearAllPreferences();
      await AppLogger.instance.clear();
      ApiClient().user.clearAuthState();
      await reloadRuntimeSettings();
      if (mounted) {
        showToast(
          context,
          AppLocalizations.of(context)!.appResetToast(removedCount),
        );
      }
    } catch (e) {
      if (mounted) {
        showToast(
          context,
          AppLocalizations.of(context)!.resetFailed(e.toString()),
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _resetting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final screenWidth = MediaQuery.of(context).size.width;
    final hp = ScreenLayout.horizontalPadding(screenWidth);
    final isWide =
        ScreenLayout.contentWidth(screenWidth) >= ScreenLayout.wideBreakpoint;

    final ink = InkTheme.maybeOf(context);
    final settings = [
      SettingAnchor(
        id: 'general.bannerVisibleTitle',
        child: SettingsSwitchTile(
          secondary: const Icon(AppGlyph.viewCarouselOutlined),
          title: Text(l10n.bannerVisibleTitle),
          value: _user.bannerVisible,
          onChanged: _user.setBannerVisible,
        ),
      ),
      SettingAnchor(
        id: 'general.autoCheckClipboardSharedLinksTitle',
        child: SettingsSwitchTile(
          secondary: const Icon(AppGlyph.contentPasteSearchRounded),
          title: Text(l10n.autoCheckClipboardSharedLinksTitle),
          value: _user.general.autoCheckClipboardSharedLinks,
          onChanged: _user.general.setAutoCheckClipboardSharedLinks,
        ),
      ),
      SettingAnchor(
        id: 'general.backExitConfirmTitle',
        child: SettingsSwitchTile(
          secondary: const Icon(AppGlyph.exitToAppRounded),
          title: Text(l10n.backExitConfirmTitle),
          value: _user.theme.backExitConfirm,
          onChanged: _user.theme.setBackExitConfirm,
        ),
      ),
      SettingAnchor(
        id: 'general.novelTitle',
        child: SettingsSwitchTile(
          secondary: const Icon(AppGlyph.novel),
          title: Text(l10n.novelTitle),
          value: _user.showNovel,
          onChanged: _user.theme.setShowNovel,
        ),
      ),
      SettingAnchor(
        id: 'general.languageTitle',
        child: SettingsChoiceTile(
          leading: const Icon(AppGlyph.region),
          title: Text(l10n.languageTitle),
          trailing: SelectTile<String>(
            arrowIcon: AppGlyph.expand,
            checkIcon: AppGlyph.check,
            value: _user.locale,
            items: [
              SelectItem('', l10n.languageSystem),
              SelectItem('zh', l10n.languageSimplified),
              SelectItem('zh-Hant', l10n.languageTraditional),
            ],
            onChanged: _user.setLocale,
          ),
        ),
      ),
      SettingAnchor(
        id: 'general.cacheManagementTitle',
        child: ListTile(
          leading: const Icon(AppGlyph.storageRounded),
          title: Text(l10n.cacheManagementTitle),
          trailing: const Icon(AppGlyph.more),
          onTap: () => context.pushNamed(AppRoutes.cacheManagement),
        ),
      ),
    ];
    final tools = [
      SettingAnchor(
        id: 'general.aiConfigTitle',
        child: ListTile(
          leading: const Icon(AppGlyph.smartToyOutlined),
          title: Text(l10n.aiConfigTitle),
          trailing: const Icon(AppGlyph.more),
          onTap: () => context.pushNamed(AppRoutes.aiConfig),
        ),
      ),
    ];
    final resetColor = _resetting ? null : ink?.danger;
    final reset = SettingAnchor(
      id: 'general.resetAppTitle',
      child: ListTile(
        leading: Icon(AppGlyph.reset, color: resetColor),
        textColor: resetColor,
        title: Text(l10n.resetAppTitle),
        trailing: _resetting
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(AppGlyph.more),
        onTap: _resetting ? null : _resetApp,
      ),
    );
    final settingsGroup = ink == null
        ? SettingTileGroup(children: settings)
        : InkSettingsGroup(
            number: 1,
            title: l10n.generalHabitsGroup,
            children: settings,
          );
    final aiConfigGroup = ink == null
        ? SettingTileGroup(children: tools)
        : InkSettingsGroup(
            number: 2,
            title: l10n.generalToolsGroup,
            illustration: const InkIllustration(slot: 'general/1', width: 48),
            children: tools,
          );
    final resetGroup = ink == null
        ? SettingTileGroup(children: [reset])
        : InkSettingsWarning(child: reset);

    return Scaffold(
      appBar: settingsAppBar(context, l10n.generalTitle, slot: 'general/0'),
      body: SettingsListView(
        padding: EdgeInsets.fromLTRB(hp, 8, hp, 8),
        children: [
          if (isWide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: settingsGroup),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    children: [
                      aiConfigGroup,
                      const SizedBox(height: AppSpacing.md),
                      resetGroup,
                    ],
                  ),
                ),
              ],
            )
          else ...[
            settingsGroup,
            const SizedBox(height: AppSpacing.md),
            aiConfigGroup,
            const SizedBox(height: AppSpacing.md),
            resetGroup,
          ],
        ],
      ),
    );
  }
}

class _ResetAppDialog extends StatefulWidget {
  const _ResetAppDialog();

  @override
  State<_ResetAppDialog> createState() => _ResetAppDialogState();
}

class _ResetAppDialogState extends State<_ResetAppDialog> {
  late final TextEditingController _controller;

  bool _matched(String requiredText) => _controller.text.trim() == requiredText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController()..addListener(_onChanged);
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onChanged)
      ..dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final requiredText = l10n.resetAppTitle;
    final ink = InkTheme.maybeOf(context);

    return AlertDialog(
      scrollable: ink != null,
      title: Text(l10n.confirmResetAppTitle),
      content: SizedBox(
        width: dialogContentWidth(context, 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.resetAppWarning,
              style: ink == null ? null : TextStyle(color: ink.warning),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(l10n.resetAppInstruction(requiredText)),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.confirmTextLabel,
                hintText: requiredText,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancelButton),
        ),
        FilledButton(
          style: ink?.dangerButtonStyle,
          onPressed: _matched(requiredText)
              ? () => Navigator.pop(context, true)
              : null,
          child: Text(l10n.confirmResetButton),
        ),
      ],
    );
  }
}
