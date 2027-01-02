import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/novel.dart';
import 'package:kira/models/novel_reader_rich.dart';
import 'package:kira/models/novel_reading_progress.dart';
import 'package:kira/models/reader_settings.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/error_retry_view.dart';
import 'package:kira/widgets/novel_volume_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers.dart';

const _book = NovelBook(pathWord: 'book', name: '小说');

NovelVolumeDetail _detail(String id, {int chapters = 4, bool image = false}) =>
    NovelVolumeDetail(
      book: _book,
      volume: NovelVolume(
        id: id,
        name: '卷 $id',
        contents: [
          if (image)
            const NovelContentEntry(
              name: '彩图',
              contentType: 2,
              content: 'image',
            ),
          for (var i = 0; i < chapters; i++)
            NovelContentEntry(name: '$id 章 $i', contentType: 1),
        ],
      ),
    );

NovelReadingProgress _progress(String id, int entry, {String? name}) =>
    NovelReadingProgress(
      pathWord: 'book',
      name: '小说',
      cover: '',
      volumeId: id,
      volumeName: '卷 $id',
      chapterName: name ?? '$id 章 $entry',
      entryIndex: entry,
      paragraphIndex: 5,
      updatedAt: DateTime(2026),
    );

class _Fixture {
  _Fixture({int count = 3})
    : volumes = [
        for (var i = 0; i < count; i++)
          NovelVolumeCatalogItem(id: 'v$i', name: '卷 v$i'),
      ];

  final List<NovelVolumeCatalogItem> volumes;
  final loads = <String>[];
  final details = <String, NovelVolumeDetail>{};
  final pending = <String, Completer<NovelVolumeDetail>>{};
  final errors = <String, Object>{};
  final taps = <(String, NovelReaderTarget, bool)>[];
  final selected = <String>[];

  Future<NovelVolumeDetail> load(String id) async {
    loads.add(id);
    if (errors[id] case final error?) throw error;
    if (pending[id] case final result?) return result.future;
    return details[id] ?? _detail(id);
  }

  Widget app({
    ThemeData? theme,
    String groupLabel = '本地',
    NovelReadingProgress? progress,
    String? lastId,
    int revision = 0,
    bool selection = false,
    bool refreshing = false,
    double scale = 1,
  }) => wrapWithApp(
    CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: 100)),
        NovelVolumeCatalog(
          key: const ValueKey('catalog'),
          groupLabel: groupLabel,
          volumes: volumes,
          loadDetail: load,
          gridItemBuilder: (_, item) => Text(item.name),
          onChapterTap: (id, target, resume) => taps.add((id, target, resume)),
          onVolumeTap: selected.add,
          onVolumeLongPress: selected.add,
          lastReadVolumeId: lastId ?? progress?.volumeId,
          lastReadProgress: progress,
          locateRevision: revision,
          selectionMode: selection,
          refreshing: refreshing,
        ),
      ],
    ),
    theme: theme,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(disableAnimations: true, textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
  );
}

Finder _volume(String id) => find.byKey(ValueKey('novel-volume-$id'));
Finder _chapter(String id, int entry, [int paragraph = 0]) =>
    find.byKey(ValueKey('novel-chapter-$id-$entry-$paragraph'));
Finder _action(String name) => find.byKey(ValueKey('novel-catalog-$name'));

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 30));
  }
}

