part of 'epub_library.dart';

class EpubBookGroup {
  const EpubBookGroup({
    required this.key,
    required this.title,
    required this.books,
    this.isManual = false,
  });

  final String key;
  final String title;
  final List<EpubBook> books;
  final bool isManual;
}

/// Uses the automatic grouping's volume-number rules, even across series.
List<EpubBook> sortEpubVolumes(Iterable<EpubBook> books) {
  final volumes =
      books
          .map(
            (book) =>
                _seriesVolume(book) ??
                (
                  book: book,
                  title: book.title,
                  position: null,
                  declared: false,
                  special: false,
                ),
          )
          .toList()
        ..sort(_compareSeriesVolumes);
  return volumes.map((volume) => volume.book).toList();
}

/// Groups the current library snapshot without changing any book identity.
/// Singletons keep their full book title; numbered volumes precede specials.
List<EpubBookGroup> groupEpubBooks(List<EpubBook> books) {
  final groups = <EpubBookGroup>[];
  final candidates = <String, List<_SeriesVolume>>{};
  for (final book in books) {
    final volume = _seriesVolume(book);
    if (volume == null) {
      groups.add(
        EpubBookGroup(key: 'book:${book.id}', title: book.title, books: [book]),
      );
    } else {
      (candidates[_seriesKeyText(volume.title)] ??= []).add(volume);
    }
  }

  for (final entry in candidates.entries) {
    for (final (authors, byAuthor) in _partitionSeriesAuthors(entry.value)) {
      for (final (identifier, volumes) in _partitionSeriesIds(byAuthor)) {
        volumes.sort(_compareSeriesVolumes);
        final series = volumes.firstWhere(
          (volume) => volume.declared,
          orElse: () => volumes.first,
        );
        groups.add(
          EpubBookGroup(
            key: 'series:${jsonEncode([entry.key, authors, identifier])}',
            title: volumes.length == 1 ? series.book.title : series.title,
            books: List.unmodifiable(volumes.map((volume) => volume.book)),
          ),
        );
      }
    }
  }
  return groups..sort((left, right) {
    final byTitle = left.title.compareTo(right.title);
    return byTitle == 0 ? left.key.compareTo(right.key) : byTitle;
  });
}

typedef _SeriesVolume = ({
  EpubBook book,
  String title,
  double? position,
  bool declared,
  bool special,
});
typedef _SeriesSuffix = ({String title, double? position});

_SeriesVolume? _seriesVolume(EpubBook book) {
  final declared = _label(book.seriesTitle ?? '');
  final fromTitle = _seriesSuffix(book.title);
  final fromFile = _fileSeriesSuffix(book);
  bool matchesBase(_SeriesSuffix? suffix, String base) =>
      suffix != null && _seriesKeyText(suffix.title) == _seriesKeyText(base);
  if (declared.isNotEmpty) {
    final hint = matchesBase(fromTitle, declared)
        ? fromTitle
        : matchesBase(fromFile, declared)
        ? fromFile
        : null;
    final number = book.seriesPosition;
    final position = number != null && number.isFinite && number >= 0
        ? number
        : hint?.position;
    return (
      book: book,
      title: declared,
      position: position,
      declared: true,
      special: position == null && hint != null,
    );
  }
  final titleHint =
      fromTitle ?? (matchesBase(fromFile, book.title) ? fromFile : null);
  if (titleHint == null) return null;
  return (
    book: book,
    title: titleHint.title,
    position: titleHint.position,
    declared: false,
    special: titleHint.position == null,
  );
}

int _compareSeriesVolumes(_SeriesVolume left, _SeriesVolume right) {
  final byPosition = (left.position ?? double.infinity).compareTo(
    right.position ?? double.infinity,
  );
  if (byPosition != 0) return byPosition;
  final byTitle = left.book.title.compareTo(right.book.title);
  return byTitle == 0 ? left.book.id.compareTo(right.book.id) : byTitle;
}

