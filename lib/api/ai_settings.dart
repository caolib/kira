import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_localizations.dart';
import '../utils/app_logger.dart';

part 'ai_api_parts/ai_settings_providers.dart';

// 持久化字段不能把错误类型转成字符串；可选字段用可空类型保留旧版默认值。
T _aiField<T>(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is T) return value;
  throw FormatException('Invalid AI setting field: $key');
}

/// 恢复可用项，但有任何损坏时禁止自动迁移覆盖原记录。
({List<T> items, bool damaged}) _readAiRecords<T>(
  Object? raw,
  T Function(Map<String, dynamic>) parse,
) {
  final items = <T>[];
  if (raw == null) return (items: items, damaged: false);
  if (raw is! String) return (items: items, damaged: true);

  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException catch (error, stack) {
    // FormatException.toString() 会带上包含密钥或提示词的原文片段。
    unawaited(
      AppLogger.instance.recordWarning(
        error.message,
        stackTrace: stack,
        source: 'ai_settings.decode',
      ),
    );
    return (items: items, damaged: true);
  }
  if (decoded is! List) return (items: items, damaged: true);

  final ids = <String>{};
  for (final item in decoded) {
    if (item is! Map<String, dynamic>) continue;
    final id = item['id'];
    if (id is! String || id.trim().isEmpty || ids.contains(id)) continue;
    try {
      items.add(parse(item));
      ids.add(id);
    } on FormatException catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'ai_settings.record',
        ),
      );
    }
  }
  return (items: items, damaged: items.length != decoded.length);
}

/// Prompt preset item.
class PromptPreset {
  final String id;
  final String name;
  final String prompt;
  final bool isBuiltIn;

  const PromptPreset({
    required this.id,
    required this.name,
    required this.prompt,
    this.isBuiltIn = false,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'prompt': prompt,
    'isBuiltIn': isBuiltIn,
  };

  factory PromptPreset.fromJson(Map<String, dynamic> json) => PromptPreset(
    id: _aiField<String>(json, 'id'),
    name: _aiField<String>(json, 'name'),
    prompt: _aiField<String>(json, 'prompt'),
    isBuiltIn: _aiField<bool?>(json, 'isBuiltIn') ?? false,
  );

  PromptPreset copyWith({String? name, String? prompt}) => PromptPreset(
    id: id,
    name: name ?? this.name,
    prompt: prompt ?? this.prompt,
    isBuiltIn: isBuiltIn,
  );
}

enum AiAutoSummaryTiming { onOpen, afterPreload }

enum OpenAiApiFormat { chatCompletions, responses }

extension OpenAiApiFormatLabel on OpenAiApiFormat {
  String get label => switch (this) {
    OpenAiApiFormat.chatCompletions => 'chat',
    OpenAiApiFormat.responses => 'responses',
  };
}

class AiProviderConfig {
  final String id;
  final String name;
  final String baseUrl;
  final String? apiKey;
  final OpenAiApiFormat apiFormat;
  final String model;
  final List<String> models;
  final bool isBuiltIn;
  final bool enabled;

  const AiProviderConfig({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.apiFormat,
    required this.model,
    required this.models,
    this.apiKey,
    this.isBuiltIn = false,
    this.enabled = true,
  });

  bool get hasConfig =>
      (apiKey?.trim().isNotEmpty ?? false) && baseUrl.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'baseUrl': baseUrl,
    'apiKey': apiKey,
    'apiFormat': apiFormat.name,
    'model': model,
    'models': models,
    'isBuiltIn': isBuiltIn,
    'enabled': enabled,
  };

  factory AiProviderConfig.fromJson(Map<String, dynamic> json) {
    final models = _aiField<List?>(json, 'models') ?? const [];
    if (models.any((model) => model is! String)) {
      throw const FormatException('Invalid AI provider models');
    }
    final model = _aiField<String?>(json, 'model') ?? AiSettings.defaultModel;
    return AiProviderConfig(
      id: _aiField<String>(json, 'id'),
      name:
          _aiField<String?>(json, 'name') ??
          AiSettings._l10n.aiConfigCustomProvider,
      baseUrl: _aiField<String?>(json, 'baseUrl') ?? AiSettings.defaultBaseUrl,
      apiKey: _aiField<String?>(json, 'apiKey'),
      apiFormat: AiSettings.parseApiFormatName(
        _aiField<String?>(json, 'apiFormat'),
      ),
      model: model,
      models: models.isEmpty ? [model] : List<String>.from(models),
      isBuiltIn: _aiField<bool?>(json, 'isBuiltIn') ?? false,
      enabled: _aiField<bool?>(json, 'enabled') ?? true,
    );
  }

