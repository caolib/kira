import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart'
    show FlutterError, LicenseEntryWithLineBreaks, LicenseRegistry, kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_color_utilities/palettes/core_palettes.dart';
import 'package:material_color_utilities/palettes/tonal_palette.dart';
import 'package:system_fonts/system_fonts.dart';

import 'api/api_client.dart';
import 'api/copy_settings_auto_updater.dart';
import 'backup/backup_auto_sync.dart';
import 'backup/backup_labels.dart';
import 'l10n/app_localizations.dart';
import 'models/theme_settings.dart';
import 'models/user_manager.dart';
import 'providers/app_providers.dart';
import 'providers/backup_providers.dart';
import 'providers/epub_providers.dart';
import 'repositories/epub_incoming_documents.dart';
import 'repositories/epub_library.dart';
import 'repositories/novel_bookshelf_repository.dart';
import 'routing/app_router.dart';
import 'theme/app_glyph.dart';
import 'theme/app_radius.dart';
import 'theme/app_spacing.dart';
import 'theme/app_typography.dart';
import 'theme/ink_theme.dart';
import 'utils/app_icon_switcher.dart';
import 'utils/app_logger.dart';
import 'utils/app_platform.dart';
import 'utils/app_storage.dart';
import 'utils/app_update.dart';
import 'utils/display_mode_preference.dart';
import 'utils/download_foreground_controller.dart';
import 'utils/download_manager.dart';
import 'utils/font_manager.dart';
import 'utils/kira_links.dart';
import 'utils/native_platform.dart' show isDesktop;
import 'utils/network_proxy.dart';
import 'utils/novel_download_manager.dart';
import 'utils/settings_backup.dart';
import 'utils/update_package_cache.dart';
import 'widgets/app_sheet.dart';
import 'widgets/backup_auto_sync_overlay.dart';
import 'widgets/backup_recovery_app.dart';
import 'widgets/chapter_list_action_style.dart';
import 'widgets/startup_failure_app.dart';
import 'widgets/windows_update_prompt.dart';

export 'utils/native_platform.dart' show isDesktop;

part 'main_parts/app_theme.dart';
part 'main_parts/external_opens.dart';
part 'main_parts/startup.dart';

void main() {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      _installProcessErrorHandlers();
      LicenseRegistry.addLicense(() async* {
        yield LicenseEntryWithLineBreaks(const [
          'Tabler Icons',
        ], await rootBundle.loadString('assets/tabler/LICENSE.txt'));
      });
      await startKira();
    },
    (error, stack) {
      // release 下 AppLogger 默认关闭，debugPrint 是 logcat 里唯一可见的线索
      debugPrint('[zone] uncaught: $error');
      _recordAppError('zone', error, stack);
    },
  );
}

void _installProcessErrorHandlers() {
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    unawaited(AppLogger.instance.recordFlutterError(details));
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    _recordAppError('platform_dispatcher', error, stack);
    return true;
  };
}

void _recordAppError(String source, Object error, StackTrace stack) {
  unawaited(
    AppLogger.instance.recordError(error, stackTrace: stack, source: source),
  );
}

/// 在保留默认触控/触控笔等拖拽设备的基础上，额外允许鼠标拖拽触发滚动和下拉刷新（桌面端适配）
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
  };
}

Locale _parseLocale(String raw) {
  // 仅支持 'zh' 和 'zh-Hant'
  if (raw == 'zh-Hant') {
    return const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');
  }
  return const Locale('zh');
}

class KiraApp extends ConsumerStatefulWidget {
  const KiraApp({super.key});

  @override
  ConsumerState<KiraApp> createState() => _KiraAppState();
}

class _KiraAppState extends ConsumerState<KiraApp> with WidgetsBindingObserver {
  final _user = UserManager();

  /// 根 ScaffoldMessenger，用于在任意页面上方弹出「检测到分享链接」提示。
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();

  /// 本次会话内已处理过的分享链接内存镜像，避免每次回前台都读 prefs。
  String? _lastHandledSharedPathWord;

  /// Android 12+ 系统动态取色调色板（Monet），启动时异步获取一次。
  ///
  /// 与 dynamic_color 插件走同一个平台通道（依赖保留在 pubspec 里以注册
  /// Android 端 handler），但直接解析返回的色调列表，避免其已废弃的
  /// [CorePalette] API。
  static const _dynamicColorChannel = OptionalMethodChannel(
    'io.material.plugins/dynamic_color',
  );

  CorePalettes? _dynamicPalettes;

