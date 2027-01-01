part of 'epub_library.dart';

class _BookRecord {
  const _BookRecord(
    this.book,
    this.cover,
    this.size, {
    required this.link,
    required this.seriesKnown,
    required this.publicationDateKnown,
    required this.publisherKnown,
    required this.descriptionKnown,
  });

  final EpubBook book;
  final String? cover;
  final int size;
  final EpubLink? link;
  final bool seriesKnown;
  final bool publicationDateKnown;
  final bool publisherKnown;
  final bool descriptionKnown;

  String original(String bookPath) {
    final original = File(p.join(bookPath, _originalName));
    if (FileSystemEntity.typeSync(original.path, followLinks: false) !=
            FileSystemEntityType.file ||
        original.lengthSync() != size) {
      throw _corrupted;
    }
    return original.path;
  }

  static _BookRecord read(String bookPath, {bool verifyOriginal = true}) {
    if (FileSystemEntity.typeSync(bookPath, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw _notFound;
    }
    final file = File(p.join(bookPath, _recordName));
    final raw = _readJson(file, _maxLinkedRecordBytes);
    if (raw
        case {
          'v': final int version,
          'id': final String id,
          'size': final int size,
          'title': final String title,
          'author': final String author,
        }
        when id == p.basename(bookPath) &&
            size > 0 &&
            size <= _maxOriginalBytes) {
      final link = switch (version) {
        1
            when !raw.containsKey('link') &&
                file.lengthSync() <= _maxRecordBytes =>
          null,
        2 => EpubLink.fromJson(raw['link']) ?? (throw _corrupted),
        _ => throw _corrupted,
      };
      final cover = raw['cover'];
      if (cover != null &&
          (cover is! String || !EpubLibrary._isAssetName(cover))) {
        throw _corrupted;
      }
      final name = raw['fileName'];
      final data = raw['series'];
      final series = _seriesFromJson(data);
      final dateData = raw['publicationDate'];
      final publicationDate = _publicationDateFromJson(dateData);
      final publisherData = raw['publisher'];
      final publisher = _metadataStringFromJson(
        publisherData,
        _maxPublisherLength,
      );
      final descriptionData = raw['description'];
      final description = _metadataStringFromJson(
        descriptionData,
        _maxDescriptionLength,
      );
      final record = _BookRecord(
        EpubBook(
          id: id,
          title: title,
          author: author,
          fileName: name is String ? _epubFileName(name) : '',
          isLinked: link != null,
        )._withMetadata((
          series: series,
          publicationDate: publicationDate,
          publisher: publisher,
          description: description,
        )),
        cover is String ? cover : null,
        size,
        link: link,
        seriesKnown:
            raw.containsKey('series') && (data == null || series != null),
        publicationDateKnown:
            raw.containsKey('publicationDate') &&
            (dateData == null || publicationDate != null),
        publisherKnown:
            raw.containsKey('publisher') &&
            (publisherData == null || publisher != null),
        descriptionKnown:
            raw.containsKey('description') &&
            (descriptionData == null || description != null),
      );
      if (verifyOriginal && link == null) record.original(bookPath);
      return record;
    }
    throw _corrupted;
  }
}

Object? _readJson(File file, int limit) {
  if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
      FileSystemEntityType.file) {
    throw _corrupted;
  }
  if (file.lengthSync() > limit) throw _tooLarge;
  return jsonDecode(file.readAsStringSync());
}

void _writeJson(File file, Object data, int limit) {
  final bytes = utf8.encode(jsonEncode(data));
  if (bytes.length > limit) throw _tooLarge;
  file.writeAsBytesSync(bytes, flush: true);
}

Future<Uint8List> _readBoundedFile(File file, int limit) async {
  final reader = await file.open();
  try {
    final length = await reader.length();
    if (length > limit) throw _tooLarge;
    final bytes = await reader.read(length);
    if (bytes.length != length) throw _corrupted;
    return bytes;
  } finally {
    await reader.close();
  }
}
