part of '../ai_config_page.dart';

extension _AiConfigProviderDialogs on _AiConfigPageState {
  Future<void> _openProviderConfigDialog({String? targetId}) async {
    final l10n = AppLocalizations.of(context)!;
    final searchTarget = targetId ?? SettingSearchScope.targetOf(context);
    if (!mounted) return;
    await showAppSheet<void>(
      context,
      title: l10n.aiConfigProvidersTitle,
      child: SettingSearchScope(
        targetId: searchTarget,
        child: ListenableBuilder(
          listenable: _settings,
          builder: (ctx, _) {
            final providers = _settings.providers;
            Widget providerTile(int i) {
              final provider = providers[i];
              final editButton = IconButton(
                tooltip: l10n.aiConfigEdit,
                icon: const Icon(AppGlyph.editOutlined),
                onPressed: () => _openProviderEditor(provider: provider),
              );
              return ListTile(
                leading: Switch(
                  value: provider.enabled,
                  onChanged: (enabled) =>
                      _settings.setProviderEnabled(provider.id, enabled),
                ),
                title: Text(provider.name),
                subtitle: Text(
                  l10n.aiConfigProviderSummary(
                    provider.models.length,
                    provider.apiFormat.label,
                    provider.baseUrl,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                isThreeLine: true,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (i == 0)
                      SettingAnchor(
                        id: searchTarget == 'ai.aiConfigAddProvider'
                            ? 'ai.aiConfigEditProvider'
                            : searchTarget ?? 'ai.aiConfigProvidersTitle',
                        child: editButton,
                      )
                    else
                      editButton,
                    if (!provider.isBuiltIn)
                      IconButton(
                        tooltip: l10n.deleteButton,
                        icon: Icon(
                          AppGlyph.delete,
                          color: Theme.of(ctx).colorScheme.error,
                        ),
                        onPressed: () => _settings.removeProvider(provider.id),
                      ),
                  ],
                ),
              );
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: SettingAnchor(
                      id: 'ai.aiConfigAddProvider',
                      child: TextButton.icon(
                        onPressed: () => _openProviderEditor(),
                        icon: const Icon(AppGlyph.add, size: 18),
                        label: Text(l10n.aiConfigAdd),
                      ),
                    ),
                  ),
                ),
                const Divider(height: 12),
                Flexible(
                  child: searchTarget == null
                      ? ListView.builder(
                          shrinkWrap: true,
                          itemCount: providers.length,
                          itemBuilder: (_, i) => providerTile(i),
                        )
                      : SingleChildScrollView(
                          child: Column(
                            children: [
                              for (var i = 0; i < providers.length; i++)
                                providerTile(i),
                            ],
                          ),
                        ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _openProviderEditor({
    AiProviderConfig? provider,
    String? targetId,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final searchTarget = targetId ?? SettingSearchScope.targetOf(context);
    final result = await showDialog<AiProviderConfig>(
      context: context,
      builder: (_) => SettingSearchScope(
        targetId: searchTarget,
        child: _ProviderEditor(
          provider: provider,
          l10n: l10n,
          promptModelId: () => _promptModelId(l10n),
          pickModels: (baseUrl, apiKey, models) =>
              _pickProviderModels(l10n, baseUrl, apiKey, models),
        ),
      ),
    );
    if (result == null) return;
    await _settings.upsertProvider(result);
    if (mounted) showToast(context, l10n.aiConfigProviderSaved);
  }

  Future<String?> _promptModelId(AppLocalizations l10n) {
    var model = '';
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.aiConfigAddModel),
        content: TextField(
          onChanged: (value) => model = value,
          autofocus: true,
          decoration: InputDecoration(
            labelText: l10n.aiConfigModelIdLabel,
            hintText: 'gpt-4o-mini',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancelButton),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, model.trim()),
            child: Text(l10n.aiConfigAdd),
          ),
        ],
      ),
    );
  }

  Future<Set<String>?> _pickProviderModels(
    AppLocalizations l10n,
    String baseUrl,
    String apiKey,
    Iterable<String> models,
  ) async {
    if (baseUrl.isEmpty || apiKey.isEmpty) {
      showToast(context, l10n.aiConfigFillBaseUrlAndApiKey, isError: true);
      return null;
    }

    List<String> fetched;
    try {
      fetched = await _api.fetchModels(baseUrl: baseUrl, apiKey: apiKey);
    } catch (e) {
      if (!mounted) return null;
      showToast(
        context,
        l10n.aiConfigFetchModelsFailed(NetworkError.message(e, l10n: l10n)),
        isError: true,
      );
      return null;
    }
    if (!mounted) return null;
    if (fetched.isEmpty) {
      showToast(context, l10n.aiConfigNoAvailableModels, isError: true);
      return null;
    }

    var modelFilter = '';
    final selected = models.toSet();
    return showDialog<Set<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) {
          final visibleModels = fetched
              .where(
                (model) => model.toLowerCase().contains(
                  modelFilter.trim().toLowerCase(),
                ),
              )
              .toList();
          return AlertDialog(
            title: Text(l10n.aiConfigAddModel),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    decoration: InputDecoration(
                      hintText: l10n.aiConfigSearchModel,
                      prefixIcon: const Icon(AppGlyph.search),
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (value) => setDialog(() => modelFilter = value),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  CheckboxListTile(
                    dense: true,
                    value: selected.length == fetched.length,
                    tristate:
                        selected.isNotEmpty && selected.length < fetched.length,
                    title: Text(l10n.selectAll),
                    onChanged: (checked) {
                      setDialog(() {
                        selected.clear();
                        if (checked == true) selected.addAll(fetched);
                      });
                    },
                  ),
                  const Divider(height: 1),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: visibleModels.length,
                      itemBuilder: (_, index) {
                        final model = visibleModels[index];
                        return CheckboxListTile(
                          dense: true,
                          value: selected.contains(model),
                          title: Text(model),
                          onChanged: (checked) {
                            setDialog(() {
                              if (checked == true) {
                                selected.add(model);
                              } else {
                                selected.remove(model);
                              }
                            });
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(l10n.cancelButton),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, selected),
                child: Text(l10n.aiConfigAddSelected),
              ),
            ],
          );
        },
      ),
    );
  }
}
