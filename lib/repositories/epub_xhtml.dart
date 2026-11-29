part of 'epub_library.dart';

const _blockTags = {
  'address',
  'article',
  'aside',
  'blockquote',
  'caption',
  'center',
  'dd',
  'div',
  'dl',
  'dt',
  'figcaption',
  'figure',
  'footer',
  'header',
  'li',
  'main',
  'ol',
  'p',
  'pre',
  'section',
  'table',
  'tbody',
  'td',
  'tfoot',
  'th',
  'thead',
  'tr',
  'ul',
  ..._headings,
};
const _ignoredTags = {
  'applet',
  'audio',
  'canvas',
  'embed',
  'form',
  'head',
  'iframe',
  'input',
  'link',
  'math',
  'meta',
  'noscript',
  'object',
  'rp',
  'rt',
  'script',
  'style',
  'template',
  'video',
};
const _maxParagraphLength = 16 * 1024;
const _xlinkNamespace = 'http://www.w3.org/1999/xlink';
final _preBreak = RegExp(r'\r\n?|\n');

typedef _InlineStyle = ({bool bold, bool italic, _EpubLink? link});
const _plainStyle = (bold: false, italic: false, link: null);

class _Chapter {
  _Chapter(this.title, this.paragraphs, this.anchors);

  String title;
  final List<_EpubParagraph> paragraphs;
  final Map<String, int> anchors;
}

class _EpubParagraph {
  const _EpubParagraph(
    this.text, {
    this.heading = false,
    this.runs = const [],
    this.image,
    this.alt = '',
  });

  final String text;
  final bool heading;
  final List<_EpubRun> runs;
  final _EpubImage? image;
  final String alt;
}

class _EpubRun {
  _EpubRun(this.start, this.end, this.style);

  final int start;
  int end;
  final _InlineStyle style;
}

/// Convert markup directly into text and stable paragraph slots, never HTML.
class _XhtmlChapter {
  _XhtmlChapter(
    this.path,
    this.loadImage,
    this.countParagraph, {
    this.positions,
  });

  final Map<XmlNode, int>? positions;
  XmlNode? _textNode;
  XmlNode? _paragraphNode;
  final String path;
  final _EpubImage? Function(String path) loadImage;
  final void Function() countParagraph;
  final _paragraphs = <_EpubParagraph>[];
  final _anchors = <String, int>{};
  final _pendingAnchors = <String>{};
  final _text = StringBuffer();
  List<_EpubRun> _runs = [];
  _InlineStyle? _space;
  bool _heading = false;

  _Chapter read(XmlElement document) {
    if (document.name.local.toLowerCase() != 'html') throw _corrupted;
    final body = document.childElements
        .where((element) => element.name.local.toLowerCase() == 'body')
        .firstOrNull;
    if (body == null) throw _corrupted;
    _rememberAnchor(document);
    _visit(body, _plainStyle);
    _flush();
    if (_paragraphs.isEmpty) _emit(const _EpubParagraph(''));
    // An empty trailing anchor, e.g. a backlink at EOF, lands at the last slot.
    _bindAnchors(_paragraphs.length - 1);
    final heading = _paragraphs
        .where((entry) => entry.heading && entry.text.trim().isNotEmpty)
        .firstOrNull;
    final htmlTitle = _child(_child(document, 'head'), 'title');
    return _Chapter(
      _label(heading?.text ?? htmlTitle?.innerText ?? ''),
      _paragraphs,
      _anchors,
    );
  }

  void _visit(XmlNode node, _InlineStyle style, {bool pre = false}) {
    if (node is XmlText || node is XmlCDATA) {
      final text = node.value ?? '';
      _textNode = node;
      pre ? _preformatted(text, style) : _append(text, style);
      _textNode = null;
      return;
    }
    if (node is! XmlElement) return;
    final tag = node.name.local.toLowerCase();
    if (_ignoredTags.contains(tag)) return;
    final isNote =
        const {
          'footnote',
          'endnote',
          'rearnote',
        }.any(_tokens(_epubType(node)).contains) ||
        const {
          'doc-footnote',
          'doc-endnote',
        }.contains(node.getAttribute('role'));
    if (!isNote && node.getAttribute('hidden') != null) return;

    final block = _blockTags.contains(tag);
    if (block) _flush();
    _rememberAnchor(node);
    final wasHeading = _heading;
    if (_headings.contains(tag)) _heading = true;
    final inline = (
      bold: style.bold || tag == 'b' || tag == 'strong',
      italic: style.italic || tag == 'i' || tag == 'em' || tag == 'cite',
      link: tag == 'a'
          ? _resolveLink(path, node.getAttribute('href'))
          : style.link,
    );
    switch (tag) {
      case 'br':
        _flush(force: true, node: node);
      case 'hr':
        _flush();
      case 'img':
        _insertImage(node, inline);
      case 'svg':
        // Render no SVG markup. A common legacy cover is an SVG wrapper
        // around a raster <image>; only its allowlisted local raster is used.
        for (final image in node.descendantElements.where(
          (child) => child.name.local == 'image',
        )) {
          _insertImage(image, inline);
        }
      default:
        for (final child in node.children) {
          _visit(child, inline, pre: pre || tag == 'pre');
        }
    }
    if (block) _flush();
    _heading = wasHeading;
  }

