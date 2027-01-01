import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:system_fonts/system_fonts.dart';

import '../l10n/app_localizations.dart';
import '../models/app_theme_option.dart';
import '../models/theme_settings.dart';
import '../models/user_manager.dart';
import '../theme/app_glyph.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../utils/app_logger.dart';
import '../utils/app_platform.dart';
import '../utils/display_mode_preference.dart';
import '../utils/font_manager.dart';
import '../utils/native_platform.dart';
import '../utils/screen_layout.dart';
import '../utils/toast.dart';
import '../widgets/app_loading_indicator.dart';
import '../widgets/ink_illustration.dart';
import '../widgets/ink_panel_screen.dart';
import '../widgets/ink_settings.dart';
import '../widgets/select_tile.dart';
import '../widgets/setting_search_target.dart';
import '../widgets/setting_tile_group.dart';
import '../widgets/settings_section.dart';
import '../widgets/text_controller_scope.dart';

part 'appearance/appearance_app_font_card.dart';
part 'appearance/appearance_controls.dart';
part 'appearance/appearance_desktop_font_card.dart';
part 'appearance/appearance_font_picker_dialog.dart';
part 'appearance/appearance_ink_controls.dart';
part 'appearance/appearance_navigation.dart';

class AppearancePage extends StatefulWidget {
  const AppearancePage({super.key});

  @override
  State<AppearancePage> createState() => _AppearancePageState();
}