  Future<void> _loadDynamicPalettes() async {
    if (!AppPlatform.supportsDynamicColor) return;
    try {
      final result = await _dynamicColorChannel.invokeMethod<List<dynamic>?>(
        'getCorePalette',
      );
      if (result == null) return;
      final colors = result.cast<int>();
      final size = TonalPalette.commonSize;
      if (colors.length != size * 5) return;
      TonalPalette partition(int index) => TonalPalette.fromList(
        colors.sublist(index * size, (index + 1) * size),
      );
      _dynamicPalettes = CorePalettes(
        partition(0),
        partition(1),
        partition(2),
        partition(3),
        partition(4),
      );
      if (mounted) setState(() {});
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'dynamic_color.palette',
        ),
      );
    }
  }

  // Router 必须只创建一次：若在 build() 里调用 createAppRouter()，
  // 每次 UserManager 通知（任意设置变化都会触发）都会重建 GoRouter，
  // 导致导航栈被重置到 initialLocation '/'（跳回首页）。
  late final GoRouter _router = createAppRouter();
  late final BackupAutoSyncService _backupAutoSync;
  Timer? _startupSyncTimer;
  EpubIncomingDocuments? _incomingEpubs;

  @override
  void initState() {
    super.initState();
    if (AppPlatform.isWindows) {
      InAppInstaller.instance.confirmWindowsInstall = _confirmWindowsInstall;
    }
    _user.addListener(_onChanged);
    WidgetsBinding.instance.addObserver(this);
    // 先尝试自动同步最近配置变化，再启动定时备份，避免旧设备抢先上传覆盖远端最新备份。
    _backupAutoSync = ref.read(backupAutoSyncProvider);
    _backupAutoSync.addEventListener(_onAutoSyncEvent);
    _startupSyncTimer = Timer(const Duration(milliseconds: 1500), () {
      unawaited(_runStartupSyncAndSchedule());
    });
    ref.read(networkAutoTestSchedulerProvider).start();
    unawaited(
      DisplayModePreference.applyRefreshRate(_user.displayModeRefreshRate),
    );
    unawaited(_loadDynamicPalettes());
    // 开启自动识别后，冷启动检测剪贴板分享链接；默认不读取剪贴板。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _listenForEpubs();
      unawaited(_checkSharedLinkClipboard());
    });
  }

  Future<bool> _confirmWindowsInstall() async {
    final context = _router.routerDelegate.navigatorKey.currentContext;
    if (!mounted || context == null || !context.mounted) return false;
    return confirmWindowsUpdate(
      context,
      isAboutCurrent:
          _router.routeInformationProvider.value.uri.path == '/about',
    );
  }

  Future<void> _runStartupSyncAndSchedule() async {
    if (!mounted) return;
    await _backupAutoSync.checkNow(force: true);
    if (!mounted) return;
    ref.read(backupSchedulerProvider).start();
  }

  Future<void> _runResumeSyncAndSchedule() async {
    await ref.read(backupAutoSyncProvider).checkNow();
    if (!mounted) return;
    ref.read(backupSchedulerProvider).poke();
  }

  void _onAutoSyncEvent(BackupAutoSyncEvent event) {
    final messenger = _messengerKey.currentState;
    final messengerContext = _messengerKey.currentContext;
    if (messenger == null ||
        messengerContext == null ||
        !messengerContext.mounted) {
      return;
    }
    final l10n = AppLocalizations.of(messengerContext)!;
    final message = formatAutoSyncEventMessage(event, l10n);
    final isError = event.kind == BackupAutoSyncEventKind.failed;
    final cs = Theme.of(messengerContext).colorScheme;
    final ink = InkTheme.maybeOf(messengerContext);
    final accent = ink == null
        ? null
        : switch (event.kind) {
            BackupAutoSyncEventKind.restored => ink.success,
            BackupAutoSyncEventKind.failed => ink.danger,
            BackupAutoSyncEventKind.skippedEncryptedNoPassword ||
            BackupAutoSyncEventKind.skippedEncryptedWrongPassword =>
              ink.warning,
          };
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: accent != null || isError
                ? TextStyle(color: accent ?? cs.onErrorContainer)
                : null,
          ),
          backgroundColor: ink != null || isError ? cs.errorContainer : null,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  void dispose() {
    if (AppPlatform.isWindows) {
      InAppInstaller.instance.confirmWindowsInstall = null;
    }
    _startupSyncTimer?.cancel();
    _backupAutoSync.removeEventListener(_onAutoSyncEvent);
    _incomingEpubs?.dispose();
    _user.removeListener(_onChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(networkAutoTestSchedulerProvider).poke();
      unawaited(_runResumeSyncAndSchedule());
      unawaited(_checkSharedLinkClipboard());
    }
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Widget _buildAppContent(BuildContext context, Widget? child) {
    final mediaQuery = MediaQuery.of(context);
    final fontSizeFactor =
        _user.theme.defaultFontSize / ThemeSettings.defaultAppFontSize;

    return MediaQuery(
      data: mediaQuery.copyWith(
        textScaler: AppTypography.composeTextScaler(
          mediaQuery.textScaler,
          fontSizeFactor,
        ),
        // 应用内开关与系统「减少动画」取并集：任一侧开启都跳过动效。
        disableAnimations:
            mediaQuery.disableAnimations || _user.theme.reduceMotion,
      ),
      child: BackupAutoSyncOverlay(
        service: _backupAutoSync,
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Kira',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      scrollBehavior: const AppScrollBehavior(),
      builder: _buildAppContent,
      theme: _buildTheme(_user, Brightness.light, _dynamicPalettes),
      darkTheme: _buildTheme(_user, Brightness.dark, _dynamicPalettes),
      themeMode: _user.themeMode,
      routerConfig: _router,
      scaffoldMessengerKey: _messengerKey,
      locale: _user.locale.isEmpty ? null : _parseLocale(_user.locale),
    );
  }
}