  void _insertImage(XmlElement element, _InlineStyle style) {
    final link = _imageLink(path, element);
    final image = link == null ? null : loadImage(link.path);
    final alt = _label(
      element.getAttribute('alt') ?? element.getAttribute('aria-label') ?? '',
    );
    if (image == null) {
      if (alt.isNotEmpty) {
        _textNode = element;
        _append(alt, style);
        _textNode = null;
      }
      return;
    }
    // The image ID belongs to the image slot, not to preceding inline text.
    final id = _id(element);
    final matchesOwnId = id != null && _pendingAnchors.remove(id);
    _flush();
    if (matchesOwnId) _pendingAnchors.add(id);
    _emit(
      _EpubParagraph('', image: image, alt: alt),
      node: element,
    );
  }

  void _rememberAnchor(XmlElement node) {
    final id = _id(node);
    if (id != null && !_anchors.containsKey(id)) _pendingAnchors.add(id);
    if (node.name.local.toLowerCase() == 'a') {
      final name = node.getAttribute('name');
      if (name != null &&
          name.isNotEmpty &&
          name.length <= _maxHrefLength &&
          !_anchors.containsKey(name)) {
        _pendingAnchors.add(name);
      }
    }
  }

  static String? _id(XmlElement node) {
    final id = node.getAttribute('id') ?? node.getAttribute('xml:id');
    return id != null && id.isNotEmpty && id.length <= _maxHrefLength
        ? id
        : null;
  }

  void _bindAnchors(int slot) {
    for (final id in _pendingAnchors) {
      _anchors.putIfAbsent(id, () => slot);
    }
    _pendingAnchors.clear();
  }

  void _emit(_EpubParagraph paragraph, {XmlNode? node}) {
    countParagraph();
    if (positions != null && node != null) {
      positions!.putIfAbsent(node, () => _paragraphs.length);
    }
    _bindAnchors(_paragraphs.length);
    _paragraphs.add(paragraph);
  }

  void _flush({bool force = false, XmlNode? node}) {
    _space = null;
    if (_text.isEmpty && !force) return;
    _emit(
      _EpubParagraph(_text.toString(), heading: _heading, runs: _runs),
      node: _paragraphNode ?? node,
    );
    _paragraphNode = null;
    _text.clear();
    _runs = [];
  }

  void _append(String value, _InlineStyle style) {
    var offset = 0;
    for (final space in _markupSpace.allMatches(value)) {
      _word(value, offset, space.start, style);
      if (_text.isNotEmpty) _space ??= style;
      offset = space.end;
    }
    _word(value, offset, value.length, style);
  }

  void _word(String value, int start, int end, _InlineStyle style) {
    if (start == end) return;
    final space = _space;
    _space = null;
    if (space != null && _text.length < _maxParagraphLength) {
      _write(' ', 0, 1, space);
    }
    _write(value, start, end, style);
  }

  void _preformatted(String value, _InlineStyle style) {
    var offset = 0;
    for (final line in _preBreak.allMatches(value)) {
      _write(value, offset, line.start, style);
      _flush(force: true, node: _textNode);
      offset = line.end;
    }
    _write(value, offset, value.length, style);
  }

  void _write(String value, int start, int end, _InlineStyle style) {
    while (start < end) {
      if (_text.length == _maxParagraphLength) _flush();
      var stop = math.min(end, start + _maxParagraphLength - _text.length);
      if (stop < end &&
          value.codeUnitAt(stop - 1) >= 0xd800 &&
          value.codeUnitAt(stop - 1) <= 0xdbff) {
        stop--;
        if (stop == start) {
          _flush();
          continue;
        }
      }
      final offset = _text.length;
      if (positions != null) _paragraphNode ??= _textNode;
      _text.write(value.substring(start, stop));
      if (style != _plainStyle) {
        final last = _runs.lastOrNull;
        if (last != null && last.end == offset && last.style == style) {
          last.end = _text.length;
        } else {
          _runs.add(_EpubRun(offset, _text.length, style));
        }
      }
      start = stop;
    }
  }
}

_EpubLink? _imageLink(String path, XmlElement element) {
  final reference = switch (element.name.local.toLowerCase()) {
    'img' => element.getAttribute('src'),
    'image' =>
      element.getAttribute('href') ??
          element.getAttribute('href', namespace: _xlinkNamespace) ??
          element.getAttribute('xlink:href'),
    _ => null,
  };
  final link = _resolveLink(path, reference);
  return link != null && link.fragment.isEmpty ? link : null;
}
