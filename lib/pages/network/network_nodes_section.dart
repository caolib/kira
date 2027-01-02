part of '../network_page.dart';

extension _NetworkNodesSection on _NetworkPageState {
  Widget _buildNodesSection(
    AppLocalizations l10n,
    TextTheme tt,
    ColorScheme cs, {
    required bool isWide,
  }) {
    final isFixed =
        _user.networkSelectionMode == NetworkSelectionMode.fixedNode;
    final cards = [
      _nodeGroup(cs, [
        for (final host in hotApiHosts)
          _buildNode(host, l10n, tt, cs, selectable: isFixed),
      ]),
      _nodeGroup(cs, [
        Text(
          l10n.networkOtherRouteGroup,
          style: tt.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final host in _networkApi.getExtraApiHosts())
          _buildNode(host, l10n, tt, cs, extra: true),
      ]),
    ];

    return SettingAnchor(
      id: 'network.networkNodesSectionTitle',
      child: SettingsSection(
        icon: AppGlyph.altRouteRounded,
        title: l10n.networkNodesSectionTitle,
        trailing: SettingAnchor(
          id: 'network.networkSelectionMode',
          child: SelectTile<NetworkSelectionMode>(
            value: _user.networkSelectionMode,
            items: [
              SelectItem(
                NetworkSelectionMode.automatic,
                l10n.networkModeAutomatic,
              ),
              SelectItem(
                NetworkSelectionMode.fixedNode,
                l10n.networkModeFixedNodeShort,
              ),
            ],
            onChanged: _setSelectionMode,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: AppSpacing.md),
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < cards.length; i++) ...[
                    if (i > 0) const SizedBox(width: AppSpacing.md),
                    Expanded(child: cards[i]),
                  ],
                ],
              )
            else
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpacing.md),
                cards[i],
              ],
            const SizedBox(height: AppSpacing.md),
            SettingTileGroup(
              children: [
                SettingAnchor(
                  id: 'network.networkAutoTestEnabled',
                  child: SwitchListTile(
                    title: Text(l10n.networkAutoTestEnabled),
                    value: _user.network.autoTestEnabled,
                    onChanged: _user.network.setAutoTestEnabled,
                  ),
                ),
                if (_user.network.autoTestEnabled)
                  SettingAnchor(
                    id: 'network.networkAutoTestInterval',
                    child: ListTile(
                      title: Text(l10n.networkAutoTestInterval),
                      trailing: SelectTile<int>(
                        value: _user.network.autoTestIntervalHours,
                        items: [
                          for (final hours
                              in NetworkSettings.autoTestIntervalOptions)
                            SelectItem(hours, '${hours}h'),
                        ],
                        onChanged: _user.network.setAutoTestIntervalHours,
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

  Widget _nodeGroup(ColorScheme cs, List<Widget> children) {
    return Material(
      color: Color.alphaBlend(
        cs.surfaceContainerHighest.withValues(alpha: .25),
        cs.surface,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.resolve(context, AppRadius.lgR),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: .7)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }

  Widget _buildNode(
    String host,
    AppLocalizations l10n,
    TextTheme tt,
    ColorScheme cs, {
    bool selectable = false,
    bool extra = false,
  }) {
    final results = extra ? _extraLatencies : _latencyTester.latencies;
    final pending = (extra ? _pendingExtra : _latencyTester.pendingHosts)
        .contains(host);
    final untested = !pending && !results.containsKey(host);
    final latency = results[host];
    final color = untested
        ? cs.onSurfaceVariant
        : _nodeTone(pending, latency).color(context);
    final selected = selectable && host == _user.fixedNodeHost;
    final active = !extra && host == _currentHost;
    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      child: Row(
        children: [
          SizedBox(
            width: AppIconSize.sm,
            child: selected
                ? Icon(AppGlyph.check, size: AppIconSize.sm, color: cs.primary)
                : Center(child: _LatencyDot(color: color)),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Tooltip(
              message: host,
              excludeFromSemantics: true,
              child: Text(
                host,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: tt.bodyMedium?.copyWith(
                  color: active || selected ? cs.primary : cs.onSurface,
                  fontWeight: active || selected
                      ? FontWeight.w700
                      : FontWeight.w500,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          _buildLatencyText(
            isPending: pending,
            untested: untested && !extra,
            latency: latency,
            color: color,
            tt: tt,
            l10n: l10n,
          ),
        ],
      ),
    );
    if (extra) return content;
    return Semantics(
      value: active ? l10n.networkCurrentInUse : null,
      selected: selectable ? selected : null,
      button: selectable,
      child: Ink(
        decoration: BoxDecoration(
          color: active ? cs.primary.withValues(alpha: .1) : null,
          borderRadius: AppRadius.mdR,
          border: Border.all(color: selected ? cs.primary : Colors.transparent),
        ),
        child: InkWell(
          borderRadius: AppRadius.mdR,
          onTap: selectable && !pending
              ? () => _user.setFixedNodeHost(host)
              : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: kMinInteractiveDimension,
            ),
            child: content,
          ),
        ),
      ),
    );
  }

  Widget _buildLatencyText({
    required bool isPending,
    required bool untested,
    required int? latency,
    required Color color,
    required TextTheme tt,
    required AppLocalizations l10n,
  }) {
    final String label;
    if (untested) {
      label = '—';
    } else if (isPending) {
      return SizedBox(
        width: 12,
        height: 12,
        child: CircularProgressIndicator(strokeWidth: 2, color: color),
      );
    } else {
      label = latency == null ? l10n.networkTimeout : '$latency ms';
    }
    return Text(
      label,
      style: tt.labelMedium?.copyWith(
        color: color,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
