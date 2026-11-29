part of 'epub_library.dart';

typedef _PageSize = ({double width, double height});
typedef _OriginalPage = ({
  _ManifestItem item,
  bool fixed,
  bool linear,
  _PageSize? size,
});

class EpubOriginalLayout {
  EpubOriginalLayout._(this.rightToLeft, List<_OriginalPage> pages)
    : _pages = List.unmodifiable(pages);

  final bool rightToLeft;
  final List<_OriginalPage> _pages;
  bool get hasFixedPages => _pages.any((page) => page.fixed);
  int get length => _pages.length;
  bool isFixed(int entry) => _pages[entry].fixed;
  bool isLinear(int entry) => _pages[entry].linear;
  bool isLastLinear(int entry) =>
      _pages[entry].linear && adjacent(entry, 1) == null;

  int? adjacent(int entry, int direction) {
    if (direction != -1 && direction != 1) return null;
    for (var i = entry + direction; i >= 0 && i < length; i += direction) {
      if (_pages[i].linear) return i;
    }
    return null;
  }

  Object _toJson() => {
    'rtl': rightToLeft,
    'pages': [
      for (final page in _pages)
        [
          page.item.path,
          page.item.media,
          page.fixed,
          page.linear,
          page.size?.width,
          page.size?.height,
        ],
    ],
  };

  static EpubOriginalLayout? _fromIndex(Object? raw) {
    if (raw is! Map || !raw.containsKey('original')) return null;
    final chapters = raw['chapters'];
    if (raw['original'] case {'rtl': final bool rtl, 'pages': final List pages}
        when chapters is List &&
            pages.length == chapters.length &&
            pages.isNotEmpty &&
            pages.length <= _maxZipEntries) {
      final result = <_OriginalPage>[];
      for (final row in pages) {
        if (row case [
          final String path,
          final String media,
          final bool fixed,
          final bool linear,
          final num? width,
          final num? height,
        ]) {
          final size = _pageSize(width?.toDouble(), height?.toDouble());
          if (fixed != (size != null) ||
              (!fixed && (width != null || height != null))) {
            throw _corrupted;
          }
          result.add((
            item: _ManifestItem(path, media, const {}),
            fixed: fixed,
            linear: linear,
            size: size,
          ));
        } else {
          throw _corrupted;
        }
      }
      return EpubOriginalLayout._(rtl, result);
    }
    throw _corrupted;
  }
}

/// The document has no host paths or externally loadable assets. Links are
/// numbered capabilities scoped to this page, resolved back to reader anchors.
class EpubOriginalDocument {
  const EpubOriginalDocument._(this.html, this.size, this.links);

  final String html;
  final ({double width, double height})? size;
  final List<NovelReaderTarget> links;
}

const _rasterMedia = {'image/png', 'image/jpeg', 'image/gif', 'image/webp'};

(String, int, int)? _checkedRaster(Uint8List bytes, String media) {
  final shape = _rasterShape(bytes, media);
  if (shape == null || shape.$2 <= 0 || shape.$3 <= 0) return null;
  if (shape.$2 > 12000 || shape.$3 > 12000 || shape.$2 * shape.$3 > 24000000) {
    throw _tooLarge;
  }
  return shape;
}

_PageSize? _pageSize(double? width, double? height) =>
    width != null &&
        height != null &&
        width.isFinite &&
        height.isFinite &&
        width >= 1 &&
        height >= 1 &&
        width <= 16000 &&
        height <= 16000
    ? (width: width, height: height)
    : null;

final _viewportDimension = RegExp(
  r'(?:^|[,;\s])(width|height)\s*=\s*([0-9]+(?:\.[0-9]+)?)(?=$|[,;\s])',
  caseSensitive: false,
);

_PageSize? _viewportSize(XmlElement root) {
  for (final meta in _children(_child(root, 'head'), 'meta')) {
    if (meta.getAttribute('name')?.toLowerCase() != 'viewport') continue;
    final dimensions = {
      for (final m in _viewportDimension.allMatches(
        meta.getAttribute('content') ?? '',
      ))
        m[1]!.toLowerCase(): double.tryParse(m[2]!),
    };
    final size = _pageSize(dimensions['width'], dimensions['height']);
    if (size != null) return size;
  }
  return null;
}

_PageSize? _svgSize(XmlElement root) {
  final box = root.getAttribute('viewBox')?.trim().split(RegExp(r'[\s,]+'));
  if (box?.length == 4 &&
      box!.every((part) => double.tryParse(part)?.isFinite == true)) {
    return _pageSize(double.tryParse(box[2]), double.tryParse(box[3]));
  }
  double? pixels(String? value) =>
      double.tryParse((value ?? '').trim().replaceFirst(RegExp(r'px$'), ''));
  return _pageSize(
    pixels(root.getAttribute('width')),
    pixels(root.getAttribute('height')),
  );
}

_PageSize? _svgWrapperSize(XmlElement root) {
  final child = _child(root, 'body')?.childElements.singleOrNull;
  return child?.name.local == 'svg' ? _svgSize(child!) : null;
}

Uint8List? _fontKey(String identifier, String algorithm) {
  if (algorithm == 'http://www.idpf.org/2008/embedding') {
    final normalized = identifier.replaceAll(RegExp(r'[ \t\r\n]'), '');
    return normalized.isEmpty
        ? null
        : Uint8List.fromList(sha1.convert(utf8.encode(normalized)).bytes);
  }
  final uuid = identifier.trim().replaceFirst(
    RegExp(r'^urn:uuid:', caseSensitive: false),
    '',
  );
  if (!RegExp(
    r'^[a-fA-F0-9]{8}(?:-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12}$',
  ).hasMatch(uuid)) {
    return null;
  }
  final hex = uuid.replaceAll('-', '');
  return Uint8List.fromList([
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ]);
}

EpubOriginalLayout? _readOriginalLayout(String bookPath, String? original) {
  final stored = _EpubPackageIndex.read(bookPath);
  if (stored != null || original == null) return stored;
  final archive = _EpubArchive(original);
  try {
    // Legacy reflowable imports keep exactly the same structured numbering.
    final parsed = _EpubPackage(archive, null).read(p.basename(bookPath), '');
    final detail = _readDetail(bookPath);
    if (parsed.chapters.length != detail.volume.contents.length ||
        parsed.pages.any((page) => page.fixed)) {
      throw _corrupted;
    }
    return EpubOriginalLayout._(parsed.rightToLeft, parsed.pages);
  } finally {
    archive.close();
  }
}

abstract final class _EpubPackageIndex {
  static EpubOriginalLayout? read(String path) => EpubOriginalLayout._fromIndex(
    _readJson(File(p.join(path, _indexName)), _maxIndexBytes),
  );
}