  AiProviderConfig copyWith({
    String? name,
    String? baseUrl,
    Object? apiKey = _unset,
    OpenAiApiFormat? apiFormat,
    String? model,
    List<String>? models,
    bool? isBuiltIn,
    bool? enabled,
  }) => AiProviderConfig(
    id: id,
    name: name ?? this.name,
    baseUrl: baseUrl ?? this.baseUrl,
    apiKey: identical(apiKey, _unset) ? this.apiKey : apiKey as String?,
    apiFormat: apiFormat ?? this.apiFormat,
    model: model ?? this.model,
    models: models ?? this.models,
    isBuiltIn: isBuiltIn ?? this.isBuiltIn,
    enabled: enabled ?? this.enabled,
  );

  static const Object _unset = Object();
}

/// Local settings for OpenAI-compatible model providers.
///
/// API keys and model choices are stored only in local SharedPreferences.
class AiSettings extends ChangeNotifier {
  static final AiSettings _instance = AiSettings._();
  factory AiSettings() => _instance;
  AiSettings._();

  static const _keyApiKey = 'zhipu_api_key';
  static const _keyBaseUrl = 'zhipu_base_url';
  static const _keyApiFormat = 'zhipu_api_format';
  static const _keyModel = 'zhipu_model';
  static const _keyProviders = 'ai_providers';
  static const _keyActiveProvider = 'ai_active_provider';
  static const _keySummaryEnabled = 'zhipu_summary_enabled';
  static const _keySpoilerAnalysis = 'zhipu_spoiler_analysis';
  static const _keyPresets = 'zhipu_prompt_presets';
  static const _keyActivePreset = 'zhipu_active_preset';
  static const _keyAutoSummary = 'zhipu_auto_summary';
  static const _keyAutoSummaryMin = 'zhipu_auto_summary_min';
  static const _keyAutoSummaryTiming = 'zhipu_auto_summary_timing';
  static const _keySummaryCollapsed = 'zhipu_summary_collapsed';
  static const _keySpoilerWarn = 'zhipu_spoiler_warn';
  static const _keyCustomModels = 'zhipu_custom_models';

  /// Common models; the first one is the default.
  static const availableModels = <String>[
    'glm-4-Flash-250414',
    'glm-4.5-flash',
    'glm-4.7-flash',
  ];

  static const defaultModel = 'glm-4.5-flash';
  static const defaultBaseUrl = 'https://open.bigmodel.cn/api/paas/v4';
  static const builtInZhipuProviderId = 'zhipu_bigmodel';

  /// Built-in preset ID.
  static const presetBasicId = 'basic';

  /// Legacy built-in style preset IDs, kept only for migration.
  static const _legacyPresetSharpId = 'sharp';
  static const _legacyPresetWarmId = 'warm';

  /// Legacy built-in spoiler preset ID, kept only for migration.
  static const presetSpoilerId = 'spoiler';

  static AppLocalizations get _l10n {
    final locale = PlatformDispatcher.instance.locale;
    if (locale.languageCode == 'zh' && locale.scriptCode == 'Hant') {
      return lookupAppLocalizations(
        const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      );
    }
    return lookupAppLocalizations(const Locale('zh'));
  }

  static String get _legacyDefaultPromptBasic =>
      _l10n.aiLegacyDefaultPromptBasic;
  static String get defaultPromptBasic => _l10n.aiDefaultPromptBasic;

  /// Requirements appended to the active prompt when spoiler analysis is enabled.
  static String get spoilerAnalysisPromptAppendix =>
      _l10n.aiSpoilerAnalysisPromptAppendix;

  /// Backward-compatible getter; spoiler analysis is now appended dynamically.
  static String get defaultPromptSpoiler =>
      '$defaultPromptBasic\n\n$spoilerAnalysisPromptAppendix';

