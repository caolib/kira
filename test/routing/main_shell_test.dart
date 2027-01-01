import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_nav_bar/google_nav_bar.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/routing/app_router.dart';
import 'package:kira/routing/main_shell.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/utils/app_update.dart';
import 'package:kira/utils/remote_notice_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

/// 带计数按钮的占位页：计数存在自己的 State 里，分支子树一旦被重挂载就清零。
class _CounterPage extends StatefulWidget {
  const _CounterPage({required this.marker, this.showCounter = false});

  final String marker;
  final bool showCounter;

  @override
  State<_CounterPage> createState() => _CounterPageState();
}

class _CounterPageState extends State<_CounterPage> {
  int _count = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.marker),
            if (widget.showCounter)
              FilledButton(
                onPressed: () => setState(() => _count++),
                child: Text('count:$_count'),
              ),
          ],
        ),
      ),
    );
  }
}

class _MarkerPage extends StatelessWidget {
  const _MarkerPage(this.marker);

  final String marker;

  @override
  Widget build(BuildContext context) {
    return Scaffold(body: Center(child: Text(marker)));
  }
}

/// 分支布局与 `_navKeyToBranchIndex` 对齐（comic 0 / search 1 / bookshelf 2 /
/// profile 3 / novel 4），保证 goBranch 的分支序号不越界。
/// preload 与 app_router 保持一致：各分支页面启动即挂载。
GoRouter _buildRouter() {
  return GoRouter(
    initialLocation: '/',
    routes: [
      StatefulShellRoute(
        navigatorContainerBuilder: buildMainShellNavigatorContainer,
        builder: (context, state, navigationShell) =>
            MainShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            preload: true,
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => const _MarkerPage('page-comic'),
              ),
            ],
          ),
          StatefulShellBranch(
            preload: true,
            routes: [
              GoRoute(
                path: '/search',
                builder: (_, _) => const _CounterPage(
                  marker: 'page-search',
                  showCounter: true,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            preload: true,
            routes: [
              GoRoute(
                path: '/bookshelf',
                builder: (_, _) => const _MarkerPage('page-bookshelf'),
              ),
            ],
          ),
          StatefulShellBranch(
            preload: true,
            routes: [
              GoRoute(
                path: '/profile',
                builder: (_, _) => const _MarkerPage('page-profile'),
              ),
            ],
          ),
          // 轻小说分支与 app_router 一致：preload 挂载页面框架，首次数据
          // 加载由 BranchDeferredInit 推迟到分支激活（测试页不发起加载）。
          // 它仍占可见序的第 5 位。
          StatefulShellBranch(
            preload: true,
            routes: [
              GoRoute(
                path: '/novels',
                builder: (_, _) => const _MarkerPage('page-novel'),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/bookmarks',
        name: AppRoutes.bookmarks,
        builder: (_, _) => const _MarkerPage('page-bookmarks'),
      ),
      GoRoute(
        path: '/browse-history',
        name: AppRoutes.browseHistory,
        builder: (_, _) => const _MarkerPage('page-browse-history'),
      ),
      GoRoute(
        path: '/download-center',
        name: AppRoutes.downloadCenter,
        builder: (_, _) => const _MarkerPage('page-download-center'),
      ),
    ],
  );
}

/// 未登录时默认可见序为 [comic, novel, search, bookshelf, profile]。
Future<GoRouter> _pumpShell(
  WidgetTester tester, {
  double textScale = 1,
  Locale locale = const Locale('zh'),
  ThemeData? theme,
  bool reducedMotion = false,
}) async {
  final router = _buildRouter();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
    await tester.pump(const Duration(seconds: 2));
  });
  await tester.pumpWidget(
    _shellApp(
      router,
      locale: locale,
      theme: theme,
      textScale: textScale,
      reducedMotion: reducedMotion,
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

Widget _shellApp(
  GoRouter router, {
  double textScale = 1,
  Locale locale = const Locale('zh'),
  ThemeData? theme,
  bool reducedMotion = false,
}) => wrapWithApp(
  Router.withConfig(config: router),
  wrapInScaffold: false,
  locale: locale,
  theme: theme,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: reducedMotion,
    ),
    child: child!,
  ),
);

Future<GoRouter> _pumpFirstLaunch(
  WidgetTester tester, {
  double textScale = 1,
}) async {
  SharedPreferences.setMockInitialValues({
    'disclaimer_accepted': false,
    'auto_check_update': false,
    'remote_notice_enabled': false,
    'app_logging_enabled': false,
  });
  await UserManager().init();
  return _pumpShell(tester, textScale: textScale);
}

/// 找到包住指定分支页面的 RepaintBoundary（父级是分支的 Opacity）。
/// 手动向上遍历祖先，绕开 find.ancestor 对 Offstage 子树的默认过滤。
RenderRepaintBoundary? _branchBoundary(WidgetTester tester, String marker) {
  RenderRepaintBoundary? boundary;
  tester.element(find.text(marker, skipOffstage: false)).visitAncestorElements((
    element,
  ) {
    final renderObject = element.renderObject;
    if (renderObject is RenderRepaintBoundary &&
        renderObject.parent is RenderOpacity) {
      boundary = renderObject;
      return false;
    }
    return true;
  });
  return boundary;
}

/// 把预热链路的时间推完（启动 1.2s 后逐帧预热各隐藏分支）。
Future<void> _pumpThroughWarmUp(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'disclaimer_accepted': true,
      'startup_notice_state_v1': 'hidden',
      'auto_check_update': false,
      'remote_notice_enabled': false,
    });
    setupSecureCredentialStoreForTest();
    await UserManager().init();
  });

  tearDown(teardownSecureCredentialStoreForTest);

  for (final (size, scale) in [
    (const Size(800, 360), 1.0),
    (const Size(360, 640), 1.0),
    (const Size(720, 260), 2.0),
  ]) {
    testWidgets('首次启动免责声明在 $size、$scale 倍字号下可勾选并确认', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      await _pumpFirstLaunch(tester, textScale: scale);
      expect(tester.takeException(), isNull);
      final confirm = find.widgetWithText(FilledButton, '确认');
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      final box = find.byType(Checkbox);
      await tester.ensureVisible(box);
      await tester.pumpAndSettle();
      expect(box.hitTestable(), findsOneWidget);
      await tester.tap(box);
      await tester.pumpAndSettle();
      if (size == const Size(360, 640)) {
        tester.view.physicalSize = const Size(640, 360);
        await tester.pumpAndSettle();
      }
      expect(tester.widget<Checkbox>(box).value, isTrue);
      expect(confirm.hitTestable(), findsOneWidget);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(UserManager().disclaimerAccepted, isTrue);
      expect(find.text('免责声明'), findsNothing);
      expect(find.text('重要通知'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('横屏免责声明不可绕过，拒绝时请求退出且不保存同意状态', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 360);
    addTearDown(tester.view.reset);
    var exitCalls = 0;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') exitCalls++;
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await _pumpFirstLaunch(tester, textScale: 1.35);
    await tester.tapAt(const Offset(4, 4));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(exitCalls, 0);
    final reject = find.widgetWithText(TextButton, '不同意并退出');
    expect(reject.hitTestable(), findsOneWidget);
    await tester.tap(reject);
    await tester.pumpAndSettle();
    expect(exitCalls, 1);
    expect(UserManager().disclaimerAccepted, isFalse);
    expect(find.text('重要通知'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('先显示免责声明，再显示首次启动通知，切分支和设置重建不重复弹出', (tester) async {
    final router = await _pumpFirstLaunch(tester);
    expect(find.text('免责声明'), findsOneWidget);
    expect(find.text('重要通知'), findsNothing);
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    await tester.pumpAndSettle();
    expect(find.text('免责声明'), findsNothing);
    expect(find.text('重要通知'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.pump(const Duration(seconds: 15));
    await tester.tap(find.widgetWithText(FilledButton, '我知道了'));
    await tester.pumpAndSettle();
    router.go('/profile');
    await tester.pumpAndSettle();
    await UserManager().theme.setBackExitConfirm(false);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('page-profile'), findsOneWidget);
    expect(
      (await SharedPreferences.getInstance()).getString(
        'startup_notice_state_v1',
      ),
      'read',
    );
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      'navigation update badge and notices remain available on $platform',
      (tester) async {
        final oldUpdateBadge = AppUpdateService.hasUnseenUpdate.value;
        final oldNoticeCount = RemoteNoticeService.unreadActiveCount.value;
        addTearDown(() {
          AppUpdateService.hasUnseenUpdate.value = oldUpdateBadge;
          RemoteNoticeService.unreadActiveCount.value = oldNoticeCount;
        });
        AppUpdateService.hasUnseenUpdate.value = true;
        RemoteNoticeService.unreadActiveCount.value = 0;
        final router = _buildRouter();
        await tester.pumpWidget(
          wrapWithApp(Router.withConfig(config: router), wrapInScaffold: false),
        );
        await tester.pumpAndSettle();
        await _pumpThroughWarmUp(tester);

        Finder badge() => find.descendant(
          of: find.byType(NavigationRail),
          matching: find.byType(Positioned),
        );
        expect(badge(), findsOneWidget);
        AppUpdateService.hasUnseenUpdate.value = false;
        await tester.pump();
        expect(badge(), findsNothing);
        RemoteNoticeService.unreadActiveCount.value = 1;
        await tester.pump();
        expect(badge(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(wrapWithApp(const SizedBox.shrink()));
        router.dispose();
      },
      variant: TargetPlatformVariant({platform}),
    );
  }

  for (final size in [const Size(568, 320), const Size(960, 600)]) {
    for (final brightness in Brightness.values) {
      testWidgets('横屏 $size / $brightness：背景铺满，内容随左右安全区避让', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final router = _buildRouter();
        addTearDown(router.dispose);
        final theme = ThemeData(brightness: brightness);

        Widget app(EdgeInsets padding) => wrapWithApp(
          Router.withConfig(config: router),
          wrapInScaffold: false,
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(padding: padding, viewPadding: padding),
            child: child!,
          ),
        );

        await tester.pumpWidget(
          app(const EdgeInsets.only(top: 24, bottom: 16)),
        );
        await tester.pumpAndSettle();
        await _pumpThroughWarmUp(tester);
        final originalPagePadding = MediaQuery.paddingOf(
          tester.element(find.byType(_MarkerPage)),
        );
        final rail = find.byType(NavigationRail);
        final railWidth = rail.evaluate().isEmpty
            ? null
            : tester.getSize(rail).width;

        for (final padding in [
          const EdgeInsets.fromLTRB(32, 24, 0, 16),
          const EdgeInsets.fromLTRB(0, 24, 32, 16),
          const EdgeInsets.fromLTRB(32, 24, 20, 16),
        ]) {
          await tester.pumpWidget(app(padding));
          await tester.pumpAndSettle();
          final page = find.byType(_MarkerPage);
          final pageRect = tester.getRect(page);
          expect(pageRect.right, size.width - padding.right);
          if (railWidth == null) {
            expect(pageRect.left, padding.left);
          } else {
            expect(tester.getRect(rail).left, padding.left);
            expect(tester.getSize(rail).width, railWidth);
          }
          final pagePadding = MediaQuery.paddingOf(tester.element(page));
          expect(pagePadding.left, 0);
          expect(pagePadding.right, 0);
          expect(pagePadding.top, originalPagePadding.top);
          expect(pagePadding.bottom, originalPagePadding.bottom);

          // 安全区只约束内容；主 Scaffold 的背景仍覆盖整个窗口。
          final shellScaffold = find
              .descendant(
                of: find.byType(MainShell),
                matching: find.byType(Scaffold),
              )
              .first;
          expect(tester.getRect(shellScaffold), Offset.zero & size);
          final background = tester.widget<Material>(
            find
                .descendant(of: shellScaffold, matching: find.byType(Material))
                .first,
          );
          expect(background.color, theme.scaffoldBackgroundColor);
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(wrapWithApp(const SizedBox.shrink()));
      });
    }
  }

  testWidgets('胶囊导航在窄宽和大字号下不横向溢出', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await _pumpShell(tester, textScale: 1.35);
    await _pumpThroughWarmUp(tester);

    expect(tester.takeException(), isNull);
  });

  for (final floating in [true, false]) {
    for (final (width, scale) in [(320.0, 1.0), (360.0, 1.35), (400.0, 1.5)]) {
      testWidgets(
        '胶囊导航 $width 宽、$scale 倍字号、${floating ? '悬浮' : '固定'}模式和自定义顺序不溢出',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 800);
          addTearDown(tester.view.reset);
          final user = UserManager();
          await user.setBottomNavLabelMode(BottomNavLabelMode.selectedOnly);
          await user.setNavOrder(const [
            'profile',
            'search',
            'bookshelf',
            'comic',
            'novel',
          ]);
          await user.theme.setFloatingNavEnabled(floating);
          final router = await _pumpShell(tester, textScale: scale);
          router.go('/novels');
          await tester.pumpAndSettle();
          await _pumpThroughWarmUp(tester);
          expect(find.byType(GNav), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('隐藏上次的小说分支后，窄屏胶囊按自定义可见序选中、滑切和记忆', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(264, 800);
    addTearDown(tester.view.reset);
    final user = UserManager();
    await user.setNavOrder(const [
      'profile',
      'novel',
      'comic',
      'search',
      'bookshelf',
    ]);
    await user.setLastNavKey('novel');
    await user.theme.setShowNovel(false);
    await user.theme.setFloatingNavEnabled(false);
    final router = await _pumpShell(tester, textScale: 2, reducedMotion: true);
    await _pumpThroughWarmUp(tester);

    GNav bar() => tester.widget<GNav>(find.byType(GNav));
    expect(find.text('page-comic'), findsOneWidget);
    expect(bar().selectedIndex, 1);
    expect(bar().tabs, hasLength(4));
    expect(bar().iconSize, 26);
    expect(bar().gap, 3);
    expect(
      bar().padding,
      const EdgeInsets.symmetric(horizontal: 6, vertical: 7.5),
    );
    expect(user.lastNavKey, 'novel');

    await tester.drag(find.text('page-comic'), const Offset(-160, 0));
    await tester.pumpAndSettle();
    expect(find.text('page-search'), findsOneWidget);
    expect(bar().selectedIndex, 2);
    expect(user.lastNavKey, 'search');

    await tester.tap(find.byType(GButton).last);
    await tester.pumpAndSettle();
    expect(find.text('page-bookshelf'), findsOneWidget);
    expect(bar().selectedIndex, 3);
    expect(user.lastNavKey, 'bookshelf');

    // 外部路由仍可到达隐藏分支；此时只回退选中首项，不改写上次点击的目标。
    router.go('/novels');
    await tester.pumpAndSettle();
    expect(find.text('page-novel'), findsOneWidget);
    expect(bar().selectedIndex, 0);
    expect(user.lastNavKey, 'bookshelf');
  });

  testWidgets('原地切换墨线和默认配色，保留分支、计数与导航状态', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 800);
    addTearDown(tester.view.reset);
    final theme = ThemeData(colorSchemeSeed: Colors.teal);
    final router = await _pumpShell(tester, theme: theme);
    await _pumpThroughWarmUp(tester);
    router.go('/search');
    await tester.pumpAndSettle();
    await tester.tap(find.text('count:0'));
    await tester.pump();
    final original = tester.state(find.byType(GNav));
    for (final current in [InkTheme.apply(theme), theme]) {
      await tester.pumpWidget(_shellApp(router, theme: current));
      await tester.pumpAndSettle();
      final ink = current.extension<InkTheme>();
      final bar = tester.widget<GNav>(find.byType(GNav));
      expect(tester.state(find.byType(GNav)), same(original));
      expect(bar.selectedIndex, 2);
      expect(find.byIcon(AppGlyph.searchSelected), findsOneWidget);
      expect(find.byIcon(AppGlyph.heart), findsOneWidget);
      expect(find.byIcon(Icons.favorite_border), findsNothing);
      expect(
        bar.tabBackgroundColor,
        ink == null ? theme.colorScheme.secondaryContainer : Colors.transparent,
      );
      expect(
        bar.activeColor,
        ink?.ink ?? theme.colorScheme.onSecondaryContainer,
      );
      expect(find.text('count:1'), findsOneWidget);
    }
  });

  for (final brightness in Brightness.values) {
    testWidgets('墨线 $brightness 悬浮胶囊保留硬影，方形气泡跟随窄屏滑切', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 800);
      addTearDown(tester.view.reset);
      final theme = InkTheme.apply(ThemeData(brightness: brightness));
      final ink = theme.extension<InkTheme>()!;
      await _pumpShell(tester, textScale: 2, theme: theme);
      await _pumpThroughWarmUp(tester);
      final nav = find.byType(GNav);
      final bar = tester.widget<GNav>(nav);
      expect(bar.tabBackgroundColor, Colors.transparent);
      expect(bar.activeColor, ink.ink);
      final bubble = find.byKey(const ValueKey('ink-nav-speech'));
      expect(bubble, findsOneWidget);
      expect(
        find.descendant(of: bubble, matching: find.text('漫画')),
        findsOneWidget,
      );
      expect(bar.color, ink.ink);
      expect(bar.duration, greaterThan(Duration.zero));
      final shell = tester
          .widgetList<DecoratedBox>(
            find.ancestor(of: nav, matching: find.byType(DecoratedBox)),
          )
          .map((box) => box.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((decoration) => decoration.boxShadow != null);
      expect(shell.color, ink.paper);
      expect(shell.border?.top.color, ink.border);
      expect(shell.boxShadow!.single.blurRadius, 0);
      expect(shell.boxShadow!.single.offset, const Offset(3, 3));
      expect(shell.boxShadow!.single.color, ink.shadow);
      expect(tester.widget<Icon>(find.byIcon(AppGlyph.heart)).color, ink.ink);

      await tester.drag(find.text('page-comic'), const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(tester.widget<GNav>(nav).selectedIndex, 1);
      expect(find.text('page-novel'), findsOneWidget);
      expect(
        tester.widget<Icon>(find.byIcon(AppGlyph.novelSelected)).color,
        ink.ink,
      );
      expect(tester.widget<Text>(find.text('轻小说')).style?.color, ink.ink);
      expect(
        find.descendant(of: bubble, matching: find.text('轻小说')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('墨线窄屏首尾切换和隐藏标签时，方形气泡的三条强调线和尖角均可见', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 730);
    addTearDown(tester.view.reset);
    await _pumpShell(
      tester,
      theme: InkTheme.apply(ThemeData.light()),
      textScale: 2.5,
    );
    await _pumpThroughWarmUp(tester);
    Future<void> checkBubble({required bool last}) async {
      final bubble = tester.renderObject<RenderBox>(
        find.byKey(const ValueKey('ink-nav-speech')),
      );
      final w = bubble.size.width + 14;
      final h = bubble.size.height + 15;
      // 按绘制时的局部坐标选取线条内部，保留实际的旋转、偏移和祖先裁剪。
      final points =
          [
                Offset(w - 4.7, -10),
                Offset(w + 5, -9),
                Offset(w + 10, -2),
                // 尖角内部是纸色，沿两边分别取距底框 6dp 的描边。
                Offset(.24 * w, h + 6),
                Offset(.308 * w, h + 6),
              ]
              .map(
                (p) => bubble.localToGlobal(
                  Offset((last ? w - p.dx : p.dx) - 7, p.dy - 7.5),
                ),
              )
              .toList();
      final root = tester.binding.renderViews.first;
      await tester.runAsync(() async {
        final image = await (root.debugLayer! as OffsetLayer).toImage(
          Offset.zero & root.size,
        );
        final pixels = (await image.toByteData())!;
        final width = image.width;
        image.dispose();
        for (final point in points) {
          final x = point.dx.floor();
          final y = point.dy.floor();
          expect((Offset.zero & root.size).contains(point), isTrue);
          expect(
            pixels.getUint8((y * width + x) * 4),
            lessThan(160),
            reason: '气泡在 $point 被裁剪',
          );
        }
      });
    }

    await checkBubble(last: false);
    await tester.tap(find.byType(GButton).last);
    await tester.pumpAndSettle();
    expect(find.text('page-profile'), findsOneWidget);
    await checkBubble(last: true);
    await UserManager().setBottomNavLabelMode(BottomNavLabelMode.hidden);
    await tester.pumpAndSettle();
    expect(find.text('我的'), findsNothing);
    await checkBubble(last: true);
    await tester.tap(find.byType(GButton).first);
    await tester.pumpAndSettle();
    expect(find.text('page-comic'), findsOneWidget);
    await checkBubble(last: false);
  });

  testWidgets('默认导航的 Tabler 线框与实心选中图标随分支和布局同步切换', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 800);
    addTearDown(tester.view.reset);
    await _pumpShell(tester);
    await _pumpThroughWarmUp(tester);
    expect(find.byIcon(AppGlyph.comicSelected), findsOneWidget);
    expect(find.byIcon(AppGlyph.heart), findsOneWidget);
    await tester.tap(find.byIcon(AppGlyph.heart));
    await tester.pumpAndSettle();
    expect(find.byIcon(AppGlyph.comic), findsOneWidget);
    expect(find.byIcon(AppGlyph.heartFilled), findsOneWidget);
    await UserManager().theme.setFloatingNavEnabled(false);
    await UserManager().setBottomNavLabelMode(BottomNavLabelMode.always);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byIcon(AppGlyph.heartFilled), findsOneWidget);
    tester.view.physicalSize = const Size(1000, 650);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byIcon(AppGlyph.heartFilled), findsOneWidget);
    expect(find.byIcon(AppGlyph.bookmarks), findsOneWidget);
    expect(find.byIcon(AppGlyph.history), findsOneWidget);
    expect(find.byIcon(AppGlyph.download), findsOneWidget);
    expect(find.text('page-bookshelf'), findsOneWidget);
  });

  testWidgets('墨线固定栏在隐藏文字和经典模式间切换，横屏侧栏保留反白与选中分支', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 800);
    addTearDown(tester.view.reset);
    final user = UserManager();
    await user.theme.setFloatingNavEnabled(false);
    await user.setBottomNavLabelMode(BottomNavLabelMode.hidden);
    final theme = InkTheme.apply(ThemeData.dark());
    final ink = theme.extension<InkTheme>()!;
    await _pumpShell(tester, theme: theme, reducedMotion: true);
    await _pumpThroughWarmUp(tester);
    final nav = tester.widget<GNav>(find.byType(GNav));
    expect(nav.duration, Duration.zero);
    expect(nav.tabBackgroundColor, ink.solid);
    expect(find.byKey(const ValueKey('ink-nav-speech')), findsNothing);
    expect(find.text('漫画'), findsNothing);
    final search = find.byType(GButton).at(2);
    expect(tester.getSemantics(search).label, '搜索');
    await tester.tap(search);
    await tester.pumpAndSettle();
    expect(find.text('page-search'), findsOneWidget);
    expect(
      tester.getSemantics(search).getSemanticsData().flagsCollection.isSelected,
      Tristate.isTrue,
    );

    await user.setBottomNavLabelMode(BottomNavLabelMode.always);
    await tester.pumpAndSettle();
    final classic = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(classic.selectedIndex, 2);
    expect(classic.animationDuration, Duration.zero);
    expect(classic.indicatorColor, ink.solid);
    final destination = tester.widget<NavigationDestination>(
      find.byType(NavigationDestination).at(2),
    );
    expect((destination.selectedIcon as Icon).color, ink.onSolid);
    expect((destination.icon as Icon).color, ink.ink);
    await tester.tap(find.text('书架'));
    await tester.pumpAndSettle();
    expect(find.text('page-bookshelf'), findsOneWidget);

    tester.view.physicalSize = const Size(1000, 650);
    await tester.pumpAndSettle();
    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.selectedIndex, 3);
    expect(rail.indicatorColor, ink.solid);
    expect(rail.selectedIconTheme?.color, ink.onSolid);
    expect(rail.unselectedIconTheme?.color, ink.ink);
    expect(rail.indicatorShape, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('漫绘横屏以气泡指向内容区，矮屏放大文字后仍能切换和滚动至快捷入口', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 360);
    addTearDown(tester.view.reset);
    final router = await _pumpShell(
      tester,
      theme: InkTheme.apply(ThemeData.light()),
      textScale: 2,
    );
    await _pumpThroughWarmUp(tester);
    final rail = find.byType(NavigationRail);
    final shape = tester.widget<NavigationRail>(rail).indicatorShape!;
    final bubble = shape.getOuterPath(const Rect.fromLTWH(0, 0, 56, 32));
    expect(bubble.contains(const Offset(28, 16)), isTrue);
    expect(bubble.contains(const Offset(53, 18)), isTrue);
    expect(bubble.contains(const Offset(53, 9)), isFalse);
    expect(
      tester.widget<VerticalDivider>(find.byType(VerticalDivider)).thickness,
      2,
    );

    await tester.tap(find.text('轻小说'));
    await tester.pumpAndSettle();
    expect(find.text('page-novel'), findsOneWidget);
    expect(tester.widget<NavigationRail>(rail).selectedIndex, 1);
    final download = find.text('下载');
    await tester.ensureVisible(download);
    await tester.pumpAndSettle();
    await tester.tap(download);
    await tester.pumpAndSettle();
    expect(find.text('page-download-center'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('page-novel'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('隐藏导航文字仍保留本地化名称、按钮角色和选中状态', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    final user = UserManager();
    await user.setBottomNavLabelMode(BottomNavLabelMode.hidden);
    await user.setNavOrder(const [
      'comic',
      'novel',
      'search',
      'bookshelf',
      'profile',
    ]);
    final router = await _pumpShell(tester);
    router.go('/novels');
    await tester.pumpAndSettle();
    await _pumpThroughWarmUp(tester);

    final labels = ['漫画', '轻小说', '搜索', '书架', '我的'];
    final buttons = find.byType(GButton);
    expect(buttons, findsNWidgets(labels.length));
    for (var index = 0; index < labels.length; index++) {
      final node = tester.getSemantics(buttons.at(index));
      expect(node.label, labels[index]);
      final data = node.getSemanticsData();
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expect(data.flagsCollection.isButton, isTrue);
      expect(
        data.flagsCollection.isSelected,
        index == 1 ? Tristate.isTrue : Tristate.isFalse,
      );
    }
    semantics.dispose();
  });

  testWidgets('滑动切页保状态，且所有分支 widget 结构稳定', (tester) async {
    await _pumpShell(tester);

    // 结构稳定：隐藏分支也保持同一套包装结构（Offstage>TickerMode>ExcludeFocus>
    // IgnorePointer>Opacity>RepaintBoundary），5 个分支各有一份。
    const branchMarkers = [
      'page-comic',
      'page-search',
      'page-bookshelf',
      'page-profile',
      'page-novel',
    ];
    for (final marker in branchMarkers) {
      expect(_branchBoundary(tester, marker), isNotNull, reason: marker);
    }

    // 预热后：不可见的相邻分支应已被绘制（无待重绘标记），首次滑入不再付
    // 首次光栅化的开销。未登录时书架分支仍然可见（本地小说进度也挂在那里），
    // 所以它同样会被预热。
    await _pumpThroughWarmUp(tester);
    expect(_branchBoundary(tester, 'page-search')!.debugNeedsPaint, isFalse);
    expect(_branchBoundary(tester, 'page-profile')!.debugNeedsPaint, isFalse);
    expect(_branchBoundary(tester, 'page-bookshelf')!.debugNeedsPaint, isFalse);

    // 未登录也必须有书架入口：小说阅读记录等本地内容在那里。
    // 默认 800x600 视口宽>高，主导航走左侧 NavigationRail。
    expect(
      tester
          .widget<NavigationRail>(find.byType(NavigationRail))
          .destinations
          .length,
      5,
    );

    Future<void> swipeLeft(String marker, String expected) async {
      await tester.timedDrag(
        find.text(marker),
        const Offset(-400, 0),
        const Duration(milliseconds: 300),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(expected), findsOneWidget);
      expect(find.text(marker), findsNothing);
    }

    Future<void> swipeRight(String marker, String expected) async {
      await tester.timedDrag(
        find.text(marker),
        const Offset(400, 0),
        const Duration(milliseconds: 300),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(expected), findsOneWidget);
      expect(find.text(marker), findsNothing);
    }

    // 可见序为 comic → novel → search → bookshelf → profile，逐页左滑。
    await swipeLeft('page-comic', 'page-novel');
    await swipeLeft('page-novel', 'page-search');

    // 改动搜索页内部状态，滑走再滑回来，状态必须保留。
    await tester.tap(find.text('count:0'));
    await tester.pump();
    expect(find.text('count:1'), findsOneWidget);

    await swipeLeft('page-search', 'page-bookshelf');
    await swipeLeft('page-bookshelf', 'page-profile');

    await swipeRight('page-profile', 'page-bookshelf');
    await swipeRight('page-bookshelf', 'page-search');
    expect(find.text('count:1'), findsOneWidget);

    // 滑动结束后结构依旧稳定。
    for (final marker in branchMarkers) {
      expect(_branchBoundary(tester, marker), isNotNull, reason: marker);
    }
  });

  testWidgets('横屏侧边栏居中且提供书签、浏览记录、下载中心快捷入口', (tester) async {
    tester.view.physicalSize = const Size(960, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = await _pumpShell(tester);
    await _pumpThroughWarmUp(tester);

    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.groupAlignment, 0.0);
    expect(rail.indicatorShape, isNull);
    expect(
      tester.widget<VerticalDivider>(find.byType(VerticalDivider)).thickness,
      1,
    );

    for (final entry in [
      ('书签', 'page-bookmarks'),
      ('浏览', 'page-browse-history'),
      ('下载', 'page-download-center'),
    ]) {
      final button = find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text(entry.$1),
      );
      expect(button, findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text(entry.$2), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
    }

    // 矮横屏（如手机横屏）下侧边栏可滚动，不发生溢出。
    tester.view.physicalSize = const Size(800, 360);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
