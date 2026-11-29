part of 'epub_library.dart';

final _fixedRasterEffects = RegExp(
  r'(?:^|[;{])\s*(?:background(?:-image)?|content|clip[\w-]*|mask[\w-]*|'
  r'transform|object-(?:fit|position)|display|visibility|opacity|filter)\s*:',
  caseSensitive: false,
);

// A fixed illustration isn't a layout that needs a browser. Accept a single
// local raster, possibly inside an untransformed SVG that it fills completely.
// Leave SVG artwork, overlays and multi-object compositions to the original view.
XmlElement? _fixedRasterElement(XmlElement node, _PageSize size) {
  while (true) {
    final tag = node.name.local.toLowerCase();
    if (node.getAttribute('hidden') != null ||
        node.getAttribute('aria-hidden') == 'true' ||
        _fixedRasterEffects.hasMatch(node.getAttribute('style') ?? '')) {
      return null;
    }
    if (const {'img', 'svg'}.contains(tag)) break;
    if (!const {
          'body',
          'div',
          'section',
          'figure',
          'p',
          'center',
        }.contains(tag) ||
        node.children.any(_hasMarkupText)) {
      return null;
    }
    final child = node.childElements.singleOrNull;
    if (child == null) return null;
    node = child;
  }
  if (node.name.local == 'img') return node;
  final drawing = node.childElements.where(
    (child) => !const {'title', 'desc'}.contains(child.name.local),
  );
  final image = drawing.singleOrNull;
  if (image == null ||
      image.name.local != 'image' ||
      node.children.any(_hasMarkupText) ||
      image.childElements.isNotEmpty) {
    return null;
  }
  const geometry = {'width', 'height', 'id', 'version', 'preserveAspectRatio'};
  bool allowed(XmlElement node, Set<String> extra) =>
      node.attributes.every(
        (a) =>
            a.name.qualified == 'xmlns' ||
            a.name.prefix == 'xmlns' ||
            geometry.contains(a.name.local) ||
            extra.contains(a.name.local),
      ) &&
      (node.getAttribute('preserveAspectRatio')?.trim() ?? 'xMidYMid meet') ==
          'xMidYMid meet';
  if (!allowed(node, const {'viewBox'}) ||
      !allowed(image, const {'x', 'y', 'href', 'alt', 'aria-label'})) {
    return null;
  }
  final viewBox = node.getAttribute('viewBox')?.trim().split(RegExp(r'[\s,]+'));
  if (viewBox != null &&
      (viewBox.length != 4 ||
          double.tryParse(viewBox[0]) != 0 ||
          double.tryParse(viewBox[1]) != 0)) {
    return null;
  }
  final canvas = _svgSize(node) ?? size;
  bool covers(String? dimension, double extent) =>
      dimension == '100%' ||
      double.tryParse(dimension?.replaceFirst(RegExp(r'px$'), '') ?? '') ==
          extent;
  bool zero(String? value) => value == null || double.tryParse(value) == 0;
  return zero(image.getAttribute('x')) &&
          zero(image.getAttribute('y')) &&
          covers(image.getAttribute('width'), canvas.width) &&
          covers(image.getAttribute('height'), canvas.height)
      ? image
      : null;
}

bool _hasMarkupText(XmlNode node) =>
    (node is XmlText || node is XmlCDATA) &&
    (node.value ?? '').trim().isNotEmpty;

// Prefer structured paragraphs when the DOM expresses a readable sequence.
// Don't strip a layout whose separate positioned blocks, artwork or CSS
// determine reading order or are needed to reconstruct all its content.
final _fixedComposition = RegExp(
  r'(?:^|[;{])\s*(?:position|inset[\w-]*|columns?|column-[\w-]+|float|order|'
  r'grid[\w-]*|flex-direction|transform|clip[\w-]*|mask[\w-]*|content|'
  r'background[\w-]*|display|visibility|opacity)\s*:',
  caseSensitive: false,
);

bool _fixedHasReadableFlow(XmlElement document, XmlElement body) {
  const contentTags = {
    ..._blockTags,
    'body',
    'a',
    'abbr',
    'b',
    'br',
    'cite',
    'code',
    'em',
    'hr',
    'i',
    'img',
    'q',
    'rp',
    'rt',
    'ruby',
    's',
    'small',
    'span',
    'strong',
    'sub',
    'sup',
    'u',
    'wbr',
  };
  const compositionTags = {
    'table',
    'tbody',
    'td',
    'tfoot',
    'th',
    'thead',
    'tr',
  };
  var hasText = false;
  for (final node in [body, ...body.descendantElements]) {
    final tag = node.name.local.toLowerCase();
    if (!contentTags.contains(tag) ||
        compositionTags.contains(tag) ||
        node.getAttribute('hidden') != null ||
        node.getAttribute('aria-hidden') == 'true' ||
        _fixedComposition.hasMatch(node.getAttribute('style') ?? '') ||
        (tag == 'img' && node.getAttribute('srcset') != null) ||
        (tag == 'a' && node.getAttribute('href') != null)) {
      return false;
    }
    if (tag != 'rt' && tag != 'rp') {
      hasText |= node.children.any(_hasMarkupText);
    }
  }
  if (!hasText ||
      _fixedComposition.hasMatch(document.getAttribute('style') ?? '')) {
    return false;
  }
  for (final node
      in _child(document, 'head')?.childElements ?? const <XmlElement>[]) {
    if (node.name.local == 'link' &&
            _tokens(node.getAttribute('rel')).contains('stylesheet') ||
        node.name.local == 'style' &&
            (_fixedComposition.hasMatch(node.innerText) ||
                node.innerText.toLowerCase().contains('@import'))) {
      return false;
    }
  }
  return true;
}

