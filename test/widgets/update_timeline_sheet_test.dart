import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/chapter.dart';
import 'package:kira/models/reader_settings.dart';
import 'package:kira/models/update_timeline.dart';
import 'package:kira/widgets/app_sheet.dart';
import 'package:kira/widgets/update_timeline_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

Chapter _chapter(String id, String? date, {String? name, int size = 0}) =>
    Chapter(
      uuid: id,
      name: name ?? '第 $id 话',
      index: 0,
      size: size,
      datetimeCreated: date,
    );

UpdateTimeline _sample({String? latest}) => UpdateTimeline.chapters([
  _chapter('01', '2022-04-27'),
  _chapter('02', '2022-05-04 20:00:00'),
  _chapter('03', '2022-05-04 01:00:00'),
  _chapter('04', '2022-05-11'),
  _chapter('05', '2022-05-25'),
  _chapter('06', '2022-06-08'),
], latestChapterId: latest);

Future<void> _open(
  WidgetTester tester,
  UpdateTimeline timeline, {
  Size size = const Size(375, 812),
  double scale = 1,
  bool traditional = false,
  bool dark = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    wrapWithApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showUpdateTimelineSheet(context, timeline: timeline),
          child: const Text('打开'),
        ),
      ),
      theme: dark ? ThemeData.dark() : ThemeData.light(),
      locale: traditional
          ? const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')
          : const Locale('zh'),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: scale > 1,
        ),
        child: child!,
      ),
    ),
  );
  await tester.tap(find.text('打开'));
  await tester.pumpAndSettle();
}

final _logScroll = find
    .descendant(
      of: find.byType(AppSheet),
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    )
    .first;
final _chart = find.byKey(const ValueKey('timeline-chart'));
Finder _bar(String key) => find.byKey(ValueKey('timeline-bar-$key'));
Finder _mark(String key) => find.byKey(ValueKey('timeline-mark-$key'));
Finder _record(String key) => find.byKey(ValueKey('timeline-day-$key'));
Finder _node(String key) => find.byKey(ValueKey('timeline-node-$key'));

