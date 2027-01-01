part of 'epub_library.dart';

enum EpubError {
  drm,
  fixedLayout,
  tooLarge,
  corrupted,
  notFound,
  io,
  sourceUnavailable,
  sourceChanged,
  sourceDeleteDenied,
  originalDeleted,
}

class EpubException implements Exception {
  const EpubException(this.error);

  final EpubError error;

  @override
  String toString() => 'EPUB: ${error.name}';
}

class EpubBook {
  const EpubBook({
    required this.id,
    required this.title,
    this.author = '',
    this.fileName = '',
    this.seriesTitle,
    this.seriesPosition,
    this.seriesIdentifier,
    this.publicationDate,
    this.publisher,
    this.description,
    this.isLinked = false,
  });

  final String id;
  final String title;
  final String author;
  final String fileName;
  final String? seriesTitle;
  final double? seriesPosition;
  final String? seriesIdentifier;

  /// Declared publication date at its original precision: YYYY, YYYY-MM, or YYYY-MM-DD.
  final String? publicationDate;
  final String? publisher;

  /// Plain text from the volume's own description, not a series-wide synopsis.
  final String? description;
  final bool isLinked;

  /// Declared series position or an explicit volume suffix, never a list index.
  double? get volumeNumber => _seriesVolume(this)?.position;

  /// True only for a recognized special suffix, not for every unnumbered book.
  bool get isSeriesSpecial => _seriesVolume(this)?.special ?? false;

  _DeclaredSeries? get _series => switch (seriesTitle) {
    final title? => (
      title: title,
      position: seriesPosition,
      identifier: seriesIdentifier,
    ),
    null => null,
  };

  EpubBook _withMetadata(_PackageMetadata metadata) => EpubBook(
    id: id,
    title: title,
    author: author,
    fileName: fileName,
    seriesTitle: metadata.series?.title,
    seriesPosition: metadata.series?.position,
    seriesIdentifier: metadata.series?.identifier,
    publicationDate: metadata.publicationDate,
    publisher: metadata.publisher,
    description: metadata.description,
    isLinked: isLinked,
  );
}