  /// Backward-compatible getter.
  static String get defaultSummaryPrompt => defaultPromptBasic;

  static List<PromptPreset> get builtInPresets => [
    PromptPreset(
      id: presetBasicId,
      name: _l10n.aiPromptBasicName,
      prompt: defaultPromptBasic,
      isBuiltIn: true,
    ),
  ];

  String? _apiKey;
  String _baseUrl = defaultBaseUrl;
  OpenAiApiFormat _apiFormat = OpenAiApiFormat.chatCompletions;
  String _model = defaultModel;
  String _summaryPrompt = defaultPromptBasic;
  bool _loaded = false;
  bool _summaryEnabled = false;
  bool _spoilerAnalysis = false;
  bool _autoSummary = false;
  int _autoSummaryMin = 30;
  AiAutoSummaryTiming _autoSummaryTiming = AiAutoSummaryTiming.onOpen;
  bool _summaryCollapsed = true;
  bool _spoilerWarn = true;
  List<PromptPreset> _presets = List.from(builtInPresets);
  String _activePresetId = presetBasicId;
  List<String> _customModels = [];
  List<AiProviderConfig> _providers = [];
  String _activeProviderId = builtInZhipuProviderId;

  String? get apiKey => _apiKey;
  String get baseUrl => _baseUrl;
  OpenAiApiFormat get apiFormat => _apiFormat;
  String get model => _model;
  String get summaryPrompt => _summaryPrompt;
  bool get hasApiKey => activeProvider.hasConfig;
  bool get hasConfig => activeProvider.enabled && activeProvider.hasConfig;
  bool get summaryEnabled => _summaryEnabled;
  bool get spoilerAnalysis => _spoilerAnalysis;
  bool get autoSummary => _autoSummary;
  int get autoSummaryMin => _autoSummaryMin;
  AiAutoSummaryTiming get autoSummaryTiming => _autoSummaryTiming;
  bool get summaryCollapsed => _summaryCollapsed;
  bool get spoilerWarn => _spoilerWarn;
  List<PromptPreset> get presets => List.unmodifiable(_presets);
  String get activePresetId => _activePresetId;
  List<String> get customModels => List.unmodifiable(_customModels);
  List<AiProviderConfig> get providers => List.unmodifiable(_providers);
  List<AiProviderConfig> get enabledProviders => List.unmodifiable(
    _providers.where((p) => p.enabled && p.hasConfig && p.models.isNotEmpty),
  );
  String get activeProviderId => _activeProviderId;

  AiProviderConfig get activeProvider {
    if (_providers.isEmpty) return _defaultZhipuProvider();
    final enabled = _providers.where((p) => p.enabled).toList();
    final candidates = enabled.isEmpty ? _providers : enabled;
    return candidates.where((p) => p.id == _activeProviderId).firstOrNull ??
        candidates.first;
  }

  PromptPreset? get activePreset =>
      _presets.where((p) => p.id == _activePresetId).firstOrNull;

  Future<void> load() async {
    if (_loaded) return;
    await _loadFromPrefs();
    _loaded = true;
    notifyListeners();
  }

  /// 重新从 SharedPreferences 读取全部 AI 设置(导入备份 / 清除数据后调用)。
  ///
  /// [load] 由 `_loaded` 守卫,进程内只生效一次;导入备份后 prefs 已变,
  /// 必须走这条路径才能让内存态跟上。
  Future<void> reloadFromPrefs({bool persistMigrations = true}) =>
      _loadFromPrefs(persistMigrations: persistMigrations);

