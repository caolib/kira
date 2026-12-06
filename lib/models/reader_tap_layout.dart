import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../utils/json_helpers.dart';

enum ReaderTapAction {
  none,
  toggleToolbar,
  backward,
  forward,
  previousChapter,
  nextChapter,
}

/// horizontal 横切上下，vertical 竖切左右；first 始终为上方或左方。
enum ReaderTapAxis { horizontal, vertical }

enum ReaderTapPreset { verticalThirds, horizontalThirds, grid }

@immutable
class ReaderTapRegion {
  const ReaderTapRegion({
    required this.path,
    required this.bounds,
    required this.action,
  });

  final String path;
  final Rect bounds;
  final ReaderTapAction action;
}

@immutable
class ReaderTapDivider {
  const ReaderTapDivider({
    required this.path,
    required this.bounds,
    required this.axis,
    required this.ratio,
  });

  final String path;

  /// 分割节点的父矩形，不是分割线自身的包围盒。
  final Rect bounds;
  final ReaderTapAxis axis;
  final double ratio;
}

/// 以父矩形中的相对比例表示切分；支持比例联动与其他平行边界固定的拖动。
@immutable
class ReaderTapNode {
  const ReaderTapNode.leaf([this.action = ReaderTapAction.toggleToolbar])
    : axis = null,
      ratio = 0.5,
      first = null,
      second = null;

  factory ReaderTapNode.split({
    required ReaderTapAxis axis,
    required double ratio,
    required ReaderTapNode first,
    required ReaderTapNode second,
  }) {
    _validateRatio(ratio);
    return ReaderTapNode._split(axis, ratio, first, second);
  }

  const ReaderTapNode._split(this.axis, this.ratio, this.first, this.second)
    : action = ReaderTapAction.none;

  final ReaderTapAxis? axis;
  final double ratio;
  final ReaderTapNode? first;
  final ReaderTapNode? second;

  /// 仅叶子有动作，分割节点的此字段恒为 none。
  final ReaderTapAction action;

  bool get isLeaf => axis == null;
  bool get hasToolbar => isLeaf
      ? action == ReaderTapAction.toggleToolbar
      : first!.hasToolbar || second!.hasToolbar;

  ReaderTapNode nodeAt(String path) {
    _validatePath(path);
    var node = this;
    for (final step in path.codeUnits) {
      if (node.isLeaf) throw ArgumentError.value(path, 'path', 'Missing node');
      node = step == 48 ? node.first! : node.second!;
    }
    return node;
  }

  ReaderTapNode withAction(String path, ReaderTapAction action) =>
      _editAt(path, (node) {
        if (!node.isLeaf) throw StateError('Only a leaf has a tap action');
        return ReaderTapNode.leaf(action);
      });

  ReaderTapNode splitAt(String path, ReaderTapAxis axis) =>
      _editAt(path, (node) {
        if (!node.isLeaf) throw StateError('Only a leaf can be split');
        return ReaderTapNode.split(
          axis: axis,
          ratio: 0.5,
          first: node,
          second: node,
        );
      });

  ReaderTapNode mergeAt(String path, ReaderTapAction action) =>
      _editAt(path, (node) {
        if (node.isLeaf || !node.first!.isLeaf || !node.second!.isLeaf) {
          throw StateError('Only two sibling leaves can be merged');
        }
        return ReaderTapNode.leaf(action);
      });

  ReaderTapNode resizeAt(String path, double ratio) {
    _validateRatio(ratio);
    return _editAt(path, (node) {
      if (node.isLeaf) throw StateError('A leaf has no divider to resize');
      return ReaderTapNode.split(
        axis: node.axis!,
        ratio: ratio,
        first: node.first!,
        second: node.second!,
      );
    });
  }