class _AppearancePageState extends State<AppearancePage>
    with WidgetsBindingObserver {
  final _user = UserManager();
  double? _previewCoverBrightness;
  double? _previewCardShadowElevation;
  List<int> _refreshRates = DisplayModePreference.refreshRates(const []);
  int? _activeRefreshRate;
  Timer? _refreshRateTimer;
  int _refreshRateGeneration = 0;
  bool _refreshRateVisible = false;
  bool _applyingRate = false;

  @override
  void initState() {
    super.initState();
    _user.addListener(_onChanged);
    WidgetsBinding.instance.addObserver(this);
    if (DisplayModePreference.isSupportedPlatform) {
      unawaited(_loadRefreshRates());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _refreshRateVisible = TickerMode.valuesOf(context).enabled;
    _syncRefreshRatePolling();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _syncRefreshRatePolling();
  }

  void _syncRefreshRatePolling() {
    _refreshRateTimer?.cancel();
    final generation = ++_refreshRateGeneration;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (!mounted ||
        !DisplayModePreference.isSupportedPlatform ||
        !_refreshRateVisible ||
        _applyingRate ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed)) {
      return;
    }
    unawaited(_readActiveRefreshRate(generation));
  }

  Future<void> _readActiveRefreshRate(int generation) async {
    var interval = const Duration(seconds: 1);
    int? rate;
    try {
      rate = await DisplayModePreference.activeRefreshRate();
    } catch (e, stack) {
      interval = const Duration(seconds: 5);
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'appearance.active_refresh_rate',
        ),
      );
    }
    // Ignore responses from before a preference/lifecycle change or disposal.
    if (!mounted || generation != _refreshRateGeneration) return;
    if (rate != _activeRefreshRate) {
      setState(() => _activeRefreshRate = rate);
    }
    // A single cancellable timer also observes delayed native mode switches.
    _refreshRateTimer = Timer(
      interval,
      () => unawaited(_readActiveRefreshRate(generation)),
    );
  }

  Future<void> _loadRefreshRates() async {
    try {
      final rates = await DisplayModePreference.loadRefreshRates();
      if (!mounted) return;
      setState(() => _refreshRates = rates);
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'appearance.refresh_rates',
        ),
      );
    }
  }

  Future<void> _selectRefreshRate(int rate) async {
    if (_applyingRate || rate == _user.displayModeRefreshRate) return;
    setState(() => _applyingRate = true);
    _syncRefreshRatePolling();
    await _user.setDisplayModeRefreshRate(rate);
    final applied = await DisplayModePreference.applyRefreshRate(rate);
    if (!mounted) return;
    setState(() => _applyingRate = false);
    _syncRefreshRatePolling();
    final l10n = AppLocalizations.of(context)!;
    showToast(
      context,
      applied
          ? l10n.appearanceRefreshRateRequested(_formatRefreshRate(rate, l10n))
          : l10n.appearanceRefreshRateSaved,
    );
  }

  @override
  void dispose() {
    _refreshRateTimer?.cancel();
    ++_refreshRateGeneration;
    WidgetsBinding.instance.removeObserver(this);
    _user.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _showLogoError(Object error) {
    final l10n = AppLocalizations.of(context)!;
    final reason = switch (error) {
      InterfaceStyleWriteError() => '',
      PlatformException(:final message, :final code) => message ?? code,
      _ => error.toString(),
    };
    showToast(
      context,
      reason.trim().isEmpty
          ? l10n.appearanceLogoSaveFailed
          : l10n.appearanceLogoFailed(reason),
      isError: true,
    );
  }

  Future<void> _switchLogo(int index) async {
    if (_user.logoIndex == index && _user.theme.logoSwitchError == null) return;
    try {
      await _user.setLogoIndex(index);
    } catch (error) {
      // 原始异常与堆栈由 ThemeSettings 记录。
      if (mounted) _showLogoError(error);
      return;
    }
    if (!mounted) return;
    if (_user.theme.logoSwitchError case final error?) {
      _showLogoError(error);
    } else if (Platform.isAndroid || Platform.isIOS) {
      showToast(context, AppLocalizations.of(context)!.appearanceLogoChanged);
    }
  }

  Future<void> _selectInterfaceStyle(InterfaceStyle value) async {
    try {
      await _user.theme.setInterfaceStyle(value);
      if (!mounted) return;
      if (_user.theme.logoSwitchError case final error?) _showLogoError(error);
    } catch (error) {
      // ThemeSettings 已记录原始异常和堆栈，保留当前选中项。
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      final reason = switch (error) {
        InterfaceStyleWriteError() => '',
        PlatformException(:final message, :final code) => message ?? code,
        _ => error.toString(),
      };
      showToast(
        context,
        reason.trim().isEmpty
            ? l10n.appearanceInterfaceStyleSaveFailed
            : l10n.appearanceInterfaceStyleSaveFailedDetail(reason),
        isError: true,
      );
    }
  }

  Future<void> _pickCustomThemeColor() async {
    var selectedColor = _user.customThemeColor;
    final l10n = AppLocalizations.of(context)!;
    final didSelectColor =
        await ColorPicker(
          color: selectedColor,
          onColorChanged: (color) => selectedColor = color,
          pickersEnabled: const <ColorPickerType, bool>{
            ColorPickerType.both: false,
            ColorPickerType.primary: false,
            ColorPickerType.accent: false,
            ColorPickerType.bw: false,
            ColorPickerType.custom: false,
            ColorPickerType.wheel: true,
          },
          enableShadesSelection: false,
          showColorCode: true,
          selectedColorIcon: AppGlyph.check,
          copyPasteBehavior: const ColorPickerCopyPasteBehavior(
            copyIcon: AppGlyph.copyText,
          ),
          colorCodeHasColor: true,
          showEditIconButton: true,
          editIcon: AppGlyph.editOutlined,
          wheelDiameter: 220,
          wheelWidth: 20,
          wheelSquareBorderRadius: 12,
          wheelHasBorder: true,
          heading: Text(l10n.appearanceColorPickerHeading),
          wheelSubheading: Text(l10n.appearanceColorPickerSubheading),
          borderRadius: 12,
        ).showPickerDialog(
          context,
          constraints: const BoxConstraints(maxWidth: 460),
        );

    if (!didSelectColor) return;

    await _user.setCustomThemeColor(selectedColor);
    if (mounted) {
      showToast(
        context,
        l10n.appearanceThemeColorUpdated(_colorToHex(selectedColor)),
      );
    }
  }

  Widget _buildShadowSection(AppLocalizations l10n) {
    final cardShadowElevation =
        _previewCardShadowElevation ?? _user.theme.cardShadowElevation;
    // 阴影卡片不再要标题：滑块自己写着「统一阴影大小」。
    return SettingsSection(
      child: Column(
        children: [
          SettingAnchor(
            id: 'appearance.appearanceCardShadowSize',
            child: _AppearanceSliderControl(
              icon: AppGlyph.viewAgendaOutlined,
              title: l10n.appearanceCardShadowSize,
              valueText: cardShadowElevation.toStringAsFixed(1),
              value: cardShadowElevation,
              min: ThemeSettings.minCardShadowElevation,
              max: ThemeSettings.maxCardShadowElevation,
              divisions: 8,
              onChanged: (value) {
                setState(() => _previewCardShadowElevation = value);
              },
              onChangeEnd: (value) {
                setState(() => _previewCardShadowElevation = null);
                unawaited(_user.theme.setCardShadowElevation(value));
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIconSection(AppLocalizations l10n, TextTheme tt, InkTheme? ink) {
    final logoChoices = Wrap(
      spacing: 16,
      runSpacing: 12,
      children: [
        for (var i = 0; i < UserManager.appLogoPaths.length; i++)
          _LogoOptionTile(
            assetPath: UserManager.appLogoPaths[i],
            selected: _user.logoIndex == i,
            onTap: () => _switchLogo(i),
          ),
      ],
    );
    return SettingAnchor(
      id: 'appearance.appearanceAppIcon',
      child: ink == null
          ? SettingsSection(
              icon: AppGlyph.switchAccountOutlined,
              title: l10n.appearanceAppIcon,
              child: logoChoices,
            )
          : Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n.appearanceAppIcon, style: tt.titleSmall),
                  const SizedBox(height: AppSpacing.md),
                  logoChoices,
                ],
              ),
            ),
    );
  }

  Widget? _buildRefreshRateTile(AppLocalizations l10n, InkTheme? ink) {
    if (!DisplayModePreference.isSupportedPlatform) return null;
    return SettingAnchor(
      id: 'appearance.appearanceRefreshRateTitle',
      child: SettingsChoiceTile(
        leading: const Icon(AppGlyph.monitorHeartOutlined),
        title: Text(l10n.appearanceRefreshRateTitle),
        trailing: SelectTile<int>(
          wrapPillLabel: ink != null,
          value: _user.displayModeRefreshRate,
          items: [
            SelectItem(
              0,
              l10n.appearanceAutoSystem,
              compactLabel: _activeRefreshRate == null
                  ? l10n.appearanceAutoShort
                  : l10n.appearanceAutoRefreshRate(_activeRefreshRate!),
            ),
            for (final rate in _refreshRates)
              SelectItem(
                rate,
                rate == _activeRefreshRate
                    ? l10n.appearanceRefreshRateCurrent(rate)
                    : '$rate Hz',
              ),
          ],
          onChanged: _applyingRate ? (_) {} : _selectRefreshRate,
        ),
      ),
    );
  }

  List<Widget> _buildThemeTiles(
    AppLocalizations l10n,
    ThemeData theme,
    InkTheme? ink,
  ) {
    final modes = [
      SelectItem(ThemeMode.system, l10n.appearanceSystemMode),
      SelectItem(ThemeMode.light, l10n.appearanceLightMode),
      SelectItem(ThemeMode.dark, l10n.appearanceDarkMode),
    ];
    return [
      SettingAnchor(
        id: 'appearance.appearanceInterfaceStyle',
        child: ink != null
            ? _InkStyleSamples(onChanged: _selectInterfaceStyle)
            : ListTile(
                leading: const Icon(AppGlyph.styleOutlined),
                title: Text(l10n.appearanceInterfaceStyle),
                trailing: SelectTile<InterfaceStyle>(
                  value: _user.theme.interfaceStyle,
                  menuMaxCharacters: 4,
                  items: [
                    SelectItem(
                      InterfaceStyle.standard,
                      l10n.appearanceInterfaceStyleDefault,
                    ),
                    SelectItem(
                      InterfaceStyle.ink,
                      l10n.appearanceInterfaceStyleInk,
                    ),
                  ],
                  onChanged: _selectInterfaceStyle,
                ),
              ),
      ),
      SettingAnchor(
        id: 'appearance.appearanceThemeMode',
        child: SettingsChoiceTile(
          leading: const Icon(AppGlyph.settingsBrightness),
          title: Text(l10n.appearanceThemeMode),
          trailing: ink != null
              ? _InkModeSelector(
                  modes: modes,
                  value: _user.themeMode,
                  onChanged: _user.setThemeMode,
                )
              : SelectTile<ThemeMode>(
                  value: _user.themeMode,
                  items: modes,
                  onChanged: (v) => _user.setThemeMode(v),
                ),
        ),
      ),
      _buildCoverBrightnessTile(l10n, theme, ink),
    ];
  }

  Widget _buildCoverBrightnessTile(
    AppLocalizations l10n,
    ThemeData theme,
    InkTheme? ink,
  ) {
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    String percent(double value) => '${(value * 100).round()}%';
    final coverBrightness =
        _previewCoverBrightness ?? _user.darkModeCoverBrightness;
    final label = percent(coverBrightness);
    final brightnessSlider = Slider(
      value: coverBrightness,
      min: UserManager.minDarkModeCoverBrightness,
      divisions:
          ((UserManager.maxDarkModeCoverBrightness -
                      UserManager.minDarkModeCoverBrightness) /
                  0.05)
              .round(),
      label: label,
      semanticFormatterCallback: percent,
      onChanged: (value) {
        setState(() => _previewCoverBrightness = value);
      },
      onChangeEnd: (value) {
        setState(() => _previewCoverBrightness = null);
        unawaited(_user.setDarkModeCoverBrightness(value));
      },
    );
    return SettingAnchor(
      id: 'appearance.appearanceDarkCoverBrightness',
      child: ink != null
          ? _InkSlider(
              icon: AppGlyph.brightnessLowOutlined,
              title: l10n.appearanceDarkCoverBrightness,
              valueText: label,
              slider: brightnessSlider,
            )
          : Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        AppGlyph.brightnessLowOutlined,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(child: Text(l10n.appearanceDarkCoverBrightness)),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(child: brightnessSlider),
                      const SizedBox(width: AppSpacing.md),
                      SizedBox(
                        width: 52,
                        child: Text(
                          label,
                          textAlign: TextAlign.end,
                          style: tt.labelLarge?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }

  List<Widget> _buildColorSections(AppLocalizations l10n, ColorScheme cs) {
    final supportsDynamicColor = AppPlatform.supportsDynamicColor;
    return [
      SettingTileGroup(
        children: [
          if (supportsDynamicColor)
            SettingAnchor(
              id: 'appearance.appearanceDynamicColor',
              child: SwitchListTile(
                secondary: Icon(
                  AppGlyph.colorizeRounded,
                  color: cs.onSurfaceVariant,
                ),
                title: Text(l10n.appearanceDynamicColor),
                value: _user.theme.useDynamicColor,
                onChanged: (value) =>
                    unawaited(_user.theme.setUseDynamicColor(value)),
              ),
            ),
          SettingAnchor(
            id: 'appearance.appearanceAmoledDark',
            child: SwitchListTile(
              secondary: Icon(
                AppGlyph.contrastRounded,
                color: cs.onSurfaceVariant,
              ),
              title: Text(l10n.appearanceAmoledDark),
              value: _user.theme.amoledDark,
              onChanged: (value) => unawaited(_user.theme.setAmoledDark(value)),
            ),
          ),
        ],
      ),
      if (!supportsDynamicColor || !_user.theme.useDynamicColor)
        _buildManualThemeSection(l10n),
    ];
  }

  Widget _buildManualThemeSection(AppLocalizations l10n) => SettingAnchor(
    id: 'appearance.appearanceThemeStyle',
    child: SettingsSection(
      icon: AppGlyph.appearance,
      title: l10n.appearanceThemeStyle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final option in appThemeVariantOptions)
                Tooltip(
                  message: option.localizedDescription(l10n),
                  child: ChoiceChip(
                    label: Text(option.localizedLabel(l10n)),
                    selected: _user.themeVariant == option.variant,
                    showCheckmark: false,
                    onSelected: (_) => _user.setThemeVariant(option.variant),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          SettingAnchor(
            id: 'appearance.appearanceThemeColor',
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final option in appThemeOptions)
                  _ThemeColorTile(
                    color: option.seedColor,
                    selected: _user.themeColor == option.id,
                    onTap: () => _user.setThemeColor(option.id),
                  ),
                _ThemeColorTile(
                  color: _user.customThemeColor,
                  selected: _user.themeColor == customThemeOptionId,
                  onTap: _pickCustomThemeColor,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final ink = InkTheme.maybeOf(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final hp = ScreenLayout.horizontalPadding(screenWidth);
    final isWide =
        ScreenLayout.contentWidth(screenWidth) >= ScreenLayout.wideBreakpoint &&
        MediaQuery.textScalerOf(context).scale(14) <= 21;

    final themeTiles = _buildThemeTiles(l10n, theme, ink);
    final appFontCard = _AppFontCard(user: _user);
    final desktopFontCard = isDesktop
        ? SettingAnchor(
            id: 'appearance.appearanceDesktopFont',
            child: _DesktopFontCard(user: _user),
          )
        : null;
    // 动效开关：与系统无障碍设置取并集，影响页面切换、封面交叉淡化与骨架。
    final motion = SettingAnchor(
      id: 'appearance.appearanceReduceMotionTitle',
      child: SettingsSwitchTile(
        secondary: Icon(
          AppGlyph.motionPhotosOffOutlined,
          color: cs.onSurfaceVariant,
        ),
        title: Text(l10n.appearanceReduceMotionTitle),
        value: _user.theme.reduceMotion,
        onChanged: (value) => unawaited(_user.theme.setReduceMotion(value)),
      ),
    );
    final appearanceCards = [
      if (ink == null) ...[
        SettingTileGroup(children: themeTiles),
        ..._buildColorSections(l10n, cs),
        appFontCard,
        ?desktopFontCard,
        SettingTileGroup(children: [motion]),
      ] else ...[
        InkSettingsGroup(
          number: 1,
          title: l10n.appearanceInterfaceStyle,
          children: themeTiles,
        ),
        InkSettingsGroup(
          number: 2,
          title: l10n.appearanceFontMotionGroup,
          illustration: const InkIllustration(slot: 'appearance/2', width: 48),
          children: [appFontCard, ?desktopFontCard, motion],
        ),
      ],
    ];

    final navTiles = _buildNavTiles(l10n, theme, ink);
    final iconSection = _buildIconSection(l10n, theme.textTheme, ink);
    final refreshRate = _buildRefreshRateTile(l10n, ink);
    final navigationCards = [
      if (ink == null) ...[
        SettingTileGroup(children: navTiles),
        _buildShadowSection(l10n),
        iconSection,
        if (refreshRate != null) SettingTileGroup(children: [refreshRate]),
      ] else ...[
        InkSettingsGroup(
          number: 3,
          title: l10n.appearanceNavigationGroup,
          children: navTiles,
        ),
        InkSettingsGroup(
          number: 4,
          title: l10n.appearanceIconDisplayGroup,
          children: [iconSection, ?refreshRate],
        ),
      ],
    ];

    List<Widget> spaced(Iterable<Widget> cards) => [
      for (final (i, card) in cards.indexed) ...[
        if (i > 0) const SizedBox(height: AppSpacing.sm),
        card,
      ],
    ];

    Widget column(List<Widget> cards) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: spaced(cards),
      ),
    );

    return Scaffold(
      appBar: settingsAppBar(
        context,
        l10n.appearanceTitle,
        slot: 'appearance/0',
      ),
      body: SettingsListView(
        padding: EdgeInsets.fromLTRB(hp, AppSpacing.sm, hp, AppSpacing.sm),
        // 常用外观在左、导航和设备选项在右；大字号回到单列。
        children: isWide
            ? [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    column(appearanceCards),
                    const SizedBox(width: AppSpacing.lg),
                    column(navigationCards),
                  ],
                ),
              ]
            : spaced([...appearanceCards, ...navigationCards]),
      ),
    );
  }
}
