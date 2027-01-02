part of '../main.dart';

/// Starts the production initialization and mounts the app in the caller's zone.
/// The executable entry installs process error handlers; integration tests keep
/// their binding's handlers while exercising this same initialization path.
Future<void> startKira() async {
  WidgetsFlutterBinding.ensureInitialized();
  final backups = SettingsBackupService();
  try {
    await backups.recoverPendingRestore();
  } catch (error, stack) {
    _recordAppError('startup.backup_recovery', error, stack);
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
    _recordAppError('startup.fatal', error, stack);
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
    _recordAppError('startup.$name', error, stack);
  }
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
  await _startupStep(
    'hot_node_cache',
    () => ApiClient().network.nodes.restore(),
  );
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
        _recordAppError('desktop_font', e, stack);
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
