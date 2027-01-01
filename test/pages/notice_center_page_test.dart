import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/l10n/app_localizations.dart';
import 'package:kira/models/general_settings.dart';
import 'package:kira/models/remote_notice.dart';
import 'package:kira/pages/notice_center_page.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/utils/remote_notice_service.dart';
import 'package:kira/widgets/app_sheet.dart';
import 'package:kira/widgets/notice_card.dart';
import 'package:kira/widgets/settings_section.dart';
import 'package:kira/widgets/timeline_item.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

Widget _buildTestApp(Widget child) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: ThemeData(
      useMaterial3: true,
      cardTheme: const CardThemeData(elevation: 3),
    ),
    home: child,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(teardownSecureCredentialStoreForTest);

  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({'app_logging_enabled': false});
    await GeneralSettings().initFromPrefs(
      await SharedPreferences.getInstance(),
    );
    RemoteNoticeService.unreadActiveCount.value = 0;
  });

  testWidgets(
    'notice settings use a single card and retain switch interaction',
    (tester) async {
      await tester.pumpWidget(
        wrapWithApp(
          NoticeCenterPage(service: _FakeNoticeService(notices: [])),
          wrapInScaffold: false,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(AppGlyph.gear));
      await tester.pumpAndSettle();
      expect(find.byType(AppSheet), findsOneWidget);
      final card = find.byKey(const ValueKey('notice-settings-card'));
      expect(find.byType(SettingsSection), findsOneWidget);
      final toggle = find.descendant(
        of: card,
        matching: find.byType(SwitchListTile),
      );
      final before = tester.widget<SwitchListTile>(toggle).value;
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(toggle).value, !before);
      expect(tester.takeException(), isNull);
    },
  );

  for (final hidden in [false, true]) {
    testWidgets('公告始终可重新打开，不显示红点，隐藏=$hidden', (tester) async {
      final prefs = await SharedPreferences.getInstance();
      if (hidden) {
        await prefs.setString(GeneralSettings.startupNoticeStateKey, 'hidden');
        await GeneralSettings().initFromPrefs(prefs);
      } else {
        await GeneralSettings().completeStartupNotice();
      }
      final service = _FakeNoticeService(notices: []);
      await tester.pumpWidget(
        wrapWithApp(NoticeCenterPage(service: service), wrapInScaffold: false),
      );
      await tester.pumpAndSettle();
      expect(find.text('公告'), findsOneWidget);
      expect(
        tester
            .widget<NoticeCard>(
              find.byKey(const ValueKey('startup-announcement-card')),
            )
            .type,
        RemoteNoticeType.caution,
      );
      final announcement = find.byKey(
        const ValueKey('startup-announcement-card'),
      );
      expect(
        find.descendant(of: announcement, matching: find.text('重要通知')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: announcement, matching: find.byType(Positioned)),
        findsNothing,
      );
      expect(find.byTooltip('全部已读'), findsNothing);
      expect(RemoteNoticeService.unreadActiveCount.value, 0);
      await tester.tap(announcement);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.textContaining('不要在任何公开平台（抖音、B站等）宣传、推广本应用'), findsOneWidget);
      expect(find.text('我知道了（15 秒）'), findsNothing);
      expect(find.byType(CheckboxListTile), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, '我知道了'));
      await tester.pumpAndSettle();
      expect(announcement, findsOneWidget);
      expect(
        prefs.getString(GeneralSettings.startupNoticeStateKey),
        hidden ? 'hidden' : 'read',
      );
      expect(service.markSeenCalls, 0);
      expect(service.syncCalls, 1);
      expect(RemoteNoticeService.unreadActiveCount.value, 0);
    });
  }

  testWidgets('公告区没有调试按钮，仍可正常重新打开已读公告', (tester) async {
    await GeneralSettings().completeStartupNotice();
    final service = _FakeNoticeService(notices: []);
    await tester.pumpWidget(
      wrapWithApp(NoticeCenterPage(service: service), wrapInScaffold: false),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('startup-announcement-preview')),
      findsNothing,
    );
    expect(find.text('调试公告'), findsNothing);
    expect(find.byIcon(Icons.restart_alt_rounded), findsNothing);
    expect(find.byIcon(AppGlyph.reset), findsNothing);
    await tester.tap(find.byKey(const ValueKey('startup-announcement-card')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('我知道了（15 秒）'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, '我知道了'));
    await tester.pumpAndSettle();
    expect(GeneralSettings().showStartupNotice, isFalse);
    expect(service.markSeenCalls, 0);
    expect(RemoteNoticeService.unreadActiveCount.value, 0);
  });

  testWidgets('远程通知加载期间仍可重新打开公告', (tester) async {
    await GeneralSettings().completeStartupNotice();
    final service = _FakeNoticeService(notices: [])
      ..syncGate = Completer<void>();
    await tester.pumpWidget(
      wrapWithApp(NoticeCenterPage(service: service), wrapInScaffold: false),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('startup-announcement-card')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '我知道了'));
    await tester.pump();
    service.syncGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(GeneralSettings().showStartupNotice, isFalse);
  });

  testWidgets('远程通知加载失败不影响公告重新打开', (tester) async {
    await GeneralSettings().completeStartupNotice();
    final service = _FakeNoticeService(notices: [])
      ..syncError = StateError('Injected notice loading failure');
    await tester.pumpWidget(
      wrapWithApp(NoticeCenterPage(service: service), wrapInScaffold: false),
    );
    await tester.pumpAndSettle();
    final announcement = find.byKey(
      const ValueKey('startup-announcement-card'),
    );
    expect(announcement, findsOneWidget);
    await tester.tap(announcement);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '我知道了'));
    await tester.pumpAndSettle();
    expect(GeneralSettings().showStartupNotice, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('does not mark notices as read when opened', (tester) async {
    final notice = RemoteNotice(
      id: 'new-notice',
      title: '新通知',
      content: '通知内容',
      publishedAt: DateTime.now(),
    );
    final service = _FakeNoticeService(notices: [notice]);

    await tester.pumpWidget(_buildTestApp(NoticeCenterPage(service: service)));
    await tester.pumpAndSettle();

    expect(find.text('新通知'), findsOneWidget);
    expect(find.text('未读'), findsNothing);
    expect(
      find.byKey(const ValueKey('notice-unread-dot-new-notice')),
      findsOneWidget,
    );
    expect(find.byTooltip('全部已读'), findsOneWidget);
    expect(service.markSeenCalls, 0);
    expect(RemoteNoticeService.unreadActiveCount.value, 1);
  });

  testWidgets('marks all notices as read after tapping the action', (
    tester,
  ) async {
    final notice = RemoteNotice(
      id: 'new-notice',
      title: '新通知',
      content: '通知内容',
      publishedAt: DateTime.now(),
    );
    final service = _FakeNoticeService(notices: [notice]);

    await tester.pumpWidget(_buildTestApp(NoticeCenterPage(service: service)));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('全部已读'));
    await tester.pump();

    expect(find.text('已读通知'), findsNothing);
    expect(find.text('新通知'), findsOneWidget);
    expect(find.text('未读'), findsNothing);
    expect(
      find.byKey(const ValueKey('notice-unread-dot-new-notice')),
      findsNothing,
    );
    expect(service.markSeenCalls, 1);
    expect(RemoteNoticeService.unreadActiveCount.value, 0);
  });

  testWidgets('marks a single notice as read after tapping its card', (
    tester,
  ) async {
    final now = DateTime.now();
    final first = RemoteNotice(
      id: 'first-notice',
      title: '第一条通知',
      content: '第一条内容',
      publishedAt: now,
    );
    final second = RemoteNotice(
      id: 'second-notice',
      title: '第二条通知',
      content: '第二条内容',
      publishedAt: now.subtract(const Duration(minutes: 1)),
    );
    final service = _FakeNoticeService(notices: [first, second]);

    await tester.pumpWidget(_buildTestApp(NoticeCenterPage(service: service)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('第一条通知'));
    await tester.pump();

    expect(
      find.byKey(const ValueKey('notice-unread-dot-first-notice')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('notice-unread-dot-second-notice')),
      findsOneWidget,
    );
    expect(find.textContaining('第一条内容', findRichText: true), findsOneWidget);
    expect(service.markSeenCalls, 1);
    expect(service.markedNoticeIds, ['first-notice']);
    expect(RemoteNoticeService.unreadActiveCount.value, 1);
  });

  testWidgets('collapses read notice content and toggles it on tap', (
    tester,
  ) async {
    final notice = RemoteNotice(
      id: 'read-notice',
      title: '已读通知标题',
      content: '已读通知正文',
      publishedAt: DateTime.now(),
    );
    final service = _FakeNoticeService(
      notices: [notice],
      seenKeys: {RemoteNoticeService.seenKeyFor(notice)},
    );

    await tester.pumpWidget(_buildTestApp(NoticeCenterPage(service: service)));
    await tester.pumpAndSettle();

    expect(find.text('已读通知标题'), findsOneWidget);
    expect(find.textContaining('已读通知正文', findRichText: true), findsNothing);

    await tester.tap(find.text('已读通知标题'));
    await tester.pump();

    expect(find.textContaining('已读通知正文', findRichText: true), findsOneWidget);

    await tester.tap(find.text('已读通知标题'));
    await tester.pump();

    expect(find.textContaining('已读通知正文', findRichText: true), findsNothing);
    expect(service.markSeenCalls, 0);
  });

  testWidgets('uses notice type colors for 2px card borders', (tester) async {
    // 公告区新增占用高度，给五种远程卡片足够视口，避免误测 ListView 懒构建。
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final notices = [
      RemoteNotice(
        id: 'note',
        title: '说明通知',
        content: '通知内容',
        publishedAt: now,
      ),
      RemoteNotice(
        id: 'tip',
        title: '提示通知',
        content: '通知内容',
        publishedAt: now.subtract(const Duration(minutes: 1)),
        type: RemoteNoticeType.tip,
      ),
      RemoteNotice(
        id: 'warning',
        title: '警告通知',
        content: '通知内容',
        publishedAt: now.subtract(const Duration(minutes: 2)),
        type: RemoteNoticeType.warning,
      ),
      RemoteNotice(
        id: 'important',
        title: '重要通知',
        content: '通知内容',
        publishedAt: now.subtract(const Duration(minutes: 3)),
        type: RemoteNoticeType.important,
      ),
      RemoteNotice(
        id: 'caution',
        title: '注意通知',
        content: '通知内容',
        publishedAt: now.subtract(const Duration(minutes: 4)),
        type: RemoteNoticeType.caution,
      ),
    ];
    final service = _FakeNoticeService(notices: notices);

    await tester.pumpWidget(_buildTestApp(NoticeCenterPage(service: service)));
    await tester.pumpAndSettle();

    final cards = tester
        .widgetList<Card>(
          find.descendant(
            of: find.byWidgetPredicate(
              (widget) =>
                  widget is NoticeCard &&
                  widget.key != const ValueKey('startup-announcement-card'),
            ),
            matching: find.byType(Card),
          ),
        )
        .toList();
    final borderSides = cards.map(_cardBorderSide).toList();
    final borderColors = borderSides
        .map((side) => side.color.toARGB32())
        .toSet();

    expect(cards, hasLength(5));
    expect(borderSides.map((side) => side.width).toSet(), {2.0});
    expect(borderColors, hasLength(5));
    for (final card in cards) {
      expect(card.color, isNot(_cardBorderSide(card).color));
      expect(card.color!.a, 1.0);
      expect(card.elevation, isNull);
    }

    final colorScheme = Theme.of(
      tester.element(find.byType(NoticeCenterPage)),
    ).colorScheme;
    expect(
      cards.first.color,
      Color.alphaBlend(
        colorScheme.primary.withValues(alpha: 0.045),
        colorScheme.surface,
      ),
    );
  });

  testWidgets('uses timeline marker shape instead of pinned tag', (
    tester,
  ) async {
    final notice = RemoteNotice(
      id: 'pinned-notice',
      title: '置顶样式通知',
      content: '通知内容',
      publishedAt: DateTime.now(),
      level: RemoteNoticeLevel.pinned,
    );
    final service = _FakeNoticeService(notices: [notice]);

    await tester.pumpWidget(_buildTestApp(NoticeCenterPage(service: service)));
    await tester.pumpAndSettle();

    expect(find.text('置顶'), findsNothing);
    expect(find.bySemanticsLabel('置顶通知节点'), findsOneWidget);
  });

  testWidgets('folds expired notices only', (tester) async {
    final now = DateTime.now();
    final readNotice = RemoteNotice(
      id: 'read-notice',
      title: '已读通知标题',
      content: '已读内容',
      publishedAt: now.subtract(const Duration(hours: 2)),
    );
    final expiredNotice = RemoteNotice(
      id: 'expired-notice',
      title: '过期通知标题',
      content: '过期内容',
      publishedAt: now.subtract(const Duration(days: 3)),
      expiresAt: now.subtract(const Duration(days: 1)),
    );
    final service = _FakeNoticeService(
      notices: [readNotice, expiredNotice],
      seenKeys: {RemoteNoticeService.seenKeyFor(readNotice)},
    );

    await tester.pumpWidget(_buildTestApp(NoticeCenterPage(service: service)));
    await tester.pumpAndSettle();

    expect(find.text('已读通知标题'), findsOneWidget);
    expect(find.text('已读通知'), findsNothing);
    expect(find.text('过期通知'), findsOneWidget);
    expect(find.text('过期通知标题'), findsNothing);

    await tester.tap(find.text('过期通知'));
    await tester.pump();

    expect(find.text('过期通知标题'), findsOneWidget);
  });

  testWidgets('does not badge expired unread notices', (tester) async {
    final now = DateTime.now();
    final expiredNotice = RemoteNotice(
      id: 'expired-unread-notice',
      title: '过期未读通知标题',
      content: '过期未读内容',
      publishedAt: now.subtract(const Duration(days: 3)),
      expiresAt: now.subtract(const Duration(days: 1)),
    );
    final service = _FakeNoticeService(notices: [expiredNotice]);

    await tester.pumpWidget(_buildTestApp(NoticeCenterPage(service: service)));
    await tester.pumpAndSettle();

    expect(find.byTooltip('全部已读'), findsNothing);
    expect(RemoteNoticeService.unreadActiveCount.value, 0);

    await tester.tap(find.text('过期通知'));
    await tester.pump();

    expect(find.text('过期未读通知标题'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('notice-unread-dot-expired-unread-notice')),
      findsNothing,
    );
  });

  testWidgets('有效与过期时间线分开排序和连线，全部已读只标记有效项', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    RemoteNotice item(
      String id,
      int days, {
      bool pinned = false,
      bool expired = false,
    }) => RemoteNotice(
      id: id,
      title: id,
      content: '$id 正文',
      publishedAt: now.subtract(Duration(days: days)),
      pinned: pinned,
      expiresAt: expired ? now.subtract(const Duration(hours: 1)) : null,
    );
    final service = _FakeNoticeService(
      notices: [
        item('较早过期置顶', 4, pinned: true, expired: true),
        item('最新', 0),
        item('较新过期', 3, expired: true),
        item('有效置顶', 2, pinned: true),
      ],
    );
    await tester.pumpWidget(
      wrapWithApp(NoticeCenterPage(service: service), wrapInScaffold: false),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('过期通知'));
    await tester.pump();

    double top(String title) => tester.getTopLeft(find.text(title)).dy;
    expect(top('有效置顶'), lessThan(top('最新')));
    expect(top('较新过期'), lessThan(top('较早过期置顶')));
    expect(find.text('已过期'), findsNWidgets(2));
    final rows = tester.widgetList<TimelineItem>(find.byType(TimelineItem));
    expect(rows.map((row) => (row.first, row.last)), [
      (true, false),
      (false, true),
      (true, false),
      (false, true),
    ]);
    await tester.tap(find.byTooltip('全部已读'));
    await tester.pump();
    expect(service.markedNoticeIds, ['最新', '有效置顶']);
    expect(find.text('较新过期 正文', findRichText: true), findsNothing);
    await tester.tap(find.text('较新过期'));
    await tester.pump();
    expect(service.markedNoticeIds, ['最新', '有效置顶', '较新过期']);
    expect(find.text('较新过期 正文', findRichText: true), findsOneWidget);
    expect(RemoteNoticeService.unreadActiveCount.value, 0);
  });

  testWidgets('正文链接不吞末尾标点，内容不变复用手势，更新后替换', (tester) async {
    final now = DateTime.now();
    RemoteNotice item(String data) => RemoteNotice(
      id: 'links',
      title: '链接通知',
      content: data,
      publishedAt: now,
      url: 'https://example.org/details',
    );
    List<TextSpan> links(String data) {
      final body = find.text(data, findRichText: true);
      final span = tester.widget<RichText>(body).text;
      if (span is! TextSpan) fail('通知正文应使用 TextSpan');
      return span.children!
          .whereType<TextSpan>()
          .where((s) => s.recognizer != null)
          .toList();
    }

    const initial = '详情 https://example.org/a）。 或 http://example.org/b!';
    const updated = '新地址 https://example.org/new';
    final service = _FakeNoticeService(notices: [item(initial)]);
    await tester.pumpWidget(
      wrapWithApp(NoticeCenterPage(service: service), wrapInScaffold: false),
    );
    await tester.pumpAndSettle();
    final original = links(initial);
    expect(original.map((s) => s.text), [
      'https://example.org/a',
      'http://example.org/b',
    ]);
    expect(find.text('打开链接'), findsOneWidget);
    await tester.tap(find.text('链接通知'));
    await tester.pump();
    expect(links(initial).first.recognizer, same(original.first.recognizer));

    service.notices[0] = item(updated);
    await tester.tap(find.byTooltip('刷新通知'));
    await tester.pumpAndSettle();
    final current = links(updated).single;
    expect(current.text, 'https://example.org/new');
    expect(current.recognizer, isNot(same(original.first.recognizer)));
    expect(
      find.byKey(const ValueKey('notice-unread-dot-links')),
      findsOneWidget,
    );
    expect(service.markSeenCalls, 1);
  });

  testWidgets('opening and both refresh actions always request notices', (
    tester,
  ) async {
    final service = _FakeNoticeService(
      notices: [
        RemoteNotice(
          id: 'refresh',
          title: '刷新通知',
          content: '内容',
          publishedAt: DateTime.now(),
        ),
      ],
    );
    await tester.pumpWidget(
      wrapWithApp(NoticeCenterPage(service: service), wrapInScaffold: false),
    );
    await tester.pumpAndSettle();
    expect(service.syncCalls, 1);

    await tester.tap(find.byTooltip('刷新通知'));
    await tester.pumpAndSettle();
    expect(service.syncCalls, 2);

    await tester.drag(find.byType(ListView), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(service.syncCalls, 3);
  });

  testWidgets('refresh failure preserves the existing unread badge', (
    tester,
  ) async {
    final service = _FakeNoticeService(
      notices: [
        RemoteNotice(
          id: 'unread',
          title: '未读通知',
          content: '内容',
          publishedAt: DateTime.now(),
        ),
      ],
    );
    await tester.pumpWidget(
      wrapWithApp(NoticeCenterPage(service: service), wrapInScaffold: false),
    );
    await tester.pumpAndSettle();
    expect(RemoteNoticeService.unreadActiveCount.value, 1);

    service.syncError = StateError('Injected notice refresh failure');
    await tester.tap(find.byTooltip('刷新通知'));
    await tester.pumpAndSettle();
    expect(RemoteNoticeService.unreadActiveCount.value, 1);
    expect(
      find.textContaining('Injected notice refresh failure'),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
  });

  for (final markAll in [false, true]) {
    testWidgets('read persistence failure is shown (mark all: $markAll)', (
      tester,
    ) async {
      final service = _FakeNoticeService(
        notices: [
          RemoteNotice(
            id: 'save-failure',
            title: '未读通知',
            content: '内容',
            publishedAt: DateTime.now(),
          ),
        ],
      );
      await tester.pumpWidget(
        wrapWithApp(NoticeCenterPage(service: service), wrapInScaffold: false),
      );
      await tester.pumpAndSettle();
      service.unreadCountError = StateError(
        'Injected unread persistence failure',
      );
      await tester.tap(markAll ? find.byTooltip('全部已读') : find.text('未读通知'));
      await tester.pumpAndSettle();

      expect(RemoteNoticeService.unreadActiveCount.value, 1);
      expect(
        find.textContaining('Injected unread persistence failure'),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('shows only relative time on notice cards', (tester) async {
    final notice = RemoteNotice(
      id: 'relative-time',
      title: '相对时间通知',
      content: '通知内容',
      publishedAt: DateTime.now().subtract(const Duration(hours: 2)),
    );
    final service = _FakeNoticeService(notices: [notice]);

    await tester.pumpWidget(_buildTestApp(NoticeCenterPage(service: service)));
    await tester.pumpAndSettle();

    expect(find.text('2小时前'), findsOneWidget);
    expect(find.textContaining(' · '), findsNothing);
  });
}

BorderSide _cardBorderSide(Card card) {
  final shape = card.shape;
  if (shape is RoundedRectangleBorder) return shape.side;
  fail('notice card should use RoundedRectangleBorder');
}

class _FakeNoticeService extends RemoteNoticeService {
  _FakeNoticeService({required this.notices, Set<String>? seenKeys})
    : _seenKeys = {...?seenKeys},
      super(noticeUrl: '');

  final List<RemoteNotice> notices;
  final Set<String> _seenKeys;
  final List<String> markedNoticeIds = [];
  int markSeenCalls = 0;
  int syncCalls = 0;
  Object? syncError;
  Object? unreadCountError;
  Completer<void>? syncGate;

  @override
  Future<RemoteNoticeSyncResult> sync() async {
    syncCalls++;
    await syncGate?.future;
    final error = syncError;
    if (error != null) throw error;
    final unseenActive = _unseenActive();
    RemoteNoticeService.unreadActiveCount.value = unseenActive.length;
    return RemoteNoticeSyncResult(notices: notices, unseenActive: unseenActive);
  }

  @override
  Future<Set<String>> loadSeenKeys() async {
    return {..._seenKeys};
  }

  @override
  Future<void> markSeen(Iterable<RemoteNotice> notices) async {
    markSeenCalls += 1;
    final next = notices.toList();
    markedNoticeIds.addAll(next.map((notice) => notice.id));
    _seenKeys.addAll(next.map(RemoteNoticeService.seenKeyFor));
  }

  @override
  Future<int> updateUnreadActiveCount(List<RemoteNotice> notices) async {
    final error = unreadCountError;
    if (error != null) throw error;
    final count = _unseenActive().length;
    RemoteNoticeService.unreadActiveCount.value = count;
    return count;
  }

  List<RemoteNotice> _unseenActive() {
    final now = DateTime.now();
    return notices
        .where((notice) => notice.isActive(now))
        .where(
          (notice) =>
              !_seenKeys.contains(RemoteNoticeService.seenKeyFor(notice)),
        )
        .toList();
  }
}