List<(List<String>, List<_SeriesVolume>)> _partitionSeriesAuthors(
  List<_SeriesVolume> volumes,
) {
  final known = <String, (List<String>, List<_SeriesVolume>)>{};
  final unknown = <_SeriesVolume>[];
  for (final volume in volumes) {
    // Imported OPF creators are joined with the enumeration comma. Retain
    // whole names (including spaces/internal punctuation) as distinct atoms.
    final authors =
        volume.book.author
            .split('、')
            .map(_seriesKeyText)
            .where((name) => name.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    if (authors.isEmpty) {
      unknown.add(volume);
    } else {
      (known[jsonEncode(authors)] ??= (authors, [])).$2.add(volume);
    }
  }

  final partitions = known.values.toList();
  final matches = <int, List<int>>{};
  for (var i = 0; i < partitions.length; i++) {
    for (var j = i + 1; j < partitions.length; j++) {
      final a = partitions[i].$1;
      final b = partitions[j].$1;
      if (a.length < b.length && a.every(b.contains) ||
          b.length < a.length && b.every(a.contains)) {
        (matches[i] ??= []).add(j);
        (matches[j] ??= []).add(i);
      }
    }
  }
  final merged = <(List<String>, List<_SeriesVolume>)>[];
  for (final (i, partition) in partitions.indexed) {
    // A single name may appear alongside a variant in an OPF, but must not
    // bridge two competing bylines. Only coalesce mutually unique subsets.
    final compatible = matches[i];
    if (compatible != null && compatible.length == 1) {
      final other = compatible.single;
      if (matches[other]!.length == 1) {
        final counterpart = partitions[other];
        if (partition.$1.length < counterpart.$1.length) {
          partition.$2.addAll(counterpart.$2);
          merged.add(partition);
        }
        continue;
      }
    }
    merged.add(partition);
  }
  if (unknown.isNotEmpty) {
    if (merged.length == 1) {
      merged.single.$2.addAll(unknown);
    } else if (merged.isEmpty) {
      merged.add(([], unknown));
    } else {
      // With conflicting known bylines, there is no safe assignment.
      merged.addAll(unknown.map((volume) => (['', volume.book.id], [volume])));
    }
  }
  return merged;
}

List<(Object?, List<_SeriesVolume>)> _partitionSeriesIds(
  List<_SeriesVolume> volumes,
) {
  final ids = <String, List<_SeriesVolume>>{};
  final unspecified = <_SeriesVolume>[];
  for (final volume in volumes) {
    final id = volume.book.seriesIdentifier;
    if (id == null || id.isEmpty) {
      unspecified.add(volume);
    } else {
      (ids[id] ??= []).add(volume);
    }
  }
  if (ids.length <= 1) {
    return [(ids.keys.firstOrNull, volumes)];
  }
  return [
    for (final entry in ids.entries) (entry.key, entry.value),
    // Neither a guessed suffix nor an identifier-less declaration should
    // select between two known series which happen to share a name.
    for (final volume in unspecified) ([volume.book.id], [volume]),
  ];
}

String _epubFileName(String name) => _label(name.split(RegExp(r'[/\\]')).last);

String _epubFileStem(String name) =>
    _epubFileName(name).replaceFirst(_epubExtension, '');

final _epubExtension = RegExp(r'\.epub$', caseSensitive: false);

// Fold presentation variants, but retain internal separators and words. In
// particular, a subtitle is never truncated to make two series keys agree.
const _seriesPunctuation = {
  0x2010: 0x2d, // hyphen
  0x2011: 0x2d, // non-breaking hyphen
  0x2013: 0x2d, // en dash
  0x2014: 0x2d, // em dash
  0x2212: 0x2d, // minus
  0x3014: 0x5b, // 〔
  0x3015: 0x5d, // 〕
  0x3010: 0x5b, // 【
  0x3011: 0x5d, // 】
  0x30fb: 0xb7, // ・
  0x3000: 0x20, // ideographic space
};

String _foldSeriesPunctuation(String value) => String.fromCharCodes(
  value.codeUnits.map(
    (unit) => unit >= 0xff01 && unit <= 0xff5e
        ? unit - 0xfee0
        : _seriesPunctuation[unit] ?? unit,
  ),
);

final _seriesDividerSpace = RegExp(r'\s*([-:·])\s*');

String _seriesKeyText(String value) => _label(
  _foldSeriesPunctuation(value),
).replaceAllMapped(_seriesDividerSpace, (match) => match[1]!).toLowerCase();

const _decimalSeriesNumber = r'[0-9]+(?:\.[0-9]+)?';
const _bareVolumeNumber = r'[0-9]{1,3}(?:\.[0-9]{1,3})?';
const _eastAsianVolume =
    r'(?:第\s*)?('
    '$_decimalSeriesNumber|[零〇一二两兩三四五六七八九十]+'
    r')\s*[卷巻册冊]';
const _westernVolume =
    r'vol(?:ume)?\.?\s*('
    '$_decimalSeriesNumber)';
const _specialVolume = r'ss|side story|番外(?:篇)?|外[传傳]|短篇(?:集)?|特典';

final _decimalSeriesValue = RegExp('^$_decimalSeriesNumber\$');
final _bracketedSuffix = RegExp(r'(?:\(([^()]*)\)|\[([^\[\]]*)\])$');
final _filenameDomains = RegExp(
  r'^[a-z0-9-]+(?:\.[a-z0-9-]+)*\.[a-z]{2,}(?:\s*,\s*[a-z0-9-]+(?:\.[a-z0-9-]+)*\.[a-z]{2,})*$',
  caseSensitive: false,
);
final _eastAsianSuffix = RegExp('(?<![0-9.])$_eastAsianVolume\$');
final _spacedSuffix = RegExp(
  r'\s+('
  '$_westernVolume|$_specialVolume|$_bareVolumeNumber)\$',
  caseSensitive: false,
);
final _numericVolume = RegExp('^$_bareVolumeNumber\$');
final _markedVolume = RegExp(
  '^(?:$_westernVolume|$_eastAsianVolume)\$',
  caseSensitive: false,
);
final _specialVolumeValue = RegExp(
  '^(?:$_specialVolume)\$',
  caseSensitive: false,
);
final _hasSeriesWord = RegExp(r'[\p{L}\p{N}]', unicode: true);

_SeriesSuffix? _fileSeriesSuffix(EpubBook book) {
  final stem = _epubFileStem(book.fileName);
  final direct = _seriesSuffix(stem);
  if (direct != null) return direct;
  // Some file names append a bracketed creator and/or source domains after
  // the explicit volume. Strip only exact creator names and domain labels.
  final authors = book.author.split('、').map(_seriesKeyText).toSet();
  var label = stem;
  while (label.isNotEmpty) {
    final bracket = _bracketedSuffix.firstMatch(_foldSeriesPunctuation(label));
    if (bracket == null) break;
    final annotation = (bracket[1] ?? bracket[2]!).trim();
    if (annotation.isEmpty ||
        !_filenameDomains.hasMatch(annotation) &&
            !authors.contains(_seriesKeyText(annotation))) {
      break;
    }
    label = label.substring(0, bracket.start).trimRight();
    final suffix = _seriesSuffix(label);
    if (suffix != null) return suffix;
  }
  return null;
}

_SeriesSuffix? _seriesSuffix(String value) {
  final label = _label(value);
  final folded = _foldSeriesPunctuation(label).trimRight();
  final bracket = _bracketedSuffix.firstMatch(folded);
  final eastAsian = _eastAsianSuffix.firstMatch(folded);
  final spaced = _spacedSuffix.firstMatch(folded);
  final suffix = bracket ?? eastAsian ?? spaced;
  if (suffix == null) return null;
  final token =
      (bracket != null
              ? bracket[1] ?? bracket[2]!
              : folded.substring(suffix.start))
          .trim();
  final marked = _markedVolume.firstMatch(token);
  final number = marked?[1] ?? marked?[2];
  final position = number != null
      ? _parseSeriesPosition(number) ?? _parseHanPosition(number)
      : _numericVolume.hasMatch(token)
      ? _parseSeriesPosition(token)
      : null;
  if (position == null && !_specialVolumeValue.hasMatch(token)) return null;
  var end = folded.substring(0, suffix.start).trimRight().length;
  if (end > 0 && '-:'.contains(folded[end - 1])) end--;
  final title = label.substring(0, end).trimRight();
  return _hasSeriesWord.hasMatch(title)
      ? (title: title, position: position)
      : null;
}

double? _parseSeriesPosition(String value) {
  final normalized = _foldSeriesPunctuation(value).trim();
  if (!_decimalSeriesValue.hasMatch(normalized)) return null;
  final number = double.tryParse(normalized);
  return number != null && number.isFinite ? number : null;
}

const _hanDigit = {
  '零': 0,
  '〇': 0,
  '一': 1,
  '二': 2,
  '两': 2,
  '兩': 2,
  '三': 3,
  '四': 4,
  '五': 5,
  '六': 6,
  '七': 7,
  '八': 8,
  '九': 9,
};

double? _parseHanPosition(String value) {
  final digit = _hanDigit[value];
  if (digit != null) return digit.toDouble();
  final parts = value.split('十');
  if (parts.length != 2) return null;
  final tens = parts[0].isEmpty ? 1 : _hanDigit[parts[0]];
  final ones = parts[1].isEmpty ? 0 : _hanDigit[parts[1]];
  if (tens == null ||
      tens == 0 ||
      ones == null ||
      ones == 0 && parts[1].isNotEmpty) {
    return null;
  }
  return (10 * tens + ones).toDouble();
}