  Future<void> _loadFromPrefs({bool persistMigrations = true}) async {
    final sp = await SharedPreferences.getInstance();
    _apiKey = sp.getString(_keyApiKey);
    _baseUrl = sp.getString(_keyBaseUrl) ?? defaultBaseUrl;
    _apiFormat = _parseApiFormat(sp.getString(_keyApiFormat));
    _model = sp.getString(_keyModel) ?? defaultModel;
    _summaryEnabled = sp.getBool(_keySummaryEnabled) ?? false;
    _spoilerAnalysis = sp.getBool(_keySpoilerAnalysis) ?? false;
    _autoSummary = sp.getBool(_keyAutoSummary) ?? false;
    _autoSummaryMin = sp.getInt(_keyAutoSummaryMin) ?? 30;
    _autoSummaryTiming = _parseAutoSummaryTiming(
      sp.getString(_keyAutoSummaryTiming),
    );
    _summaryCollapsed = sp.getBool(_keySummaryCollapsed) ?? true;
    _spoilerWarn = sp.getBool(_keySpoilerWarn) ?? true;
    // 默认模型随提供商一起迁移，校验记录前不改写旧版字段。
    _customModels = sp.getStringList(_keyCustomModels) ?? [];
    await _loadProviders(sp, persistMigrations: persistMigrations);
    await _loadPresets(sp, persistMigrations: persistMigrations);
    _syncPrompt();
    _loaded = true;
    notifyListeners();
  }

  static OpenAiApiFormat parseApiFormatName(String? value) {
    for (final format in OpenAiApiFormat.values) {
      if (format.name == value) return format;
    }
    return OpenAiApiFormat.chatCompletions;
  }

  AiAutoSummaryTiming _parseAutoSummaryTiming(String? value) {
    for (final timing in AiAutoSummaryTiming.values) {
      if (timing.name == value) return timing;
    }
    return AiAutoSummaryTiming.onOpen;
  }

  OpenAiApiFormat _parseApiFormat(String? value) {
    return parseApiFormatName(value);
  }

  Future<void> _loadPresets(
    SharedPreferences sp, {
    bool persistMigrations = true,
  }) async {
    final raw = sp.get(_keyPresets);
    final stored = _readAiRecords(raw, PromptPreset.fromJson);
    final active = sp.get(_keyActivePreset);
    _activePresetId = active is String ? active : presetBasicId;
    var migrated = false;
    final presets = <PromptPreset>[];
    for (final preset in stored.items) {
      final current = _migrateStoredPreset(preset);
      if (!identical(current, preset)) migrated = true;
      if (!_shouldKeepStoredPreset(current)) {
        migrated = true;
        continue;
      }
      presets.add(current);
    }
    // Saved copies override defaults. First use needs no preset write.
    for (final builtIn in builtInPresets) {
      if (presets.every((p) => p.id != builtIn.id)) {
        presets.insert(
          builtIn == builtInPresets[0] ? 0 : presets.length,
          builtIn,
        );
        if (raw != null) migrated = true;
      }
    }
    _presets = presets;
    if (_activePresetId == presetSpoilerId ||
        _presets.every((preset) => preset.id != _activePresetId)) {
      _activePresetId = presetBasicId;
      migrated = true;
    }
    if (migrated && persistMigrations && !stored.damaged && active is String?) {
      await sp.setString(
        _keyPresets,
        jsonEncode(_presets.map((e) => e.toJson()).toList()),
      );
      await sp.setString(_keyActivePreset, _activePresetId);
    }
  }

  PromptPreset _migrateStoredPreset(PromptPreset preset) {
    if (preset.id == presetBasicId &&
        preset.isBuiltIn &&
        preset.prompt == _legacyDefaultPromptBasic) {
      return builtInPresets.first;
    }
    return preset;
  }

  bool _shouldKeepStoredPreset(PromptPreset preset) {
    final isLegacyBuiltInStyle =
        preset.id == _legacyPresetSharpId || preset.id == _legacyPresetWarmId;
    if (isLegacyBuiltInStyle &&
        (preset.isBuiltIn || preset.name == '毒辣风格' || preset.name == '温和风格')) {
      return false;
    }
    if (preset.id == presetSpoilerId &&
        (preset.isBuiltIn || preset.name == '带剧透分析的提示词')) {
      return false;
    }
    final isCurrentBuiltIn = builtInPresets.any(
      (builtIn) => builtIn.id == preset.id,
    );
    return !preset.isBuiltIn || isCurrentBuiltIn;
  }

