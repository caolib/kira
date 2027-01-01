import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/repositories/epub_incoming_documents.dart';
import 'package:kira/repositories/epub_library.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

const _volume = EpubLibrary.volumeId;
const _container = '''
<container xmlns="urn:oasis:names:tc:opendocument:xmlns:container" version="1.0">
  <rootfiles><rootfile full-path="OPS/book.opf" media-type="application/oebps-package+xml"/></rootfiles>
</container>''';
const _manif = '''
<item id="one" href="Text/one.xhtml" media-type="application/xhtml+xml"/>
<item id="two" href="Text/%E4%BA%8C.xhtml" media-type="application/xhtml+xml"/>
<item id="foot" href="Notes/foot.xhtml" media-type="application/xhtml+xml"/>
<item id="cover" href="Images/pic%20one.png" media-type="image/png" properties="cover-image"/>
<item id="nav" href="Nav/toc.xhtml" media-type="application/xhtml+xml" properties="nav"/>
<item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
<item id="font" href="Fonts/hidden.otf" media-type="application/vnd.ms-opentype"/>
<item id="wrapper" href="Images/wrapper.svg" media-type="image/svg+xml"/>''';
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a9ZkAAAAASUVORK5CYII=',
);

String _opf({
  String version = '3.0',
  String metadata = '<dc:title>合成 EPUB</dc:title><dc:creator>作者</dc:creator>',
  String manifest = _manif,
  String spine = '<itemref idref="two"/><itemref idref="one"/>',
  String guide = '',
}) =>
    '''
<package xmlns="http://www.idpf.org/2007/opf" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:opf="http://www.idpf.org/2007/opf" version="$version">
  <metadata>$metadata</metadata><manifest>$manifest</manifest>
  <spine toc="ncx">$spine</spine>$guide
</package>''';

String _html(String body, {String title = '后备章名'}) => '''
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:ops="http://www.idpf.org/2007/ops"
      xmlns:xlink="http://www.w3.org/1999/xlink"><head><title>$title</title></head><body>$body</body></html>''';

Map<String, Object> _fixture({
  String? opf,
  Map<String, Object> extra = const {},
}) => {
  'mimetype': 'application/epub+zip',
  'META-INF/container.xml': _container,
  'OPS/book.opf': opf ?? _opf(),
  'OPS/Text/one.xhtml': _html('''
<h1>原书章名</h1>
<p id="first">甲 <strong>😀<em>强调</em></strong> <a href="../Notes/foot.xhtml#%E6%B3%A8">注</a></p>
<p>图前<img src="../Images/pic%20one.png" alt="画" id="picture"/>图后</p>
<p><a href="%E4%BA%8C.xhtml#other">跨章</a> <a href="#picture">看图</a> <a href="//example.invalid/private">站外</a></p>
<script>隐藏脚本</script><style>隐藏样式</style><p hidden="hidden">隐藏正文</p>
<p>&nbsp;实体 &mdash; &amp; <img src="https://example.invalid/private.png"/></p>
<p><a href="../../../outside.xhtml">越界</a><a href="bad%GG#x">坏地址</a></p>'''),
  'OPS/Text/二.xhtml': _html('<h2 id="other">前章</h2><p>按 spine 排序</p>'),
  'OPS/Notes/foot.xhtml': _html(
    '''
<div>附录开头</div><aside ops:type="footnote" hidden="hidden" id="注"><p>注释 <a href="../Text/one.xhtml#first">返回</a></p></aside>''',
  ),
  'OPS/Nav/toc.xhtml': _html('''
<nav ops:type="landmarks"><ol><li><a href="../Text/one.xhtml">非目录</a></li></ol></nav>
<nav ops:type="toc"><ol>
<li><a href="../Text/%E4%BA%8C.xhtml#other">第一节</a><ol>
<li><a href="../Text/one.xhtml#first">第二节</a><ol>
<li><a href="../Text/one.xhtml#picture">插画</a></li></ol></li>
</ol></li><li><a href="../Text/one.xhtml#absent">无目标</a></li>
</ol></nav>'''),
  'OPS/toc.ncx':
      '''<!DOCTYPE ncx PUBLIC "-//NISO//DTD ncx 2005-1//EN" "http://example.invalid/ncx.dtd">
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/"><navMap>
<navPoint><navLabel><text>第一章</text></navLabel><content src="Text/one.xhtml#first"/>
<navPoint><navLabel><text>画</text></navLabel><content src="Text/one.xhtml#picture"/></navPoint></navPoint>
</navMap></ncx>''',
  'OPS/Images/pic one.png': _png,
  'OPS/Fonts/hidden.otf': [1, 2, 3],
  'OPS/Images/wrapper.svg':
      '''<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink">
<image xlink:href="pic%20one.png"/><script>不得执行</script></svg>''',
  ...extra,
};

List<int> _zip(Map<String, Object> members) {
  final archive = Archive();
  for (final entry in members.entries) {
    final value = entry.value;
    final bytes = switch (value) {
      String() => utf8.encode(value),
      List<int>() => value,
      _ => throw ArgumentError.value(value),
    };
    final file = ArchiveFile.bytes(entry.key, bytes);
    if (entry.key == 'mimetype') file.compression = CompressionType.none;
    archive.addFile(file);
  }
  return ZipEncoder().encodeBytes(archive);
}

Matcher _epubError(EpubError type) =>
    isA<EpubException>().having((error) => error.error, 'error', type);

class _TestDocuments extends PathProviderPlatform {
  _TestDocuments(this.documents);

  final String documents;

  @override
  Future<String?> getApplicationDocumentsPath() async => documents;
}

class _NativeLinkAccess extends EpubLinkedSourceAccess {
  _NativeLinkAccess(this.file);

  final File file;
  final actions = <String>[];

  @override
  Future<void> stageSelection(String ticket, String path, int limit) async {
    actions.add('copy:$ticket');
    expect(await file.length(), lessThan(limit));
    await file.copy(path);
  }

  @override
  Future<void> stage(EpubLink link, String path, int limit) async {
    actions.add('stage');
    expect(await file.length(), lessThan(limit));
    await file.copy(path);
  }

  @override
  Future<void> verify(EpubLink link, String digest, int size) async {
    actions.add('verify');
    expect(digest, sha256.convert(await file.readAsBytes()).toString());
    expect(size, await file.length());
  }

  @override
  Future<void> delete(EpubLink link, String digest, int size) async {
    actions.add('delete');
    throw PlatformException(code: 'source_delete_denied');
  }

  @override
  Future<void> release(EpubLink link) async => actions.add('release');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory sandbox;
  late Directory root;
  late EpubLibrary library;
  late EpubNovelReaderSource source;
  var fixtureCount = 0;

  Future<File> writeBytes(List<int> bytes) => File(
    p.join(sandbox.path, 'fixture-${fixtureCount++}.epub'),
  ).writeAsBytes(bytes);
  Future<File> write(Map<String, Object> members) => writeBytes(_zip(members));
  Future<EpubBook> import(
    Map<String, Object> members, {
    String name = '样书.epub',
  }) async => library.importFile((await write(members)).path, fileName: name);

  setUp(() async {
    sandbox = await Directory.systemTemp.createTemp('kira-epub-test-');
    root = Directory(p.join(sandbox.path, 'library'));
    library = EpubLibrary(rootDirectory: () async => root);
    source = EpubNovelReaderSource(library);
  });

  tearDown(() async => sandbox.delete(recursive: true));

