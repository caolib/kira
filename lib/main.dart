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

import 'api/copy_settings_auto_updater.dart';
import 'backup/backup_auto_sync.dart';
import 'l10n/app_localizations.dart';
import 'models/theme_settings.dart';
import 'models/user_manager.dart';
import 'pages/backup/backup_labels.dart';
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
import 'utils/network_proxy.dart';
import 'utils/novel_download_manager.dart';
import 'utils/settings_backup.dart';
import 'utils/update_package_cache.dart';
import 'widgets/app_sheet.dart';
import 'widgets/backup_recovery_app.dart';
import 'widgets/chapter_list_action_style.dart';
import 'widgets/startup_failure_app.dart';
import 'widgets/windows_update_prompt.dart';

bool get isDesktop =>
    !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

/// Drops expired business cache entries once per launch.
///
/// Entries were only ever evicted when something happened to read them again,
/// so caches for content the user stopped opening lingered indefinitely. Runs
/// after a delay so it never competes with first-frame rendering.
Future<void> _clearExpiredCacheInBackground() async {
  await Future<void>.delayed(const Duration(seconds: 5));
  try {
    await AppStorage.cache.clearExpired();
  } catch (e, stack) {
    unawaited(
      AppLogger.instance.recordWarning(
        e,
        stackTrace: stack,
        source: 'startup.clear_expired_cache',
      ),
    );
  }
}

Locale _parseLocale(String raw) {
  // 仅支持 'zh' 和 'zh-Hant'
  if (raw == 'zh-Hant') {
    return const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');
  }
  return const Locale('zh');
}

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
      unawaited(
        AppLogger.instance.recordError(
          error,
          stackTrace: stack,
          source: 'zone',
        ),
      );
    },
  );
}

/// Starts the production initialization and mounts the app in the caller's zone.
/// The executable entry installs process error handlers; integration tests keep
/// their binding's handlers while exercising this same initialization path.
Future<void> startKira() async {
  WidgetsFlutterBinding.ensureInitialized();
  final backups = SettingsBackupService();
  try {
    await backups.recoverPendingRestore();
  } catch (error, stack) {
    unawaited(
      AppLogger.instance.recordError(
        error,
        stackTrace: stack,
        source: 'startup.backup_recovery',
      ),
    );
    final recovered = Completer<void>();
    runApp(
      BackupRecoveryApp(
        onRetry: () async {
          await backups.recoverPendingRestore();
          if (!recovered.isCompleted) recovered.complete();
        },
      ),
    );
    await recovered.future;
  }

  try {
    await _bootstrap();
  } catch (error, stack) {
    // 最后一道兜底：runApp 之前任何未预期异常都不允许留下白屏。
    debugPrint('[startup] fatal: $error');
    unawaited(
      AppLogger.instance.recordError(
        error,
        stackTrace: stack,
        source: 'startup.fatal',
      ),
    );
    runApp(StartupFailureApp(error: error, onRetry: _bootstrap));
  }
}

/// 可恢复的启动步骤：单步失败只记录，不中断启动。
///
/// 插件/平台通道故障（例如 SharedPreferences 不可用）曾让 `main()` 在
/// runApp 之前直接终止，表现为「开屏页之后永久白屏」且没有任何可见线索。
/// 降级继续启动至少能进入界面，并把错误写进 logcat。
Future<void> _startupStep(String name, Future<void> Function() action) async {
  try {
    await action();
  } catch (error, stack) {
    debugPrint('[startup] $name failed: $error');
    unawaited(
      AppLogger.instance.recordError(
        error,
        stackTrace: stack,
        source: 'startup.$name',
      ),
    );
  }
}

void _installProcessErrorHandlers() {
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    unawaited(AppLogger.instance.recordFlutterError(details));
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    unawaited(
      AppLogger.instance.recordError(
        error,
        stackTrace: stack,
        source: 'platform_dispatcher',
      ),
    );
    return true;
  };
}