  Future<void> _savePresets() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      _keyPresets,
      jsonEncode(_presets.map((e) => e.toJson()).toList()),
    );
  }

  void _syncPrompt() {
    final preset = activePreset;
    final basePrompt = preset?.prompt.trim().isNotEmpty == true
        ? preset!.prompt.trim()
        : defaultPromptBasic;
    _summaryPrompt = _spoilerAnalysis
        ? '$basePrompt\n\n$spoilerAnalysisPromptAppendix'
        : basePrompt;
  }

  Future<void> setApiKey(String? key) async {
    final trimmed = key?.trim();
    final provider = activeProvider.copyWith(
      apiKey: trimmed == null || trimmed.isEmpty ? null : trimmed,
    );
    await _replaceProvider(provider);
    notifyListeners();
  }

  Future<void> setBaseUrl(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;
    await _replaceProvider(activeProvider.copyWith(baseUrl: trimmed));
    notifyListeners();
  }

  Future<void> setApiFormat(OpenAiApiFormat format) async {
    await _replaceProvider(activeProvider.copyWith(apiFormat: format));
    notifyListeners();
  }

  Future<void> setProviderConfig({
    String? name,
    required String baseUrl,
    required OpenAiApiFormat apiFormat,
    required String? apiKey,
  }) async {
    final trimmedBaseUrl = baseUrl.trim();
    final trimmedKey = apiKey?.trim();
    final provider = activeProvider.copyWith(
      name: name,
      baseUrl: trimmedBaseUrl.isEmpty ? null : trimmedBaseUrl,
      apiFormat: apiFormat,
      apiKey: trimmedKey == null || trimmedKey.isEmpty ? null : trimmedKey,
    );
    await _replaceProvider(provider);
    notifyListeners();
  }

  Future<void> setActiveProvider(String id) async {
    if (_providers.every((p) => p.id != id)) return;
    _activeProviderId = id;
    _syncActiveProviderFields();
    await _saveProviders();
    notifyListeners();
  }

  Future<void> setProviderEnabled(String id, bool enabled) async {
    final idx = _providers.indexWhere((p) => p.id == id);
    if (idx < 0) return;
    _providers[idx] = _providers[idx].copyWith(enabled: enabled);
    if (!enabled && _activeProviderId == id) {
      _activeProviderId =
          _providers.where((p) => p.enabled && p.id != id).firstOrNull?.id ??
          id;
    } else if (enabled &&
        !_providers.any((p) => p.id == _activeProviderId && p.enabled)) {
      _activeProviderId = id;
    }
    _syncActiveProviderFields();
    await _saveProviders();
    notifyListeners();
  }

  Future<void> upsertProvider(AiProviderConfig provider) async {
    final trimmedName = provider.name.trim().isEmpty
        ? _l10n.aiConfigCustomProvider
        : provider.name.trim();
    final trimmedModel = provider.model.trim().isEmpty
        ? defaultModel
        : provider.model.trim();
    final normalized = provider.copyWith(
      name: trimmedName,
      baseUrl: provider.baseUrl.trim(),
      apiKey: provider.apiKey?.trim().isEmpty == true
          ? null
          : provider.apiKey?.trim(),
      model: trimmedModel,
      models: _mergeModels(provider.models, trimmedModel),
    );
    final idx = _providers.indexWhere((p) => p.id == normalized.id);
    if (idx < 0) {
      _providers.add(normalized);
    } else {
      _providers[idx] = normalized;
    }
    if (_providers.where((p) => p.enabled).length == 1 && normalized.enabled) {
      _activeProviderId = normalized.id;
    }
    _syncActiveProviderFields();
    await _saveProviders();
    notifyListeners();
  }

  Future<void> removeProvider(String id) async {
    final provider = _providers.where((p) => p.id == id).firstOrNull;
    if (provider == null || provider.isBuiltIn || _providers.length <= 1) {
      return;
    }
    _providers.removeWhere((p) => p.id == id);
    if (_activeProviderId == id) _activeProviderId = _providers.first.id;
    _syncActiveProviderFields();
    await _saveProviders();
    notifyListeners();
  }

  Future<void> setModel(String model) async {
    final trimmed = model.trim();
    if (trimmed.isEmpty) return;
    await _replaceProvider(
      activeProvider.copyWith(
        model: trimmed,
        models: _mergeModels(_customModels, trimmed),
      ),
    );
    notifyListeners();
  }

  Future<void> setActiveModel({
    required String providerId,
    required String model,
  }) async {
    final trimmed = model.trim();
    if (trimmed.isEmpty) return;
    final idx = _providers.indexWhere((p) => p.id == providerId);
    if (idx < 0) return;
    final provider = _providers[idx];
    if (!provider.enabled) return;
    _providers[idx] = provider.copyWith(
      model: trimmed,
      models: _mergeModels(provider.models, trimmed),
    );
    _activeProviderId = providerId;
    _syncActiveProviderFields();
    await _saveProviders();
    notifyListeners();
  }

  Future<void> setSummaryEnabled(bool enabled) async {
    _summaryEnabled = enabled;
    final sp = await SharedPreferences.getInstance();
    await sp.setBool(_keySummaryEnabled, enabled);
    notifyListeners();
  }

  Future<void> setAutoSummary(bool enabled) async {
    _autoSummary = enabled;
    final sp = await SharedPreferences.getInstance();
    await sp.setBool(_keyAutoSummary, enabled);
    notifyListeners();
  }

  Future<void> setAutoSummaryMin(int min) async {
    _autoSummaryMin = min < 1 ? 1 : min;
    final sp = await SharedPreferences.getInstance();
    await sp.setInt(_keyAutoSummaryMin, _autoSummaryMin);
    notifyListeners();
  }

  Future<void> setAutoSummaryTiming(AiAutoSummaryTiming timing) async {
    _autoSummaryTiming = timing;
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_keyAutoSummaryTiming, timing.name);
    notifyListeners();
  }

  Future<void> setSummaryCollapsed(bool collapsed) async {
    _summaryCollapsed = collapsed;
    final sp = await SharedPreferences.getInstance();
    await sp.setBool(_keySummaryCollapsed, collapsed);
    notifyListeners();
  }

  Future<void> setSpoilerWarn(bool enabled) async {
    _spoilerWarn = enabled;
    final sp = await SharedPreferences.getInstance();
    await sp.setBool(_keySpoilerWarn, enabled);
    notifyListeners();
  }

  Future<void> setSpoilerAnalysis(bool enabled) async {
    _spoilerAnalysis = enabled;
    _syncPrompt();
    final sp = await SharedPreferences.getInstance();
    await sp.setBool(_keySpoilerAnalysis, enabled);
    notifyListeners();
  }

  Future<void> setActivePreset(String id) async {
    if (_presets.every((p) => p.id != id)) return;
    _activePresetId = id;
    _syncPrompt();
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_keyActivePreset, id);
    notifyListeners();
  }

  Future<void> updatePreset(String id, {String? name, String? prompt}) async {
    final idx = _presets.indexWhere((p) => p.id == id);
    if (idx < 0) return;
    _presets[idx] = _presets[idx].copyWith(name: name, prompt: prompt);
    _syncPrompt();
    await _savePresets();
    notifyListeners();
  }

  Future<void> resetPreset(String id) async {
    final builtIn = builtInPresets.where((p) => p.id == id).firstOrNull;
    if (builtIn == null) return;
    final idx = _presets.indexWhere((p) => p.id == id);
    if (idx < 0) return;
    _presets[idx] = builtIn;
    _syncPrompt();
    await _savePresets();
    notifyListeners();
  }

  Future<void> addPreset(String name, String prompt) async {
    final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';
    _presets.add(PromptPreset(id: id, name: name, prompt: prompt));
    _activePresetId = id;
    _syncPrompt();
    await _savePresets();
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_keyActivePreset, _activePresetId);
    notifyListeners();
  }

  Future<void> removePreset(String id) async {
    final preset = _presets.where((p) => p.id == id).firstOrNull;
    if (preset == null || preset.isBuiltIn) return;
    _presets.removeWhere((p) => p.id == id);
    if (_activePresetId == id) {
      _activePresetId = presetBasicId;
    }
    _syncPrompt();
    await _savePresets();
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_keyActivePreset, _activePresetId);
    notifyListeners();
  }

  bool isPresetModified(String id) {
    final builtIn = builtInPresets.where((p) => p.id == id).firstOrNull;
    if (builtIn == null) return false;
    final current = _presets.where((p) => p.id == id).firstOrNull;
    if (current == null) return false;
    return current.prompt != builtIn.prompt || current.name != builtIn.name;
  }
}