  /// 拖动一条边界时保留其他平行边界的屏幕位置，避免三等分互相带动。
  ReaderTapNode resizeDividerAt(String path, double ratio) {
    _validateRatio(ratio);
    return _editAt(path, (node) {
      if (node.isLeaf) throw StateError('A leaf has no divider to resize');
      return ReaderTapNode.split(
        axis: node.axis!,
        ratio: ratio,
        first: _rebaseParallelCuts(
          node.first!,
          node.axis!,
          oldStart: 0,
          oldEnd: node.ratio,
          newStart: 0,
          newEnd: ratio,
        ),
        second: _rebaseParallelCuts(
          node.second!,
          node.axis!,
          oldStart: node.ratio,
          oldEnd: 1,
          newStart: ratio,
          newEnd: 1,
        ),
      );
    });
  }

  static ReaderTapNode _rebaseParallelCuts(
    ReaderTapNode node,
    ReaderTapAxis axis, {
    required double oldStart,
    required double oldEnd,
    required double newStart,
    required double newEnd,
  }) {
    if (node.isLeaf || (oldStart == newStart && oldEnd == newEnd)) return node;
    final parallel = node.axis == axis;
    final cut = oldStart + (oldEnd - oldStart) * node.ratio;
    return ReaderTapNode.split(
      axis: node.axis!,
      ratio: parallel ? (cut - newStart) / (newEnd - newStart) : node.ratio,
      first: _rebaseParallelCuts(
        node.first!,
        axis,
        oldStart: oldStart,
        oldEnd: parallel ? cut : oldEnd,
        newStart: newStart,
        newEnd: parallel ? cut : newEnd,
      ),
      second: _rebaseParallelCuts(
        node.second!,
        axis,
        oldStart: parallel ? cut : oldStart,
        oldEnd: oldEnd,
        newStart: parallel ? cut : newStart,
        newEnd: newEnd,
      ),
    );
  }

  ReaderTapNode _editAt(
    String path,
    ReaderTapNode Function(ReaderTapNode) edit,
  ) {
    _validatePath(path);
    ReaderTapNode replace(ReaderTapNode node, int index) {
      if (index == path.length) return edit(node);
      if (node.isLeaf) throw ArgumentError.value(path, 'path', 'Missing node');
      final replaceFirst = path.codeUnitAt(index) == 48;
      return ReaderTapNode.split(
        axis: node.axis!,
        ratio: node.ratio,
        first: replaceFirst ? replace(node.first!, index + 1) : node.first!,
        second: replaceFirst ? node.second! : replace(node.second!, index + 1),
      );
    }

    return replace(this, 0);
  }

  List<ReaderTapRegion> get regions {
    final result = <ReaderTapRegion>[];
    _visit('', _unitBounds, (path, bounds, node) {
      if (node.isLeaf) {
        result.add(
          ReaderTapRegion(path: path, bounds: bounds, action: node.action),
        );
      }
    });
    return List.unmodifiable(result);
  }

  List<ReaderTapDivider> get dividers {
    final result = <ReaderTapDivider>[];
    _visit('', _unitBounds, (path, bounds, node) {
      if (!node.isLeaf) {
        result.add(
          ReaderTapDivider(
            path: path,
            bounds: bounds,
            axis: node.axis!,
            ratio: node.ratio,
          ),
        );
      }
    });
    return List.unmodifiable(result);
  }

  void _visit(
    String path,
    Rect bounds,
    void Function(String path, Rect bounds, ReaderTapNode node) visit,
  ) {
    visit(path, bounds, this);
    if (isLeaf) return;
    final (firstBounds, secondBounds) = _splitBounds(bounds);
    first!._visit('${path}0', firstBounds, visit);
    second!._visit('${path}1', secondBounds, visit);
  }

  /// 分割边界唯一归 second；外围边界也可命中，none 不回退到默认动作。
  ReaderTapAction actionAt(Offset normalizedPosition) {
    if (!normalizedPosition.dx.isFinite || !normalizedPosition.dy.isFinite) {
      throw ArgumentError.value(normalizedPosition, 'normalizedPosition');
    }
    final position = Offset(
      normalizedPosition.dx.clamp(0.0, 1.0),
      normalizedPosition.dy.clamp(0.0, 1.0),
    );
    var node = this;
    var bounds = _unitBounds;
    while (!node.isLeaf) {
      final (firstBounds, secondBounds) = node._splitBounds(bounds);
      final inFirst = node.axis == ReaderTapAxis.horizontal
          ? position.dy < firstBounds.bottom
          : position.dx < firstBounds.right;
      bounds = inFirst ? firstBounds : secondBounds;
      node = inFirst ? node.first! : node.second!;
    }
    return node.action;
  }

