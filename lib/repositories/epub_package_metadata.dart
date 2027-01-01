part of 'epub_library.dart';

const _opfNamespace = 'http://www.idpf.org/2007/opf';
const _dcNamespace = 'http://purl.org/dc/elements/1.1/';
final _publicationDatePattern = RegExp(
  r'^([0-9]{4})(?:-([0-9]{2})(?:-([0-9]{2})'
  r'(?:[Tt](?:[01][0-9]|2[0-3]):[0-5][0-9](?::[0-5][0-9](?:\.[0-9]+)?)?'
  r'(?:[Zz]|[+-](?:[01][0-9]|2[0-3]):?[0-5][0-9])?)?)?)?$',
);

typedef _DeclaredSeries = ({
  String title,
  double? position,
  String? identifier,
});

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
