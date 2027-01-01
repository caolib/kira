import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/chapter.dart';
import 'package:kira/pages/reader/reader_image_preload.dart';

ChapterDetail _chapter(String id, List<String> images, {bool local = false}) =>
    ChapterDetail(
      uuid: id,
      index: 0,
      name: id,
      contents: images,
      isDownloaded: local,
    );

void main() {
  test('空链没有预加载目标', () {
    expect(
      readerImagePreloadSources(
        const [],
        chapterIndex: 0,
        localIndex: 0,
        range: 2,
      ),
      isEmpty,
    );
  });

  test('单章末页只取窗口内图片，重复地址保留页序和次数', () {
    final chain = [
      _chapter('a', ['a0', 'same', 'a2', 'same']),
    ];
    expect(
      readerImagePreloadSources(
        chain,
        chapterIndex: 0,
        localIndex: 3,
        range: 2,
      ),
      ['same', 'a2', 'same'],
    );
  });

  test('双页窗口可跨多章，邻近本地页占用距离但不预加载', () {
    final chain = [
      _chapter('a', ['a0', 'a1', 'a2']),
      _chapter('b', ['local'], local: true),
      _chapter('c', ['c0']),
      _chapter('d', ['d0']),
      _chapter('e', ['e0', 'e1', 'e2']),
    ];
    expect(
      readerImagePreloadSources(
        chain,
        chapterIndex: 2,
        localIndex: 0,
        range: 3,
      ),
      ['a1', 'a2', 'c0', 'd0', 'e0', 'e1'],
    );
    expect(
      readerImagePreloadSources(
        chain,
        chapterIndex: 1,
        localIndex: 0,
        range: 3,
      ),
      isEmpty,
    );
  });
}
