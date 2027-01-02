import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/network_defaults.dart'
    show
        hotApiHosts,
        defaultCopyApiHost,
        defaultCopyAppVersion,
        defaultCopyVersionCode,
        copyLoginHostOptions,
        hotWebHostOptions;
import '../l10n/app_localizations.dart';
import '../models/network_settings.dart';
import '../models/user_manager.dart';
import '../providers/app_providers.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_status_colors.dart';
import '../theme/ink_theme.dart';
import '../utils/adaptive_motion.dart';
import '../utils/app_logger.dart';
import '../utils/network_error.dart';
import '../utils/network_proxy.dart';
import '../utils/screen_layout.dart';
import '../utils/time_format.dart';
import '../utils/toast.dart';
import '../widgets/app_back_button.dart';
import '../widgets/select_tile.dart';
import '../widgets/setting_search_target.dart';
import '../widgets/setting_tile_group.dart';
import '../widgets/settings_section.dart';

part 'network/network_actions.dart';
part 'network/network_advanced_section.dart';
part 'network/network_nodes_section.dart';
part 'network/network_proxy_section.dart';
part 'network/network_shared_widgets.dart';

/// 网络诊断与配置页 —— 设置页风格（SettingsSection / SettingTileGroup）。
///
///  - 顶部状态卡：呼吸灯 + 当前健康度 + 测速入口。
///  - 代理设置：tile 组内完成模式切换与手动代理配置。
///  - 热辣节点：自动选择 / 优先固定，分别显示使用中的节点与手选节点。
///  - 高级设置（COPY）：默认折叠，点击标题就地展开（无动画）。
class NetworkPage extends ConsumerStatefulWidget {
  const NetworkPage({super.key});

  @override
  ConsumerState<NetworkPage> createState() => _NetworkPageState();
}