const _fixedContentDirectory = 'fixed_content_v1';
const _fixedPagesName = 'pages.json';

Future<NovelVolumeContent> _prepareFixedContent(
  String bookPath,
  String original,
  EpubOriginalLayout layout,
) async {
  final published = p.join(bookPath, _fixedContentDirectory);
  final type = await FileSystemEntity.type(published, followLinks: false);
  if (type != FileSystemEntityType.notFound) {
    return Isolate.run(
      () => _workerOperation(() => _readContent(bookPath, fixedLayout: layout)),
    );
  }
  final stage = await Directory(p.dirname(bookPath)).createTemp('.import-');
  try {
    final stagePath = stage.path;
    return await Isolate.run(
      () => _workerOperation(() {
        final archive = _EpubArchive(original);
        try {
          final package = _EpubPackage(archive, Directory(stagePath))
            .._openManifest();
          final pages = <String, Object>{};
          for (final (entry, page) in layout._pages.indexed) {
            if (!page.fixed) continue;
            final item = package._byPath[page.item.path];
            if (item == null || item.media != page.item.media) throw _corrupted;
            final paragraphs = _rasterMedia.contains(item.media)
                ? package._fixedRasterParagraphs(item.path)
                : package._kiraFixedParagraphs(
                    item,
                    archive.xml(item.path, xhtml: item.isXhtml),
                    page.size!,
                  );
            pages['$entry'] = [
              for (final paragraph in paragraphs)
                package._paragraphJson(paragraph),
            ];
          }
          _writeJson(
            File(p.join(stagePath, _fixedPagesName)),
            pages,
            _maxBodyBytes,
          );
        } finally {
          archive.close();
        }
        final content = _readContent(
          bookPath,
          fixedLayout: layout,
          fixedStage: stagePath,
        );
        Directory(stagePath).renameSync(published);
        return content;
      }),
    );
  } finally {
    await _discardStage(stage);
  }
}

Map<int, List<Object?>> _readFixedPages(
  String path,
  EpubOriginalLayout layout,
) {
  if (FileSystemEntity.typeSync(path, followLinks: false) !=
      FileSystemEntityType.directory) {
    throw _corrupted;
  }
  final raw = _readJson(File(p.join(path, _fixedPagesName)), _maxBodyBytes);
  if (raw is! Map) throw _corrupted;
  final result = <int, List<Object?>>{};
  for (var entry = 0; entry < layout.length; entry++) {
    if (!layout.isFixed(entry)) continue;
    final rows = raw['$entry'];
    if (rows is! List || rows.isEmpty) throw _corrupted;
    result[entry] = rows;
  }
  if (result.length != raw.length) throw _corrupted;
  return result;
}

extension _FixedEpubContent on _EpubPackage {
  List<_EpubParagraph> _kiraFixedParagraphs(
    _ManifestItem item,
    XmlElement document,
    _PageSize size,
  ) {
    final root = document.name.local.toLowerCase();
    final body = root == 'html' ? _child(document, 'body') : null;
    if (root != 'svg' && body == null) throw _corrupted;
    final raster = _fixedRasterElement(body ?? document, size);
    final link = raster == null ? null : _imageLink(item.path, raster);
    final image = link == null ? null : _image(link.path);
    if (image != null) {
      _countParagraph();
      return [
        _EpubParagraph(
          '',
          image: image,
          alt: _label(
            raster!.getAttribute('alt') ??
                raster.getAttribute('aria-label') ??
                '',
          ),
        ),
      ];
    }
    if (body != null &&
        _fixedHasReadableFlow(document, body) &&
        body.descendantElements.where((e) => e.name.local == 'img').every((e) {
          final link = _imageLink(item.path, e);
          return link != null && _image(link.path) != null;
        })) {
      return _XhtmlChapter(
        item.path,
        _image,
        _countParagraph,
      ).read(document).paragraphs;
    }
    _countParagraph();
    // Keep the source page addressable even when only WebView can render it.
    return const [_EpubParagraph('')];
  }

  List<_EpubParagraph> _fixedRasterParagraphs(String path) {
    final image = _image(path);
    if (image == null) throw _corrupted;
    _countParagraph();
    return [_EpubParagraph('', image: image)];
  }
}
