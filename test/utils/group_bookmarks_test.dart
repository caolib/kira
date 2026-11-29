import 'package:flutter_test/flutter_test.dart';
import 'package:kira/utils/group_bookmarks.dart';

void main() {
  test('显式映射合并卷组，保留原书签身份与跨卷条目顺序', () {
    final sections = groupBookmarks<String>(
      bookmarks: ['volume-2', 'volume-1', 'online-book'],
      groups: [
        for (final id in ['volume-1', 'volume-2', 'volume-3', 'online-book'])
          (pathWord: id, pinned: false, updatedAt: DateTime.utc(2026, 11)),
      ],
      pathWordOf: (id) => id,
      dateOf: (_) => DateTime.utc(2026, 11),
      groupPathWord: (id) => id.startsWith('volume-') ? 'volume-1' : id,
    );
    expect(sections, hasLength(2));
    final series = sections.firstWhere((group) => group.pathWord == 'volume-1');
    expect(series.bookmarks, ['volume-2', 'volume-1']);
    expect(
      sections.firstWhere((group) => group.pathWord == 'online-book').bookmarks,
      ['online-book'],
    );
  });

  test('重复空卷组仅显示一组，置顶取任一卷、日期取最新卷', () {
    final sections = groupBookmarks<String>(
      bookmarks: const [],
      groups: [
        (pathWord: 'a', pinned: false, updatedAt: DateTime.utc(2026, 11)),
        (pathWord: 'b', pinned: true, updatedAt: DateTime.utc(2026, 11, 3)),
        (
          pathWord: 'other',
          pinned: false,
          updatedAt: DateTime.utc(2026, 11, 4),
        ),
      ],
      pathWordOf: (id) => id,
      dateOf: (_) => null,
      groupPathWord: (id) => id == 'b' ? 'a' : id,
    );
    expect(sections.map((group) => group.pathWord), ['a', 'other']);
    expect(sections.first.pinned, isTrue);
    expect(sections.first.bookmarks, isEmpty);
  });

  test('没有映射时保留普通作品的独立组与最新排序', () {
    final sections = groupBookmarks<String>(
      bookmarks: const [],
      groups: [
        (pathWord: 'a', pinned: false, updatedAt: DateTime.utc(2026, 11)),
        (pathWord: 'b', pinned: false, updatedAt: DateTime.utc(2026, 11, 3)),
      ],
      pathWordOf: (id) => id,
      dateOf: (_) => null,
    );
    expect(sections.map((group) => group.pathWord), ['b', 'a']);
  });
}