  test(
    'copies raw bytes, deduplicates simultaneous imports, and reopens/deletes from Documents',
    () async {
      final docs = Directory(p.join(sandbox.path, 'Documents'));
      final previousProvider = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _TestDocuments(docs.path);
      addTearDown(() => PathProviderPlatform.instance = previousProvider);
      final active = EpubLibrary();
      final activeRoot = Directory(p.join(docs.path, 'epub_library_v1'));
      await Directory(
        p.join(activeRoot.path, '.import-leftover'),
      ).create(recursive: true);
      await Directory(p.join(activeRoot.path, '.delete-leftover')).create();
      final original = _zip(_fixture());
      final first = await writeBytes(original);
      final second = await writeBytes(original);
      final imported = await Future.wait([
        active.importFile(first.path, fileName: '一.epub'),
        active.importFile(second.path, fileName: '二.epub'),
      ]);
      final book = imported.first;
      expect(book.id, 'epub-${sha256.convert(original)}');
      expect(EpubLibrary.isBookId(book.id), isTrue);
      expect(EpubLibrary.isBookId('${book.id}\n'), isFalse);
      expect(imported.last.id, book.id);
      expect(book.title, '合成 EPUB');
      expect(book.author, '作者');
      expect(await first.readAsBytes(), original);
      expect(await second.readAsBytes(), original);
      expect(
        (await activeRoot.list().toList()).map(
          (entity) => p.basename(entity.path),
        ),
        [book.id],
      );
      expect(
        await File(
          p.join(activeRoot.path, book.id, 'source.epub'),
        ).readAsBytes(),
        original,
      );
      await first.delete();
      await second.delete();

      final reopened = EpubLibrary();
      expect((await reopened.listBooks()).single.id, book.id);
      final reader = EpubNovelReaderSource(reopened);
      expect(reader.localOnly, isTrue);
      final volume = (await reader.loadVolumes(book.id)).single;
      expect(volume.id, _volume);
      expect(volume.txtAddr, isEmpty);
      expect(
        (await reader.loadContent(
          book.id,
          _volume,
          cachedOnly: true,
        ))!.detail.hasText,
        isTrue,
      );
      final cover = (await reopened.coverFile(book.id))!;
      expect(await cover.readAsBytes(), _png);
      expect(await reader.loadImageBytes(book.id, _volume, cover.path), _png);
      await expectLater(
        reader.loadImageBytes(
          book.id,
          _volume,
          'https://example.invalid/image-0.png',
        ),
        throwsA(_epubError(EpubError.notFound)),
      );
      await expectLater(
        reader.loadImageBytes(
          book.id,
          _volume,
          p.join(activeRoot.path, 'image-0.png'),
        ),
        throwsA(_epubError(EpubError.notFound)),
      );
      await expectLater(
        reader.loadVolumeDetail(book.id, 'invalid'),
        throwsA(_epubError(EpubError.notFound)),
      );
      await expectLater(
        reopened.deleteBook('../'),
        throwsA(_epubError(EpubError.notFound)),
      );
      await reopened.deleteBook(book.id);
      expect(await reopened.listBooks(), isEmpty);
      expect(await reopened.coverFile(book.id), isNull);
      await expectLater(
        reader.loadContent(book.id, _volume),
        throwsA(_epubError(EpubError.notFound)),
      );
      await reopened.deleteBook(book.id);
      expect(await activeRoot.list().toList(), isEmpty);
    },
  );

  test(
    'linked sources survive reconstruction without retaining source.epub',
    () async {
      final original = await write(_fixture());
      final link = EpubLink(EpubLinkKind.file, original.path);
      final book = await library.importLink(link, fileName: '链接.epub');
      final dir = p.join(root.path, book.id);
      expect(book.isLinked, isTrue);
      expect(await File(p.join(dir, 'source.epub')).exists(), isFalse);
      final reopened = EpubLibrary(rootDirectory: () async => root);
      expect((await reopened.listBooks()).single.isLinked, isTrue);
      final reader = EpubNovelReaderSource(reopened);
      expect(
        (await reader.loadContent(book.id, _volume))!.detail.hasText,
        isTrue,
      );
      expect(
        (await reopened.importFile(
          original.path,
          fileName: '副本.epub',
        )).isLinked,
        isTrue,
      );
      final moved = await original.rename('${original.path}.moved');
      await expectLater(
        reader.loadContent(book.id, _volume),
        throwsA(_epubError(EpubError.sourceUnavailable)),
      );
      expect((await reopened.listBooks()).single.id, book.id);
      await reopened.deleteBook(book.id);
      expect(await moved.exists(), isTrue);
      expect(await reopened.listBooks(), isEmpty);
    },
  );

  test(
    'only a confirmed linked original is deleted and replacements are preserved',
    () async {
      final original = await write(_fixture());
      final link = EpubLink(EpubLinkKind.file, original.path);
      final copied = await library.importFile(
        original.path,
        fileName: '复制.epub',
      );
      expect(
        (await library.importLink(link, fileName: '链接.epub')).isLinked,
        isFalse,
      );
      await library.deleteBook(copied.id, deleteOriginal: true);
      expect(await original.exists(), isTrue);

      final bytes = await original.readAsBytes();
      final linked = await library.importLink(link, fileName: '链接.epub');
      final replacement = [...bytes]..[100] ^= 1;
      await original.writeAsBytes(replacement);
      await expectLater(
        source.loadContent(linked.id, _volume),
        throwsA(_epubError(EpubError.sourceChanged)),
      );
      await expectLater(
        library.deleteBook(linked.id, deleteOriginal: true),
        throwsA(_epubError(EpubError.sourceChanged)),
      );
      expect(await original.readAsBytes(), replacement);
      expect((await library.listBooks()).single.id, linked.id);
      await original.writeAsBytes(bytes);
      await library.deleteBook(linked.id, deleteOriginal: true);
      expect(await original.exists(), isFalse);
      expect(await library.listBooks(), isEmpty);
    },
  );

  test(
    'copying a picker selection uses only temporary document access',
    () async {
      final original = await write(_fixture());
      final access = _NativeLinkAccess(original);
      final library = EpubLibrary(
        rootDirectory: () async => root,
        linkedSources: access,
      );
      final book = await library.importSelection((
        name: '所选.epub',
        path: null,
        ticket: 'selected',
      ), linked: false);
      expect(book?.isLinked, isFalse);
      expect(access.actions, ['copy:selected']);
      expect(
        await File(p.join(root.path, book!.id, 'source.epub')).readAsBytes(),
        await original.readAsBytes(),
      );
      await library.deleteBook(book.id, deleteOriginal: true);
      expect(await original.exists(), isTrue);
      expect(access.actions, ['copy:selected']);
    },
  );

  test(
    'native staging, verification, denied deletion and grant release are distinct',
    () async {
      final file = await write(_fixture());
      final access = _NativeLinkAccess(file);
      final library = EpubLibrary(
        rootDirectory: () async => root,
        linkedSources: access,
      );
      const link = EpubLink(
        EpubLinkKind.android,
        'content://test/document/book',
      );
      final book = await library.importLink(link, fileName: '链接.epub');
      expect(access.actions, ['stage']);
      final reopened = EpubLibrary(
        rootDirectory: () async => root,
        linkedSources: access,
      );
      await EpubNovelReaderSource(reopened).loadContent(book.id, _volume);
      expect(access.actions, ['stage', 'verify']);
      await expectLater(
        reopened.deleteBook(book.id, deleteOriginal: true),
        throwsA(_epubError(EpubError.sourceDeleteDenied)),
      );
      expect((await reopened.listBooks()).single.id, book.id);
      expect(await file.exists(), isTrue);
      await reopened.deleteBook(book.id);
      expect(access.actions, ['stage', 'verify', 'delete', 'release']);
      expect(await file.exists(), isTrue);
      expect(await reopened.listBooks(), isEmpty);
    },
  );

