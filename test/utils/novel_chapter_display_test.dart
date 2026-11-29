import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/novel.dart';
import 'package:kira/models/novel_reader_rich.dart';
import 'package:kira/utils/novel_chapter_display.dart';

void main() {
  const detail = NovelVolumeDetail(
    book: NovelBook(pathWord: 'book', name: '卷标题'),
    volume: NovelVolume(
      id: 'book',
      name: '卷标题',
      contents: [
        NovelContentEntry(name: '卷标题', contentType: 1),
        NovelContentEntry(name: '卷标题', contentType: 1),
        NovelContentEntry(name: '第三章', contentType: 1),
        NovelContentEntry(name: '第四章', contentType: 1),
      ],
    ),
    toc: [
      NovelReaderTocItem(
        title: '卷标题',
        target: NovelReaderTarget(entryIndex: 0),
      ),
      NovelReaderTocItem(
        title: '第一章',
        target: NovelReaderTarget(entryIndex: 0, paragraphIndex: 2),
      ),
      NovelReaderTocItem(
        title: '第二组',
        target: NovelReaderTarget(entryIndex: 0, paragraphIndex: 10),
      ),
      NovelReaderTocItem(
        title: '卷标题：第二章',
        depth: 1,
        target: NovelReaderTarget(entryIndex: 0, paragraphIndex: 10),
      ),
      NovelReaderTocItem(
        title: '第三章',
        target: NovelReaderTarget(entryIndex: 2, paragraphIndex: 3),
      ),
    ],
  );

  test('EPUB 从段落锚点找到章节，续篇文件不回退到重复卷标题', () {
    String at(int entry, int paragraph) =>
        epubChapterName(detail, entryIndex: entry, paragraphIndex: paragraph);
    expect(at(0, 0), isEmpty);
    expect(at(0, 9), '第一章');
    expect(at(0, 10), '第二章');
    expect(at(1, 0), '第二章');
    expect(at(2, 2), '第二章');
    expect(at(2, 3), '第三章');
    expect(at(3, 0), '第四章');
    expect(at(4, 0), isEmpty);
  });

  test('历史只显示不同的作品名、卷名与章节名', () {
    expect(
      novelHistoryLocation(
        bookName: '第一卷',
        volumeName: '第一卷',
        chapterName: ' 第一卷 ',
      ),
      isEmpty,
    );
    expect(
      novelHistoryLocation(
        bookName: '作品',
        volumeName: '第一卷',
        chapterName: '第一卷 · 章节',
      ),
      '第一卷 · 章节',
    );
    expect(
      novelHistoryLocation(
        bookName: '作品',
        volumeName: '第一卷',
        chapterName: '第一卷外传',
      ),
      '第一卷 · 第一卷外传',
    );
  });
}
