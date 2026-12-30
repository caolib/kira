import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_icon_sizes.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_spacing.dart';
import '../../theme/ink_theme.dart';
import '../../utils/novel_tts/novel_tts_controller.dart';
import '../../utils/novel_tts/novel_tts_settings.dart';
import '../../utils/novel_tts/novel_tts_voice.dart';
import '../../widgets/ink_heading.dart';
import '../../widgets/section_header.dart';
import '../../widgets/select_tile.dart';
import '../../widgets/settings_section.dart';

/// 听书设置弹层：声音（含旁白/对话交替）、折叠试听卡片、分角色语速与音调、定时关闭与卷末连播。
class NovelTtsSettingsSheet extends StatefulWidget {
  const NovelTtsSettingsSheet({super.key, required this.controller});

  final NovelTtsController controller;

  @override
  State<NovelTtsSettingsSheet> createState() => _NovelTtsSettingsSheetState();
}

class _NovelTtsSettingsSheetState extends State<NovelTtsSettingsSheet> {
  static const double _previewListMaxHeight = 220;

  NovelTtsVoiceRole _editingRole = NovelTtsVoiceRole.narration;
  bool _previewExpanded = false;
  bool _previewFemaleTab = true;
  late double _rate = widget.controller.settings.rate;
  late int _pitchHz = widget.controller.settings.pitchHz;

