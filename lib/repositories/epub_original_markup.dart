part of 'epub_library.dart';

const _originalCsp =
    "default-src 'none'; script-src 'none'; "
    "style-src 'unsafe-inline' data:; img-src data:; font-src data:; "
    "base-uri 'none'; form-action 'none'";
const _maxOriginalPageBytes = 40 * 1024 * 1024;
const _htmlText = HtmlEscape(HtmlEscapeMode.element);
const _htmlAttribute = HtmlEscape(HtmlEscapeMode.attribute);

EpubOriginalDocument _renderOriginal(
  String original,
  EpubOriginalLayout layout,
  int entry,
) {
  final archive = _EpubArchive(original);
  try {
    final package = _EpubPackage(archive, null).._openManifest();
    return _OriginalMarkup(package, layout, entry).render();
  } finally {
    archive.close();
  }
}

class _OriginalMarkup {
  _OriginalMarkup(this.package, this.layout, this.entry)
    : entries = {
        for (final (i, page) in layout._pages.indexed) page.item.path: i,
      };

  final _EpubPackage package;
  final EpubOriginalLayout layout;
  final int entry;
  final Map<String, int> entries;
  final positions = <XmlNode, int>{};
  final targets = <NovelReaderTarget>[];
  final chapterAnchors = <String, Map<String, int>>{};
  final resources = <String, String?>{};
  final activeResources = <String>{};
  int resourceBytes = 0;
  int rewrittenResourceLength = 0;
  int markupLength = 0;

  _EpubArchive get archive => package.archive;

  EpubOriginalDocument render() {
    final page = layout._pages[entry];
    final path = page.item.path;
    final item = package._byPath[path];
    if (item == null || item.media != page.item.media) throw _corrupted;
    final head = StringBuffer('''<meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="$_originalCsp">
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>:root{color-scheme:light}</style>''');
    final body = StringBuffer();
    var rootAttributes = '';
    if (item.isXhtml) {
      final root = archive.xml(path, xhtml: true);
      final source = _child(root, 'body');
      if (root.name.local != 'html' || source == null) throw _corrupted;
      if (!page.fixed) {
        chapterAnchors[path] = _chapter(
          path,
          root,
          positions: positions,
        ).anchors;
      }
      for (final node
          in _child(root, 'head')?.childElements ?? const <XmlElement>[]) {
        final tag = node.name.local;
        final css = switch (tag) {
          'style' => _css(path, node.innerText),
          'link'
              when _tokens(node.getAttribute('rel')).contains('stylesheet') =>
            _stylesheet(path, node.getAttribute('href')),
          _ => null,
        };
        if (css != null) {
          final media = node.getAttribute('media');
          head.write(
            '<style${_attr('media', media)}>${_styleText(css)}</style>',
          );
          _count(css.length);
        }
      }
      // Keep book CSS after the CSP, including declarations on the root.
      rootAttributes = _attributes(root, path, svg: false, skipStyle: true);
      final rootStyle = root.getAttribute('style');
      if (rootStyle != null) {
        final css = _styleText(_css(path, rootStyle));
        _count(css.length);
        head.write('<style>:root{$css}</style>');
      }
      final wrapper = page.fixed && _viewportSize(root) == null
          ? source.childElements.singleOrNull
          : null;
      if (wrapper?.name.local == 'svg') {
        final size = page.size!;
        final style = _css(path, source.getAttribute('style') ?? '');
        body.write(
          '<body${_attributes(source, path, svg: false, skipStyle: true)}'
          '${_attr('style', 'margin:0;width:${size.width}px;height:${size.height}px;$style')}>',
        );
        _element(wrapper!, path, body, svg: true, standalone: true);
        body.write('</body>');
      } else {
        _element(source, path, body);
      }
    } else if (item.media == 'image/svg+xml') {
      final root = archive.xml(path);
      if (root.name.local != 'svg') throw _corrupted;
      final size = page.size!;
      body.write(
        '<body style="margin:0;width:${size.width}px;height:${size.height}px">',
      );
      _element(root, path, body, svg: true, standalone: true);
      body.write('</body>');
    } else if (_rasterMedia.contains(item.media)) {
      final image = _resource(path, '#', kind: _ResourceKind.image);
      if (image == null) throw _corrupted;
      final size = page.size!;
      body.write(
        '<body style="margin:0;width:${size.width}px;height:${size.height}px">'
        '<img style="display:block;width:100%;height:100%"${_attr('src', image)}></body>',
      );
      _count(image.length);
    } else {
      throw _corrupted;
    }
    return EpubOriginalDocument._(
      '<!doctype html><html$rootAttributes><head>$head</head>$body</html>',
      page.size,
      List.unmodifiable(targets),
    );
  }

