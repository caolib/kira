part of 'epub_library.dart';

const _epubNamespace = 'http://www.idpf.org/2007/ops';
const _opfNamespace = 'http://www.idpf.org/2007/opf';
const _dcNamespace = 'http://purl.org/dc/elements/1.1/';
const _headings = {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'};
final _markupSpace = RegExp(r'[ \t\r\n\f]+');
final _publicationDatePattern = RegExp(
  r'^([0-9]{4})(?:-([0-9]{2})(?:-([0-9]{2})'
  r'(?:[Tt](?:[01][0-9]|2[0-3]):[0-5][0-9](?::[0-5][0-9](?:\.[0-9]+)?)?'
  r'(?:[Zz]|[+-](?:[01][0-9]|2[0-3]):?[0-5][0-9])?)?)?)?$',
);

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

typedef _DeclaredSeries = ({
  String title,
  double? position,
  String? identifier,
});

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

typedef _PackageMetadata = ({
  _DeclaredSeries? series,
  String? publicationDate,
  String? publisher,
  String? description,
});

const _maxPublisherLength = 512;
const _maxDescriptionLength = 4096;
final _metadataHiddenMarkup = RegExp(
  r'<(script|style|iframe|object|template|head|noscript)\b[^>]*>[\s\S]*?(?:</\1\s*>|$)',
  caseSensitive: false,
);
final _metadataComment = RegExp(r'<!--[\s\S]*?(?:-->|$)');
final _metadataBreakMarkup = RegExp(
  r'</?(?:p|div|blockquote|section|article|li|h[1-6])\b[^>]*>|<br\b[^>]*>',
  caseSensitive: false,
);
final _metadataMarkup = RegExp(r'</?[a-z][^>]*>', caseSensitive: false);
final _metadataControl = RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]');
final _metadataInlineSpace = RegExp(r'[^\S\n]+');

/// Legacy entries already passed a full import. Probe only the package metadata.
_PackageMetadata _readPackageMetadata(String original) {
  final archive = _EpubArchive(original, metadataOnly: true);
  try {
    final (_, package) = _readPackageDocument(archive);
    final metadata = _child(package, 'metadata');
    if (metadata == null) throw _corrupted;
    return _packageMetadata(metadata);
  } finally {
    archive.close();
  }
}

_PackageMetadata _packageMetadata(XmlElement metadata) => (
  series: _declaredSeries(metadata),
  publicationDate: _declaredPublicationDate(metadata),
  publisher: _declaredPublisher(metadata),
  description: metadata
      .findElements('description', namespace: _dcNamespace)
      .map(
        (element) => _metadataText(
          element,
          limit: _maxDescriptionLength,
          paragraphs: true,
        ),
      )
      .nonNulls
      .firstOrNull,
);

String? _declaredPublisher(XmlElement metadata) {
  final publishers = metadata
      .findElements('publisher', namespace: _dcNamespace)
      .map((element) => _metadataText(element, limit: _maxPublisherLength))
      .nonNulls
      .toSet();
  return publishers.isEmpty
      ? null
      : _boundedMetadataText(publishers.join('、'), _maxPublisherLength);
}

/// Metadata can contain XML children or escaped HTML. Reduce both to text;
/// never load images, resolve links, or execute embedded content.
String? _metadataText(
  XmlElement element, {
  required int limit,
  bool paragraphs = false,
}) {
  final buffer = StringBuffer();
  void visit(XmlNode node) {
    if (node is XmlText || node is XmlCDATA) {
      buffer.write(node.value ?? '');
      return;
    }
    if (node is! XmlElement) return;
    final tag = node.name.local.toLowerCase();
    if (_ignoredTags.contains(tag) ||
        tag == 'svg' ||
        node.getAttribute('hidden') != null) {
      return;
    }
    final block = _blockTags.contains(tag) || tag == 'br';
    if (block) buffer.write('\n');
    for (final child in node.children) {
      visit(child);
    }
    if (block && tag != 'br') buffer.write('\n');
  }

  for (final child in element.children) {
    visit(child);
  }
  final entities = _SafeEntityMapping(true);
  var text = entities.decode(buffer.toString());
  text = text
      .replaceAll(_metadataComment, '')
      .replaceAll(_metadataHiddenMarkup, '')
      .replaceAll(_metadataBreakMarkup, '\n')
      .replaceAll(_metadataMarkup, '');
  text = entities.decode(text).replaceAll(_metadataControl, '');
  text = paragraphs
      ? text
            .replaceAll(RegExp(r'\r\n?'), '\n')
            .split('\n')
            .map((line) => line.replaceAll(_metadataInlineSpace, ' ').trim())
            .join('\n')
            .replaceAll(RegExp(r'\n{3,}'), '\n\n')
            .trim()
      : text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return text.isEmpty ? null : _boundedMetadataText(text, limit);
}

String _boundedMetadataText(String text, int limit) {
  final runes = text.runes.take(limit + 1).toList();
  return runes.length > limit
      ? '${String.fromCharCodes(runes.take(limit - 1))}…'
      : text;
}

