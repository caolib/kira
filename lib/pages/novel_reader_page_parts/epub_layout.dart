part of '../novel_reader_page.dart';

typedef _EpubChapterStarts = Set<(int, int)>;

extension on NovelReaderSettings {
  bool get _preferOriginalEpub =>
      epubOriginalLayout && NovelReaderOriginalEpub.supported;
}

extension _EpubLayoutPart on _NovelReaderPageState {
  bool _isOriginalEntry(
    int entry,
    EpubOriginalLayout? layout,
    NovelReaderSettings settings,
  ) =>
      layout != null &&
      entry >= 0 &&
      entry < layout.length &&
      (_epubFallbackEntries.contains(entry) || settings._preferOriginalEpub);

  void _indexEpubReading(
    NovelVolumeContent content,
    EpubOriginalLayout? layout,
  ) {
    _epubFallbackEntries = layout == null
        ? const {}
        : {
            for (final entry in content.entries)
              if (entry.entryIndex >= 0 &&
                  entry.entryIndex < layout.length &&
                  layout.isFixed(entry.entryIndex) &&
                  !entry.paragraphs.any((text) => text.trim().isNotEmpty) &&
                  !entry.richParagraphs.values.any(
                    (paragraph) => paragraph.imagePath != null,
                  ))
                entry.entryIndex,
          };
    // TOC entries can have paragraph targets even within the same XHTML file.
    _epubChapterStarts = {
      for (final item in content.detail.toc ?? const <NovelReaderTocItem>[])
        (item.target.entryIndex, item.target.paragraphIndex),
    };
  }

  bool _epubChapterStart(NovelReaderParagraph paragraph) => _epubChapterStarts
      .contains((paragraph.entry.entryIndex, paragraph.paragraphIndex));

  /// Keep the full document for the slider/history. Only show the contiguous
  /// run surrounding the current anchor in Kira; complex pages have their own
  /// viewer, and non-linear entries only appear when explicitly opened.
  void _updateEpubWindow() {
    final document = _document;
    final layout = _epubLayout;
    final entry = _target.entryIndex;
    final previous = _epubWindow;
    if (document == null ||
        layout == null ||
        document.itemCount == 0 ||
        _usesOriginalLayout ||
        entry < 0 ||
        entry >= layout.length) {
      _epubWindow = null;
      return;
    }
    var first = entry;
    var next = entry + 1;
    if (layout.isLinear(entry)) {
      while (first > 0 &&
          layout.isLinear(first - 1) &&
          !_epubFallbackEntries.contains(first - 1)) {
        first--;
      }
      while (next < layout.length &&
          layout.isLinear(next) &&
          !_epubFallbackEntries.contains(next)) {
        next++;
      }
    }
    final start = document.itemFor(NovelReaderAnchor(entryIndex: first));
    final end = _epubEntryEnd(document, layout, next - 1);
    if (start == 0 && end == document.itemCount || end <= start) {
      _epubWindow = null;
    } else if (previous == null ||
        !identical(previous.source, document) ||
        start != previous.start ||
        end != previous.end) {
      _epubWindow = NovelReaderWindow(document, start, end);
    }
  }

  int _epubEntryEnd(
    NovelTextDocument document,
    EpubOriginalLayout layout,
    int entry,
  ) => entry + 1 == layout.length
      ? document.itemCount
      : document.itemFor(NovelReaderAnchor(entryIndex: entry + 1));

  NovelReaderLocation? _fullLocation(NovelReaderLocation? location) =>
      location == null
      ? null
      : _epubWindow?.toSourceLocation(location) ?? location;

  int? _adjacentEpubSection(int direction) {
    final window = _epubWindow;
    if (window == null) return null;
    final entry = window
        .anchorFor(direction < 0 ? 0 : window.itemCount - 1)
        .entryIndex;
    return _epubLayout?.adjacent(entry, direction);
  }

  void _stepEpub(int entry, int direction) {
    _linkOrigin = null;
    _setToolbarVisible(false);
    final document = _document!;
    final layout = _epubLayout!;
    final first = NovelReaderAnchor(entryIndex: entry, volumeId: _volumeId);
    if (direction < 0 && !_isOriginalEntry(entry, layout, _settings)) {
      final end = _epubEntryEnd(document, layout, entry);
      // Go back to the end of the preceding chapter, not its first page.
      _jumpTo(
        document.anchorFor(
          math.max(0, end - 1),
          alignment: _settings.mode == NovelReaderMode.paged
              ? -double.maxFinite
              : 0,
        ),
      );
    } else {
      _jumpTo(first);
    }
  }
}