  _Chapter _chapter(
    String path,
    XmlElement root, {
    Map<XmlNode, int>? positions,
  }) => _XhtmlChapter(
    path,
    package._image,
    package._countParagraph,
    positions: positions,
  ).read(root);

  void _count(int length) {
    markupLength += length;
    if (markupLength > _maxOriginalPageBytes) throw _tooLarge;
  }

  void _element(
    XmlElement node,
    String path,
    StringBuffer out, {
    bool svg = false,
    bool standalone = false,
    bool imageOnly = false,
  }) {
    final tag = node.name.local;
    final inSvg = svg || tag == 'svg';
    if (!(inSvg ? _svgTags : _htmlTags).contains(tag)) return;
    var attrs = _attributes(node, path, svg: inSvg, imageOnly: imageOnly);
    if (standalone) {
      // Match the SVG's viewBox instead of an HTML replaced element's default size.
      attrs =
          '${_attributes(node, path, svg: true, skipStyle: true, skipSize: true)}'
          '${_attr('style', '${_css(path, node.getAttribute('style') ?? '')};display:block;width:100%;height:100%')}';
    }
    if (inSvg && tag == 'svg') attrs += ' xmlns="http://www.w3.org/2000/svg"';
    final ownPosition = positions[node];
    final textPositions = [
      for (final child in node.children)
        if ((child is XmlText || child is XmlCDATA) && positions[child] != null)
          positions[child]!,
    ];
    final basePosition = ownPosition ?? textPositions.firstOrNull;
    if (basePosition != null) attrs += ' data-kira-p="$basePosition"';
    _count(tag.length * 2 + attrs.length + 5);
    out.write('<$tag$attrs>');
    if (!inSvg && _voidTags.contains(tag)) return;
    if (tag == 'style') {
      final css = _styleText(_css(path, node.innerText));
      _count(css.length);
      out.write(css);
    } else {
      for (final child in node.children) {
        if (child is XmlElement) {
          _element(child, path, out, svg: inSvg, imageOnly: imageOnly);
        } else if (child is XmlText || child is XmlCDATA) {
          final text = _htmlText.convert(child.value ?? '');
          final slot = positions[child];
          final wrapper = !inSvg && slot != null && slot != basePosition;
          _count(text.length + (wrapper ? 40 : 0));
          if (wrapper) out.write('<span data-kira-p="$slot">');
          out.write(text);
          if (wrapper) out.write('</span>');
        }
      }
    }
    out.write('</$tag>');
  }

  String _attributes(
    XmlElement node,
    String path, {
    required bool svg,
    bool imageOnly = false,
    bool skipStyle = false,
    bool skipSize = false,
  }) {
    final tag = node.name.local;
    final out = StringBuffer();
    for (final attr in node.attributes) {
      final name = attr.name.local;
      final prefix = attr.name.prefix;
      final value = attr.value;
      if (prefix != null &&
          !(prefix == 'xml' && (name == 'id' || name == 'lang')) &&
          !(prefix == 'xlink' && name == 'href')) {
        continue;
      }
      if (skipSize && (name == 'width' || name == 'height')) continue;
      if (name == 'style') {
        if (!skipStyle) out.write(_attr(name, _css(path, value)));
      } else if (name == 'href' &&
          tag == 'a' &&
          !imageOnly &&
          !layout.isFixed(entry)) {
        if (_link(path, value) case final index?) {
          // No real URL; the app resolves the numbered target.
          out.write(' href="#" data-kira-link="$index"');
        }
      } else if (name == 'src' && tag == 'img' ||
          name == 'href' && svg && tag == 'image') {
        out.write(
          _attr(name, _resource(path, value, kind: _ResourceKind.image)),
        );
      } else if (name == 'href' && svg && _svgReferenceTags.contains(tag)) {
        if (value.startsWith('#') && value.length <= _maxHrefLength) {
          out.write(_attr('href', value));
        }
      } else if (_htmlAttrs.contains(name) || svg && _svgAttrs.contains(name)) {
        out.write(
          _attr(
            name,
            svg && _svgCssAttrs.contains(name) ? _css(path, value) : value,
          ),
        );
      }
    }
    return out.toString();
  }