String? _declaredPublicationDate(XmlElement metadata) {
  String? unqualified;
  for (final element in metadata.findElements(
    'date',
    namespace: _dcNamespace,
  )) {
    if (element.childElements.isNotEmpty) continue;
    // A default XML namespace does not qualify attributes. Give the real OPF
    // qualifier precedence, but also recognize the bare event used by some books.
    final opfEvent = element.attributes.where((attribute) {
      return attribute.name.local == 'event' &&
          attribute.name.prefix != null &&
          attribute.namespaceUri == _opfNamespace;
    }).firstOrNull;
    final event = (opfEvent?.value ?? element.getAttribute('event'))
        ?.trim()
        .toLowerCase();
    if (event != null && event != 'publication') continue;
    final date = _normalizePublicationDate(element.innerText);
    if (date == null) continue;
    if (event == 'publication') return date;
    // EPUB 3 allows at most one dc:date; tolerate repeats in document order.
    unqualified ??= date;
  }
  return unqualified;
}

String? _normalizePublicationDate(String raw) {
  final date = raw.trim();
  final match = _publicationDatePattern.firstMatch(date);
  if (match == null) return null;
  final year = int.parse(match[1]!);
  if (year == 0) return null;
  final monthText = match[2];
  if (monthText == null) return date;
  final month = int.parse(monthText);
  if (month < 1 || month > 12) return null;
  final dayText = match[3];
  if (dayText == null) return date;
  final day = int.parse(dayText);
  // Check the calendar components, not the timestamp: an offset must never
  // move the declared date to an adjacent day.
  if (DateTime.utc(year, month, day).day != day) return null;
  return date.substring(0, 10);
}

_DeclaredSeries? _declaredSeries(XmlElement metadata) {
  final ids = <String, int>{};
  final collections = <XmlElement>[];
  final refinements = <String, List<XmlElement>>{};
  final calibreNames = <String>{};
  final calibrePositions = <double>{};
  for (final element in metadata.childElements) {
    final id = element.getAttribute('id');
    if (id != null) ids.update(id, (count) => count + 1, ifAbsent: () => 1);
    if (element.name.local != 'meta') continue;
    final refines = element.getAttribute('refines')?.trim();
    if (refines != null) {
      (refinements[refines] ??= []).add(element);
    } else if (element.getAttribute('property') == 'belongs-to-collection') {
      collections.add(element);
    } else {
      final content = element.getAttribute('content');
      if (content == null) continue;
      switch (element.getAttribute('name')) {
        case 'calibre:series':
          final title = _elementSeriesTitle(content);
          if (title != null) calibreNames.add(title);
        case 'calibre:series_index':
          final value = _parseSeriesPosition(content);
          if (value != null) calibrePositions.add(value);
      }
    }
  }

  final declared = <(String, String?), _DeclaredSeries>{};
  for (final collection in collections) {
    final id = collection.getAttribute('id');
    if (id == null || id.isEmpty || ids[id] != 1) continue;
    final title = _elementSeriesTitle(collection.innerText);
    final elements = refinements['#$id'];
    if (title == null || elements == null) continue;
    final types = <String>{};
    final positions = <double>{};
    final identifiers = <String>{};
    for (final element in elements) {
      switch (element.getAttribute('property')) {
        case 'collection-type':
          types.add(element.innerText.trim().toLowerCase());
        case 'group-position':
          final position = _parseSeriesPosition(element.innerText);
          if (position != null) positions.add(position);
        case 'dcterms:identifier':
          final identifier = element.innerText.trim();
          if (identifier.isNotEmpty && identifier.length <= 512) {
            identifiers.add(identifier);
          }
      }
    }
    if (types.length != 1 ||
        types.single != 'series' ||
        identifiers.length > 1) {
      continue;
    }
    final position = positions.length == 1 ? positions.single : null;
    final identifier = identifiers.singleOrNull;
    final key = (_seriesKeyText(title), identifier);
    final previous = declared[key];
    declared[key] = (
      title: previous?.title ?? title,
      position: previous == null || previous.position == position
          ? position
          : null,
      identifier: identifier,
    );
  }
  if (declared.length == 1) return declared.values.single;
  // Multiple differently named series are ambiguous; a single legacy series
  // can still disambiguate. Anthologies/sets are never treated as series.
  if (calibreNames.length != 1) return null;
  return (
    title: calibreNames.single,
    position: calibrePositions.length == 1 ? calibrePositions.single : null,
    identifier: null,
  );
}