  (Rect, Rect) _splitBounds(Rect bounds) {
    if (axis == ReaderTapAxis.horizontal) {
      final cut = bounds.top + bounds.height * ratio;
      return (
        Rect.fromLTRB(bounds.left, bounds.top, bounds.right, cut),
        Rect.fromLTRB(bounds.left, cut, bounds.right, bounds.bottom),
      );
    }
    final cut = bounds.left + bounds.width * ratio;
    return (
      Rect.fromLTRB(bounds.left, bounds.top, cut, bounds.bottom),
      Rect.fromLTRB(cut, bounds.top, bounds.right, bounds.bottom),
    );
  }

  static ReaderTapNode defaults({
    required bool isPageMode,
    required int direction,
  }) {
    if (!isPageMode) return const ReaderTapNode.leaf();
    final axis = direction == 2
        ? ReaderTapAxis.horizontal
        : ReaderTapAxis.vertical;
    final reversed = direction == 1;
    return _thirds(
      axis,
      first: ReaderTapNode.leaf(
        reversed ? ReaderTapAction.forward : ReaderTapAction.backward,
      ),
      middle: const ReaderTapNode.leaf(),
      last: ReaderTapNode.leaf(
        reversed ? ReaderTapAction.backward : ReaderTapAction.forward,
      ),
    );
  }

  /// 固定屏幕坐标的预设；仅中间区域切换工具栏，其余区域无动作。
  static ReaderTapNode preset(ReaderTapPreset preset) {
    const none = ReaderTapNode.leaf(ReaderTapAction.none);
    const toolbar = ReaderTapNode.leaf();
    final axis = preset == ReaderTapPreset.horizontalThirds
        ? ReaderTapAxis.horizontal
        : ReaderTapAxis.vertical;
    if (preset != ReaderTapPreset.grid) {
      return _thirds(axis, first: none, middle: toolbar, last: none);
    }
    final emptyColumn = _thirds(
      ReaderTapAxis.horizontal,
      first: none,
      middle: none,
      last: none,
    );
    return _thirds(
      ReaderTapAxis.vertical,
      first: emptyColumn,
      middle: _thirds(
        ReaderTapAxis.horizontal,
        first: none,
        middle: toolbar,
        last: none,
      ),
      last: emptyColumn,
    );
  }

  static ReaderTapNode _thirds(
    ReaderTapAxis axis, {
    required ReaderTapNode first,
    required ReaderTapNode middle,
    required ReaderTapNode last,
  }) => ReaderTapNode.split(
    axis: axis,
    ratio: 2 / 3,
    first: ReaderTapNode.split(
      axis: axis,
      ratio: 0.5,
      first: first,
      second: middle,
    ),
    second: last,
  );

  Map<String, dynamic> _toJson() => isLeaf
      ? {'action': action.name}
      : {
          'axis': axis!.name,
          'ratio': ratio,
          'first': first!._toJson(),
          'second': second!._toJson(),
        };
}

/// null 是未自定义，不是当前方向的默认布局快照。
@immutable
class ReaderTapLayouts {
  const ReaderTapLayouts({this.scroll, this.page});

  final ReaderTapNode? scroll;
  final ReaderTapNode? page;

  ReaderTapNode? customFor(bool isPageMode) => isPageMode ? page : scroll;

  ReaderTapNode layoutFor({required bool isPageMode, required int direction}) =>
      customFor(isPageMode) ??
      ReaderTapNode.defaults(isPageMode: isPageMode, direction: direction);

  ReaderTapLayouts withLayout({
    required bool isPageMode,
    required ReaderTapNode? layout,
  }) => ReaderTapLayouts(
    scroll: isPageMode ? scroll : layout,
    page: isPageMode ? layout : page,
  );

