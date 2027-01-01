part of '../ai_config_page.dart';

/// 只编辑当前弹窗的草稿；确认时交回配置，由页面负责保存。
class _ProviderEditor extends StatefulWidget {
  const _ProviderEditor({
    required this.provider,
    required this.l10n,
    required this.promptModelId,
    required this.pickModels,
  });

  final AiProviderConfig? provider;
  final AppLocalizations l10n;
  final Future<String?> Function() promptModelId;
  final Future<Set<String>?> Function(
    String baseUrl,
    String apiKey,
    Iterable<String> models,
  )
  pickModels;

  @override
  State<_ProviderEditor> createState() => _ProviderEditorState();
}

class _ProviderEditorState extends State<_ProviderEditor> {
  static const _custom = 'custom';
  static const _zhipu = AiSettings.builtInZhipuProviderId;
  static const _agnes = 'agnes';
  static const _agnesBaseUrl = 'https://apihub.agnes-ai.com/v1';

  late final TextEditingController _nameCtrl;
  late final TextEditingController _baseUrlCtrl;
  late final TextEditingController _apiKeyCtrl;
  var _preset = _custom;
  var _apiFormat = OpenAiApiFormat.chatCompletions;
  var _obscure = true;
  // 获取模型期间仍可编辑；保留列表引用，等响应返回时再读取当时的选择。
  final _models = <String>[];
  var _selectedModel = '';

  @override
  void initState() {
    super.initState();
    final provider = widget.provider;
    _nameCtrl = TextEditingController(text: provider?.name ?? '');
    _baseUrlCtrl = TextEditingController(text: provider?.baseUrl ?? '');
    _apiKeyCtrl = TextEditingController(text: provider?.apiKey ?? '');
    if (provider == null) return;

    if (provider.id == _zhipu) _preset = _zhipu;
    _apiFormat = provider.apiFormat;
    _selectedModel = provider.model;
    for (final model in {...provider.models, provider.model}) {
      if (model.trim().isNotEmpty) _models.add(model.trim());
    }
    if (_selectedModel.isNotEmpty && !_models.contains(_selectedModel)) {
      _models.add(_selectedModel);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _baseUrlCtrl.dispose();
    _apiKeyCtrl.dispose();
    super.dispose();
  }

  void _changePreset(String? value) {
    if (value == null) return;
    final l10n = widget.l10n;
    setState(() {
      _preset = value;
      _models.clear();
      _selectedModel = '';
      if (value == _zhipu) {
        _nameCtrl.text = l10n.aiConfigZhipuName;
        _baseUrlCtrl.text = AiSettings.defaultBaseUrl;
        _apiFormat = OpenAiApiFormat.chatCompletions;
        _models.addAll(AiSettings.availableModels);
        _selectedModel = AiSettings.defaultModel;
      } else if (value == _agnes) {
        _nameCtrl.text = l10n.aiConfigAgnesName;
        _baseUrlCtrl.text = _agnesBaseUrl;
        _apiFormat = OpenAiApiFormat.chatCompletions;
      } else {
        _baseUrlCtrl.text = '';
        final name = _nameCtrl.text.trim();
        if (name.isEmpty ||
            name == l10n.aiConfigZhipuName ||
            name == l10n.aiConfigAgnesName) {
          _nameCtrl.text = '';
        }
      }
    });
  }

  Future<void> _addModel() async {
    final model = (await widget.promptModelId())?.trim();
    if (!mounted || model == null || model.isEmpty) return;
    setState(() {
      if (!_models.contains(model)) _models.add(model);
      _selectedModel = model;
    });
  }

  void _deleteModel(String model) {
    setState(() {
      _models.removeWhere((item) => item == model);
      if (_selectedModel == model) _selectedModel = _models.firstOrNull ?? '';
    });
  }

  void _clearModels() {
    setState(() {
      _models.clear();
      _selectedModel = '';
    });
  }

  Future<void> _fetchModels() async {
    final result = await widget.pickModels(
      _baseUrlCtrl.text.trim(),
      _apiKeyCtrl.text.trim(),
      _models,
    );
    if (!mounted || result == null || result.isEmpty) return;
    setState(() {
      _models
        ..clear()
        ..addAll(result)
        ..sort();
      if (!_models.contains(_selectedModel)) _selectedModel = _models.first;
    });
  }

  AiProviderConfig _buildResult() {
    final provider = widget.provider;
    final l10n = widget.l10n;
    final customName = _nameCtrl.text.trim();
    final name = switch (_preset) {
      _zhipu => l10n.aiConfigZhipuName,
      _agnes => l10n.aiConfigAgnesName,
      _ =>
        customName.isEmpty
            ? provider?.name ?? l10n.aiConfigCustomProvider
            : customName,
    };
    final key = _apiKeyCtrl.text.trim();
    final model = _selectedModel.trim();
    return AiProviderConfig(
      id: provider?.id ?? 'custom_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      baseUrl: _baseUrlCtrl.text.trim(),
      apiKey: key.isEmpty ? null : key,
      apiFormat: _apiFormat,
      model: model,
      models: {..._models, if (model.isNotEmpty) model}.toList(),
      isBuiltIn: provider?.isBuiltIn ?? false,
      enabled: provider?.enabled ?? true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    return AlertDialog(
      title: Text(
        widget.provider == null
            ? l10n.aiConfigAddProvider
            : l10n.aiConfigEditProvider,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ..._buildProviderFields(),
            const SizedBox(height: AppSpacing.md),
            ..._buildConnectionFields(),
            const SizedBox(height: AppSpacing.md),
            ..._buildModelFields(),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancelButton),
        ),
        FilledButton(
          onPressed: _models.isEmpty
              ? null
              : () => Navigator.pop(context, _buildResult()),
          child: Text(l10n.commentSettingsSaveButton),
        ),
      ],
    );
  }