String? _elementSeriesTitle(String value) {
  final title = _label(value);
  return title.isNotEmpty && _hasSeriesWord.hasMatch(title) ? title : null;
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
    final spineCount = _chapters.length;

    _readNavigation(spine);
    // Some books place notes in XHTML files omitted from the spine. Follow
    // only archive-local XHTML manifest links, transitively, once per file.
    for (final nav in _navigation) {
      _addLinkedChapter(nav.link);
    }
    for (var i = 0; i < _chapters.length; i++) {
      for (final paragraph in _chapters[i].paragraphs) {
        for (final run in paragraph.runs) {
          _addLinkedChapter(run.style.link);
        }
      }
    }

    final toc = <NovelReaderTocItem>[];
    final chapterTitles = <int, _NavigationItem>{};
    final targets = [for (final nav in _navigation) _target(nav.link)];
    for (final (index, nav) in _navigation.indexed) {
      final target =
          targets[index] ??
          (nav.link == null ? _groupTarget(index, nav.depth, targets) : null);
      if (target == null) continue;
      toc.add(
        NovelReaderTocItem(title: nav.title, target: target, depth: nav.depth),
      );
      if (nav.link == null) continue;
      final selected = chapterTitles[target.entryIndex];
      if (selected == null || nav.depth < selected.depth) {
        chapterTitles[target.entryIndex] = nav;
      }
    }
    for (final (index, chapter) in _chapters.indexed) {
      chapter.title =
          chapterTitles[index]?.title ??
          (chapter.title.isNotEmpty ? chapter.title : '${index + 1}');
    }
    if (toc.isEmpty) {
      for (var index = 0; index < spineCount; index++) {
        toc.add(
          NovelReaderTocItem(
            title: _chapters[index].title,
            target: NovelReaderTarget(entryIndex: index),
          ),
        );
      }
    }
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

  void _addLinkedChapter(_EpubLink? link) {
    if (link == null || _byChapterPath.containsKey(link.path)) return;
    final item = _byPath[link.path];
    if (item != null &&
        item.isXhtml &&
        !item.properties.contains('nav') &&
        archive.contains(item.path)) {
      _addChapter(item);
    }
  }

  void _readNavigation(XmlElement spine) {
    final nav = _manifest.values
        .where((item) => item.properties.contains('nav') && item.isXhtml)
        .firstOrNull;
    if (nav != null && archive.contains(nav.path)) {
      final document = archive.xml(nav.path, xhtml: true);
      final toc = document.descendantElements
          .where(
            (element) =>
                element.name.local == 'nav' &&
                (_tokens(_epubType(element)).contains('toc') ||
                    _tokens(element.getAttribute('role')).contains('doc-toc')),
          )
          .firstOrNull;
      final list = _child(toc, 'ol') ?? _child(toc, 'ul');
      if (list != null) _parseNavList(list, nav.path, 0);
    }
    if (_navigation.isNotEmpty) return;
    final ncx =
        _manifest[spine.getAttribute('toc')] ??
        _manifest.values
            .where((item) => item.media == 'application/x-dtbncx+xml')
            .firstOrNull;
    if (ncx == null || !archive.contains(ncx.path)) return;
    final navMap = _child(archive.xml(ncx.path, xhtml: true), 'navMap');
    if (navMap != null) _parseNcx(navMap, ncx.path, 0);
  }

  void _parseNavList(XmlElement list, String path, int depth) {
    for (final entry in _children(list, 'li')) {
      final anchor = _child(entry, 'a');
      final nested = _child(entry, 'ol') ?? _child(entry, 'ul');
      if (anchor != null) {
        _addNav(anchor, anchor.getAttribute('href'), path, depth);
      } else if (nested != null) {
        final label = _child(entry, 'span');
        final title = label == null ? '' : _elementLabel(label);
        if (title.isNotEmpty) {
          _navigation.add((title: title, link: null, depth: depth));
        }
      }
      if (nested != null) _parseNavList(nested, path, depth + 1);
    }
  }

  // A valid EPUB 3 <span> group has no href. Our reader TOC requires a
  // target for each row, so navigate to the group's first reachable child.
  NovelReaderTarget? _groupTarget(
    int group,
    int depth,
    List<NovelReaderTarget?> targets,
  ) {
    for (var i = group + 1; i < targets.length; i++) {
      if (_navigation[i].depth <= depth) break;
      if (targets[i] != null) return targets[i];
    }
    return null;
  }

  void _parseNcx(XmlElement list, String path, int depth) {
    for (final point in _children(list, 'navPoint')) {
      _addNav(
        _child(_child(point, 'navLabel'), 'text'),
        _child(point, 'content')?.getAttribute('src'),
        path,
        depth,
      );
      _parseNcx(point, path, depth + 1);
    }
  }

  void _addNav(XmlElement? label, String? href, String path, int depth) {
    final link = _resolveLink(path, href);
    if (label == null || link == null) return;
    final text = _elementLabel(label);
    if (text.isNotEmpty) {
      _navigation.add((title: text, link: link, depth: depth));
    }
  }

  NovelReaderTarget? _target(_EpubLink? link) {
    if (link == null) return null;
    final index = _byChapterPath[link.path];
    if (index == null) return null;
    final paragraph = link.fragment.isEmpty || _originalPages[index].fixed
        ? 0
        : _chapters[index].anchors[link.fragment];
    return paragraph == null
        ? null
        : NovelReaderTarget(entryIndex: index, paragraphIndex: paragraph);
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
typedef _NavigationItem = ({String title, _EpubLink? link, int depth});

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