void main() {
  setUp(() async {
    setupSecureCredentialStoreForTest();
    SharedPreferences.setMockInitialValues({
      'reader_novel_detail_list_layout': true,
    });
    await ReaderSettings().initFromPrefs(await SharedPreferences.getInstance());
  });
  tearDown(teardownSecureCredentialStoreForTest);

  for (final brightness in Brightness.values) {
    for (final ink in [false, true]) {
      testWidgets('${ink ? '漫绘' : '默认'} $brightness 小说详情分组文字跟随选中前景色', (
        tester,
      ) async {
        final base = ThemeData(brightness: brightness);
        final theme = ink ? InkTheme.apply(base) : base;
        final expected =
            theme.extension<InkTheme>()?.onSolid ??
            theme.colorScheme.onSecondaryContainer;
        final fixture = _Fixture(count: 1);
        for (final label in ['在线', '本地']) {
          await tester.pumpWidget(fixture.app(theme: theme, groupLabel: label));
          final text = tester.renderObject<RenderParagraph>(find.text(label));
          expect(text.text.style?.color, expected, reason: label);
          expect(text.text.style?.fontSize, 13);
        }
      });
    }
  }

  for (final ink in [false, true]) {
    testWidgets('${ink ? '漫绘' : '默认'}卷行、章节面板和选中背景使用一致的主题形状', (tester) async {
      final fixture = _Fixture(count: 1);
      await tester.pumpWidget(
        fixture.app(
          theme: ink ? InkTheme.apply(ThemeData.light()) : ThemeData.light(),
          progress: _progress('v0', 1),
        ),
      );
      await tester.tap(_volume('v0'));
      await _settle(tester);
      final sort = tester.widget<FilledButton>(_action('sort'));
      final shape = sort.style!.shape!.resolve({})! as RoundedRectangleBorder;
      expect(
        shape.borderRadius,
        ink ? BorderRadius.zero : BorderRadius.circular(12),
      );
      const corner = Radius.circular(16);
      for (final (row, outer) in [
        (_volume('v0'), BorderRadius.circular(16)),
        (_chapter('v0', 0), const BorderRadius.vertical(top: corner)),
        (_chapter('v0', 1), BorderRadius.zero),
        (_chapter('v0', 3), const BorderRadius.vertical(bottom: corner)),
      ]) {
        final clip = find
            .ancestor(of: row, matching: find.byType(ClipRRect))
            .first;
        expect(
          tester.widget<ClipRRect>(clip).borderRadius,
          ink ? BorderRadius.zero : outer,
        );
      }
      expect(
        tester.widget<Material>(_chapter('v0', 1)).borderRadius,
        ink ? BorderRadius.zero : BorderRadius.circular(12),
      );
    });
  }

  testWidgets('本地分组与小按钮沿用漫画规格，章节行紧凑排列', (tester) async {
    final fixture = _Fixture(count: 1);
    await tester.pumpWidget(fixture.app());
    expect(find.text('本地'), findsOneWidget);
    final volumeMaterial = tester.widget<Material>(_volume('v0'));
    expect(
      volumeMaterial.color,
      Theme.of(tester.element(_volume('v0'))).colorScheme.surfaceContainerHigh,
    );
    expect(find.textContaining('本地分卷'), findsNothing);
    final group = find.byKey(const ValueKey('novel-catalog-group'));
    expect(tester.getSize(group).width, greaterThan(300));
    await tester.pumpWidget(fixture.app(refreshing: true));
    await tester.pump();
    final dot = find.byKey(const ValueKey('novel-catalog-refreshing'));
    expect(tester.getCenter(dot).dy, tester.getCenter(_action('layout')).dy);
    expect(tester.getRect(group).right, tester.getRect(dot).left);
    expect(
      tester.getRect(dot).right,
      lessThan(tester.getRect(_action('layout')).left),
    );
    for (final name in ['layout', 'sort', 'locate']) {
      final button = tester.widget<FilledButton>(_action(name));
      expect(button.style!.fixedSize!.resolve({}), const Size(38, 38));
      expect(button.style!.minimumSize!.resolve({}), const Size(38, 38));
      expect(button.style!.maximumSize!.resolve({}), const Size(38, 38));
      expect(button.style!.padding!.resolve({}), EdgeInsets.zero);
      final cs = Theme.of(tester.element(_action(name))).colorScheme;
      expect(button.style!.side!.resolve({})!.color, cs.outlineVariant);
    }
    await tester.tap(_volume('v0'));
    await _settle(tester);
    expect(tester.getSize(_chapter('v0', 0)).height, 48);
    expect(
      tester.getTopLeft(_chapter('v0', 1)).dy -
          tester.getTopLeft(_chapter('v0', 0)).dy,
      48,
    );
  });

  testWidgets('网格默认保留且布局图标切换并保存选择', (tester) async {
    await ReaderSettings().setNovelDetailListLayout(false);
    final fixture = _Fixture(count: 1);
    await tester.pumpWidget(fixture.app());
    expect(fixture.loads, isEmpty);
    expect(_chapter('v0', 0), findsNothing);
    await tester.tap(_action('layout'));
    await _settle(tester);
    expect(_volume('v0'), findsOneWidget);
    expect(ReaderSettings().novelDetailListLayout, isTrue);
    expect(
      (await SharedPreferences.getInstance()).getBool(
        'reader_novel_detail_list_layout',
      ),
      isTrue,
    );
    expect(fixture.loads, isEmpty);
  });

  testWidgets('长章节名完整换行且按真实多行高度定位', (tester) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = _Fixture(count: 1);
    final longName = '这一章的名字很长需要完整展示而不是省略' * 20;
    final targetName = '目标章节也需要换行显示完整名称' * 3;
    fixture.details['v0'] = NovelVolumeDetail(
      book: _book,
      volume: NovelVolume(
        id: 'v0',
        name: '卷 v0',
        contents: [
          NovelContentEntry(name: longName, contentType: 1),
          const NovelContentEntry(name: '中间章节', contentType: 1),
          NovelContentEntry(name: targetName, contentType: 1),
        ],
      ),
    );
    await tester.pumpWidget(
      fixture.app(progress: _progress('v0', 2, name: targetName)),
    );
    await tester.tap(_volume('v0'));
    await _settle(tester);
    final title = tester.widget<Text>(find.text(longName));
    expect(title.maxLines, isNull);
    expect(title.overflow, isNull);
    expect(tester.getSize(_chapter('v0', 0)).height, greaterThan(48));
    expect(
      tester.getRect(find.text(longName)).bottom,
      lessThanOrEqualTo(tester.getRect(_chapter('v0', 0)).bottom),
    );
    await tester.ensureVisible(_action('locate'));
    await tester.tap(_action('locate'));
    await _settle(tester);
    final rect = tester.getRect(_chapter('v0', 2));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(520));
    expect(tester.takeException(), isNull);
  });

  testWidgets('开着自动定位切换布局也不重新展开或跳转', (tester) async {
    await ReaderSettings().setNovelAutoLocateLastReadChapter(true);
    final fixture = _Fixture();
    await tester.pumpWidget(fixture.app(progress: _progress('v1', 1)));
    await _settle(tester);
    expect(fixture.loads, ['v1']);
    await tester.ensureVisible(_action('layout'));
    await tester.tap(_action('layout'));
    await _settle(tester);
    await tester.tap(_action('layout'));
    await _settle(tester);
    expect(_chapter('v1', 1), findsNothing);
    expect(ReaderSettings().novelAutoLocateLastReadChapter, isTrue);
    expect(fixture.loads, ['v1']);
  });

  testWidgets('卷行只展开，支持多卷，折叠后复用目录', (tester) async {
    final fixture = _Fixture();
    await tester.pumpWidget(fixture.app());
    await _settle(tester);
    expect(fixture.loads, isEmpty);
    await tester.tap(_volume('v0'));
    await _settle(tester);
    expect(fixture.loads, ['v0']);
    expect(fixture.taps, isEmpty);
    expect(_chapter('v0', 0), findsOneWidget);
    await tester.ensureVisible(_volume('v1'));
    await tester.tap(_volume('v1'));
    await _settle(tester);
    expect(fixture.loads, ['v0', 'v1']);
    await tester.ensureVisible(_volume('v0'));
    await tester.tap(_volume('v0'));
    await _settle(tester);
    await tester.tap(_volume('v0'));
    await _settle(tester);
    expect(fixture.loads, ['v0', 'v1']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('插图合并且章节使用原始索引，只有当前章续读', (tester) async {
    final fixture = _Fixture(count: 1);
    fixture.details['v0'] = _detail('v0', image: true);
    await tester.pumpWidget(
      fixture.app(progress: _progress('v0', 2, name: 'v0 章 1')),
    );
    await tester.tap(_volume('v0'));
    await _settle(tester);
    expect(
      find.byKey(const ValueKey('novel-illustrations-v0')),
      findsOneWidget,
    );
    await tester.tap(_chapter('v0', 2));
    expect(fixture.taps.single.$2.entryIndex, 2);
    expect(fixture.taps.single.$3, isTrue);
    await tester.tap(_chapter('v0', 1));
    expect(fixture.taps.last.$2.entryIndex, 1);
    expect(fixture.taps.last.$3, isFalse);
  });

  testWidgets('定位可滚到未构建的远卷深章节，并只展开目标卷', (tester) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = _Fixture(count: 70);
    fixture.details['v60'] = _detail('v60', chapters: 150);
    await tester.pumpWidget(fixture.app(progress: _progress('v60', 120)));
    await tester.tap(_volume('v0'));
    await _settle(tester);
    await tester.ensureVisible(_action('locate'));
    await tester.tap(_action('locate'));
    await _settle(tester);
    expect(fixture.loads, ['v0', 'v60']);
    expect(_chapter('v60', 120), findsOneWidget);
    final rect = tester.getRect(_chapter('v60', 120));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(520));
    expect(_chapter('v0', 0), findsNothing);
    expect(ReaderSettings().novelAutoLocateLastReadChapter, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('卷倒序不反转章节，不保存排序', (tester) async {
    final fixture = _Fixture();
    await tester.pumpWidget(fixture.app());
    await tester.tap(_action('sort'));
    await _settle(tester);
    expect(
      tester.getTopLeft(_volume('v2')).dy,
      lessThan(tester.getTopLeft(_volume('v0')).dy),
    );
    await tester.tap(_volume('v2'));
    await _settle(tester);
    expect(
      tester.getTopLeft(_chapter('v2', 0)).dy,
      lessThan(tester.getTopLeft(_chapter('v2', 1)).dy),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().where((key) => key.contains('sort')), isEmpty);
  });

  testWidgets('新阅读进度到达后自动收起其他卷并重新定位', (tester) async {
    await ReaderSettings().setNovelAutoLocateLastReadChapter(true);
    final fixture = _Fixture(count: 20);
    await tester.pumpWidget(fixture.app(progress: _progress('v0', 1)));
    await _settle(tester);
    await tester.pumpWidget(
      fixture.app(progress: _progress('v18', 2), revision: 1),
    );
    await _settle(tester);
    expect(_chapter('v18', 2), findsOneWidget);
    expect(_chapter('v0', 1), findsNothing);
    expect(fixture.loads, ['v0', 'v18']);
  });

  testWidgets('关闭定位时进度刷新不改变展开和滚动位置', (tester) async {
    final fixture = _Fixture();
    await tester.pumpWidget(fixture.app(progress: _progress('v0', 1)));
    await tester.tap(_volume('v0'));
    await _settle(tester);
    final before = tester.getTopLeft(_chapter('v0', 1));
    await tester.pumpWidget(
      fixture.app(progress: _progress('v1', 2), revision: 1),
    );
    await _settle(tester);
    expect(tester.getTopLeft(_chapter('v0', 1)), before);
    expect(fixture.loads, ['v0']);
  });

  testWidgets('无记录可开启，缺失章节尽力回退第一章且不假高亮', (tester) async {
    final fixture = _Fixture();
    await tester.pumpWidget(fixture.app());
    await tester.tap(_action('locate'));
    await _settle(tester);
    expect(fixture.loads, isEmpty);
    expect(ReaderSettings().novelAutoLocateLastReadChapter, isTrue);
    await tester.pumpWidget(
      fixture.app(progress: _progress('v1', 90), revision: 1),
    );
    await _settle(tester);
    expect(_chapter('v1', 0), findsOneWidget);
    final material = tester.widget<Material>(_chapter('v1', 0));
    expect(
      material.color,
      Theme.of(
        tester.element(_chapter('v1', 0)),
      ).colorScheme.surfaceContainerLow,
    );
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('失败显示真实原因并可重试，在途展开不重复请求', (tester) async {
    final fixture = _Fixture(count: 1);
    fixture.errors['v0'] = StateError('目录读取失败原因');
    await tester.pumpWidget(fixture.app());
    await tester.tap(_volume('v0'));
    await _settle(tester);
    expect(find.textContaining('目录读取失败原因'), findsOneWidget);
    final pending = Completer<NovelVolumeDetail>();
    fixture.errors.clear();
    fixture.pending['v0'] = pending;
    final retry = tester.widget<ErrorRetryView>(find.byType(ErrorRetryView));
    retry.onRetry();
    await tester.pump();
    await tester.tap(_volume('v0'));
    await tester.pump();
    await tester.tap(_volume('v0'));
    await tester.pump();
    expect(fixture.loads, ['v0', 'v0']);
    pending.complete(_detail('v0'));
    await _settle(tester);
    expect(_chapter('v0', 0), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('EPUB层级保留段落锚点，同entry的不同章不误续读', (tester) async {
    final fixture = _Fixture(count: 1);
    fixture.details['v0'] = NovelVolumeDetail(
      book: _book,
      volume: _detail('v0').volume,
      toc: const [
        NovelReaderTocItem(
          title: '第一节',
          target: NovelReaderTarget(entryIndex: 0),
        ),
        NovelReaderTocItem(
          title: '第二节',
          depth: 1,
          target: NovelReaderTarget(entryIndex: 0, paragraphIndex: 3),
        ),
        NovelReaderTocItem(
          title: '第三节',
          depth: 2,
          target: NovelReaderTarget(entryIndex: 0, paragraphIndex: 8),
        ),
      ],
    );
    await tester.pumpWidget(fixture.app(progress: _progress('v0', 0)));
    await tester.tap(_volume('v0'));
    await _settle(tester);
    await tester.tap(_chapter('v0', 0, 3));
    expect(fixture.taps.single.$2.paragraphIndex, 3);
    expect(fixture.taps.single.$3, isTrue);
    await tester.tap(_chapter('v0', 0, 8));
    expect(fixture.taps.last.$2.paragraphIndex, 8);
    expect(fixture.taps.last.$3, isFalse);
  });

  testWidgets('选择态点击卷只选择，不加载目录；窄屏大字体不溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = _Fixture(count: 1);
    await tester.pumpWidget(fixture.app(selection: true, scale: 2));
    await tester.tap(_volume('v0'));
    expect(fixture.selected, ['v0']);
    expect(fixture.loads, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