  /// 草稿允许暂时移除唯一 toolbar；只在持久化提交边界校验可退出性。
  void validateForSave() {
    _validateToolbar(scroll);
    _validateToolbar(page);
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'scroll': scroll?._toJson(),
    'page': page?._toJson(),
  };

  factory ReaderTapLayouts.fromJson(dynamic json) {
    final object = _jsonObject(json);
    _validateFields(object, {'version'}, optional: {'scroll', 'page'});
    if (object['version'] is! int || jsonInt(object, 'version') != 1) {
      throw const FormatException('Unsupported reader tap layout version');
    }
    final parser = _ReaderTapParser();
    ReaderTapNode? read(String key) {
      if (object[key] == null) return null;
      final node = parser.parse(object[key], 0);
      if (!node.hasToolbar) {
        throw const FormatException(
          'A reader tap layout needs a toolbar region',
        );
      }
      return node;
    }

    return ReaderTapLayouts(scroll: read('scroll'), page: read('page'));
  }
}

const _unitBounds = Rect.fromLTWH(0, 0, 1, 1);

void _validateRatio(double ratio) {
  if (!ratio.isFinite || ratio <= 0 || ratio >= 1) {
    throw ArgumentError.value(
      ratio,
      'ratio',
      'Must be finite and between 0 and 1',
    );
  }
}

void _validatePath(String path) {
  if (path.codeUnits.any((unit) => unit != 48 && unit != 49)) {
    throw ArgumentError.value(
      path,
      'path',
      'Only 0 and 1 are valid path steps',
    );
  }
}

void _validateToolbar(ReaderTapNode? layout) {
  if (layout != null && !layout.hasToolbar) {
    throw ArgumentError('A saved reader tap layout needs a toolbar region');
  }
}

Map<String, dynamic> _jsonObject(dynamic value) {
  if (value is! Map ||
      value.length > 4 ||
      value.keys.any((key) => key is! String)) {
    throw const FormatException('A reader tap layout node must be an object');
  }
  return jsonMap({'value': value}, 'value')!;
}

void _validateFields(
  Map<String, dynamic> json,
  Set<String> required, {
  Set<String> optional = const {},
}) {
  if (!required.every(json.containsKey) ||
      json.keys.any(
        (key) => !required.contains(key) && !optional.contains(key),
      )) {
    throw const FormatException('Invalid reader tap layout fields');
  }
}

/// 只限制不可信的持久化/备份解析，不限制正常编辑的区域数量。
class _ReaderTapParser {
  static const _maxDepth = 64;
  static const _maxNodes = 4095;
  int _nodes = 0;

  ReaderTapNode parse(dynamic value, int depth) {
    if (depth > _maxDepth || ++_nodes > _maxNodes) {
      throw const FormatException(
        'Reader tap layout data is too large or deep',
      );
    }
    final json = _jsonObject(value);
    if (!json.containsKey('axis')) {
      _validateFields(json, {'action'});
      if (json['action'] is! String) {
        throw const FormatException('Invalid reader tap action');
      }
      final action = ReaderTapAction.values
          .where((action) => action.name == jsonString(json, 'action'))
          .firstOrNull;
      if (action == null) {
        throw const FormatException('Unknown reader tap action');
      }
      return ReaderTapNode.leaf(action);
    }
    _validateFields(json, {'axis', 'ratio', 'first', 'second'});
    if (json['axis'] is! String || json['ratio'] is! num) {
      throw const FormatException('Invalid reader tap divider');
    }
    final axis = ReaderTapAxis.values
        .where((axis) => axis.name == jsonString(json, 'axis'))
        .firstOrNull;
    final ratio = jsonDouble(json, 'ratio');
    if (axis == null || !ratio.isFinite || ratio <= 0 || ratio >= 1) {
      throw const FormatException('Invalid reader tap axis or ratio');
    }
    return ReaderTapNode.split(
      axis: axis,
      ratio: ratio,
      first: parse(json['first'], depth + 1),
      second: parse(json['second'], depth + 1),
    );
  }
}