  static Color _voiceGenderColor(BuildContext context, bool isFemale) {
    final ink = InkTheme.maybeOf(context);
    if (ink != null) return ink.ink;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isFemale) {
      return isDark ? const Color(0xFFEF5350) : const Color(0xFFE53935);
    }
    return isDark ? const Color(0xFF64B5F6) : const Color(0xFF1E88E5);
  }

  static IconData _voiceGenderIcon(bool isFemale) =>
      isFemale ? Icons.face_3_rounded : Icons.face_6_rounded;

  List<SelectItem<String>> _buildVoiceItems(BuildContext context) {
    final femaleColor = _voiceGenderColor(context, true);
    final maleColor = _voiceGenderColor(context, false);
    return [
      for (final voice in _femaleVoices)
        SelectItem(
          voice.id,
          '${voice.name} · ${voice.description}',
          icon: _voiceGenderIcon(true),
          iconColor: femaleColor,
        ),
      for (var i = 0; i < _maleVoices.length; i++)
        SelectItem(
          _maleVoices[i].id,
          '${_maleVoices[i].name} · ${_maleVoices[i].description}',
          icon: _voiceGenderIcon(false),
          iconColor: maleColor,
          dividerBefore: i == 0,
        ),
    ];
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  NovelTtsVoiceRole _effectiveRole(NovelTtsSettings settings) =>
      settings.separateDialogueVoices
      ? _editingRole
      : NovelTtsVoiceRole.narration;

  void _syncSlidersFromSettings() {
    final settings = widget.controller.settings;
    final role = _effectiveRole(settings);
    _editingRole = role;
    _rate = settings.rateFor(role);
    _pitchHz = settings.pitchHzFor(role);
  }

  void _onChanged() {
    if (!mounted) return;
    setState(_syncSlidersFromSettings);
  }

  void _selectEditingRole(NovelTtsVoiceRole role) {
    final settings = widget.controller.settings;
    setState(() {
      _editingRole = role;
      _rate = settings.rateFor(role);
      _pitchHz = settings.pitchHzFor(role);
    });
  }

  String _sleepLabel(AppLocalizations l10n, NovelTtsSleepTimerMode mode) =>
      switch (mode) {
        NovelTtsSleepTimerMode.off => l10n.novelTtsSleepOff,
        NovelTtsSleepTimerMode.minutes15 => l10n.novelTtsSleepMinutes(15),
        NovelTtsSleepTimerMode.minutes30 => l10n.novelTtsSleepMinutes(30),
        NovelTtsSleepTimerMode.minutes60 => l10n.novelTtsSleepMinutes(60),
        NovelTtsSleepTimerMode.endOfChapter => l10n.novelTtsSleepEndOfChapter,
      };

  String _previewSampleForRole(AppLocalizations l10n, NovelTtsVoiceRole role) =>
      switch (role) {
        NovelTtsVoiceRole.narration => l10n.novelReaderPreviewText,
        NovelTtsVoiceRole.dialogueA => l10n.novelTtsPreviewDialogueA,
        NovelTtsVoiceRole.dialogueB => l10n.novelTtsPreviewDialogueB,
      };

  Widget _selectRow({required String label, required Widget select}) {
    final style = Theme.of(context).textTheme.bodyMedium;
    final title = Text(label, style: style);
    final control = Align(alignment: Alignment.centerRight, child: select);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 大字号下为音色图标、箭头及至少两个汉字留出空间。
          final em = MediaQuery.textScalerOf(
            context,
          ).scale(style?.fontSize ?? 14);
          if (InkTheme.maybeOf(context) != null &&
              constraints.maxWidth <
                  (label.length + 2) * em + 80 + AppSpacing.md) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title,
                const SizedBox(height: AppSpacing.xs),
                control,
              ],
            );
          }
          return Row(
            children: [
              title,
              const SizedBox(width: AppSpacing.md),
              Expanded(child: control),
            ],
          );
        },
      ),
    );
  }

  Widget _voiceRow({
    required Key tileKey,
    required String label,
    required String value,
    required List<SelectItem<String>> items,
    required ValueChanged<String> onChanged,
  }) => _selectRow(
    label: label,
    select: SelectTile<String>(
      key: tileKey,
      value: value,
      items: items,
      menuMaxCharacters: 20,
      pillMaxWidth: double.infinity,
      onChanged: onChanged,
    ),
  );

  static final List<NovelTtsVoice> _femaleVoices = [
    for (final voice in NovelTtsVoice.presets)
      if (voice.isFemale) voice,
  ];

  static final List<NovelTtsVoice> _maleVoices = [
    for (final voice in NovelTtsVoice.presets)
      if (!voice.isFemale) voice,
  ];

  Widget _buildPreviewVoiceTile({
    required BuildContext context,
    required AppLocalizations l10n,
    required NovelTtsVoice voice,
    required NovelTtsVoiceRole activeRole,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final selected = widget.controller.previewVoiceId == voice.id;
    final rowLoading = selected && widget.controller.isPreviewLoading;
    final rowPlaying = selected && widget.controller.isPreviewPlaying;
    final ink = InkTheme.maybeOf(context);
    final radius = ink == null ? AppRadius.smR : BorderRadius.zero;
    final activeColor = ink?.onSolid ?? cs.primary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected
            ? ink?.solid ?? cs.primaryContainer.withValues(alpha: 0.45)
            : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          key: ValueKey('novel-tts-preview-voice-${voice.id}'),
          borderRadius: radius,
          onTap: () => unawaited(
            widget.controller.previewVoice(
              voice.id,
              _previewSampleForRole(l10n, activeRole),
              rate: double.parse(_rate.toStringAsFixed(2)),
              pitchHz: _pitchHz,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs + 2,
            ),
            child: Row(
              children: [
                Icon(
                  _voiceGenderIcon(voice.isFemale),
                  size: AppIconSize.md,
                  color: selected && ink != null
                      ? ink.onSolid
                      : _voiceGenderColor(context, voice.isFemale),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        voice.name,
                        style: tt.bodyMedium?.copyWith(
                          color: selected ? activeColor : null,
                          fontWeight: selected ? FontWeight.w600 : null,
                        ),
                      ),
                      Text(
                        voice.description,
                        style: tt.bodySmall?.copyWith(
                          color: selected && ink != null
                              ? ink.onSolid
                              : cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (rowLoading)
                  SizedBox(
                    width: AppIconSize.md,
                    height: AppIconSize.md,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: activeColor,
                    ),
                  )
                else
                  Icon(
                    rowPlaying
                        ? Icons.stop_circle_outlined
                        : Icons.play_circle_outline,
                    size: AppIconSize.lg,
                    color: selected ? activeColor : cs.onSurfaceVariant,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewCard(
    BuildContext context,
    AppLocalizations l10n,
    NovelTtsVoiceRole activeRole,
  ) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final ink = InkTheme.maybeOf(context);
    final voices = _previewFemaleTab ? _femaleVoices : _maleVoices;
    const toggleKey = ValueKey('novel-tts-preview-card-toggle');
    void toggle() => setState(() => _previewExpanded = !_previewExpanded);

    Tab voiceTab(String title, bool selected) {
      if (ink == null) return Tab(height: 36, text: title);
      return Tab(
        height: 48,
        child: selected
            ? InkStamp(title: title, titleStyle: tt.titleSmall)
            : Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      );
    }

    return Card(
      color: ink?.paper ?? cs.surfaceBright,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (ink != null)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              child: Semantics(
                expanded: _previewExpanded,
                child: SectionHeader(
                  key: toggleKey,
                  title: l10n.novelTtsPreview,
                  titleStyle: tt.titleSmall,
                  icon: Icons.headphones_outlined,
                  trailing: Icon(
                    _previewExpanded ? Icons.expand_less : Icons.expand_more,
                  ),
                  onTap: toggle,
                ),
              ),
            )
          else
            InkWell(
              key: toggleKey,
              onTap: toggle,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.novelTtsPreview,
                        style: tt.titleSmall ?? tt.titleMedium,
                      ),
                    ),
                    Icon(
                      _previewExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: cs.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          if (_previewExpanded) ...[
            if (widget.controller.previewError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, AppSpacing.xs),
                child: Text(
                  widget.controller.previewError!,
                  style: tt.bodySmall?.copyWith(color: cs.error),
                ),
              ),
            DefaultTabController(
              length: 2,
              initialIndex: _previewFemaleTab ? 0 : 1,
              child: TabBar(
                key: const ValueKey('novel-tts-preview-tabs'),
                onTap: (index) =>
                    setState(() => _previewFemaleTab = index == 0),
                indicator: ink == null ? null : const BoxDecoration(),
                labelPadding: ink == null
                    ? null
                    : const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                dividerHeight: ink == null ? null : 2,
                dividerColor:
                    ink?.border ?? cs.outlineVariant.withValues(alpha: 0.4),
                unselectedLabelColor: ink?.ink,
                tabs: [
                  voiceTab(l10n.novelTtsVoiceFemale, _previewFemaleTab),
                  voiceTab(l10n.novelTtsVoiceMale, !_previewFemaleTab),
                ],
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(
                maxHeight: _previewListMaxHeight,
              ),
              child: ListView(
                key: ValueKey(
                  _previewFemaleTab
                      ? 'novel-tts-preview-list-female'
                      : 'novel-tts-preview-list-male',
                ),
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                children: [
                  for (final voice in voices)
                    _buildPreviewVoiceTile(
                      context: context,
                      l10n: l10n,
                      voice: voice,
                      activeRole: activeRole,
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final ink = InkTheme.maybeOf(context);
    final settings = widget.controller.settings;
    final activeRole = _effectiveRole(settings);
    final voiceItems = _buildVoiceItems(context);

    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      children: [
        _buildPreviewCard(context, l10n, activeRole),
        const SizedBox(height: AppSpacing.md),
        SettingsSection(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _voiceRow(
                tileKey: const ValueKey('novel-tts-narration-voice'),
                label: settings.separateDialogueVoices
                    ? l10n.novelTtsNarrationVoice
                    : l10n.novelTtsVoice,
                value: settings.voice.id,
                items: voiceItems,
                onChanged: (value) => widget.controller.updateSettings(
                  settings.copyWith(voiceId: value),
                ),
              ),
              SwitchListTile.adaptive(
                key: const ValueKey('novel-tts-separate-dialogue'),
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.novelTtsSeparateDialogueVoices),
                value: settings.separateDialogueVoices,
                onChanged: (value) => widget.controller.updateSettings(
                  settings.copyWith(separateDialogueVoices: value),
                ),
              ),
              if (settings.separateDialogueVoices) ...[
                _voiceRow(
                  tileKey: const ValueKey('novel-tts-dialogue-voice-a'),
                  label: l10n.novelTtsDialogueVoiceA,
                  value: settings.dialogueVoiceA.id,
                  items: voiceItems,
                  onChanged: (value) => widget.controller.updateSettings(
                    settings.copyWith(dialogueVoiceAId: value),
                  ),
                ),
                _voiceRow(
                  tileKey: const ValueKey('novel-tts-dialogue-voice-b'),
                  label: l10n.novelTtsDialogueVoiceB,
                  value: settings.dialogueVoiceB.id,
                  items: voiceItems,
                  onChanged: (value) => widget.controller.updateSettings(
                    settings.copyWith(dialogueVoiceBId: value),
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Divider(
                  height: 1,
                  color:
                      ink?.border ?? cs.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              if (settings.separateDialogueVoices) ...[
                SegmentedButton<NovelTtsVoiceRole>(
                  key: const ValueKey('novel-tts-role-segment'),
                  showSelectedIcon: ink != null,
                  segments: [
                    ButtonSegment<NovelTtsVoiceRole>(
                      value: NovelTtsVoiceRole.narration,
                      label: Text(l10n.novelTtsNarrationVoice),
                    ),
                    ButtonSegment<NovelTtsVoiceRole>(
                      value: NovelTtsVoiceRole.dialogueA,
                      label: Text(l10n.novelTtsDialogueVoiceA),
                    ),
                    ButtonSegment<NovelTtsVoiceRole>(
                      value: NovelTtsVoiceRole.dialogueB,
                      label: Text(l10n.novelTtsDialogueVoiceB),
                    ),
                  ],
                  selected: {activeRole},
                  onSelectionChanged: (selection) {
                    if (selection.isNotEmpty) {
                      _selectEditingRole(selection.first);
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              Row(
                children: [
                  Text(l10n.novelTtsRate, style: tt.bodyMedium),
                  const Spacer(),
                  Text(
                    '${_rate.toStringAsFixed(2)}x',
                    style: tt.bodyMedium?.copyWith(color: cs.primary),
                  ),
                ],
              ),
              Slider(
                key: const ValueKey('novel-tts-rate-slider'),
                value: _rate.clamp(
                  NovelTtsSettings.minRate,
                  NovelTtsSettings.maxRate,
                ),
                min: NovelTtsSettings.minRate,
                max: NovelTtsSettings.maxRate,
                divisions: 30,
                label: '${_rate.toStringAsFixed(2)}x',
                onChanged: (value) => setState(() => _rate = value),
                onChangeEnd: (value) => widget.controller.updateSettings(
                  settings.withRole(
                    role: activeRole,
                    rate: double.parse(value.toStringAsFixed(2)),
                  ),
                ),
              ),
              Row(
                children: [
                  Text(l10n.novelTtsPitch, style: tt.bodyMedium),
                  const Spacer(),
                  Text(
                    '${_pitchHz >= 0 ? '+' : ''}${_pitchHz}Hz',
                    style: tt.bodyMedium?.copyWith(color: cs.primary),
                  ),
                ],
              ),
              Slider(
                key: const ValueKey('novel-tts-pitch-slider'),
                value: _pitchHz.toDouble().clamp(
                  NovelTtsSettings.minPitchHz.toDouble(),
                  NovelTtsSettings.maxPitchHz.toDouble(),
                ),
                min: NovelTtsSettings.minPitchHz.toDouble(),
                max: NovelTtsSettings.maxPitchHz.toDouble(),
                divisions: 20,
                label: '${_pitchHz >= 0 ? '+' : ''}${_pitchHz}Hz',
                onChanged: (value) => setState(() => _pitchHz = value.round()),
                onChangeEnd: (value) => widget.controller.updateSettings(
                  settings.withRole(role: activeRole, pitchHz: value.round()),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        SettingsSection(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _selectRow(
                label: l10n.novelTtsSleepTimer,
                select: SelectTile<NovelTtsSleepTimerMode>(
                  key: const ValueKey('novel-tts-sleep-select'),
                  value: widget.controller.sleepMode,
                  menuMaxCharacters: ink == null ? null : 8,
                  items: [
                    for (final mode in NovelTtsSleepTimerMode.values)
                      SelectItem(mode, _sleepLabel(l10n, mode)),
                  ],
                  onChanged: widget.controller.setSleepTimer,
                ),
              ),
              SwitchListTile.adaptive(
                key: const ValueKey('novel-tts-auto-next-volume'),
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.novelTtsAutoNextVolume),
                value: settings.autoNextVolume,
                onChanged: (value) => widget.controller.updateSettings(
                  settings.copyWith(autoNextVolume: value),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
