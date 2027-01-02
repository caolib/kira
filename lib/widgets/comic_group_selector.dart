import 'dart:math' as math;

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/app_spacing.dart';
import 'chapter_list_action_style.dart';

/// 漫画目录分组：按组名和话数的实际宽度排布，只有剩余空间才均分。
class ComicGroupSelector extends StatelessWidget {
  const ComicGroupSelector({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });

  final Map<String, String> labels;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final style = SegmentedButtonTheme.of(context).style;
    final side =
        style?.side?.resolve({}) ?? BorderSide(color: controlOutlineColor(cs));
    final shape = style?.shape?.resolve({}) ?? const StadiumBorder();

    Widget segment(String group, String label) {
      final active = group == selected;
      final states = <WidgetState>{if (active) WidgetState.selected};
      return Semantics(
        selected: active,
        inMutuallyExclusiveGroup: true,
        child: TextButton(
          onPressed: () => onSelected(group),
          style: TextButton.styleFrom(
            foregroundColor:
                style?.foregroundColor?.resolve(states) ??
                (active ? cs.onSecondaryContainer : cs.onSurface),
            backgroundColor:
                style?.backgroundColor?.resolve(states) ??
                (active ? cs.secondaryContainer : Colors.transparent),
            shape: const RoundedRectangleBorder(),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            minimumSize: const Size(kMinInteractiveDimension, 40),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.standard,
          ),
          child: Text(label, maxLines: 1, style: const TextStyle(fontSize: 13)),
        ),
      );
    }

    final buttons = Material(
      color: Colors.transparent,
      shape: shape.copyWith(side: side),
      clipBehavior: Clip.antiAlias,
      child: Table(
        // 横向滚动提供无限最大宽度；无 flex 的固有列按同样的增量补齐最小宽度。
        defaultColumnWidth: const IntrinsicColumnWidth(),
        defaultVerticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
        border: TableBorder(verticalInside: side),
        children: [
          TableRow(
            children: [
              for (final entry in labels.entries)
                segment(entry.key, entry.value),
            ],
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (_, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: constraints.minWidth),
          child: buttons,
        ),
      ),
    );
  }
}

/// 同行时分组占按钮以外的余宽；放不下时分组占整行，操作区另起一行靠右。
class ComicGroupBar extends MultiChildRenderObjectWidget {
  ComicGroupBar({
    super.key,
    required ComicGroupSelector groups,
    required Widget actions,
  }) : super(children: [groups, actions]);

  @override
  RenderBox createRenderObject(BuildContext context) => _RenderComicGroupBar();
}

class _GroupBarParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderComicGroupBar extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _GroupBarParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _GroupBarParentData> {
  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _GroupBarParentData) {
      child.parentData = _GroupBarParentData();
    }
  }

  @override
  void performLayout() {
    final groups = firstChild!;
    final actions = lastChild!;
    final width = constraints.maxWidth;
    actions.layout(constraints.loosen(), parentUsesSize: true);
    final remaining = width - actions.size.width;
    groups.layout(
      BoxConstraints(minWidth: remaining, maxWidth: width),
      parentUsesSize: true,
    );
    final wrap = groups.size.width - remaining > precisionErrorTolerance;
    if (wrap && groups.size.width < width) {
      groups.layout(
        BoxConstraints.tightFor(width: width),
        parentUsesSize: true,
      );
    }
    final height = wrap
        ? groups.size.height + AppSpacing.xs + actions.size.height
        : math.max(groups.size.height, actions.size.height);
    size = constraints.constrain(Size(width, height));
    final groupData = groups.parentData! as _GroupBarParentData;
    final actionData = actions.parentData! as _GroupBarParentData;
    groupData.offset = Offset(0, wrap ? 0 : (height - groups.size.height) / 2);
    actionData.offset = Offset(
      remaining,
      wrap ? height - actions.size.height : (height - actions.size.height) / 2,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