// Android 12+ 由系统绘制；其他平台只利用已有的初始化时间，不额外延长启动。
class StartupLogo extends StatelessWidget {
  const StartupLogo({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    return ColoredBox(
      color: dark ? Colors.black : Colors.white,
      child: Center(
        child: Image.asset(
          UserManager().appLogoPath,
          width: 96,
          height: 96,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}

Future<void> _bootstrap() async {
  await AppLogger.instance.init();
  await _startupStep('user_manager', () => UserManager().init());
  await _startupStep('startup_logo', () async {
    if (await AppIconSwitcher.needsStartupLogo()) runApp(const StartupLogo());
  });
  await _startupStep('network_proxy', NetworkProxy.init);
  // 恢复漫画与轻小说持久化下载队列并自动续传。
  final comicDownloads = DownloadManager();
  await _startupStep('comic_downloads', comicDownloads.init);
  try {
    // 旧版本书架缓存曾把 COPY token 放入固定 cache key，启动时只删除
    // 旧 envelope；新的按 scope/排序分区由仓库按需加载。
    await NovelBookshelfRepository.migrateLegacyCache();
  } catch (error, stack) {
    unawaited(
      AppLogger.instance.recordWarning(
        error,
        stackTrace: stack,
        source: 'novel_bookshelf.migrate_cache',
      ),
    );
  }
  final novelDownloads = NovelDownloadManager();
  // 离线库可能包含大量小说文件：恢复队列、探测清单与自动续传都不该挡在
  // 首帧之前，否则开屏白屏时长随用户下载量线性增长。首帧渲染完再跑。
  unawaited(_startupStep('novel_downloads', novelDownloads.init));
  // 两种下载共用一个前台服务，避免各自启停互相覆盖通知状态。
  final downloadListenable = Listenable.merge([comicDownloads, novelDownloads]);
  await _startupStep(
    'download_foreground',
    () async => DownloadForegroundController(
      listenable: downloadListenable,
      activity: () =>
          DownloadForegroundController.comicActivity(comicDownloads.tasks) +
          novelDownloads.activity,
      title: (l10n) => l10n.downloadForegroundGenericTitle,
      channelName: (l10n) => l10n.downloadForegroundGenericChannel,
    ).attach(),
  );
  // 距上次尝试满一天才在后台更新 COPY 高级设置。
  unawaited(
    _startupStep('copy_settings', CopySettingsAutoUpdater.maybeUpdateOnStartup),
  );
  unawaited(_clearExpiredCacheInBackground());
  if (Platform.isAndroid || Platform.isWindows) {
    unawaited(UpdatePackageCache.instance.initialize());
  }
  if (isDesktop) {
    final font = UserManager().desktopFontFamily;
    if (font.isNotEmpty) {
      try {
        await SystemFonts().loadFont(font);
      } catch (e, stack) {
        unawaited(
          AppLogger.instance.recordError(
            e,
            stackTrace: stack,
            source: 'desktop_font',
          ),
        );
      }
    }
  }
  final appFont = UserManager().theme.appFontFamily;
  if (appFont.isNotEmpty) {
    unawaited(FontManager().ensureFontReady(appFont));
  }
  unawaited(
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    ),
  );
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemStatusBarContrastEnforced: false,
    ),
  );
  runApp(const ProviderScope(child: KiraApp()));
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

  CardThemeData _cardTheme(ColorScheme cs) => CardThemeData(
    clipBehavior: Clip.hardEdge,
    shape: RoundedRectangleBorder(borderRadius: AppRadius.lgR),
    elevation: _user.theme.cardShadowElevation,
    surfaceTintColor: Colors.transparent,
    // 与全应用卡片色统一（SettingTileGroup 等同款）；显式指定颜色的卡片不受影响。
    color: cs.surfaceBright,
  );

  // Router 必须只创建一次：若在 build() 里调用 createAppRouter()，
  // 每次 UserManager 通知（任意设置变化都会触发）都会重建 GoRouter，
  // 导致导航栈被重置到 initialLocation '/'（跳回首页）。
  late final GoRouter _router = createAppRouter();
  late final BackupAutoSyncService _backupAutoSync;
  Timer? _startupSyncTimer;
  EpubIncomingDocuments? _incomingEpubs;

  void _listenForEpubs() {
    if (!mounted || kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    final invalidate = ref.read(epubLibraryInvalidatorProvider);
    final incoming = EpubIncomingDocuments(
      library: ref.read(epubLibraryProvider),
      onImported: (book) => invalidate([book.id]),
      onOpened: (book) {
        unawaited(
          _router.pushNamed<void>(
            AppRoutes.novelReader,
            pathParameters: {
              'pathWord': book.id,
              'volumeId': EpubLibrary.volumeId,
            },
            extra: NovelReaderExtra(
              name: book.title,
              resume: true,
              noDetailBelow: true,
            ),
          ),
        );
      },
      onError: (error, stack) {
        unawaited(
          AppLogger.instance.recordWarning(
            error,
            stackTrace: stack,
            source: 'epub_system_open',
          ),
        );
        final messenger = _messengerKey.currentState;
        if (messenger == null) return;
        final l10n = AppLocalizations.of(messenger.context)!;
        messenger.showSnackBar(
          SnackBar(content: Text(epubErrorMessage(error, l10n: l10n))),
        );
      },
    );
    _incomingEpubs = incoming;
    unawaited(incoming.start());
  }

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

  /// 由系统 [CorePalettes] 构建 Flutter 的 [ColorScheme]。
  ///
  /// 色调映射遵循 Material 3 的 `Scheme.lightFromCorePalette` /
  /// `Scheme.darkFromCorePalette`；`surfaceContainer*` 档位由中性色调
  /// 推导，与 fromSeed 的梯度保持一致的明暗关系。
  ColorScheme _dynamicColorScheme(CorePalettes palette, Brightness brightness) {
    final light = brightness == Brightness.light;
    final p = palette.primary;
    final s = palette.secondary;
    final t = palette.tertiary;
    final n = palette.neutral;
    final nv = palette.neutralVariant;

    // 标准错误色（与 CorePalette 的固定 error 色调一致：hue 25, chroma 84）。
    final e = TonalPalette.of(25, 84);
    int tone(TonalPalette palette, int lightTone, int darkTone) =>
        palette.get(light ? lightTone : darkTone);
    final surfaceTone = tone(n, 98, 6);
    Color container(int neutralToneLight, int neutralToneDark) =>
        Color(tone(n, neutralToneLight, neutralToneDark));

    return ColorScheme(
      brightness: brightness,
      primary: Color(tone(p, 40, 80)),
      onPrimary: Color(tone(p, 100, 20)),
      primaryContainer: Color(tone(p, 90, 30)),
      onPrimaryContainer: Color(tone(p, 10, 90)),
      secondary: Color(tone(s, 40, 80)),
      onSecondary: Color(tone(s, 100, 20)),
      secondaryContainer: Color(tone(s, 90, 30)),
      onSecondaryContainer: Color(tone(s, 10, 90)),
      tertiary: Color(tone(t, 40, 80)),
      onTertiary: Color(tone(t, 100, 20)),
      tertiaryContainer: Color(tone(t, 90, 30)),
      onTertiaryContainer: Color(tone(t, 10, 90)),
      error: Color(tone(e, 40, 80)),
      onError: Color(tone(e, 100, 20)),
      errorContainer: Color(tone(e, 90, 30)),
      onErrorContainer: Color(tone(e, 10, 90)),
      surface: Color(surfaceTone),
      onSurface: Color(tone(n, 10, 90)),
      surfaceDim: container(87, 11),
      surfaceBright: container(98, 24),
      surfaceContainerLowest: container(100, 4),
      surfaceContainerLow: container(96, 10),
      surfaceContainer: container(94, 12),
      surfaceContainerHigh: container(92, 17),
      surfaceContainerHighest: container(90, 22),
      onSurfaceVariant: Color(tone(nv, 30, 80)),
      outline: Color(tone(nv, 50, 60)),
      outlineVariant: Color(tone(nv, 80, 30)),
      shadow: Color(tone(n, 0, 0)),
      scrim: Color(tone(n, 0, 0)),
      inverseSurface: Color(tone(n, 20, 90)),
      onInverseSurface: Color(tone(n, 95, 20)),
      inversePrimary: Color(tone(p, 80, 40)),
      surfaceTint: Color(tone(p, 40, 80)),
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

  /// 剪贴板里有漫画分享链接时弹 SnackBar，点击「打开」跳转对应详情页。
  Future<void> _checkSharedLinkClipboard() async {
    if (!mounted || !_user.general.autoCheckClipboardSharedLinks) return;
    try {
      if (!await Clipboard.hasStrings()) return;
      if (!mounted || !_user.general.autoCheckClipboardSharedLinks) return;
      final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      if (text == null || text.isEmpty) return;
      final pathWord = KiraLinks.extractComicPathWord(text);
      if (pathWord == null) return;
      if (pathWord == _lastHandledSharedPathWord) return;
      final handled = await SharedLinkRecord.read();
      if (handled == pathWord) {
        // 分享者（分享时已标记）或之前已提示过——同步内存镜像，本次不再弹。
        _lastHandledSharedPathWord = pathWord;
        return;
      }
      _lastHandledSharedPathWord = pathWord;
      await SharedLinkRecord.markHandled(pathWord);
      final messengerContext = _messengerKey.currentContext;
      if (messengerContext == null || !messengerContext.mounted) return;
      final l10n = AppLocalizations.of(messengerContext)!;
      final name = KiraLinks.extractComicName(text) ?? pathWord;
      _messengerKey.currentState
        ?..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            // 内置关闭按钮固定使用 Material 图标；保留操作、关闭顺序和常驻行为。
            persist: true,
            padding: const EdgeInsetsDirectional.only(
              start: AppSpacing.lg,
              end: AppSpacing.xs,
            ),
            content: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.md,
                    ),
                    child: Text(l10n.sharedLinkDetected(name)),
                  ),
                ),
                SnackBarAction(
                  label: l10n.sharedLinkOpen,
                  onPressed: () => _router.push('/comic/$pathWord'),
                ),
                Builder(
                  builder: (context) => IconButton(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    icon: const Icon(AppGlyph.close),
                    color: DefaultTextStyle.of(context).style.color,
                    onPressed: () => ScaffoldMessenger.of(
                      context,
                    ).hideCurrentSnackBar(reason: SnackBarClosedReason.dismiss),
                  ),
                ),
              ],
            ),
            duration: const Duration(seconds: 8),
          ),
        );
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'shared_link_clipboard',
        ),
      );
    }
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  ThemeData _buildTheme(Brightness brightness, [CorePalettes? dynamicPalette]) {
    final seedColor = _user.themeOption.seedColor;
    var colorScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
      dynamicSchemeVariant: _user.themeVariant,
    );

    final useDynamicColor =
        AppPlatform.supportsDynamicColor && _user.theme.useDynamicColor;
    if (useDynamicColor && dynamicPalette != null) {
      colorScheme = _dynamicColorScheme(dynamicPalette, brightness);
    }

    // 修复“彩虹”等变体会固定生成独立色相（例如粉色）且不随主题色变化的背景问题
    if (_user.themeVariant == DynamicSchemeVariant.rainbow &&
        !useDynamicColor) {
      final standardScheme = ColorScheme.fromSeed(
        seedColor: seedColor,
        brightness: brightness,
      );
      colorScheme = colorScheme.copyWith(
        surface: standardScheme.surface,
        surfaceDim: standardScheme.surfaceDim,
        surfaceBright: standardScheme.surfaceBright,
        surfaceContainerLowest: standardScheme.surfaceContainerLowest,
        surfaceContainerLow: standardScheme.surfaceContainerLow,
        surfaceContainer: standardScheme.surfaceContainer,
        surfaceContainerHigh: standardScheme.surfaceContainerHigh,
        surfaceContainerHighest: standardScheme.surfaceContainerHighest,
        onSurface: standardScheme.onSurface,
        onSurfaceVariant: standardScheme.onSurfaceVariant,
      );
    }

    // AMOLED 纯黑模式：暗色下把背景/表面压到纯黑，省电且无拖影。
    if (brightness == Brightness.dark && _user.theme.amoledDark) {
      const black = Color(0xFF000000);
      colorScheme = colorScheme.copyWith(
        surface: black,
        surfaceDim: black,
        surfaceContainerLowest: black,
        surfaceContainerLow: black,
        surfaceContainer: black,
      );
    }

    // 暗色分层与前景收敛：M3 的 surfaceBright 是 T24（最高浮层色阶），铺在 T6 的
    // 页面背景上比底部导航栏（surfaceContainer T12）还亮 12 档，降到 T17 让卡片
    // 不泛白；同时把 T90/T80 的全局文字色阶同步收敛到柔和档，褪去暗光下的刺眼感。
    if (brightness == Brightness.dark) {
      colorScheme = AppTypography.softenDarkColorScheme(
        colorScheme.copyWith(surfaceBright: colorScheme.surfaceContainerHigh),
      );
    }

    final appFont = _user.theme.appFontFamily;
    final desktopFont = _user.desktopFontFamily;

    String? resolvedFont;
    if (appFont.isNotEmpty) {
      resolvedFont = appFont;
    } else if (isDesktop && desktopFont.isNotEmpty) {
      resolvedFont = desktopFont;
    }

    // RikkaHub 式背景分层：亮色下页面背景用 surfaceContainer（比卡片的
    // surfaceBright 深 4 档色调），阴影关掉也靠纯色对比区分层级；暗色下
    // surface(T6) 与 surfaceBright(T24) 本就差 18 档，保持默认。
    final pageColor = brightness == Brightness.light
        ? colorScheme.surfaceContainer
        : colorScheme.surface;

    final controlSide = WidgetStateProperty.resolveWith<BorderSide>(
      (states) => BorderSide(
        color: states.contains(WidgetState.disabled)
            ? colorScheme.onSurface.withValues(alpha: 0.12)
            : controlOutlineColor(colorScheme),
      ),
    );
    final base = ThemeData(
      colorScheme: colorScheme,
      useMaterial3: true,
      scaffoldBackgroundColor: pageColor,
      iconTheme: brightness == Brightness.dark
          ? IconThemeData(color: colorScheme.onSurface)
          : null,
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) => const Icon(AppGlyph.back),
        closeButtonIconBuilder: (_) => const Icon(AppGlyph.close),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: pageColor,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: _cardTheme(colorScheme),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(side: controlSide),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        selectedIcon: const Icon(AppGlyph.check),
        style: ButtonStyle(side: controlSide),
      ),
      searchBarTheme: SearchBarThemeData(
        constraints: const BoxConstraints(
          minWidth: 360,
          maxWidth: 800,
          minHeight: kMinInteractiveDimension,
        ),
        elevation: const WidgetStatePropertyAll(0),
        side: WidgetStatePropertyAll(
          BorderSide(color: colorScheme.outline.withValues(alpha: 0.5)),
        ),
      ),
      // 组件级圆角阶梯：卡片 lg(16) / 对话框与弹层 xl(20)。弹层外观统一由
      // AppSheet / showAppSheet 承载，这里兜底所有直接用系统组件的调用点。
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: AppRadius.xlR),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        constraints: BoxConstraints(maxWidth: AppSheet.maxWidth),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      // SnackBar 与自定义 Toast 同为“悬浮圆角条”观感，避免两套通知皮。
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.mdR),
      ),
      fontFamily: resolvedFont,
    );
    // 两种风格共用同一份原主题，阅读路由可取回当前明暗模式下的完整设置。
    return _user.theme.interfaceStyle == InterfaceStyle.ink
        ? InkTheme.apply(base)
        : base;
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
      child: child ?? const SizedBox.shrink(),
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
      theme: _buildTheme(Brightness.light, _dynamicPalettes),
      darkTheme: _buildTheme(Brightness.dark, _dynamicPalettes),
      themeMode: _user.themeMode,
      routerConfig: _router,
      scaffoldMessengerKey: _messengerKey,
      locale: _user.locale.isEmpty ? null : _parseLocale(_user.locale),
    );
  }
}