  int? _link(String path, String value) {
    final link = _resolveLink(path, value);
    final index = entries[link?.path];
    if (link == null || index == null) return null;
    var paragraph = 0;
    final page = layout._pages[index];
    if (!page.fixed && link.fragment.isNotEmpty) {
      final anchors = chapterAnchors.putIfAbsent(
        link.path,
        () => _chapter(link.path, archive.xml(link.path, xhtml: true)).anchors,
      );
      paragraph = anchors[link.fragment] ?? 0;
    }
    if (targets.length >= 10000) throw _tooLarge;
    targets.add(
      NovelReaderTarget(entryIndex: index, paragraphIndex: paragraph),
    );
    return targets.length - 1;
  }

  String? _stylesheet(String path, String? reference) {
    final link = _resolveLink(path, reference);
    if (link == null ||
        link.fragment.isNotEmpty ||
        package._byPath[link.path]?.media != 'text/css' ||
        !archive.contains(link.path)) {
      return null;
    }
    return _withResource(
      link.path,
      () => _css(link.path, _decodeMarkup(_bytes(link.path, _maxXmlBytes))),
    );
  }

  Uint8List _bytes(String path, int limit) {
    final bytes = archive.bytes(path, limit: limit);
    resourceBytes += bytes.length;
    if (resourceBytes > _maxAssetBytes) throw _tooLarge;
    return bytes;
  }

  String? _withResource(String path, String? Function() read) {
    if (resources.containsKey(path)) return resources[path];
    if (activeResources.length >= 16 || !activeResources.add(path)) return null;
    try {
      final resource = read();
      rewrittenResourceLength += resource?.length ?? 0;
      if (rewrittenResourceLength > _maxOriginalPageBytes) throw _tooLarge;
      return resources[path] = resource;
    } finally {
      activeResources.remove(path);
    }
  }

  String? _resource(
    String base,
    String reference, {
    required _ResourceKind kind,
  }) {
    final link = _resolveLink(base, reference);
    if (link == null) return null;
    final path = link.path;
    final item = package._byPath[path];
    if (item == null || !archive.contains(path)) return null;
    final media = item.media;
    final raster = _rasterMedia.contains(media);
    final svg = media == 'image/svg+xml';
    final font = kind == _ResourceKind.css && item.isFont;
    if (!raster && !svg && !font) return null;
    final url = _withResource(path, () {
      if (svg) {
        final root = archive.xml(path);
        if (root.name.local != 'svg') return null;
        final out = StringBuffer();
        _element(root, path, out, svg: true, imageOnly: true);
        return _dataUrl(media, utf8.encode(out.toString()));
      }
      final bytes = _bytes(path, _maxAssetBytes);
      if (raster) {
        if (_checkedRaster(bytes, media) == null) return null;
        return _dataUrl(media, bytes);
      }
      if (package._obfuscatedFonts.containsKey(path)) {
        final key = package._obfuscatedFonts[path];
        if (key == null) return null;
        final length = math.min(bytes.length, key.length == 20 ? 1040 : 1024);
        for (var i = 0; i < length; i++) {
          bytes[i] ^= key[i % key.length];
        }
      }
      final fontType = _fontType(bytes);
      return fontType == null ? null : _dataUrl(fontType, bytes);
    });
    return url == null || link.fragment.isEmpty
        ? url
        : '$url#${Uri.encodeComponent(link.fragment)}';
  }

  // CSS is never used as markup. Rewrite ordinary book-relative references;
  // CSP denies all non-data fetches even for CSS syntax not handled here.
  String _css(String path, String input) {
    final out = StringBuffer();
    var offset = 0;
    for (final match in _cssReferences.allMatches(input)) {
      out.write(input.substring(offset, match.start));
      final import = match[1] != null;
      final ref = (match[2] ?? match[3] ?? match[4] ?? '').trim();
      if (import) {
        final css = _stylesheet(path, ref);
        if (css != null) {
          out.write(
            '@import url("${_dataUrl('text/css;charset=utf-8', utf8.encode(css))}")',
          );
        } else {
          // No URL leaves the document, even with a missing/imported stylesheet.
          out.write('@import url("data:text/css,")');
        }
      } else if (ref.startsWith('#') && ref.isNotEmpty) {
        out.write('url("#${Uri.encodeComponent(ref.substring(1))}")');
      } else {
        final url = _resource(path, ref, kind: _ResourceKind.css);
        out.write(url == null ? 'url("")' : 'url("$url")');
      }
      if (out.length > _maxOriginalPageBytes) throw _tooLarge;
      offset = match.end;
    }
    out.write(input.substring(offset));
    return out.toString();
  }
}