  List<Widget> _buildProviderFields() {
    final l10n = widget.l10n;
    return [
      SettingAnchor(
        id: 'ai.aiConfigProviderNameLabel',
        child: DropdownButtonFormField<String>(
          icon: const Icon(AppGlyph.arrowDropDown),
          initialValue: _preset,
          decoration: InputDecoration(
            labelText: l10n.aiConfigProviderNameLabel,
            border: const OutlineInputBorder(),
          ),
          items: [
            DropdownMenuItem(
              value: _custom,
              child: Text(l10n.aiConfigCustomProvider),
            ),
            DropdownMenuItem(
              value: _zhipu,
              child: Text(l10n.aiConfigZhipuName),
            ),
            DropdownMenuItem(
              value: _agnes,
              child: Text(l10n.aiConfigAgnesName),
            ),
          ],
          onChanged: _changePreset,
        ),
      ),
      if (_preset == _custom) ...[
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _nameCtrl,
          decoration: InputDecoration(
            labelText: l10n.aiConfigCustomNameLabel,
            hintText: l10n.aiConfigCustomNameHint,
            border: const OutlineInputBorder(),
          ),
        ),
      ],
    ];
  }

  List<Widget> _buildConnectionFields() {
    final l10n = widget.l10n;
    return [
      SettingAnchor(
        id: 'ai.baseUrl',
        child: TextField(
          controller: _baseUrlCtrl,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Base URL',
            hintText: 'https://api.openai.com/v1',
            border: OutlineInputBorder(),
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      SettingAnchor(
        id: 'ai.apiKey',
        child: TextField(
          controller: _apiKeyCtrl,
          onChanged: (_) => setState(() {}),
          obscureText: _obscure,
          decoration: InputDecoration(
            labelText: 'API Key',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: Icon(
                _obscure ? AppGlyph.visibilityOff : AppGlyph.visibility,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
      ),
      if (_preset == _zhipu || _preset == _agnes) ...[
        const SizedBox(height: AppSpacing.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => launchUrl(
              Uri.parse(
                _preset == _zhipu
                    ? 'https://open.bigmodel.cn/apikey/platform'
                    : 'https://platform.agnes-ai.com/settings/apiKeys',
              ),
              mode: LaunchMode.externalApplication,
            ),
            icon: const Icon(AppGlyph.openInNew, size: 14),
            label: Text(
              _preset == _zhipu
                  ? l10n.aiConfigGetZhipuApiKey
                  : l10n.aiConfigGetAgnesApiKey,
            ),
          ),
        ),
      ],
      const SizedBox(height: AppSpacing.md),
      SettingAnchor(
        id: 'ai.aiConfigApiFormatLabel',
        child: DropdownButtonFormField<OpenAiApiFormat>(
          icon: const Icon(AppGlyph.arrowDropDown),
          initialValue: _apiFormat,
          decoration: InputDecoration(
            labelText: l10n.aiConfigApiFormatLabel,
            border: const OutlineInputBorder(),
          ),
          items: [
            for (final format in OpenAiApiFormat.values)
              DropdownMenuItem(value: format, child: Text(format.label)),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _apiFormat = value);
          },
        ),
      ),
    ];
  }

  List<Widget> _buildModelFields() {
    final l10n = widget.l10n;
    final canFetch =
        _baseUrlCtrl.text.trim().isNotEmpty &&
        _apiKeyCtrl.text.trim().isNotEmpty;
    return [
      SettingAnchor(
        id: 'ai.aiConfigDefaultModelLabel',
        child: DropdownButtonFormField<String>(
          icon: const Icon(AppGlyph.arrowDropDown),
          initialValue: _models.contains(_selectedModel)
              ? _selectedModel
              : null,
          decoration: InputDecoration(
            labelText: l10n.aiConfigDefaultModelLabel,
            border: const OutlineInputBorder(),
          ),
          items: [
            if (_models.isEmpty)
              DropdownMenuItem(child: Text(l10n.aiConfigNoSelection)),
            for (final model in _models)
              DropdownMenuItem(value: model, child: Text(model)),
          ],
          onChanged: (value) => setState(() => _selectedModel = value ?? ''),
        ),
      ),
      if (_models.isNotEmpty) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final model in _models)
                InputChip(
                  label: Text(model),
                  deleteIcon: const Icon(AppGlyph.close),
                  onDeleted: () => _deleteModel(model),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
      Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            ActionChip(
              avatar: const Icon(AppGlyph.add, size: 18),
              label: Text(l10n.aiConfigAdd),
              onPressed: _addModel,
            ),
            if (_models.isNotEmpty)
              ActionChip(
                avatar: const Icon(AppGlyph.clearAll, size: 18),
                label: Text(l10n.aiConfigClear),
                onPressed: _clearModels,
              ),
            ActionChip(
              avatar: const Icon(AppGlyph.cloudDownloadOutlined, size: 18),
              label: Text(l10n.aiConfigFetch),
              backgroundColor: canFetch
                  ? Theme.of(context).colorScheme.primaryContainer
                  : null,
              onPressed: canFetch ? _fetchModels : null,
            ),
          ],
        ),
      ),
    ];
  }
}
