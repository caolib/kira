import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/reader_tap_layout.dart';

import '../test_helpers.dart';

ReaderTapNode _nestedLayout() => const ReaderTapNode.leaf()
    .splitAt('', ReaderTapAxis.vertical)
    .resizeAt('', 0.4)
    .splitAt('1', ReaderTapAxis.horizontal)
    .resizeAt('1', 0.25)
    .withAction('10', ReaderTapAction.previousChapter)
    .withAction('11', ReaderTapAction.none);

double _dividerPosition(ReaderTapDivider divider) =>
    divider.axis == ReaderTapAxis.vertical
    ? divider.bounds.left + divider.bounds.width * divider.ratio
    : divider.bounds.top + divider.bounds.height * divider.ratio;

Map<String, dynamic> _record(dynamic page) => {
  'version': 1,
  'scroll': null,
  'page': page,
};

Map<String, dynamic> _leaf([String action = 'toggleToolbar']) => {
  'action': action,
};

Map<String, dynamic> _split({
  dynamic axis = 'vertical',
  dynamic ratio = 0.5,
  dynamic first,
  dynamic second,
}) => {
  'axis': axis,
  'ratio': ratio,
  'first': first ?? _leaf(),
  'second': second ?? _leaf('forward'),
};

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  group('geometry and immutable editing', () {
    test('leaf and nested rectangles cover the unit rectangle', () {
      const leaf = ReaderTapNode.leaf();
      expect(leaf.isLeaf, isTrue);
      expect(leaf.axis, isNull);
      expect(leaf.first, isNull);
      expect(leaf.second, isNull);
      expect(leaf.regions.single.bounds, const Rect.fromLTWH(0, 0, 1, 1));
      expect(leaf.regions.single.path, '');
      expect(leaf.dividers, isEmpty);

      final root = _nestedLayout();
      expect(root.isLeaf, isFalse);
      expect(root.regions.map((region) => region.path), ['0', '10', '11']);
      expect(root.regions.map((region) => region.bounds), [
        const Rect.fromLTRB(0, 0, 0.4, 1),
        const Rect.fromLTRB(0.4, 0, 1, 0.25),
        const Rect.fromLTRB(0.4, 0.25, 1, 1),
      ]);
      expect(root.dividers.map((divider) => divider.path), ['', '1']);
      expect(root.dividers.first.axis, ReaderTapAxis.vertical);
      expect(root.dividers.first.ratio, 0.4);
      expect(root.dividers.first.bounds, const Rect.fromLTWH(0, 0, 1, 1));
      expect(root.dividers.last.axis, ReaderTapAxis.horizontal);
      expect(root.dividers.last.bounds, const Rect.fromLTRB(0.4, 0, 1, 1));
      expect(root.hasToolbar, isTrue);
      expect(() => root.regions.clear(), throwsUnsupportedError);
      expect(() => root.dividers.clear(), throwsUnsupportedError);
    });

    test('resizing ancestors recursively moves every descendant boundary', () {
      final original = _nestedLayout().splitAt('11', ReaderTapAxis.vertical);
      final resized = original.resizeAt('', 0.2).resizeAt('1', 0.6);
      expect(resized.regions.map((region) => region.bounds), [
        const Rect.fromLTRB(0, 0, 0.2, 1),
        const Rect.fromLTRB(0.2, 0, 1, 0.6),
        const Rect.fromLTRB(0.2, 0.6, 0.2 + 0.8 * 0.5, 1),
        const Rect.fromLTRB(0.2 + 0.8 * 0.5, 0.6, 1, 1),
      ]);
      expect(resized.dividers.last.path, '11');
      expect(resized.dividers.last.bounds, const Rect.fromLTRB(0.2, 0.6, 1, 1));
      expect(resized.dividers.last.ratio, 0.5);
      expect(original.ratio, 0.4);
      expect(original.nodeAt('1').ratio, 0.25);
      expect(identical(original.first, resized.first), isTrue);
      expect(identical(original.nodeAt('11'), resized.nodeAt('11')), isTrue);
    });

    test('split inherits actions and merge only collapses sibling leaves', () {
      const original = ReaderTapNode.leaf(ReaderTapAction.nextChapter);
      final split = original.splitAt('', ReaderTapAxis.horizontal);
      expect(split.ratio, 0.5);
      expect(split.first!.action, ReaderTapAction.nextChapter);
      expect(split.second!.action, ReaderTapAction.nextChapter);
      final nested = split.splitAt('0', ReaderTapAxis.vertical);
      expect(
        () => nested.mergeAt('', ReaderTapAction.toggleToolbar),
        throwsStateError,
      );
      final firstMerged = nested.mergeAt('0', ReaderTapAction.toggleToolbar);
      expect(firstMerged.isLeaf, isFalse);
      expect(firstMerged.first!.isLeaf, isTrue);
      expect(firstMerged.second!.action, ReaderTapAction.nextChapter);
      final merged = firstMerged.mergeAt('', ReaderTapAction.backward);
      expect(merged.isLeaf, isTrue);
      expect(merged.action, ReaderTapAction.backward);
      expect(original.isLeaf, isTrue);
      expect(nested.nodeAt('00').action, ReaderTapAction.nextChapter);
    });

    test('invalid paths, node operations and ratios are rejected', () {
      final root = _nestedLayout();
      expect(identical(root.nodeAt(''), root), isTrue);
      expect(root.nodeAt('10').action, ReaderTapAction.previousChapter);
      for (final path in ['2', '01', '100', 'x', '/1']) {
        expect(() => root.nodeAt(path), throwsArgumentError, reason: path);
        expect(
          () => root.withAction(path, ReaderTapAction.none),
          throwsArgumentError,
        );
        expect(
          () => root.splitAt(path, ReaderTapAxis.vertical),
          throwsArgumentError,
        );
        expect(
          () => root.mergeAt(path, ReaderTapAction.none),
          throwsArgumentError,
        );
        expect(() => root.resizeAt(path, 0.5), throwsArgumentError);
      }
      expect(() => root.withAction('', ReaderTapAction.none), throwsStateError);
      expect(() => root.splitAt('', ReaderTapAxis.vertical), throwsStateError);
      expect(() => root.resizeAt('0', 0.5), throwsStateError);
      expect(() => root.mergeAt('0', ReaderTapAction.none), throwsStateError);
      for (final ratio in [0.0, 1.0, -1.0, 2.0, double.nan, double.infinity]) {
        expect(() => root.resizeAt('', ratio), throwsArgumentError);
        expect(
          () => ReaderTapNode.split(
            axis: ReaderTapAxis.vertical,
            ratio: ratio,
            first: const ReaderTapNode.leaf(),
            second: const ReaderTapNode.leaf(),
          ),
          throwsArgumentError,
        );
      }
    });

    test('normal editing has no artificial region or depth limit', () {
      var root = const ReaderTapNode.leaf();
      var path = '';
      for (var i = 0; i < 80; i++) {
        root = root.splitAt(path, ReaderTapAxis.vertical);
        path += '0';
      }
      expect(root.regions, hasLength(81));
      expect(root.nodeAt(path).isLeaf, isTrue);
      expect(
        root.withAction(path, ReaderTapAction.none).nodeAt(path).action,
        ReaderTapAction.none,
      );
      expect(ReaderTapLayouts(page: root).toJson()['page'], isNotNull);
    });
  });

  group('unique hit testing and defaults', () {
    test(
      'divider intersection belongs to second children and none stays none',
      () {
        final root = _nestedLayout();
        expect(
          root.actionAt(const Offset(0, 0)),
          ReaderTapAction.toggleToolbar,
        );
        expect(
          root.actionAt(const Offset(0.399, 0.25)),
          ReaderTapAction.toggleToolbar,
        );
        expect(
          root.actionAt(const Offset(0.4, 0.249)),
          ReaderTapAction.previousChapter,
        );
        expect(root.actionAt(const Offset(0.4, 0.25)), ReaderTapAction.none);
        expect(root.actionAt(const Offset(1, 1)), ReaderTapAction.none);
        expect(
          root.actionAt(const Offset(-2, 3)),
          ReaderTapAction.toggleToolbar,
        );
        expect(
          root.actionAt(const Offset(3, -2)),
          ReaderTapAction.previousChapter,
        );
        for (final region in root.regions) {
          expect(root.actionAt(region.bounds.center), region.action);
        }
        for (final position in [
          const Offset(double.nan, 0),
          const Offset(0, double.infinity),
          const Offset(double.negativeInfinity, 0),
        ]) {
          expect(() => root.actionAt(position), throwsArgumentError);
        }
      },
    );

    test('scroll always defaults to one toolbar region', () {
      for (final direction in [0, 1, 2]) {
        final root = ReaderTapNode.defaults(
          isPageMode: false,
          direction: direction,
        );
        expect(root.isLeaf, isTrue);
        expect(
          root.actionAt(const Offset(0.9, 0.1)),
          ReaderTapAction.toggleToolbar,
        );
      }
    });

    test('page defaults use exact thirds and adapt only unsaved layouts', () {
      for (final direction in [0, 1, 2]) {
        final root = ReaderTapNode.defaults(
          isPageMode: true,
          direction: direction,
        );
        expect(root.regions, hasLength(3));
        expect(
          root.axis,
          direction == 2 ? ReaderTapAxis.horizontal : ReaderTapAxis.vertical,
        );
        Offset point(double position) =>
            direction == 2 ? Offset(0.8, position) : Offset(position, 0.8);
        expect(
          root.actionAt(point(0)),
          direction == 1 ? ReaderTapAction.forward : ReaderTapAction.backward,
        );
        expect(root.actionAt(point(1 / 3)), ReaderTapAction.toggleToolbar);
        expect(
          root.actionAt(point(2 / 3)),
          direction == 1 ? ReaderTapAction.backward : ReaderTapAction.forward,
        );
        expect(
          root.actionAt(point(1)),
          direction == 1 ? ReaderTapAction.backward : ReaderTapAction.forward,
        );
        for (final region in root.regions) {
          expect(
            direction == 2 ? region.bounds.height : region.bounds.width,
            closeTo(1 / 3, 1e-12),
          );
        }
      }
      final custom = _nestedLayout();
      final layouts = ReaderTapLayouts(page: custom);
      for (final direction in [0, 1, 2]) {
        expect(
          identical(
            layouts.layoutFor(isPageMode: true, direction: direction),
            custom,
          ),
          isTrue,
        );
      }
      const defaults = ReaderTapLayouts();
      expect(
        defaults
            .layoutFor(isPageMode: true, direction: 0)
            .actionAt(const Offset(0, 0)),
        ReaderTapAction.backward,
      );
      expect(
        defaults
            .layoutFor(isPageMode: true, direction: 1)
            .actionAt(const Offset(0, 0)),
        ReaderTapAction.forward,
      );
    });
  });

  group('preset layouts', () {
    test(
      'independent dragging preserves parallel cuts below perpendicular splits',
      () {
        final root = _nestedLayout()
            .splitAt('11', ReaderTapAxis.vertical)
            .splitAt('110', ReaderTapAxis.vertical);
        final resized = root.resizeDividerAt('', 0.5);
        for (final divider in root.dividers.skip(1)) {
          final updated = resized.dividers.singleWhere(
            (item) => item.path == divider.path,
          );
          expect(
            _dividerPosition(updated),
            closeTo(_dividerPosition(divider), 1e-12),
          );
        }
        expect(
          resized.regions.map((region) => region.action),
          root.regions.map((region) => region.action),
        );
      },
    );

    for (final preset in ReaderTapPreset.values) {
      test(
        '$preset dragging either divider keeps the other coordinates fixed',
        () {
          final root = ReaderTapNode.preset(preset);
          for (final path in ['', '0']) {
            final resized = root.resizeDividerAt(
              path,
              path.isEmpty ? 0.8 : 0.25,
            );
            for (final divider in root.dividers) {
              if (divider.path == path) continue;
              final updated = resized.dividers.singleWhere(
                (item) => item.path == divider.path,
              );
              expect(
                _dividerPosition(updated),
                closeTo(_dividerPosition(divider), 1e-12),
              );
            }
            expect(resized.nodeAt(path).ratio, path.isEmpty ? 0.8 : 0.25);
            expect(root.ratio, 2 / 3);
            final layouts = ReaderTapLayouts(scroll: resized);
            expect(
              ReaderTapLayouts.fromJson(layouts.toJson()).toJson(),
              layouts.toJson(),
            );
          }
          expect(() => root.resizeDividerAt('', 0.2), throwsArgumentError);
          expect(
            () => root.resizeDividerAt('', double.nan),
            throwsArgumentError,
          );
          expect(() => root.resizeDividerAt('x', 0.5), throwsArgumentError);
          expect(
            () => const ReaderTapNode.leaf().resizeDividerAt('', 0.5),
            throwsStateError,
          );
        },
      );

      test(
        '$preset uses equal cells and only the middle toggles the toolbar',
        () {
          final root = ReaderTapNode.preset(preset);
          final grid = preset == ReaderTapPreset.grid;
          expect(root.regions, hasLength(grid ? 9 : 3));
          expect(root.dividers, hasLength(grid ? 8 : 2));
          expect(
            root.regions.where(
              (region) => region.action == ReaderTapAction.toggleToolbar,
            ),
            hasLength(1),
          );
          var totalArea = 0.0;
          for (final region in root.regions) {
            final bounds = region.bounds;
            expect(
              bounds.width,
              closeTo(
                preset == ReaderTapPreset.horizontalThirds ? 1 : 1 / 3,
                1e-12,
              ),
            );
            expect(
              bounds.height,
              closeTo(
                preset == ReaderTapPreset.verticalThirds ? 1 : 1 / 3,
                1e-12,
              ),
            );
            totalArea += bounds.width * bounds.height;
            expect(root.actionAt(bounds.center), region.action);
          }
          expect(totalArea, closeTo(1, 1e-12));
          final layouts = ReaderTapLayouts(scroll: root, page: root);
          expect(layouts.validateForSave, returnsNormally);
          final restored = ReaderTapLayouts.fromJson(
            jsonDecode(jsonEncode(layouts.toJson())),
          );
          expect(restored.toJson(), layouts.toJson());
          for (final mode in [false, true]) {
            for (final direction in [0, 1, 2]) {
              final layout = restored.layoutFor(
                isPageMode: mode,
                direction: direction,
              );
              for (var row = 0; row < 3; row++) {
                for (var column = 0; column < 3; column++) {
                  final middle = switch (preset) {
                    ReaderTapPreset.verticalThirds => column == 1,
                    ReaderTapPreset.horizontalThirds => row == 1,
                    ReaderTapPreset.grid => row == 1 && column == 1,
                  };
                  expect(
                    layout.actionAt(
                      Offset((column + 0.5) / 3, (row + 0.5) / 3),
                    ),
                    middle
                        ? ReaderTapAction.toggleToolbar
                        : ReaderTapAction.none,
                  );
                }
              }
            }
          }
        },
      );
    }
  });

  group('independent modes and serialization', () {
    test('mode changes and explicit clearing preserve the other layout', () {
      final scroll = _nestedLayout();
      final page = const ReaderTapNode.leaf().splitAt(
        '',
        ReaderTapAxis.horizontal,
      );
      final both = ReaderTapLayouts(
        scroll: scroll,
      ).withLayout(isPageMode: true, layout: page);
      expect(both.customFor(false), same(scroll));
      expect(both.customFor(true), same(page));
      final clearPage = both.withLayout(isPageMode: true, layout: null);
      expect(clearPage.scroll, same(scroll));
      expect(clearPage.page, isNull);
      expect(
        clearPage
            .layoutFor(isPageMode: true, direction: 1)
            .regions
            .first
            .action,
        ReaderTapAction.forward,
      );
      final clearScroll = both.withLayout(isPageMode: false, layout: null);
      expect(clearScroll.scroll, isNull);
      expect(clearScroll.page, same(page));
    });

    test(
      'toolbar-less drafts serialize but cannot be saved or parsed as saved data',
      () {
        final draft = const ReaderTapLayouts().withLayout(
          isPageMode: true,
          layout: const ReaderTapNode.leaf(ReaderTapAction.none),
        );
        expect(draft.page!.hasToolbar, isFalse);
        expect(draft.toJson()['page'], _leaf('none'));
        expect(draft.validateForSave, throwsArgumentError);
        expect(
          () => ReaderTapLayouts.fromJson(draft.toJson()),
          throwsFormatException,
        );
        final repaired = draft.withLayout(
          isPageMode: true,
          layout: draft.page!
              .splitAt('', ReaderTapAxis.horizontal)
              .withAction('1', ReaderTapAction.toggleToolbar),
        );
        expect(repaired.validateForSave, returnsNormally);
      },
    );

    test(
      'round trip retains every action, split axis, ratios and null modes',
      () {
        var page = const ReaderTapNode.leaf();
        var path = '';
        for (final action in ReaderTapAction.values) {
          page = page
              .splitAt(path, ReaderTapAxis.horizontal)
              .withAction('${path}0', action);
          path += '1';
        }
        final layouts = ReaderTapLayouts(scroll: _nestedLayout(), page: page);
        final json = layouts.toJson();
        expect(json['version'], 1);
        final restored = ReaderTapLayouts.fromJson(
          jsonDecode(jsonEncode(json)),
        );
        expect(restored.toJson(), json);
        expect(
          restored.page!.regions.map((region) => region.action).toSet(),
          ReaderTapAction.values.toSet(),
        );
        expect(
          ReaderTapLayouts.fromJson(const {'version': 1}).toJson(),
          const ReaderTapLayouts().toJson(),
        );
        expect(
          ReaderTapLayouts.fromJson(const ReaderTapLayouts().toJson()).page,
          isNull,
        );
      },
    );

    test(
      'bad versions, shapes, enum values and ratios are strictly rejected',
      () {
        final invalid = <dynamic>[
          null,
          [],
          'json',
          {1: 'bad'},
          {},
          {'version': '1'},
          {'version': 2},
          {'version': 1, 'unknown': true},
          _record([]),
          _record({}),
          _record(_leaf('unknown')),
          _record(_leaf('none')),
          _record({'action': 1}),
          _record({'action': 'toggleToolbar', 'first': _leaf()}),
          _record({'axis': null, 'action': 'toggleToolbar'}),
          _record({'axis': 'vertical', 'ratio': 0.5, 'first': _leaf()}),
          _record({..._split(), 'second': null}),
          _record({..._split(), 'action': 'toggleToolbar'}),
          _record(_split(axis: 'unknown')),
          _record(_split(axis: 1)),
          for (final ratio in [
            null,
            '0.5',
            0,
            1,
            -0.1,
            2,
            double.nan,
            double.infinity,
          ])
            _record(_split(ratio: ratio)),
        ];
        for (final json in invalid) {
          expect(
            () => ReaderTapLayouts.fromJson(json),
            throwsFormatException,
            reason: '$json',
          );
        }
        expect(
          () => ReaderTapLayouts.fromJson({
            'version': 1,
            'scroll': _leaf('forward'),
          }),
          throwsFormatException,
        );
      },
    );

    test(
      'untrusted parsing bounds total nodes and depth, including cycles',
      () {
        dynamic deep = _leaf();
        for (var i = 0; i < 66; i++) {
          deep = _split(first: deep);
        }
        expect(
          () => ReaderTapLayouts.fromJson(_record(deep)),
          throwsFormatException,
        );
        final cyclic = _split();
        cyclic['first'] = cyclic;
        expect(
          () => ReaderTapLayouts.fromJson(_record(cyclic)),
          throwsFormatException,
        );
        Map<String, dynamic> balanced(int depth) => depth == 0
            ? _leaf()
            : _split(first: balanced(depth - 1), second: balanced(depth - 1));
        final allowed = balanced(10);
        expect(
          ReaderTapLayouts.fromJson(_record(allowed)).page!.regions,
          hasLength(1024),
        );
        final oversized = balanced(12);
        expect(
          () => ReaderTapLayouts.fromJson(_record(oversized)),
          throwsFormatException,
        );
        expect(
          () => ReaderTapLayouts.fromJson({
            'version': 1,
            'scroll': balanced(11),
            'page': _leaf(),
          }),
          throwsFormatException,
        );
      },
    );
  });
}