enum _ResourceKind { image, css }

final _cssReferences = RegExp(
  r'''(?:(@import)\s+(?:url\s*\(\s*)?|\burl\s*\(\s*)(?:"([^"\r\n]*)"|'([^'\r\n]*)'|([^()\s;"']+))(?:\s*\))?''',
  caseSensitive: false,
);

String _styleText(String css) => css.replaceAll('<', r'\3c ');
String _attr(String name, String? value) =>
    value == null ? '' : ' $name="${_htmlAttribute.convert(value)}"';
String _dataUrl(String mime, List<int> bytes) =>
    'data:$mime;base64,${base64Encode(bytes)}';

String? _fontType(Uint8List bytes) {
  if (bytes.length < 4) return null;
  return switch (ByteData.sublistView(bytes).getUint32(0)) {
    0x00010000 || 0x74727565 => 'font/ttf',
    0x4f54544f => 'font/otf',
    0x774f4646 => 'font/woff',
    0x774f4632 => 'font/woff2',
    _ => null,
  };
}

const _voidTags = {'br', 'col', 'hr', 'img', 'wbr'};
const _htmlTags = {
  ..._blockTags,
  ..._voidTags,
  'a',
  'abbr',
  'b',
  'bdi',
  'bdo',
  'big',
  'body',
  'cite',
  'code',
  'colgroup',
  'del',
  'dfn',
  'em',
  'font',
  'i',
  'ins',
  'kbd',
  'mark',
  'q',
  'rp',
  'rt',
  'ruby',
  's',
  'samp',
  'small',
  'span',
  'strike',
  'strong',
  'sub',
  'sup',
  'time',
  'tt',
  'u',
  'var',
};
const _htmlAttrs = {
  'alt',
  'aria-label',
  'aria-hidden',
  'class',
  'colspan',
  'dir',
  'height',
  'hidden',
  'id',
  'lang',
  'role',
  'rowspan',
  'start',
  'title',
  'type',
  'width',
  'align',
  'color',
  'face',
  'size',
  'valign',
  'bgcolor',
  'name',
  'value',
};
const _svgReferenceTags = {
  'use',
  'linearGradient',
  'radialGradient',
  'pattern',
  'textPath',
};
const _svgTags = {
  ..._svgReferenceTags,
  'svg',
  'a',
  'g',
  'defs',
  'symbol',
  'title',
  'desc',
  'image',
  'rect',
  'circle',
  'ellipse',
  'line',
  'polyline',
  'polygon',
  'path',
  'text',
  'tspan',
  'clipPath',
  'mask',
  'stop',
  'marker',
  'style',
  'filter',
  'feGaussianBlur',
  'feOffset',
  'feColorMatrix',
  'feBlend',
  'feFlood',
  'feMerge',
  'feMergeNode',
  'feComposite',
};
const _svgCssAttrs = {
  'fill',
  'stroke',
  'clip-path',
  'mask',
  'filter',
  'marker-start',
  'marker-mid',
  'marker-end',
};
const _svgAttrs = {
  ..._svgCssAttrs,
  'viewBox',
  'preserveAspectRatio',
  'x',
  'y',
  'x1',
  'y1',
  'x2',
  'y2',
  'cx',
  'cy',
  'r',
  'rx',
  'ry',
  'fx',
  'fy',
  'd',
  'points',
  'dx',
  'dy',
  'rotate',
  'textLength',
  'lengthAdjust',
  'font-family',
  'font-size',
  'font-weight',
  'font-style',
  'text-anchor',
  'dominant-baseline',
  'transform',
  'opacity',
  'display',
  'visibility',
  'fill-rule',
  'fill-opacity',
  'stroke-opacity',
  'stroke-width',
  'stroke-linecap',
  'stroke-linejoin',
  'stroke-dasharray',
  'stroke-dashoffset',
  'stroke-miterlimit',
  'clip-rule',
  'clipPathUnits',
  'maskUnits',
  'maskContentUnits',
  'gradientUnits',
  'gradientTransform',
  'spreadMethod',
  'offset',
  'stop-color',
  'stop-opacity',
  'patternTransform',
  'patternUnits',
  'patternContentUnits',
  'filterUnits',
  'primitiveUnits',
  'in',
  'in2',
  'result',
  'stdDeviation',
  'values',
  'operator',
  'mode',
  'flood-color',
  'flood-opacity',
  'orient',
  'refX',
  'refY',
  'markerWidth',
  'markerHeight',
  'markerUnits',
};