class _NetworkPageState extends ConsumerState<NetworkPage>
    with TickerProviderStateMixin {
  /// extension part 文件里的成员不是 State 子类成员，不能直接调用受保护的
  /// [setState]，统一经由这个转发方法。
  void _setState(VoidCallback fn) => setState(fn);
  final _user = UserManager();
  late final _networkApi = ref.read(networkApiProvider);
  late final _latencyTester = ref.read(networkLatencyTesterProvider);
  final _proxyAddressController = TextEditingController();
  final _copyApiHostController = TextEditingController();
  final _copyAppVersionController = TextEditingController();
  final _copyVersionCodeController = TextEditingController();
  final _savedCopyValues = <TextEditingController, String>{};
  final _customLoginHostController = TextEditingController();
  final _customHotWebHostController = TextEditingController();

  bool get _testingLatency => _manualLatencyTest || _latencyTester.busy;
  bool _manualLatencyTest = false;
  bool _refreshingSystemProxy = false;
  bool _autoFillingCopySettings = false;
  bool _advancedExpanded = false;
  bool _addingLoginHost = false;
  bool _addingHotWebHost = false;
  bool _searchTargetHandled = false;
  NetworkProxyType _manualProxyType = NetworkProxyType.http;

  final _extraLatencies = <String, int?>{};
  final _pendingExtra = <String>{};
  String get _currentHost => _latencyTester.nodes.current;
  int? get _currentLatency => _latencyTester.latencies[_currentHost];

  /// 拷贝登录域名连通性：host → 延迟 ms（null = 超时）。
  /// 展开高级设置时测试。
  final Map<String, int?> _loginHostLatency = {};
  final Set<String> _pendingLoginHosts = {};

  late final AnimationController _breathController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void initState() {
    super.initState();
    _proxyAddressController.text = _manualProxyAddress;
    _syncCopyFields();
    _manualProxyType = _user.networkProxyType;
    _user.addListener(_onChanged);
    _latencyTester.addListener(_onLatencyChanged);
    _latencyTester.nodes.addListener(_onLatencyChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (prefersReducedMotion(context)) {
      _breathController.stop();
    } else if (!_breathController.isAnimating) {
      _breathController.repeat(reverse: true);
    }
    if (_searchTargetHandled) return;
    _searchTargetHandled = true;
    final target = SettingSearchScope.targetOf(context);
    const advancedTargets = {
      'network.networkAdvancedSettings',
      'network.networkCopyLoginDomain',
      'network.networkCopyLoginDomainCustom',
      'network.networkHotWebDomain',
      'network.networkHotWebDomainCustom',
      'network.networkCopyAutoUpdate',
      'network.networkCopyApiUrl',
      'network.networkCopyAppVersion',
      'network.networkCopyVersionCode',
      'network.networkFill',
    };
    _advancedExpanded = advancedTargets.contains(target);
    _addingLoginHost = target == 'network.networkCopyLoginDomainCustom';
    _addingHotWebHost = target == 'network.networkHotWebDomainCustom';
    // 普通访问保留自动择优；搜索定位只展示控件，不触发测速。
    if (target == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_testLatency());
      });
    }
  }

  @override
  void dispose() {
    _breathController.dispose();
    _user.removeListener(_onChanged);
    _latencyTester.removeListener(_onLatencyChanged);
    _latencyTester.nodes.removeListener(_onLatencyChanged);
    _proxyAddressController.dispose();
    _copyApiHostController.dispose();
    _copyAppVersionController.dispose();
    _copyVersionCodeController.dispose();
    _customLoginHostController.dispose();
    _customHotWebHostController.dispose();
    super.dispose();
  }

  String get _manualProxyAddress {
    if (!_user.hasManualProxy) return '';
    final host = _user.networkProxyHost;
    final needsBrackets =
        host.contains(':') && !host.startsWith('[') && !host.endsWith(']');
    final displayHost = needsBrackets ? '[$host]' : host;
    return '$displayHost:${_user.networkProxyPort}';
  }

  void _onLatencyChanged() {
    if (mounted) setState(() {});
  }

  void _onChanged() {
    if (mounted) setState(_syncCopyFields);
  }

  // 启动时的远程更新可能晚于页面打开，只同步尚未编辑的输入框。
  void _syncCopyFields() {
    void sync(TextEditingController controller, String value) {
      final previous = _savedCopyValues[controller];
      if (previous == value) return;
      if (previous == null || controller.text == previous) {
        controller.text = value;
      }
      _savedCopyValues[controller] = value;
    }

    sync(_copyApiHostController, _user.copyApiHost);
    sync(_copyAppVersionController, _user.copyAppVersion);
    sync(_copyVersionCodeController, _user.copyVersionCode);
  }

  // ─────────────────────────────────────────────────────────────────────
  _HealthLevel _deriveHealth() {
    if (_latencyTester.busy ||
        (_manualLatencyTest && _latencyTester.latencies.isEmpty)) {
      return _HealthLevel.busy;
    }
    if (!_latencyTester.latencies.containsKey(_currentHost)) {
      return _HealthLevel.unknown;
    }
    final latency = _currentLatency;
    if (latency == null) return _HealthLevel.bad;
    if (latency <= 800) return _HealthLevel.good;
    if (latency <= 2000) return _HealthLevel.warn;
    return _HealthLevel.bad;
  }

  // ─────────────────────────────────────────────────────────────────────
  // 页面骨架
  // ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final screenWidth = MediaQuery.of(context).size.width;
    final hp = ScreenLayout.horizontalPadding(screenWidth);
    final isWide =
        ScreenLayout.contentWidth(screenWidth) >= ScreenLayout.wideBreakpoint;

    return Scaffold(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(l10n.networkTitle),
        actions: [
          SettingAnchor(
            id: 'network.networkRefreshSystemProxy',
            child: IconButton(
              tooltip: l10n.networkRefreshSystemProxy,
              onPressed: _refreshingSystemProxy ? null : _refreshSystemProxy,
              icon: _refreshingSystemProxy
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: cs.primary,
                      ),
                    )
                  : const Icon(AppGlyph.refresh),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: SettingsListView(
        padding: EdgeInsets.fromLTRB(hp, 8, hp, 32),
        children: [
          _buildStatusSection(l10n, tt, cs),
          const SizedBox(height: AppSpacing.md),
          _buildProxySection(l10n, tt, cs),
          const SizedBox(height: AppSpacing.md),
          _buildNodesSection(l10n, tt, cs, isWide: isWide),
          const SizedBox(height: AppSpacing.md),
          _buildAdvancedSection(l10n, tt, cs),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────
  // 状态卡（呼吸灯 + 健康度 + 测速入口）
  // ─────────────────────────────────────────────────────────────────────

  Widget _buildStatusSection(
    AppLocalizations l10n,
    TextTheme tt,
    ColorScheme cs,
  ) {
    final health = _deriveHealth();
    final color = health.color(context);

    String primary;
    String secondary;
    switch (health) {
      case _HealthLevel.good:
        primary = l10n.networkStatusGood;
        secondary = _statusSecondaryGood(l10n);
      case _HealthLevel.warn:
        primary = l10n.networkStatusWarn;
        secondary = _statusSecondaryWarn(l10n);
      case _HealthLevel.bad:
        primary = l10n.networkStatusBad;
        secondary = _currentLatency == null
            ? l10n.networkTimeout
            : l10n.networkHighLatencyHint;
      case _HealthLevel.busy:
        primary = l10n.networkStatusBusy;
        secondary = l10n.networkTestingNodes;
      case _HealthLevel.unknown:
        primary = l10n.networkStatusUnknown;
        secondary = l10n.networkStatusUnknownHint;
    }

    return SettingsSection(
      color: Color.alphaBlend(color.withValues(alpha: 0.10), cs.surfaceBright),
      child: Row(
        children: [
          _BreathingDot(color: color, controller: _breathController),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  primary,
                  style: tt.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  secondary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          _buildTestButton(l10n, tt, cs),
        ],
      ),
    );
  }

  Widget _buildTestButton(AppLocalizations l10n, TextTheme tt, ColorScheme cs) {
    return SettingAnchor(
      id: 'network.networkTestLatencyShort',
      child: FilledButton.tonalIcon(
        onPressed: _testingLatency ? null : _testLatency,
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          visualDensity: VisualDensity.compact,
        ),
        icon: _testingLatency
            ? SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: cs.primary,
                ),
              )
            : const Icon(AppGlyph.bolt, size: 18),
        label: Text(l10n.networkTestLatencyShort),
      ),
    );
  }

  String _statusSecondaryGood(AppLocalizations l10n) {
    final ms = _currentLatency;
    return ms != null
        ? l10n.networkStatusGoodHint(ms)
        : l10n.networkStatusGoodFallback;
  }

  String _statusSecondaryWarn(AppLocalizations l10n) {
    final ms = _currentLatency;
    return ms != null
        ? l10n.networkStatusWarnHint(ms)
        : l10n.networkHighLatencyHint;
  }
}
