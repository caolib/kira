part of 'epub_library.dart';

const _epubNamespace = 'http://www.idpf.org/2007/ops';
const _headings = {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'};
final _markupSpace = RegExp(r'[ \t\r\n\f]+');

_ParsedEpub _parsePackage(
  String original,
  Directory stage,
  String id,
  String name,
) {
  final archive = _EpubArchive(original);
  try {
    return _EpubPackage(archive, stage).read(id, name);
  } finally {
    archive.close();
  }
}

(String, XmlElement) _readPackageDocument(_EpubArchive archive) {
  final container = archive.xml('META-INF/container.xml');
  final roots = _child(container, 'rootfiles');
  if (container.name.local != 'container' || roots == null) throw _corrupted;
  final opf = _children(roots, 'rootfile')
      .where(
        (element) =>
            element.getAttribute('media-type') ==
            'application/oebps-package+xml',
      )
      .firstOrNull;
  final path = _resolveLink('', opf?.getAttribute('full-path'))?.path;
  if (path == null) throw _corrupted;
  final package = archive.xml(path);
  final version = package.getAttribute('version')?.split('.').first;
  if (package.name.local != 'package' || (version != '2' && version != '3')) {
    throw _corrupted;
  }
  return (path, package);
}

typedef _ParsedEpub = ({
  String title,
  String author,
  _PackageMetadata metadata,
  String? cover,
  List<_Chapter> chapters,
  List<NovelReaderTocItem> toc,
  List<List<Object>> body,
  List<_OriginalPage> pages,
  bool rightToLeft,
});

class _EpubPackage {
  _EpubPackage(this.archive, this.stage);

  final _EpubArchive archive;
  final Directory? stage;
  final _originalPages = <_OriginalPage>[];
  final _obfuscatedFonts = <String, Uint8List?>{};
  late String _identifier;
  final _manifest = <String, _ManifestItem>{};
  final _byPath = <String, _ManifestItem>{};
  final _chapters = <_Chapter>[];
  final _byChapterPath = <String, int>{};
  final _assets = <String, _EpubImage?>{};
  final _navigation = <_NavigationItem>[];
  var _assetCounter = 0;
  var _paragraphCount = 0;

  void _countParagraph() {
    if (++_paragraphCount > 100000) throw _tooLarge;
  }

  _ParsedEpub read(String id, String name) {
    if (archive.contains('META-INF/rights.xml') ||
        archive.contains('META-INF/license.lcpl')) {
      throw const EpubException(EpubError.drm);
    }
    final mime = archive.bytes('mimetype', limit: 64);
    if (!_matchBytes(
      mime,
      Uint8List.fromList(ascii.encode('application/epub+zip')),
    )) {
      throw _corrupted;
    }
    final (opfPath, package, metadata) = _openManifest();
    final spine = _child(package, 'spine');
    if (spine == null) throw _corrupted;
    final packageFixed = _fixedLayout(metadata);

    final refs = _children(spine, 'itemref');
    if (refs.isEmpty) throw _corrupted;
    for (final ref in refs) {
      final properties = _tokens(ref.getAttribute('properties'));
      final fixed = properties.contains('rendition:layout-pre-paginated');
      final reflow = properties.contains('rendition:layout-reflowable');
      if (fixed && reflow) throw _corrupted;
      final item = _manifest[ref.getAttribute('idref')];
      if (item == null) throw _corrupted;
      _addChapter(
        item,
        fixed: fixed || packageFixed && !reflow,
        linear: ref.getAttribute('linear') != 'no',
      );
    }

    final toc = _resolveNavigation(spine);
    if (!_originalPages.any((page) => page.fixed) &&
        !_chapters.any(
          (chapter) => chapter.paragraphs.any(
            (paragraph) => paragraph.text.isNotEmpty || paragraph.image != null,
          ),
        )) {
      throw _corrupted;
    }

    final title = _children(
      metadata,
      'title',
    ).map(_elementLabel).where((text) => text.isNotEmpty).firstOrNull;
    final authors = _children(
      metadata,
      'creator',
    ).map(_elementLabel).where((text) => text.isNotEmpty).toSet();
    final fallback = _epubFileStem(name);
    return (
      title: title ?? (fallback.isNotEmpty ? fallback : id),
      author: _label(authors.join('、')),
      metadata: _packageMetadata(metadata),
      cover: stage == null ? null : _cover(package, metadata, opfPath)?.name,
      chapters: _chapters,
      toc: toc,
      pages: _originalPages,
      rightToLeft: spine.getAttribute('page-progression-direction') == 'rtl',
      body: stage == null
          ? const []
          : [
              for (final chapter in _chapters)
                [
                  for (final paragraph in chapter.paragraphs)
                    _paragraphJson(paragraph),
                ],
            ],
    );
  }

  (String, XmlElement, XmlElement) _openManifest() {
    final (opfPath, package) = _readPackageDocument(archive);
    final metadata = _child(package, 'metadata');
    final manifest = _child(package, 'manifest');
    if (metadata == null || manifest == null) throw _corrupted;
    for (final element in _children(manifest, 'item')) {
      final id = element.getAttribute('id');
      final link = _resolveLink(opfPath, element.getAttribute('href'));
      final media = element.getAttribute('media-type');
      if (id == null || id.isEmpty || _manifest.containsKey(id)) {
        throw _corrupted;
      }
      if (link == null || media == null || link.fragment.isNotEmpty) continue;
      final item = _ManifestItem(
        link.path,
        media,
        _tokens(element.getAttribute('properties')),
      );
      _manifest[id] = item;
      _byPath.putIfAbsent(item.path, () => item);
    }
    final uniqueId = package.getAttribute('unique-identifier');
    _identifier = uniqueId == null
        ? ''
        : _children(metadata, 'identifier')
                  .where((e) => e.getAttribute('id') == uniqueId)
                  .firstOrNull
                  ?.innerText ??
              '';
    _checkProtection();
    return (opfPath, package, metadata);
  }

  void _checkProtection() {
    const path = 'META-INF/encryption.xml';
    if (!archive.contains(path)) return;
    final root = archive.xml(path);
    if (root.name.local != 'encryption') throw _corrupted;
    for (final entry in root.descendantElements.where(
      (element) => element.name.local == 'EncryptedData',
    )) {
      final method = _child(
        entry,
        'EncryptionMethod',
      )?.getAttribute('Algorithm');
      final href = _child(
        _child(entry, 'CipherData'),
        'CipherReference',
      )?.getAttribute('URI');
      final link = _resolveLink('', href);
      final item = _byPath[link?.path];
      final fontOnly =
          link != null &&
          link.fragment.isEmpty &&
          item != null &&
          item.isFont &&
          (method == 'http://www.idpf.org/2008/embedding' ||
              method == 'http://ns.adobe.com/pdf/enc#RC');
      if (!fontOnly) throw const EpubException(EpubError.drm);
      _obfuscatedFonts[link.path] = _fontKey(_identifier, method!);
    }
  }

  bool _fixedLayout(XmlElement metadata) {
    bool? rendition;
    var legacy = false;
    for (final meta in _children(metadata, 'meta')) {
      final property =
          meta.getAttribute('property') ?? meta.getAttribute('name');
      final value = (meta.getAttribute('content') ?? meta.innerText)
          .trim()
          .toLowerCase();
      if (property == 'rendition:layout') {
        if (value == 'pre-paginated') rendition = true;
        if (value == 'reflowable') rendition = false;
      }
      if (property == 'fixed-layout' && const {'true', 'yes'}.contains(value)) {
        legacy = true;
      }
    }
    if (rendition != null) return rendition;
    if (legacy) return true;
    for (final path in [
      'META-INF/com.apple.ibooks.display-options.xml',
      'META-INF/com.kobobooks.display-options.xml',
    ]) {
      if (!archive.contains(path)) continue;
      if (archive
          .xml(path)
          .descendantElements
          .any(
            (element) =>
                element.name.local == 'option' &&
                element.getAttribute('name') == 'fixed-layout' &&
                const {
                  'true',
                  'yes',
                }.contains(element.innerText.trim().toLowerCase()),
          )) {
        return true;
      }
    }
    return false;
  }

  void _addChapter(
    _ManifestItem item, {
    bool fixed = false,
    bool linear = false,
  }) {
    final path = item.path;
    if (_byChapterPath[path] case final existing?) {
      // Keep the established entry identity when a spine repeats a resource.
      final previous = _originalPages[existing];
      if (previous.fixed != fixed) throw _corrupted;
      if (linear && !previous.linear) {
        _originalPages[existing] = (
          item: item,
          fixed: fixed,
          linear: true,
          size: previous.size,
        );
      }
      return;
    }
    final _Chapter chapter;
    _PageSize? size;
    if (item.isXhtml) {
      final document = archive.xml(path, xhtml: true);
      if (fixed) {
        size = _viewportSize(document) ?? _svgWrapperSize(document);
        if (size == null) throw const EpubException(EpubError.fixedLayout);
        chapter = _fixedChapter(document);
      } else {
        chapter = _XhtmlChapter(path, _image, _countParagraph).read(document);
      }
    } else if (fixed && item.media == 'image/svg+xml') {
      final document = archive.xml(path);
      if (document.name.local != 'svg') throw _corrupted;
      size = _svgSize(document);
      if (size == null) throw const EpubException(EpubError.fixedLayout);
      _countParagraph();
      chapter = _fixedChapter(document);
    } else if (fixed && _rasterMedia.contains(item.media)) {
      final shape = _checkedRaster(archive.bytes(path), item.media);
      if (shape == null) throw _corrupted;
      size = (width: shape.$2.toDouble(), height: shape.$3.toDouble());
      _countParagraph();
      chapter = _Chapter('', const [_EpubParagraph('')], {});
    } else {
      throw _corrupted;
    }
    _byChapterPath[path] = _chapters.length;
    _originalPages.add((item: item, fixed: fixed, linear: linear, size: size));
    _chapters.add(chapter);
  }

  _Chapter _fixedChapter(XmlElement document) {
    final root = document.name.local.toLowerCase();
    if (root != 'svg' && (root != 'html' || _child(document, 'body') == null)) {
      throw _corrupted;
    }
    final title = _child(
      root == 'svg' ? document : _child(document, 'head'),
      'title',
    );
    return _Chapter(
      _label(title?.innerText ?? ''),
      const [_EpubParagraph('')],
      {
        for (final element in [document, ...document.descendantElements])
          ?_XhtmlChapter._id(element): 0,
      },
    );
  }

  Object _paragraphJson(_EpubParagraph paragraph) {
    final runs = <List<Object?>>[];
    for (final run in paragraph.runs) {
      final target = _target(run.style.link);
      if (!run.style.bold && !run.style.italic && target == null) continue;
      runs.add([
        run.start,
        run.end,
        run.style.bold,
        run.style.italic,
        target?.entryIndex,
        target?.paragraphIndex,
      ]);
    }
    final image = paragraph.image;
    if (image == null && runs.isEmpty && !paragraph.heading) {
      return paragraph.text;
    }
    return <String, Object>{
      'text': paragraph.text,
      if (paragraph.heading) 'heading': true,
      if (image != null) ...{
        'image': image.name,
        'alt': paragraph.alt,
        'ratio': image.ratio,
      },
      if (runs.isNotEmpty) 'runs': runs,
    };
  }

  _EpubImage? _cover(XmlElement package, XmlElement metadata, String opfPath) {
    for (final item in _manifest.values) {
      if (item.properties.contains('cover-image')) {
        final image = _coverAsset(item.path);
        if (image != null) return image;
      }
    }
    for (final meta in metadata.descendantElements.where(
      (e) => e.name.local == 'meta',
    )) {
      if (meta.getAttribute('name') != 'cover') continue;
      final item = _manifest[meta.getAttribute('content')];
      final image = item == null ? null : _coverAsset(item.path);
      if (image != null) return image;
    }
    for (final ref in _children(_child(package, 'guide'), 'reference')) {
      if (!_tokens(ref.getAttribute('type')).contains('cover')) continue;
      final link = _resolveLink(opfPath, ref.getAttribute('href'));
      final image = link == null ? null : _coverAsset(link.path);
      if (image != null) return image;
    }
    return null;
  }

  _EpubImage? _coverAsset(String path) {
    final image = _image(path);
    if (image != null) return image;
    final item = _byPath[path];
    if (item == null ||
        !archive.contains(path) ||
        !item.isXhtml && item.media != 'image/svg+xml') {
      return null;
    }
    final chapterIndex = _byChapterPath[path];
    if (chapterIndex != null && !_originalPages[chapterIndex].fixed) {
      return _chapters[chapterIndex].paragraphs
          .map((e) => e.image)
          .whereType<_EpubImage>()
          .firstOrNull;
    }
    final document = archive.xml(path, xhtml: item.isXhtml);
    for (final element in document.descendantElements) {
      final link = _imageLink(path, element);
      final image = link == null ? null : _image(link.path);
      if (image != null) return image;
    }
    return null;
  }

  _EpubImage? _image(String path) => _assets.putIfAbsent(path, () {
    final item = _byPath[path];
    if (item == null ||
        !_rasterMedia.contains(item.media) ||
        !archive.contains(path)) {
      return null;
    }
    final bytes = archive.bytes(path);
    final shape = _checkedRaster(bytes, item.media);
    if (shape == null) return null;
    final (extension, width, height) = shape;
    final name = 'image-${_assetCounter++}.$extension';
    if (stage case final directory?) {
      File(p.join(directory.path, name)).writeAsBytesSync(bytes, flush: true);
    }
    return (name: name, ratio: width / height);
  });
}

class _ManifestItem {
  const _ManifestItem(this.path, this.media, this.properties);

  final String path;
  final String media;
  final Set<String> properties;

  bool get isXhtml => media == 'application/xhtml+xml' || media == 'text/html';

  bool get isFont =>
      media.startsWith('font/') ||
      const {
        'application/vnd.ms-opentype',
        'application/font-sfnt',
        'application/font-woff',
        'application/x-font-ttf',
        'application/x-font-opentype',
      }.contains(media) ||
      (media == 'application/octet-stream' &&
          RegExp(r'\.(otf|ttf|woff2?)$', caseSensitive: false).hasMatch(path));
}

typedef _EpubImage = ({String name, double ratio});

Iterable<XmlElement> _children(XmlElement? parent, String name) =>
    parent?.childElements.where((child) => child.name.local == name) ??
    const [];

XmlElement? _child(XmlElement? parent, String name) =>
    _children(parent, name).firstOrNull;

Set<String> _tokens(String? value) =>
    value == null ? const {} : value.trim().split(_markupSpace).toSet();

String? _epubType(XmlElement element) =>
    element.getAttribute('type', namespace: _epubNamespace) ??
    element.getAttribute('epub:type');

String _elementLabel(XmlElement element) => _label(element.innerText);

String _label(String value) {
  final label = value.replaceAll(_markupSpace, ' ').trim();
  const max = 512;
  if (label.length <= max) return label;
  final last = label.codeUnitAt(max - 1);
  return label.substring(0, last >= 0xd800 && last <= 0xdbff ? max - 1 : max);
}

(String, int, int)? _rasterShape(Uint8List bytes, String media) {
  final data = ByteData.sublistView(bytes);
  final length = bytes.length;
  switch (media) {
    case 'image/png':
      if (length >= 33 &&
          data.getUint32(0) == 0x89504e47 &&
          data.getUint32(4) == 0x0d0a1a0a &&
          data.getUint32(8) == 13 &&
          data.getUint32(12) == 0x49484452) {
        return ('png', data.getUint32(16), data.getUint32(20));
      }
    case 'image/gif':
      if (length >= 13 &&
          data.getUint32(0) == 0x47494638 &&
          (data.getUint16(4) == 0x3761 || data.getUint16(4) == 0x3961)) {
        return ('gif', data._u16(6), data._u16(8));
      }
    case 'image/jpeg':
      if (length < 4 || data.getUint16(0) != 0xffd8) return null;
      var i = 2;
      while (i + 3 < length && bytes[i++] == 0xff) {
        while (i < length && bytes[i] == 0xff) {
          i++;
        }
        if (i + 2 >= length) return null;
        final tag = bytes[i++];
        if (tag == 0xd9 || tag == 0xda) return null;
        final size = data.getUint16(i);
        if (size < 2 || i + size > length) return null;
        if (const {
          0xc0,
          0xc1,
          0xc2,
          0xc3,
          0xc5,
          0xc6,
          0xc7,
          0xc9,
          0xca,
          0xcb,
          0xcd,
          0xce,
          0xcf,
        }.contains(tag)) {
          return size < 7
              ? null
              : ('jpg', data.getUint16(i + 5), data.getUint16(i + 3));
        }
        i += size;
      }
    case 'image/webp':
      if (length < 25 ||
          data.getUint32(0) != 0x52494646 ||
          data.getUint32(8) != 0x57454250) {
        return null;
      }
      switch (data.getUint32(12)) {
        case 0x56503858: // VP8X
          if (length < 30) return null;
          int u24(int i) => bytes[i] | bytes[i + 1] << 8 | bytes[i + 2] << 16;
          return ('webp', u24(24) + 1, u24(27) + 1);
        case 0x5650384c: // VP8L
          if (bytes[20] != 0x2f) return null;
          final bits = data._u32(21);
          return ('webp', (bits & 0x3fff) + 1, ((bits >> 14) & 0x3fff) + 1);
        case 0x56503820: // VP8
          if (length < 30 ||
              bytes[23] != 0x9d ||
              bytes[24] != 1 ||
              bytes[25] != 0x2a) {
            return null;
          }
          return ('webp', data._u16(26) & 0x3fff, data._u16(28) & 0x3fff);
      }
  }
  return null;
}