void main() {
  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({});
    await ReaderSettings().initFromPrefs(await SharedPreferences.getInstance());
  });
  tearDown(teardownSecureCredentialStoreForTest);

  testWidgets('首屏直接对比 7、7、14、14 天；点柱原位显示当日全部章节', (tester) async {
    await _open(tester, _sample());
    expect(find.text('更新时间线'), findsOneWidget);
    expect(find.text('第 01 话 – 第 06 话，共 6 话'), findsOneWidget);
    expect(find.text('2022-04-27 – 2022-06-08，历经 42 天'), findsOneWidget);
    expect(find.textContaining('更新日'), findsNothing);
    expect(find.textContaining('第 1 页'), findsNothing);
    expect(find.text('平均'), findsOneWidget);
    expect(find.text('8.4 天/话'), findsOneWidget);
    expect(find.text('更新间隔（天）'), findsOneWidget);
    expect(find.textContaining('未更新'), findsNothing);
    expect(find.text('7'), findsNWidgets(2));
    expect(find.text('14'), findsNWidgets(2));
    expect(_bar('2022-04-27'), findsNothing);
    const dates = ['2022-05-04', '2022-05-11', '2022-05-25', '2022-06-08'];
    final bottom = tester.getBottomLeft(_mark(dates.last)).dy;
    for (final (index, date) in dates.indexed) {
      expect(tester.getBottomLeft(_mark(date)).dy, bottom);
      expect(tester.getSize(_bar(date)).width, greaterThanOrEqualTo(48));
      if (index > 0) {
        expect(
          tester.getCenter(_bar(date)).dx,
          greaterThan(tester.getCenter(_bar(dates[index - 1])).dx),
        );
      }
    }
    expect(
      tester.getSize(_mark(dates.last)).height,
      2 * tester.getSize(_mark(dates.first)).height,
    );
    expect(
      tester.widget<Semantics>(_bar(dates.last)).properties.selected,
      isTrue,
    );
    expect(find.text('第 06 话').hitTestable(), findsOneWidget);
    expect(_record(dates.last), findsOneWidget);
    expect(find.text('第 06 话'), findsOneWidget);
    expect(find.text('全部记录'), findsNothing);
    expect(
      tester.getCenter(_node(dates.last)).dx,
      tester.getCenter(_node(dates[2])).dx,
    );
    expect(find.bySemanticsLabel('2022-05-04 · 间隔 7 天 · 2 话'), findsOneWidget);
    final count = find.descendant(
      of: _bar(dates.first),
      matching: find.text('2话'),
    );
    expect(count.hitTestable(), findsOneWidget);
    expect(
      tester.getTopLeft(count).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.text('05-04')).dy),
    );
    final origin = tester.getTopLeft(_chart);
    await tester.tap(count);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(_chart), origin);
    expect(
      tester.widget<Semantics>(_bar(dates.first)).properties.selected,
      isTrue,
    );
    expect(
      tester.widget<Semantics>(_bar(dates.last)).properties.selected,
      isFalse,
    );
    expect(find.text('2022-05-04').hitTestable(), findsOneWidget);
    expect(find.text('2 话 · 间隔 7 天'), findsOneWidget);
    expect(
      tester.widget<Semantics>(_record(dates.first)).properties.selected,
      isTrue,
    );
    expect(find.text('第 02 话').hitTestable(), findsOneWidget);
    expect(find.text('第 03 话').hitTestable(), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('第 02 话')).dy,
      lessThan(tester.getTopLeft(find.text('第 03 话')).dy),
    );
    await tester.tap(find.byKey(const ValueKey('app-sheet-close')));
    await tester.pumpAndSettle();
    expect(find.byType(AppSheet), findsNothing);
  });

  testWidgets('默认过滤短篇，点柱仍选中原时间线且保留同日短篇和原间隔', (tester) async {
    final timeline = UpdateTimeline.chapters([
      _chapter('1', '2024-01-01', size: 4),
      _chapter('2', '2024-01-04', size: 1),
      _chapter('3', '2024-01-08', size: 2),
      _chapter('4', '2024-01-08', size: 10),
      _chapter('5', '2024-01-12'),
      _chapter('6', '2024-01-16', size: 3),
    ], latestChapterId: '6');
    await _open(tester, timeline);
    expect(find.text('≥ 4 页'), findsOneWidget);
    expect(find.text('3 天/话'), findsOneWidget);
    expect(_bar('2024-01-04'), findsNothing);
    expect(_bar('2024-01-16'), findsNothing);
    expect(_record('2024-01-16'), findsOneWidget);
    expect(
      tester.widget<Semantics>(_bar('2024-01-12')).properties.selected,
      isTrue,
    );
    final elapsed = timeline.daysSinceLatest(DateTime.now())!;
    expect(find.text('已 $elapsed 天未更新'), findsOneWidget);
    expect(
      find.descendant(
        of: _bar('elapsed'),
        matching: find.text('${elapsed + 4}'),
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('2024-01-08 · 间隔 7 天'), findsOneWidget);
    await tester.tap(_bar('2024-01-08'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Semantics>(_record('2024-01-08')).properties.selected,
      isTrue,
    );
    expect(find.text('2 话 · 间隔 4 天'), findsOneWidget);
    expect(find.text('第 3 话').hitTestable(), findsOneWidget);
    expect(find.text('第 4 话').hitTestable(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Semantics>(_record('2024-01-12')).properties.selected,
      isTrue,
    );
  });

  testWidgets('调高门槛后仍能修改，设为 1 恢复全部柱子且跨漫画生效', (tester) async {
    final timeline = UpdateTimeline.chapters([
      _chapter('1', '2024-01-01', size: 4),
      _chapter('2', '2024-01-02', size: 2),
      _chapter('3', '2024-01-08', size: 6),
    ]);
    await _open(tester, timeline);
    expect(_bar('2024-01-02'), findsNothing);
    await tester.tap(find.text('≥ 4 页'));
    await tester.pumpAndSettle();
    expect(find.text('每话最少页数'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '0');
    await tester.pumpAndSettle();
    expect(find.text('请输入正整数'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '确认'))
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextField), '5');
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    expect(_chart, findsNothing);
    expect(find.text('符合条件的更新日不足两天'), findsOneWidget);
    expect(_record('2024-01-02'), findsOneWidget);
    await tester.tap(find.text('≥ 5 页'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '1');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(_bar('2024-01-02'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('app-sheet-close')));
    await tester.pumpAndSettle();
    await _open(
      tester,
      UpdateTimeline.chapters([
        _chapter('a', '2025-01-01', size: 1),
        _chapter('b', '2025-01-02', size: 3),
      ]),
    );
    expect(find.text('≥ 1 页'), findsOneWidget);
    expect(_bar('2025-01-02'), findsOneWidget);
  });

  testWidgets('仅多话柱显示话数，基准日不占行，单话和至今留空对齐', (tester) async {
    Future<double> chartHeight({String? extraDay}) async {
      final timeline = UpdateTimeline.chapters([
        _chapter('01', '2024-01-01'),
        _chapter('02', '2024-01-08'),
        _chapter('03', '2024-01-15'),
        if (extraDay != null) _chapter('04', extraDay),
      ], latestChapterId: '03');
      await _open(tester, timeline, traditional: true);
      return tester.getSize(_chart).height;
    }

    final labels = find.descendant(
      of: _chart,
      matching: find.textContaining('話'),
    );
    final compact = await chartHeight();
    expect(labels, findsNothing);
    await tester.tap(find.byKey(const ValueKey('app-sheet-close')));
    await tester.pumpAndSettle();
    expect(await chartHeight(extraDay: '2024-01-01'), compact);
    expect(labels, findsNothing);
    await tester.tap(find.byKey(const ValueKey('app-sheet-close')));
    await tester.pumpAndSettle();
    expect(await chartHeight(extraDay: '2024-01-15'), greaterThan(compact));
    expect(labels, findsOneWidget);
    expect(
      find.descendant(of: _bar('2024-01-15'), matching: find.text('2話')),
      findsOneWidget,
    );
    final dateY = tester.getCenter(find.text('01-15')).dy;
    expect(tester.getCenter(find.text('01-08')).dy, dateY);
    expect(tester.getCenter(find.text('至今')).dy, dateY);
  });

  testWidgets('按新到旧默认展开首日、超长章名及日期未知项', (tester) async {
    final long = '很长的章节名' * 12;
    await _open(
      tester,
      UpdateTimeline.chapters([
        _chapter('a', '2020-09-01', name: long),
        _chapter('b', '2020-09-05'),
        _chapter('X', null),
        _chapter('c', '2020-10-31'),
      ]),
    );
    expect(find.text('全部记录'), findsNothing);
    expect(find.text(long), findsOneWidget);
    final first = _record('2020-09-01');
    expect(
      tester.getTopLeft(_record('2020-10-31')).dy,
      lessThan(tester.getTopLeft(first).dy),
    );

    expect(
      find.descendant(of: first, matching: find.textContaining('间隔')),
      findsNothing,
    );
    expect(tester.widget<Text>(find.text(long)).maxLines, isNull);
    await tester.scrollUntilVisible(
      find.text('第 X 话'),
      100,
      scrollable: _logScroll,
    );
    await tester.pumpAndSettle();
    expect(find.text('第 X 话').hitTestable(), findsOneWidget);
    expect(_record('unknown'), findsOneWidget);
  });

  for (final elapsed in [0, 3, 7, 15]) {
    testWidgets('至今 $elapsed 天：不计入历史和平均，按最新话一次估算，过期不顺延', (tester) async {
      final now = DateTime.now();
      final today = DateTime.utc(now.year, now.month, now.day);
      final latest = today.subtract(Duration(days: elapsed));
      String date(DateTime date) => date.toIso8601String().substring(0, 10);
      final expected = date(latest.add(const Duration(days: 7)));
      final timeline = UpdateTimeline.chapters([
        _chapter('01', date(latest.subtract(const Duration(days: 14)))),
        _chapter('02', date(latest.subtract(const Duration(days: 7)))),
        _chapter('03', date(latest)),
      ], latestChapterId: '03');
      await _open(tester, timeline);
      expect(find.text('7 天/话'), findsOneWidget);
      expect(find.text('已 $elapsed 天未更新'), findsOneWidget);
      expect(find.text('至今'), findsOneWidget);
      expect(
        tester.getCenter(_bar('elapsed')).dx,
        greaterThan(tester.getCenter(_bar(date(latest))).dx),
      );
      expect(
        tester.widget<Semantics>(_bar('elapsed')).properties.onTap,
        isNull,
      );
      expect(
        tester.getSize(_mark('elapsed')).height,
        closeTo(tester.getSize(_mark(date(latest))).height * elapsed / 7, 0.01),
      );
      expect(_record('elapsed'), findsNothing);
      final label = elapsed < 7
          ? '预计下次更新 $expected（还有 ${7 - elapsed} 天）'
          : elapsed == 7
          ? '预计今天更新（$expected）'
          : '原预计 $expected 更新，已过 ${elapsed - 7} 天';
      expect(find.text(label), findsOneWidget);
      await tester.tap(_bar(timeline.days[1].key));
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
      expect(
        tester
            .widget<Semantics>(_record(timeline.days[1].key))
            .properties
            .selected,
        isTrue,
      );
    });
  }

  testWidgets('已完结：显示完结日期，隐藏未更新天数与至今柱，保留速度和历史柱', (tester) async {
    final chapters = [
      _chapter('01', '2022-04-27'),
      _chapter('02', '2022-05-04'),
      _chapter('03', '2022-06-08'),
    ];
    await _open(
      tester,
      UpdateTimeline.chapters(
        chapters,
        latestChapterId: '03',
        isFinished: true,
      ),
    );
    expect(find.textContaining('未更新'), findsNothing);
    expect(find.text('至今'), findsNothing);
    expect(_bar('elapsed'), findsNothing);
    expect(find.textContaining('预计'), findsNothing);
    expect(find.text('已完结于 2022-06-08'), findsOneWidget);
    expect(find.text('平均'), findsOneWidget);
    expect(find.text('21 天/话'), findsOneWidget);
    expect(find.text('更新间隔（天）'), findsOneWidget);
    expect(_bar('2022-05-04'), findsOneWidget);
    expect(_bar('2022-06-08'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('app-sheet-close')));
    await tester.pumpAndSettle();
    await _open(
      tester,
      UpdateTimeline.chapters(
        chapters.sublist(2),
        latestChapterId: '03',
        isFinished: true,
      ),
    );
    expect(find.textContaining('未更新'), findsNothing);
    expect(find.text('已完结于 2022-06-08'), findsOneWidget);
    expect(find.text('平均'), findsNothing);
    expect(_chart, findsNothing);
    expect(find.text('第 03 话'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('app-sheet-close')));
    await tester.pumpAndSettle();
    await _open(
      tester,
      UpdateTimeline.chapters(chapters, isFinished: true),
      traditional: true,
    );
    expect(find.textContaining('已完結於'), findsNothing);
  });

  testWidgets('单一更新日有距今天数，但没有可预测的间隔', (tester) async {
    final timeline = UpdateTimeline.chapters([
      _chapter('01', '2024-01-01'),
    ], latestChapterId: '01');
    await _open(tester, timeline);
    expect(find.textContaining('未更新'), findsOneWidget);
    expect(find.textContaining('预计'), findsNothing);
    expect(_chart, findsNothing);
  });

  testWidgets('摘要只写首尾话次，时间线节点保留完整副标题', (tester) async {
    final timeline = UpdateTimeline.chapters([
      _chapter('1', '2024-02-28', name: '第100话 另一场雨'),
      _chapter('2', '2024-02-29', name: '第101话 再次相见'),
      _chapter('3', '2024-03-02', name: '第102话 出发'),
    ], latestChapterId: '3');
    await _open(tester, timeline, size: const Size(320, 720), scale: 1.14);
    expect(find.text('第100话 – 第102话，共 3 话'), findsOneWidget);
    expect(find.text('2024-02-28 – 2024-03-02，历经 3 天'), findsOneWidget);
    expect(find.text('第102话 出发'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('极长间隔显示断口和完整天数，不改变短柱比例和平均值', (tester) async {
    final timeline = UpdateTimeline.chapters([
      _chapter('a', '2025-01-01'),
      _chapter('b', '2025-01-08'),
      _chapter('c', '2025-01-22'),
      _chapter('d', '2025-11-18'),
    ]);
    await _open(tester, timeline);
    expect(find.text('300'), findsOneWidget);
    expect(find.text('107 天/话'), findsOneWidget);
    expect(find.text('间隔 300 天'), findsOneWidget);
    expect(
      find.descendant(of: _bar('2025-11-18'), matching: find.byType(ClipPath)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: _bar('2025-01-08'), matching: find.byType(ClipPath)),
      findsNothing,
    );
    final small = tester.getSize(_mark('2025-01-08')).height;
    expect(small, greaterThan(12));
    expect(tester.getSize(_mark('2025-01-22')).height, 2 * small);
  });

  testWidgets('长篇先看最近七次，横滑和键盘可选到首个间隔及末次更新', (tester) async {
    final timeline = UpdateTimeline.chapters([
      for (var i = 0; i < 100; i++)
        _chapter('$i', DateTime.utc(2023, 12, 31 + i).toIso8601String()),
    ]);
    await _open(tester, timeline);
    final days = timeline.days;
    expect(_bar(days.last.key).hitTestable(), findsOneWidget);
    expect(_bar(days[93].key).hitTestable(), findsOneWidget);
    expect(_bar(days[92].key).hitTestable(), findsNothing);
    expect(_bar(days[1].key), findsNothing);
    await tester.drag(_chart, const Offset(250, 0));
    await tester.pumpAndSettle();
    expect(_bar(days[92].key).hitTestable(), findsOneWidget);
    await tester.tap(_bar(days[92].key));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Semantics>(_record(days[92].key)).properties.selected,
      isTrue,
    );
    for (final (key, index) in [
      (LogicalKeyboardKey.home, 1),
      (LogicalKeyboardKey.arrowRight, 2),
      (LogicalKeyboardKey.arrowLeft, 1),
      (LogicalKeyboardKey.end, 99),
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      expect(
        tester.widget<Semantics>(_record(days[index].key)).properties.selected,
        isTrue,
      );
      expect(_bar(days[index].key).hitTestable(), findsOneWidget);
    }
    expect(_bar(days.first.key), findsNothing);
  });

  testWidgets('鼠标悬停查看日期，点击改变选中日', (tester) async {
    await _open(tester, _sample(), dark: true);
    const date = '2022-05-11';
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(tester.getCenter(_bar(date)));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('2022-05-11 · 间隔 7 天'), findsOneWidget);
    await mouse.down(tester.getCenter(_bar(date)));
    await mouse.up();
    await mouse.removePointer();
    await tester.pumpAndSettle();
    expect(tester.widget<Semantics>(_record(date)).properties.selected, isTrue);
  });

  for (final size in [const Size(320, 640), const Size(720, 360)]) {
    testWidgets('双倍字号深色繁体可滚动选柱，不裁掉日期和章节（$size）', (tester) async {
      final timeline = _sample(latest: '06');
      await _open(
        tester,
        timeline,
        size: size,
        scale: 2,
        traditional: true,
        dark: true,
      );
      expect(find.text('更新時間軸'), findsOneWidget);
      expect(find.text('第 01 话 – 第 06 话，共 6 話'), findsOneWidget);
      expect(find.text('2022-04-27 – 2022-06-08，歷經 42 天'), findsOneWidget);
      expect(find.textContaining('原預計 2022-06-16'), findsOneWidget);
      expect(find.text('平均'), findsOneWidget);
      expect(find.text('8.4 天/話'), findsOneWidget);
      expect(
        find.text('已 ${timeline.daysSinceLatest(DateTime.now())} 天未更新'),
        findsOneWidget,
      );
      final target = _bar('2022-05-25');
      await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('第 05 话'));
      await tester.pumpAndSettle();
      expect(find.text('2022-05-25'), findsOneWidget);
      expect(find.text('第 05 话').hitTestable(), findsOneWidget);
      expect(find.text('2022-05-25 週三'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('两个更新日只画一根柱；极小平均值不舍入为 0', (tester) async {
    await _open(
      tester,
      UpdateTimeline.chapters([
        for (var i = 0; i < 99; i++) _chapter('$i', '2024-01-01'),
        _chapter('99', '2024-01-02'),
      ]),
    );
    expect(find.text('0.01 天/话'), findsOneWidget);
    expect(_bar('2024-01-01'), findsNothing);
    expect(_bar('2024-01-02'), findsOneWidget);
    expect(find.text('间隔 1 天'), findsOneWidget);
    expect(find.text('1 话'), findsNothing);
  });

  testWidgets('单日所有章节默认展开，非法日期单列，不展示柱图或平均值', (tester) async {
    await _open(
      tester,
      UpdateTimeline.chapters([
        for (var i = 1; i <= 9; i++) _chapter('$i', '2024-02-29'),
        _chapter('X', '2024-02-30'),
        _chapter('Y', null),
      ]),
    );
    expect(_chart, findsNothing);
    expect(find.textContaining('平均'), findsNothing);
    expect(find.text('2024-02-29'), findsOneWidget);
    expect(find.text('2024-02-29 周四'), findsNothing);
    expect(find.text('9 话'), findsOneWidget);
    expect(find.text('日期未知'), findsOneWidget);
    expect(find.text('第 X 话'), findsOneWidget);
    expect(find.text('第 Y 话'), findsOneWidget);
    expect(find.text('第 9 话'), findsOneWidget);
    expect(find.textContaining('展开其余'), findsNothing);
  });

  testWidgets('空目录没有图表和虚构的更新', (tester) async {
    await _open(tester, UpdateTimeline.chapters([]));
    expect(find.text('日期暂不可用'), findsOneWidget);
    expect(find.text('当前来源未提供可用日期'), findsOneWidget);
    expect(find.text('日期未知'), findsNothing);
    expect(_chart, findsNothing);
  });

  testWidgets('全部未知仍可查看章节', (tester) async {
    await _open(tester, UpdateTimeline.chapters([_chapter('1', null)]));
    expect(find.text('日期未知'), findsOneWidget);
    expect(find.text('第 1 话'), findsOneWidget);
    expect(_chart, findsNothing);
  });
}