  test(
    'system handoffs import queued files and open the latest valid EPUB',
    () async {
      const channel = MethodChannel('test/epub_source');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final first = await write(_fixture());
      final second = await write(
        _fixture(opf: _opf(metadata: '<dc:title>后打开的书</dc:title>')),
      );
      final queued = Queue<File?>.of([null, first]);
      final imported = <EpubBook>[];
      final opened = <EpubBook>[];
      final errors = <Object>[];
      final warmOpened = Completer<void>();
      final incoming = EpubIncomingDocuments(
        channel: channel,
        library: library,
        onImported: imported.add,
        onOpened: (book) {
          opened.add(book);
          if (opened.length == 2) warmOpened.complete();
        },
        onError: (error, _) => errors.add(error),
      );
      addTearDown(incoming.dispose);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'incomingCount') return queued.length;
        expect(call.method, 'stageIncoming');
        final file = queued.removeFirst();
        if (file == null) throw PlatformException(code: 'source_unavailable');
        final Object? arguments = call.arguments;
        if (arguments case {
          'path': final String path,
          'limit': final int limit,
        }) {
          expect(p.basename(path), 'source.epub');
          expect(p.dirname(p.dirname(path)), root.path);
          expect(limit, 128 * 1024 * 1024);
          await file.copy(path);
          return p.basename(file.path);
        }
        fail('Invalid stageIncoming arguments');
      });
      await incoming.start();
      expect(errors, [
        isA<EpubException>().having(
          (e) => e.error,
          'error',
          EpubError.sourceUnavailable,
        ),
      ]);
      expect(opened.map((b) => b.title), ['合成 EPUB']);
      queued.add(second);
      await messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('incomingAvailable'),
        ),
        null,
      );
      await warmOpened.future.timeout(const Duration(seconds: 5));
      expect(opened.map((b) => b.title), ['合成 EPUB', '后打开的书']);
      expect(imported, opened);
      expect(queued, isEmpty);
      expect(await first.exists(), isTrue);
      expect(await second.exists(), isTrue);
      expect(await library.listBooks(), hasLength(2));
      for (final book in opened) {
        expect(book.isLinked, isFalse);
        expect(
          await File(p.join(root.path, book.id, 'source.epub')).exists(),
          isTrue,
        );
      }
    },
  );

  test(
    'EPUB 3 nav, UTF-16 emphasis, exact image/fragment slots and out-of-spine notes',
    () async {
      final book = await import(_fixture());
      final content = (await source.loadContent(book.id, _volume))!;
      final entries = content.entries;
      expect(entries.map((entry) => entry.entryIndex), [0, 1, 2]);
      expect(entries.map((entry) => entry.showTitle), everyElement(false));
      expect(entries[0].paragraphs, ['前章', '按 spine 排序']);
      final chapter = entries[1];
      expect(chapter.paragraphs, [
        '原书章名',
        '甲 😀强调 注',
        '图前',
        '',
        '图后',
        '跨章 看图 站外',
        '\u00a0实体 — &',
        '越界坏地址',
      ]);
      expect(chapter.richParagraphs[0]!.heading, isTrue);
      final image = chapter.richParagraphs[3]!;
      expect(image.imageAlt, '画');
      expect(image.imageAspectRatio, 1);
      expect(
        await source.loadImageBytes(book.id, _volume, image.imagePath!),
        _png,
      );
      expect(chapter.richParagraphs[7], isNull);

      final runs = chapter.richParagraphs[1]!.runs;
      expect(
        runs.map((run) => chapter.paragraphs[1].substring(run.start, run.end)),
        ['😀', '强调', '注'],
      );
      expect(runs.map((run) => (run.bold, run.italic)), [
        (true, false),
        (true, true),
        (false, false),
      ]);
      expect((runs[0].start, runs[0].end), (2, 4));
      expect(
        (runs.last.target!.entryIndex, runs.last.target!.paragraphIndex),
        (2, 1),
      );
      expect(entries[2].paragraphs, ['附录开头', '注释 返回']);
      final back = entries[2].richParagraphs[1]!.runs.single.target!;
      expect((back.entryIndex, back.paragraphIndex), (1, 1));
      final links = chapter.richParagraphs[5]!.runs
          .map((run) => run.target!)
          .toList();
      expect(links.map((link) => (link.entryIndex, link.paragraphIndex)), [
        (0, 0),
        (1, 3),
      ]);
      expect(
        content.detail.toc!.map(
          (item) => (
            item.title,
            item.depth,
            item.target.entryIndex,
            item.target.paragraphIndex,
          ),
        ),
        [('第一节', 0, 0, 0), ('第二节', 1, 1, 1), ('插画', 2, 1, 3)],
      );
    },
  );

  test(
    'preserves unlinked nav group labels and explicit spine order',
    () async {
      final book = await import(
        _fixture(
          opf: _opf(
            spine: '<itemref idref="two" linear="no"/><itemref idref="one"/>',
          ),
          extra: {
            'OPS/Nav/toc.xhtml': _html('''
<nav ops:type="toc"><ol><li><span>卷一</span><ol>
<li><a href="../Text/one.xhtml#missing">失效目标</a></li>
<li><a href="../Text/one.xhtml#first">本节</a></li>
</ol></li></ol></nav>'''),
          },
        ),
      );
      final content = (await source.loadContent(book.id, _volume))!;
      expect(content.entries.first.paragraphs.first, '前章');
      expect(
        content.detail.toc!.map(
          (item) => (
            item.title,
            item.depth,
            item.target.entryIndex,
            item.target.paragraphIndex,
          ),
        ),
        [('卷一', 0, 1, 1), ('本节', 1, 1, 1)],
      );
    },
  );

  test('unreachable nav falls back only to distinct spine chapters', () async {
    final book = await import(
      _fixture(
        opf: _opf(
          spine: '<itemref idref="one" linear="no"/><itemref idref="one"/>',
        ),
        extra: {
          'OPS/Nav/toc.xhtml': _html(
            '''
<nav ops:type="toc"><ol><li><a href="../Text/one.xhtml#absent">失效</a></li></ol></nav>''',
          ),
        },
      ),
    );
    final detail = await source.loadVolumeDetail(book.id, _volume);
    expect(detail.volume.contents.map((entry) => entry.name), [
      '原书章名',
      '后备章名',
      '前章',
    ]);
    final row = detail.toc!.single;
    expect(row.title, '原书章名');
    expect(
      (row.depth, row.target.entryIndex, row.target.paragraphIndex),
      (0, 0, 0),
    );
    final layout = (await source.loadOriginalLayout(
      book.id,
      allowLegacy: false,
    ))!;
    expect(List.generate(layout.length, layout.isLinear), [true, false, false]);
  });

  test(
    'nav-only chapters keep the first shallowest label and linked notes',
    () async {
      final book = await import(
        _fixture(
          opf: _opf(spine: '<itemref idref="two"/>'),
          extra: {
            'OPS/Nav/toc.xhtml': _html('''
<nav ops:type="toc"><ol>
<li><span>卷一</span><ol><li><a href="../Text/one.xhtml#picture">插画</a></li></ol></li>
<li><a href="../Text/one.xhtml#first">本章</a></li>
<li><a href="../Text/one.xhtml">同级别名</a></li>
</ol></nav>'''),
          },
        ),
      );
      final content = (await source.loadContent(book.id, _volume))!;
      expect(content.detail.volume.contents.map((entry) => entry.name), [
        '前章',
        '本章',
        '后备章名',
      ]);
      expect(
        content.detail.toc!.map(
          (item) => (item.title, item.target.paragraphIndex),
        ),
        [('卷一', 3), ('插画', 3), ('本章', 1), ('同级别名', 0)],
      );
      final note = content.entries[1].richParagraphs[1]!.runs.last.target!;
      expect((note.entryIndex, note.paragraphIndex), (2, 1));
    },
  );

  test(
    'EPUB 2 NCX, inert legacy doctype, metadata fallback and cover guide wrappers',
    () async {
      final book = await import(
        _fixture(
          opf: _opf(
            version: '2.0',
            metadata: '',
            manifest: _manif
                .replaceAll(RegExp(r'<item id="nav"[^>]+>'), '')
                .replaceAll(' properties="cover-image"', ''),
            guide:
                '<guide><reference type="cover" href="Images/wrapper.svg"/></guide>',
          ),
        ),
        name: r'C:\fakepath\回退.EPUB',
      );
      expect(book.title, '回退');
      expect(book.author, isEmpty);
      final detail = await source.loadVolumeDetail(book.id, _volume);
      expect(
        detail.toc!.map(
          (item) => (item.title, item.depth, item.target.paragraphIndex),
        ),
        [('第一章', 0, 1), ('画', 1, 3)],
      );
      expect(await (await library.coverFile(book.id))!.readAsBytes(), _png);
    },
  );

  test('stores publishers and plain-text descriptions across reopen', () async {
    final file = await write(
      _fixture(
        opf: _opf(
          metadata: '''
<dc:title>带元数据的书</dc:title>
<dc:publisher>  甲出版社  </dc:publisher>
<bib:publisher xmlns:bib="http://purl.org/dc/elements/1.1/">乙出版社</bib:publisher>
<dc:publisher>甲出版社</dc:publisher>
<dc:description>   </dc:description>
<dc:description><p>第一段 <strong>强调</strong> &amp; 内容。</p><p>第二段<br/>下一行。</p><script>隐藏脚本</script></dc:description>
<dc:description>不应替换首个有效简介</dc:description>''',
        ),
      ),
    );
    final book = await library.importFile(file.path, fileName: '元数据.epub');
    const description = '第一段 强调 & 内容。\n\n第二段\n下一行。';
    expect(book.publisher, '甲出版社、乙出版社');
    expect(book.description, description);
    final directory = p.join(root.path, book.id);
    final record = jsonDecode(
      await File(p.join(directory, 'book.json')).readAsString(),
    );
    expect(record['publisher'], book.publisher);
    expect(record['description'], description);
    final duplicate = await library.importFile(file.path, fileName: '改名.epub');
    expect(duplicate.publisher, book.publisher);
    expect(duplicate.description, description);
    await File(p.join(directory, 'source.epub')).delete();
    await File(p.join(directory, 'content.json')).delete();
    final reopened = EpubLibrary(rootDirectory: () async => root);
    final listed = (await reopened.listBooks()).single;
    expect(listed.publisher, book.publisher);
    expect(listed.description, description);
    expect(await File(p.join(directory, 'series_v1.json')).exists(), isFalse);
  });

  test(
    'reduces escaped HTML and CDATA descriptions without loading content',
    () async {
      for (final (markup, expected) in [
        (
          '&lt;p&gt;甲&amp;amp;乙&lt;/p&gt;&lt;p&gt;下一段&lt;br&gt;换行&lt;/p&gt;'
              '&lt;script&gt;隐藏脚本&lt;/script&gt;',
          '甲&乙\n\n下一段\n换行',
        ),
        (
          '<![CDATA[<p>甲&nbsp;乙</p><!-- comment --><style>隐藏样式</style><p>下一段</p>]]>',
          '甲 乙\n\n下一段',
        ),
        ('数学：1 &lt; 2，3 &gt; 2。', '数学：1 < 2，3 > 2。'),
      ]) {
        final book = await import(
          _fixture(
            opf: _opf(metadata: '<dc:description>$markup</dc:description>'),
          ),
        );
        expect(book.description, expected, reason: markup);
        expect(book.publisher, isNull);
      }
    },
  );

  test(
    'persists absence and bounds optional metadata without splitting emoji',
    () async {
      final absent = await import(_fixture());
      final absentPath = p.join(root.path, absent.id);
      final record = jsonDecode(
        await File(p.join(absentPath, 'book.json')).readAsString(),
      );
      expect(record, containsPair('publisher', null));
      expect(record, containsPair('description', null));
      await File(p.join(absentPath, 'source.epub')).delete();
      expect((await library.listBooks()).single.description, isNull);

      final long = await import(
        _fixture(
          opf: _opf(
            metadata:
                '<dc:publisher>${'社' * 600}</dc:publisher>'
                '<dc:description>${'😀' * 4200}</dc:description>',
          ),
        ),
      );
      expect(long.publisher!.runes.length, 512);
      expect(long.description!.runes.length, 4096);
      expect(long.description, endsWith('…'));
      expect(long.description, isNot(contains('�')));
      final reopened = EpubLibrary(rootDirectory: () async => root);
      final listed = (await reopened.listBooks()).singleWhere(
        (book) => book.id == long.id,
      );
      expect(listed.description, long.description);
    },
  );

  test('stores publication date precision without shifting timezone', () async {
    for (final (raw, expected) in [
      (' 1998 ', '1998'),
      ('2005-07', '2005-07'),
      ('2000-02-29', '2000-02-29'),
      ('2024-03-01T00:15:32.27+09:00', '2024-03-01'),
      ('2024-12-31T23:59:00-05:00', '2024-12-31'),
    ]) {
      final file = await write(
        _fixture(
          opf: _opf(
            metadata:
                '<bib:date xmlns:bib="http://purl.org/dc/elements/1.1/">'
                '$raw</bib:date>',
          ),
        ),
      );
      final book = await library.importFile(file.path, fileName: '书.epub');
      expect(book.publicationDate, expected, reason: raw);
      final directory = p.join(root.path, book.id);
      final record = jsonDecode(
        await File(p.join(directory, 'book.json')).readAsString(),
      );
      expect(record['publicationDate'], expected);
      final duplicate = await library.importFile(
        file.path,
        fileName: '改名.epub',
      );
      expect(duplicate.id, book.id);
      expect(duplicate.publicationDate, expected);
      final reopened = EpubLibrary(rootDirectory: () async => root);
      final listed = (await reopened.listBooks()).singleWhere(
        (entry) => entry.id == book.id,
      );
      expect(listed.publicationDate, expected);
      expect(await File(p.join(directory, 'series_v1.json')).exists(), isFalse);
    }
  });

  test(
    'EPUB 2 prefers valid publication events over unqualified dates',
    () async {
      const dates = '''
<dc:date opf:event="creation">1990</dc:date>
<dc:date opf:event="modification">2025-03-20</dc:date>
<dc:date opf:event="publication">2001-02-29</dc:date>
<dc:date>2002-03</dc:date>
''';
      final explicit = await import(
        _fixture(
          opf: _opf(
            version: '2.0',
            metadata:
                '$dates<dc:date xmlns:pkg="http://www.idpf.org/2007/opf" '
                'pkg:event="publication">2003-04-01</dc:date>',
          ),
        ),
      );
      final fallback = await import(
        _fixture(
          opf: _opf(version: '2.0', metadata: dates),
        ),
      );
      expect(explicit.publicationDate, '2003-04-01');
      expect(fallback.publicationDate, '2002-03');
    },
  );

  test('ignores unusable dates and persists explicit absence', () async {
    for (final (version, metadata) in [
      ('3.0', '<dc:date>1900-02-29</dc:date>'),
      ('3.0', '<dc:date>2024-13</dc:date>'),
      ('3.0', '<dc:date>2024-04-31</dc:date>'),
      ('3.0', '<dc:date>2024-04-09T25:00:00Z</dc:date>'),
      ('3.0', '<dc:date>2024-04-09 arbitrary text</dc:date>'),
      ('3.0', '<dc:date>2024-<span>04</span></dc:date>'),
      ('3.0', '<date>2003</date><dc:date xmlns:dc="urn:not-dc">2004</dc:date>'),
      ('3.0', '<meta property="dcterms:modified">2025-05-01T11:00:00Z</meta>'),
      (
        '2.0',
        '<dc:date opf:event="creation">2013</dc:date>'
            '<dc:date event="modification">2024-05-06</dc:date>',
      ),
    ]) {
      final book = await import(
        _fixture(
          opf: _opf(version: version, metadata: metadata),
        ),
      );
      expect(book.publicationDate, isNull, reason: metadata);
      final record = jsonDecode(
        await File(p.join(root.path, book.id, 'book.json')).readAsString(),
      );
      expect(record, containsPair('publicationDate', null));
    }
  });

  test('tolerates repeated EPUB 3 dates in document order', () async {
    final book = await import(
      _fixture(
        opf: _opf(
          metadata:
              '<dc:date>invalid</dc:date><dc:date>2015</dc:date>'
              '<dc:date>2016-09</dc:date>',
        ),
      ),
    );
    expect(book.publicationDate, '2015');
  });

  test(
    'retains exact raw identity for same metadata when ZIP bytes differ',
    () async {
      final a = await import(_fixture());
      final b = await import(_fixture(extra: {'OPS/unused.txt': '第二个文件'}));
      expect(a.title, b.title);
      expect(a.id, isNot(b.id));
      expect(await library.listBooks(), hasLength(2));
    },
  );

  test(
    'groups separately imported volumes with mixed metadata after reopen',
    () async {
      const creator = '<dc:creator>山田学</dc:creator>';
      Future<EpubBook> volume(String title, {String meta = '', String? name}) =>
          import(
            _fixture(
              opf: _opf(
                version: '2.0',
                metadata: '<dc:title>$title</dc:title>$creator$meta',
              ),
            ),
            name: name ?? '$title.epub',
          );

      final special = await volume('星间旅记 SS');
      final standalone = await volume('深海日志【Web版】');
      final twelve = await volume(
        '星间旅记 12',
        meta: '<dc:creator>山田學</dc:creator>',
      );
      final eight = await volume(
        '星间旅记 8',
        meta: '''
<meta name="calibre:series" content="星间旅记"/>
<meta name="calibre:series_index" content="8.0"/>''',
      );
      expect(eight.seriesTitle, '星间旅记');
      expect(eight.seriesPosition, 8);
      expect(twelve.seriesTitle, isNull);
      expect(twelve.volumeNumber, 12);
      expect(special.isSeriesSpecial, isTrue);
      expect(standalone.isSeriesSpecial, isFalse);

      final books = await EpubLibrary(
        rootDirectory: () async => root,
      ).listBooks();
      final groups = groupEpubBooks(books);
      expect(groups, hasLength(2));
      final series = groups.singleWhere((group) => group.title == '星间旅记');
      expect(series.books.map((book) => book.id), [
        eight.id,
        twelve.id,
        special.id,
      ]);
      expect(series.books.map((book) => book.volumeNumber), [8, 12, null]);
      expect(
        groups
            .singleWhere((group) => group.title == standalone.title)
            .books
            .single
            .id,
        standalone.id,
      );
      expect(
        groupEpubBooks(books.reversed.toList()).map((group) => group.key),
        groups.map((group) => group.key),
      );
    },
  );

  test(
    'EPUB 3 collection refinements outweigh Calibre and keep real decimal positions',
    () async {
      String metadata(String position) =>
          '''
<dc:title>远方列车</dc:title><dc:creator>作者</dc:creator>
<meta id="box" property="belongs-to-collection">跨作品精选</meta>
<meta refines="#box" property="collection-type">set</meta>
<meta refines="#box" property="group-position">1</meta>
<meta refines="#series" property="group-position">$position</meta>
<meta refines="#series" property="collection-type">series</meta>
<meta refines="#series" property="dcterms:identifier">urn:test:rail</meta>
<meta id="series" property="belongs-to-collection">远方列车</meta>
<meta refines="#other" property="group-position">999</meta>
<meta name="calibre:series" content="冲突系列"/>
<meta name="calibre:series_index" content="99"/>''';
      final later = await import(_fixture(opf: _opf(metadata: metadata('10'))));
      final early = await import(
        _fixture(opf: _opf(metadata: metadata('2.5'))),
      );
      final unknown = await import(
        _fixture(opf: _opf(metadata: metadata('2.2.1'))),
      );
      final supplemental = await import(
        _fixture(
          opf: _opf(
            metadata: metadata(
              '',
            ).replaceFirst('远方列车</dc:title>', '单卷副题</dc:title>'),
          ),
        ),
        name: '远方列车【３】.epub',
      );
      expect(early.seriesTitle, '远方列车');
      expect(early.seriesIdentifier, 'urn:test:rail');
      expect(early.volumeNumber, 2.5);
      expect(unknown.seriesPosition, isNull);
      expect(unknown.isSeriesSpecial, isFalse);
      expect(supplemental.seriesPosition, isNull);
      expect(supplemental.volumeNumber, 3);
      final group = groupEpubBooks(await library.listBooks()).single;
      expect(group.books.map((book) => book.id), [
        early.id,
        supplemental.id,
        later.id,
        unknown.id,
      ]);
    },
  );

  test(
    'ignores missing type and dangling refinements, accepting valid legacy series',
    () async {
      final book = await import(
        _fixture(
          opf: _opf(
            metadata: '''
<dc:title>日暮</dc:title>
<meta property="belongs-to-collection" id="collection">选集</meta>
<meta property="collection-type" refines="#different">series</meta>
<meta property="group-position" refines="#collection">13</meta>
<meta name="calibre:series" content="日暮集"/>
<meta name="calibre:series_index" content="NaN"/>''',
          ),
        ),
      );
      expect(book.seriesTitle, '日暮集');
      expect(book.volumeNumber, isNull);
    },
  );

  test(
    'title takes precedence, filename fills explicit suffixes, and subtitles stay independent',
    () async {
      final first = await import(
        _fixture(
          opf: _opf(
            metadata: '<dc:title>雾岛：回音</dc:title><dc:creator>作者</dc:creator>',
          ),
        ),
        name: r'C:\fakepath\雾岛:回音【１】 (作者) (example.invalid).EPUB',
      );
      final second = await import(
        _fixture(
          opf: _opf(
            metadata:
                '<dc:title>雾岛 : 回音 第二卷</dc:title><dc:creator>作者</dc:creator>',
          ),
        ),
        name: '雾岛【９】.epub',
      );
      final unrelated = await import(
        _fixture(
          opf: _opf(
            metadata: '<dc:title>雾岛：长夜</dc:title><dc:creator>作者</dc:creator>',
          ),
        ),
        name: '雾岛【３】.epub',
      );
      final edition = await import(
        _fixture(
          opf: _opf(
            metadata:
                '<dc:title>雾岛：回音【Web版】</dc:title><dc:creator>作者</dc:creator>',
          ),
        ),
      );
      final groups = groupEpubBooks(await library.listBooks());
      expect(first.fileName, '雾岛:回音【１】 (作者) (example.invalid).EPUB');
      expect(groups, hasLength(3));
      final grouped = groups.singleWhere((group) => group.books.length == 2);
      expect(grouped.books.map((book) => book.id), [first.id, second.id]);
      expect(grouped.books.map((book) => book.volumeNumber), [1, 2]);
      expect(
        groups
            .where((group) => group.books.length == 1)
            .map((group) => group.books.single.id),
        unorderedEquals([unrelated.id, edition.id]),
      );
    },
  );

  test('does not merge conflicting authors or collection identifiers', () {
    const a = EpubBook(id: 'a', title: '同名 1', author: '甲');
    const b = EpubBook(id: 'b', title: '同名 2', author: '乙');
    const common = EpubBook(id: 'coauthor', title: '同名 3', author: '甲、乙');
    const unknown = EpubBook(id: 'unknown', title: '同名 SS');
    expect(groupEpubBooks([a, b, unknown, common]), hasLength(4));
    expect(groupEpubBooks([a, unknown]), hasLength(1));
    const explicitA = EpubBook(
      id: 'explicit-a',
      title: '同名',
      author: '甲',
      seriesTitle: '同名',
      seriesIdentifier: 'urn:test:a',
    );
    const explicitB = EpubBook(
      id: 'explicit-b',
      title: '同名',
      author: '甲',
      seriesTitle: '同名',
      seriesIdentifier: 'urn:test:b',
    );
    expect(groupEpubBooks([explicitA, explicitB, a]), hasLength(3));
    expect(groupEpubBooks([explicitA, a]), hasLength(1));
  });

  test(
    'recovers legacy series and dates without reading body or rewriting book files',
    () async {
      final book = await import(
        _fixture(
          opf: _opf(
            metadata: '''
<dc:title>旧卷</dc:title>
<dc:date>2001-02</dc:date>
<meta name="calibre:series" content="旧有系列"/>
<meta name="calibre:series_index" content="2"/>''',
          ),
        ),
      );
      final noSeries = await import(_fixture());
      Future<File> makeLegacy(EpubBook book) async {
        final stored = p.join(root.path, book.id);
        final sidecar = File(p.join(stored, 'book.json'));
        final legacy = jsonDecode(await sidecar.readAsString());
        expect(legacy, isA<Map>());
        legacy.remove('fileName');
        legacy.remove('series');
        legacy.remove('publicationDate');
        legacy.remove('publisher');
        legacy.remove('description');
        legacy['untouched'] = 'legacy';
        await sidecar.writeAsString(jsonEncode(legacy));
        await File(p.join(stored, 'content.json')).delete();
        return sidecar;
      }

      final old = await makeLegacy(book);
      final noSeriesOld = await makeLegacy(noSeries);
      final oldBytes = await old.readAsBytes();
      final oldOriginal = File(p.join(old.parent.path, 'source.epub'));
      final originalBytes = await oldOriginal.readAsBytes();
      // Damage a chapter's ZIP local header without changing the file length.
      // The metadata-only probe must not validate the chapter or rehash it.
      final zip = ZipDecoder()..decodeBytes(originalBytes);
      final chapter = zip.directory.fileHeaders.firstWhere(
        (entry) => entry.filename == 'OPS/Text/one.xhtml',
      );
      final damaged = originalBytes.toList();
      damaged[chapter.localHeaderOffset] ^= 1;
      await oldOriginal.writeAsBytes(damaged);
      final reopened = EpubLibrary(rootDirectory: () async => root);
      final lists = await Future.wait([
        reopened.listBooks(),
        reopened.listBooks(),
      ]);
      EpubBook lookup(List<EpubBook> books) =>
          books.singleWhere((entry) => entry.id == book.id);
      for (final books in lists) {
        expect(lookup(books).seriesTitle, '旧有系列');
        expect(lookup(books).volumeNumber, 2);
        expect(lookup(books).publicationDate, '2001-02');
      }
      expect(await old.readAsBytes(), oldBytes);
      expect(await oldOriginal.readAsBytes(), damaged);
      final noSeriesCache = File(
        p.join(noSeriesOld.parent.path, 'series_v1.json'),
      );
      expect(
        jsonDecode(await noSeriesCache.readAsString()),
        containsPair('publicationDate', null),
      );

      // Both date results survive reopen without touching the source copies.
      final cache = File(p.join(old.parent.path, 'series_v1.json'));
      final cacheTime = DateTime.utc(2000);
      await noSeriesCache.setLastModified(cacheTime);
      await oldOriginal.delete();
      await File(p.join(noSeriesOld.parent.path, 'source.epub')).delete();
      final cold = EpubLibrary(rootDirectory: () async => root);
      final coldBooks = await cold.listBooks();
      expect(lookup(coldBooks).volumeNumber, 2);
      expect(lookup(coldBooks).publicationDate, '2001-02');
      expect(
        coldBooks
            .singleWhere((entry) => entry.id == noSeries.id)
            .publicationDate,
        isNull,
      );
      expect(
        (await noSeriesCache.lastModified()).isAtSameMomentAs(cacheTime),
        isTrue,
      );

      // A damaged cache can be rebuilt without rewriting the original record.
      await cache.writeAsString('{ malformed');
      final uncached = lookup(await cold.listBooks());
      expect(uncached.seriesTitle, isNull);
      expect(uncached.publicationDate, isNull);
      await oldOriginal.writeAsBytes(originalBytes);
      final rebuilt = lookup(await cold.listBooks());
      expect(rebuilt.seriesTitle, '旧有系列');
      expect(rebuilt.publicationDate, '2001-02');
      expect(await old.readAsBytes(), oldBytes);
    },
  );

  for (final seriesInRecord in [true, false]) {
    final storage = seriesInRecord ? 'book record' : 'old series cache';
    test('retains $storage series when upgrading an unknown date', () async {
      final book = await import(
        _fixture(
          opf: _opf(
            metadata: '''
<dc:title>旧卷</dc:title><dc:date>2001-02</dc:date>
<meta name="calibre:series" content="原包系列"/>''',
          ),
        ),
      );
      final directory = p.join(root.path, book.id);
      final record = File(p.join(directory, 'book.json'));
      final raw = jsonDecode(await record.readAsString());
      raw.remove('publicationDate');
      const series = {
        'title': '已保存系列',
        'position': 4.5,
        'identifier': 'urn:test:retained',
      };
      final cache = File(p.join(directory, 'series_v1.json'));
      if (seriesInRecord) {
        raw['series'] = series;
      } else {
        raw.remove('series');
        await cache.writeAsString(
          jsonEncode({'v': 1, 'id': book.id, 'series': series}),
        );
      }
      final recordJson = jsonEncode(raw);
      await record.writeAsString(recordJson);
      final priorCache = seriesInRecord ? null : await cache.readAsString();
      final original = File(p.join(directory, 'source.epub'));
      final bytes = await original.readAsBytes();
      await original.delete();
      final unavailable = (await library.listBooks()).single;
      expect(unavailable.seriesTitle, series['title']);
      expect(unavailable.seriesIdentifier, series['identifier']);
      expect(unavailable.volumeNumber, series['position']);
      expect(unavailable.publicationDate, isNull);
      if (priorCache == null) {
        expect(await cache.exists(), isFalse);
      } else {
        expect(await cache.readAsString(), priorCache);
      }

      await original.writeAsBytes(bytes);
      final migrated = (await library.listBooks()).single;
      expect(migrated.seriesTitle, series['title']);
      expect(migrated.publicationDate, '2001-02');
      expect(jsonDecode(await cache.readAsString()), {
        'v': 1,
        'id': book.id,
        'series': series,
        'publicationDate': '2001-02',
        'publisher': null,
        'description': null,
      });
      expect(await record.readAsString(), recordJson);
      expect(await original.readAsBytes(), bytes);
      await original.delete();
      final cold = EpubLibrary(rootDirectory: () async => root);
      final persisted = (await cold.listBooks()).single;
      expect(persisted.seriesTitle, series['title']);
      expect(persisted.seriesIdentifier, series['identifier']);
      expect(persisted.volumeNumber, series['position']);
      expect(persisted.publicationDate, '2001-02');
    });
  }

  test(
    'upgrades missing description fields from OPF only and caches them once',
    () async {
      for (final withOldCache in [false, true]) {
        final book = await import(
          _fixture(
            opf: _opf(
              metadata:
                  '''
<dc:title>旧元数据 $withOldCache</dc:title><dc:date>2020</dc:date>
<dc:publisher>原包出版社</dc:publisher><dc:description>旧卷简介</dc:description>
<meta name="calibre:series" content="原包系列"/>''',
            ),
          ),
        );
        final directory = p.join(root.path, book.id);
        final record = File(p.join(directory, 'book.json'));
        final raw = jsonDecode(await record.readAsString());
        raw.remove('description');
        if (withOldCache) {
          raw['publisher'] = '保留出版社';
        } else {
          raw.remove('publisher');
        }
        final recordJson = jsonEncode(raw);
        await record.writeAsString(recordJson);
        final cache = File(p.join(directory, 'series_v1.json'));
        if (withOldCache) {
          await cache.writeAsString(
            jsonEncode({
              'v': 1,
              'id': book.id,
              'series': raw['series'],
              'publicationDate': '2020',
            }),
          );
        }
        await File(p.join(directory, 'content.json')).delete();
        final original = File(p.join(directory, 'source.epub'));
        final bytes = await original.readAsBytes();
        final zip = ZipDecoder()..decodeBytes(bytes);
        final chapter = zip.directory.fileHeaders.firstWhere(
          (entry) => entry.filename == 'OPS/Text/one.xhtml',
        );
        final damaged = bytes.toList();
        damaged[chapter.localHeaderOffset] ^= 1;
        await original.writeAsBytes(damaged);
        final recovered = (await library.listBooks()).singleWhere(
          (entry) => entry.id == book.id,
        );
        final publisher = withOldCache ? '保留出版社' : '原包出版社';
        expect(recovered.publisher, publisher);
        expect(recovered.description, '旧卷简介');
        expect(recovered.seriesTitle, '原包系列');
        expect(recovered.publicationDate, '2020');
        expect(await record.readAsString(), recordJson);
        expect(await original.readAsBytes(), damaged);
        expect(
          jsonDecode(await cache.readAsString()),
          containsPair('publisher', publisher),
        );
        expect(
          jsonDecode(await cache.readAsString()),
          containsPair('description', '旧卷简介'),
        );
        final cacheTime = DateTime.utc(2000);
        await cache.setLastModified(cacheTime);
        await original.delete();
        final cold = EpubLibrary(rootDirectory: () async => root);
        final persisted = (await cold.listBooks()).singleWhere(
          (entry) => entry.id == book.id,
        );
        expect(persisted.publisher, publisher);
        expect(persisted.description, '旧卷简介');
        expect(
          (await cache.lastModified()).isAtSameMomentAs(cacheTime),
          isTrue,
        );
      }
    },
  );

  test(
    'recovers legacy metadata on dedupe even when the cache cannot be written',
    () async {
      final book = await import(
        _fixture(
          opf: _opf(
            metadata: '''
<dc:title>旧卷</dc:title><dc:date>2012</dc:date>
<dc:publisher>出版社</dc:publisher><dc:description>简介</dc:description>
<meta name="calibre:series" content="系列"/>''',
          ),
        ),
      );
      final stored = p.join(root.path, book.id);
      final sidecar = File(p.join(stored, 'book.json'));
      final raw = jsonDecode(await sidecar.readAsString());
      raw.remove('series');
      raw.remove('publicationDate');
      raw.remove('publisher');
      raw.remove('description');
      final recordJson = jsonEncode(raw);
      await sidecar.writeAsString(recordJson);
      final cache = Directory(p.join(stored, 'series_v1.json'));
      await cache.create();
      final listed = (await library.listBooks()).single;
      expect(listed.seriesTitle, '系列');
      expect(listed.publicationDate, '2012');
      expect(listed.publisher, '出版社');
      expect(listed.description, '简介');
      expect(await cache.exists(), isTrue);
      final duplicate = await library.importFile(
        (await writeBytes(
          await File(p.join(stored, 'source.epub')).readAsBytes(),
        )).path,
        fileName: '不改变原记录.epub',
      );
      expect(duplicate.id, book.id);
      expect(duplicate.seriesTitle, '系列');
      expect(duplicate.publicationDate, '2012');
      expect(duplicate.publisher, '出版社');
      expect(duplicate.description, '简介');
      expect(await sidecar.readAsString(), recordJson);
      final names = await root
          .list()
          .map((entry) => p.basename(entry.path))
          .toList();
      expect(names.where((name) => name.startsWith('.series-')), isEmpty);
    },
  );

  test('detects broken copies without concealing the deletion entry', () async {
    final original = await write(_fixture());
    final book = await library.importFile(original.path, fileName: '原书.epub');
    final stored = Directory(p.join(root.path, book.id));
    await File(p.join(stored.path, 'content.json')).delete();
    await expectLater(
      library.importFile(original.path, fileName: '同书.epub'),
      throwsA(_epubError(EpubError.corrupted)),
    );
    expect((await library.listBooks()).single.id, book.id);
    await expectLater(
      source.loadContent(book.id, _volume),
      throwsA(_epubError(EpubError.corrupted)),
    );
    await library.deleteBook(book.id);
    expect(
      (await library.importFile(original.path, fileName: '再次.epub')).id,
      book.id,
    );
  });

  test(
    'rejects protected imports and fixed pages without dimensions, ignores valid font obfuscation',
    () async {
      const method = 'http://www.idpf.org/2008/embedding';
      String encryption(String algorithm, String target) =>
          '''
<encryption><EncryptedData><EncryptionMethod Algorithm="$algorithm"/>
<CipherData><CipherReference URI="$target"/></CipherData></EncryptedData></encryption>''';
      final obfuscated = await import(
        _fixture(
          extra: {
            'META-INF/encryption.xml': encryption(
              method,
              'OPS/Fonts/hidden.otf',
            ),
          },
        ),
      );
      expect(obfuscated.title, '合成 EPUB');
      await expectLater(
        import(
          _fixture(
            extra: {
              'META-INF/encryption.xml': encryption(
                method,
                'OPS/Text/one.xhtml',
              ),
            },
          ),
        ),
        throwsA(_epubError(EpubError.drm)),
      );
      await expectLater(
        import(_fixture(extra: {'META-INF/rights.xml': '<rights/>'})),
        throwsA(_epubError(EpubError.drm)),
      );
      await expectLater(
        import(
          _fixture(
            opf: _opf(
              metadata:
                  '<meta property="rendition:layout">pre-paginated</meta>',
            ),
          ),
        ),
        throwsA(_epubError(EpubError.fixedLayout)),
      );
      await expectLater(
        import(
          _fixture(
            opf: _opf(
              spine:
                  '<itemref idref="one" properties="rendition:layout-pre-paginated"/>',
            ),
          ),
        ),
        throwsA(_epubError(EpubError.fixedLayout)),
      );
      await expectLater(
        import(
          _fixture(
            extra: {
              'META-INF/com.apple.ibooks.display-options.xml':
                  '<display_options><platform><option name="fixed-layout">true</option></platform></display_options>',
            },
          ),
        ),
        throwsA(_epubError(EpubError.fixedLayout)),
      );
      expect(
        (await root.list().toList()).map((item) => p.basename(item.path)),
        [obfuscated.id],
      );
    },
  );

  test('derives Kira pages without rewriting an imported mixed EPUB', () async {
    final file = await write(
      _fixture(
        opf: _opf(
          spine: '''
<itemref idref="two"/>
<itemref idref="wrapper" properties="rendition:layout-pre-paginated"/>
<itemref idref="one" properties="rendition:layout-pre-paginated"/>
<itemref idref="foot" properties="rendition:layout-pre-paginated"/>''',
        ),
        extra: {
          'OPS/Images/wrapper.svg': '''
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"
     width="100%" height="100%" viewBox="0 0 640 960">
  <image width="640" height="960" xlink:href="pic%20one.png" aria-label="整页插画"/>
</svg>''',
          'OPS/Text/one.xhtml':
              _html(
                '<p id="first">第一页<strong>文字</strong></p><p>第二段</p>',
              ).replaceFirst(
                '</head>',
                '<meta name="viewport" content="width=640,height=960"/></head>',
              ),
          'OPS/Notes/foot.xhtml':
              _html(
                '<p style="position:absolute;left:120px">保持定位</p>',
              ).replaceFirst(
                '</head>',
                '<meta name="viewport" content="width=640,height=960"/></head>',
              ),
        },
      ),
    );
    final book = await library.importLink(
      EpubLink(EpubLinkKind.file, file.path),
      fileName: 'mixed.epub',
    );
    final path = p.join(root.path, book.id);
    final index = File(p.join(path, 'index.json'));
    final body = File(p.join(path, 'content.json'));
    final originalIndex = await index.readAsBytes();
    final originalBody = await body.readAsBytes();
    final derived = Directory(p.join(path, 'fixed_content_v1'));
    expect(await derived.exists(), isFalse);

    // Two readers may open the same imported volume before its sidecar exists.
    final contents = await Future.wait([
      source.loadContent(book.id, _volume),
      source.loadContent(book.id, _volume),
    ]);
    for (final content in contents) {
      final entries = content!.entries;
      expect(entries.map((e) => e.entryIndex), [0, 1, 2, 3]);
      expect(entries[0].paragraphs.last, '按 spine 排序');
      final illustration = entries[1].richParagraphs[0]!;
      expect(illustration.imageAlt, '整页插画');
      expect(
        await source.loadImageBytes(book.id, _volume, illustration.imagePath!),
        _png,
      );
      expect(entries[2].paragraphs, ['第一页文字', '第二段']);
      expect(entries[2].richParagraphs[0]!.runs.single.bold, isTrue);
      expect(entries[3].paragraphs, ['']);
      expect(content.detail.toc![1].target.paragraphIndex, 0);
    }
    expect(await File(p.join(derived.path, 'pages.json')).exists(), isTrue);
    expect(await index.readAsBytes(), originalIndex);
    expect(await body.readAsBytes(), originalBody);
    expect(await File(p.join(path, 'source.epub')).exists(), isFalse);
    expect(
      (await root.list().toList()).map((entry) => p.basename(entry.path)),
      [book.id],
    );

    await file.writeAsBytes([1, 2, 3]);
    await expectLater(
      source.loadContent(book.id, _volume),
      throwsA(_epubError(EpubError.sourceChanged)),
    );
  });

  test('renders single-page XHTML, SVG and raster in mixed spine order', () async {
    final book = await import(
      _fixture(
        opf:
            _opf(
              metadata:
                  '<meta property="rendition:layout">pre-paginated</meta>',
              spine: '''
<itemref idref="two" properties="rendition:layout-reflowable"/>
<itemref idref="one"/><itemref idref="wrapper" linear="no"/>
<itemref idref="cover"/>''',
            ).replaceFirst(
              '<spine toc="ncx">',
              '<spine toc="ncx" page-progression-direction="rtl">',
            ),
        extra: {
          'OPS/Text/one.xhtml':
              _html(
                '<p id="first" style="position:absolute;left:120px">固定頁</p>',
              ).replaceFirst(
                '</head>',
                '<meta name="viewport" content="width=800, height=1200"/></head>',
              ),
          'OPS/Images/wrapper.svg':
              '<svg viewBox="0 0 640 960"><rect width="640" height="960" fill="red"/></svg>',
        },
      ),
    );
    final layout = (await source.loadOriginalLayout(
      book.id,
      allowLegacy: false,
    ))!;
    expect(layout.hasFixedPages, isTrue);
    expect(layout.rightToLeft, isTrue);
    expect(
      [
        for (var entry = 0; entry < layout.length; entry++)
          layout.isFixed(entry),
      ],
      [false, true, true, true],
    );
    expect(layout.adjacent(0, 1), 1);
    expect(layout.adjacent(1, 1), 3);
    expect(layout.adjacent(3, -1), 1);
    expect(layout.adjacent(3, 1), isNull);
    final content = (await source.loadContent(book.id, _volume))!;
    expect(content.entries[1].paragraphs, ['']);
    expect(content.detail.toc!.first.target.entryIndex, 0);
    expect(content.detail.toc![1].target.paragraphIndex, 0);
    final intro = await source.loadOriginalDocument(book.id, layout, 0);
    expect(intro.size, isNull);
    expect(intro.html, contains('data-kira-p="1">按 spine 排序'));
    final page = await source.loadOriginalDocument(book.id, layout, 1);
    expect(page.size, (width: 800.0, height: 1200.0));
    expect(page.html, contains('position:absolute;left:120px'));
    final svg = await source.loadOriginalDocument(book.id, layout, 2);
    expect(svg.size, (width: 640.0, height: 960.0));
    expect(svg.html, contains('<rect'));
    final raster = await source.loadOriginalDocument(book.id, layout, 3);
    expect(raster.size, (width: 1.0, height: 1.0));
    expect(raster.html, contains('data:image/png;base64,'));
  });

  test(
    'original layout preserves styles and paragraph slots without active content',
    () async {
      final book = await import(
        _fixture(
          opf: _opf(
            manifest:
                '$_manif'
                '<item id="css" href="Style/main.css" media-type="text/css"/>'
                '<item id="css2" href="Style/nested.css" media-type="text/css"/>',
          ),
          extra: {
            'OPS/Text/one.xhtml':
                _html(
                  '''
<h1>章名</h1><p id="first" onclick="not-for-the-reader">甲<strong>乙</strong></p>
<p>圖前<img src="../Images/pic%20one.png" alt="圖"/>圖後</p>
<p><a href="../Notes/foot.xhtml#%E6%B3%A8">註</a><a href="https://example.invalid/">網頁</a></p>
<iframe src="https://example.invalid/frame"/><script>not-for-the-reader</script>
<img src="file:///not-in-book.png" srcset="https://example.invalid/set.png"/>
<svg viewBox="0 0 1 1"><foreignObject/><image href="../Images/pic%20one.png"/></svg>''',
                ).replaceFirst(
                  '</head>',
                  '<base href="https://example.invalid/base"/>'
                      '<meta http-equiv="refresh" content="0;url=https://example.invalid/refresh"/>'
                      '<link rel="stylesheet" href="../Style/main.css"/></head>',
                ),
            'OPS/Style/main.css': '''
@import 'nested.css';
body { color: #123456; background: url(../Images/pic%20one.png); }
@font-face { font-family: book; src: url('../Fonts/hidden.otf'); }
h1 { background-image: url(https://example.invalid/banner); }''',
            'OPS/Style/nested.css': 'strong { letter-spacing: .1em; }',
            'OPS/Fonts/hidden.otf': [0x4f, 0x54, 0x54, 0x4f, 1],
          },
        ),
      );
      final layout = (await source.loadOriginalLayout(
        book.id,
        allowLegacy: false,
      ))!;
      expect(layout.hasFixedPages, isFalse);
      final original = await source.loadOriginalDocument(book.id, layout, 1);
      expect(original.html, contains("script-src 'none'"));
      expect(original.html, contains('color: #123456'));
      expect(original.html, contains('data:text/css;charset=utf-8;base64,'));
      expect(original.html, contains('data:font/otf;base64,'));
      expect(original.html, contains('data:image/png;base64,'));
      expect(original.html, contains('id="first" data-kira-p="1"'));
      expect(original.html, contains('data-kira-p="4"'));
      expect(original.links.single.entryIndex, 2);
      expect(original.links.single.paragraphIndex, 1);
      for (final text in [
        'example.invalid',
        'file://',
        'not-for-the-reader',
        'foreignObject',
        '<iframe',
        '<script',
      ]) {
        expect(original.html, isNot(contains(text)));
      }
    },
  );

  test(
    'legacy linked book opens original styles without rewriting or publishing a copy',
    () async {
      final file = await write(_fixture());
      final book = await library.importLink(
        EpubLink(EpubLinkKind.file, file.path),
        fileName: 'legacy.epub',
      );
      final path = p.join(root.path, book.id);
      final indexFile = File(p.join(path, 'index.json'));
      final index = jsonDecode(await indexFile.readAsString());
      index.remove('original');
      final legacy = jsonEncode(index);
      await indexFile.writeAsString(legacy);
      expect(
        await source.loadOriginalLayout(book.id, allowLegacy: false),
        isNull,
      );
      final layout = (await source.loadOriginalLayout(
        book.id,
        allowLegacy: true,
      ))!;
      final original = await source.loadOriginalDocument(book.id, layout, 1);
      expect(original.html, contains('data-kira-p="1"'));
      expect(await indexFile.readAsString(), legacy);
      expect(await File(p.join(path, 'source.epub')).exists(), isFalse);
      expect((await root.list().toList()).length, 1);
      await file.writeAsBytes([1, 2, 3]);
      await expectLater(
        source.loadOriginalDocument(book.id, layout, 1),
        throwsA(_epubError(EpubError.sourceChanged)),
      );
    },
  );

  test(
    'bounds source, ZIP expansion, XML depth, rejects damage and rolls stage back after asset writes',
    () async {
      final huge = await writeBytes([]);
      final handle = await huge.open(mode: FileMode.write);
      try {
        await handle.truncate(128 * 1024 * 1024 + 1);
      } finally {
        await handle.close();
      }
      await expectLater(
        library.importFile(huge.path, fileName: '大.epub'),
        throwsA(_epubError(EpubError.tooLarge)),
      );
      await expectLater(
        import(
          _fixture(
            extra: {
              'OPS/Text/one.xhtml': _html(
                '<p>${'10164' * (4 * 1024 * 1024)}</p>',
              ),
            },
          ),
        ),
        throwsA(_epubError(EpubError.tooLarge)),
      );
      await expectLater(
        import(
          _fixture(
            extra: {
              'OPS/Text/one.xhtml': _html('${'<div>' * 100}长${'</div>' * 100}'),
            },
          ),
        ),
        throwsA(_epubError(EpubError.tooLarge)),
      );
      await expectLater(
        import(_fixture(extra: {'OPS/Nav/toc.xhtml': '<html>未闭合'})),
        throwsA(_epubError(EpubError.corrupted)),
      );
      await expectLater(
        import(_fixture(extra: {'../outside.txt': '越界数据'})),
        throwsA(_epubError(EpubError.corrupted)),
      );
      await expectLater(
        import(
          _fixture(
            extra: {
              'OPS/Text/one.xhtml':
                  '<!DOCTYPE html [<!ENTITY a "private">]>${_html('<p>&a;</p>')}',
            },
          ),
        ),
        throwsA(_epubError(EpubError.corrupted)),
      );
      final damaged = _zip(_fixture()).toList();
      damaged.removeRange(damaged.length - 12, damaged.length);
      await expectLater(
        library.importFile(
          (await writeBytes(damaged)).path,
          fileName: '损坏.epub',
        ),
        throwsA(_epubError(EpubError.corrupted)),
      );
      expect(await root.list().toList(), isEmpty);
      expect(await File(p.join(sandbox.path, 'outside.txt')).exists(), isFalse);
    },
  );

  test(
    'validates consumed entry checksums and does not expose book contents in exceptions',
    () async {
      final bytes = Uint8List.fromList(_zip(_fixture()));
      final zip = ZipDecoder()..decodeBytes(bytes);
      final header = zip.directory.fileHeaders.firstWhere(
        (entry) => entry.filename == 'OPS/Text/one.xhtml',
      );
      final local = header.localHeaderOffset;
      final raw = ByteData.sublistView(bytes);
      final start =
          local +
          30 +
          raw.getUint16(local + 26, Endian.little) +
          raw.getUint16(local + 28, Endian.little);
      bytes[start + header.compressedSize ~/ 2] ^= 1;
      final file = await writeBytes(bytes);
      await expectLater(
        library.importFile(file.path, fileName: 'private.epub'),
        throwsA(
          allOf(
            _epubError(EpubError.corrupted),
            predicate(
              (error) =>
                  !error.toString().contains('private') &&
                  !error.toString().contains('强调'),
            ),
          ),
        ),
      );
    },
  );
}
