part of 'epub_library.dart';

typedef _NavigationItem = ({String title, _EpubLink? link, int depth});

extension _EpubPackageNavigation on _EpubPackage {
  List<NovelReaderTocItem> _resolveNavigation(XmlElement spine) {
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
    return toc;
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
}
