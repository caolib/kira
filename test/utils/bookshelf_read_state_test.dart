import 'package:flutter_test/flutter_test.dart';
import 'package:kira/utils/bookshelf_read_state.dart';

void main() {
  group('resolveBookshelfReadState', () {
    test('最新章节缺失或空白时视为已追平（不显示角标）', () {
      expect(
        resolveBookshelfReadState(
          lastChapterId: null,
          lastBrowseId: null,
          localReadIds: null,
        ),
        BookshelfReadState.caughtUp,
      );
      expect(
        resolveBookshelfReadState(
          lastChapterId: '   ',
          lastBrowseId: 'old',
          localReadIds: {'old'},
        ),
        BookshelfReadState.caughtUp,
      );
    });

    test('云端与本机均无阅读记录时视为未读', () {
      expect(
        resolveBookshelfReadState(
          lastChapterId: 'ch-5',
          lastBrowseId: null,
          localReadIds: null,
        ),
        BookshelfReadState.unread,
      );
      expect(
        resolveBookshelfReadState(
          lastChapterId: 'ch-5',
          lastBrowseId: '',
          localReadIds: {'', '   '}..removeWhere((e) => e.trim().isEmpty),
        ),
        BookshelfReadState.unread,
      );
    });

    test('仅本机读过旧章且云端无记录时视为有更新', () {
      expect(
        resolveBookshelfReadState(
          lastChapterId: 'ch-5',
          lastBrowseId: null,
          localReadIds: {'ch-1'},
        ),
        BookshelfReadState.hasUpdate,
      );
    });

    test('仅云端读过旧章且本机无记录时视为有更新', () {
      expect(
        resolveBookshelfReadState(
          lastChapterId: 'ch-5',
          lastBrowseId: 'ch-2',
          localReadIds: null,
        ),
        BookshelfReadState.hasUpdate,
      );
    });

    test('云端或本机任一侧已覆盖最新章节时视为已追平', () {
      expect(
        resolveBookshelfReadState(
          lastChapterId: 'ch-5',
          lastBrowseId: 'ch-5',
          localReadIds: {'ch-1'},
        ),
        BookshelfReadState.caughtUp,
      );
      expect(
        resolveBookshelfReadState(
          lastChapterId: 'ch-5',
          lastBrowseId: 'ch-2',
          localReadIds: {'ch-5', 'ch-1'},
        ),
        BookshelfReadState.caughtUp,
      );
      expect(
        resolveBookshelfReadState(
          lastChapterId: 'ch-5',
          lastBrowseId: null,
          localReadIds: {'ch-5'},
        ),
        BookshelfReadState.caughtUp,
      );
    });
  });

  test('未筛选时匹配不读取状态，计数不遍历已加载作品', () {
    final filter = BookshelfFilter<int>(
      showUpdateOnly: false,
      showUnread: false,
      readState: (_) => fail('不应读取作品状态'),
    );
    final items = [1];
    expect(filter.matches(1), isTrue);
    expect(filter.apply(items), same(items));
    final lazy = items.map<int>((_) => fail('不应遍历已加载作品'));
    expect(filter.count(lazy, total: 42), (total: 42, filtered: null));
  });

  group('formatBookshelfTabLabel', () {
    test('未加载或总数为 0 时只显示标题', () {
      expect(formatBookshelfTabLabel('漫画', null), '漫画');
      expect(formatBookshelfTabLabel('漫画', (total: 0, filtered: 0)), '漫画');
    });

    test('未开启筛选显示总数，开启筛选显示筛出数与总数', () {
      expect(
        formatBookshelfTabLabel('漫画', (total: 42, filtered: null)),
        '漫画 (42)',
      );
      expect(
        formatBookshelfTabLabel('漫画', (total: 42, filtered: 3)),
        '漫画 (3/42)',
      );
      expect(
        formatBookshelfTabLabel('轻小说', (total: 73, filtered: 0)),
        '轻小说 (0/73)',
      );
    });
  });
}
