part of 'epub_library.dart';

const _maxZipEntries = 4096;
const _maxArchiveExpandedBytes = 256 * 1024 * 1024;
const _maxXmlBytes = 4 * 1024 * 1024;
const _maxTotalXmlBytes = 24 * 1024 * 1024;
const _maxXmlDepth = 80;
const _maxXmlEvents = 500000;
const _maxHrefLength = 4096;
final _invalidPathCharacter = RegExp(r'[\x00-\x1f\x7f\\]');
final _uriScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:');

/// Read the single-disk ZIP32 subset used by OCF (Store and Deflate). Validate
/// sizes, offsets and names *before* decoding, and only open needed members.
/// In particular, nothing from a ZIP name is passed to a filesystem API.
class _EpubArchive {
  _EpubArchive(String path, {bool metadataOnly = false})
    : _file = File(path).openSync() {
    var opened = false;
    try {
      _readDirectory(metadataOnly: metadataOnly);
      opened = true;
    } finally {
      if (!opened) _file.closeSync();
    }
  }

  final RandomAccessFile _file;
  final _members = <String, _ZipMember>{};
  late final int _directoryOffset;
  var _xmlBytes = 0;
  var _xmlEvents = 0;

  void close() => _file.closeSync();
  bool contains(String name) => _members.containsKey(name);

  Uint8List _read(int start, int size) {
    _file.setPositionSync(start);
    final bytes = _file.readSync(size);
    if (bytes.length != size) throw _corrupted;
    return bytes;
  }

  void _readDirectory({required bool metadataOnly}) {
    const footerSize = 22;
    final length = _file.lengthSync();
    if (length > _maxOriginalBytes) throw _tooLarge;
    if (length < footerSize) throw _corrupted;
    final tailStart = math.max(0, length - footerSize - 65535);
    final tail = ByteData.sublistView(_read(tailStart, length - tailStart));
    var footer = tail.lengthInBytes - footerSize;
    while (footer >= 0 &&
        (tail._u32(footer) != ZipDirectory.eocdSignature ||
            footer + footerSize + tail._u16(footer + 20) !=
                tail.lengthInBytes)) {
      footer--;
    }
    if (footer < 0) throw _corrupted;
    final entries = tail._u16(footer + 10);
    final dirSize = tail._u32(footer + 12);
    final dirOffset = tail._u32(footer + 16);
    if (entries > _maxZipEntries || dirSize > 8 * 1024 * 1024) throw _tooLarge;
    if (entries == 0 ||
        tail._u16(footer + 4) != 0 ||
        tail._u16(footer + 6) != 0 ||
        tail._u16(footer + 8) != entries ||
        dirOffset + dirSize != tailStart + footer) {
      throw _corrupted;
    }

    _directoryOffset = dirOffset;
    final directory = _read(dirOffset, dirSize);
    final data = ByteData.sublistView(directory);
    final spans = <(int, int)>[];
    var offset = 0;
    var expanded = 0;
    for (var index = 0; index < entries; index++) {
      if (offset + 46 > dirSize ||
          data._u32(offset) != ZipFileHeader.signature) {
        throw _corrupted;
      }
      final flags = data._u16(offset + 8);
      final method = data._u16(offset + 10);
      final crc = data._u32(offset + 16);
      final packed = data._u32(offset + 20);
      final size = data._u32(offset + 24);
      final nameLength = data._u16(offset + 28);
      final localOffset = data._u32(offset + 42);
      final nameOffset = offset + 46;
      final next =
          nameOffset +
          nameLength +
          data._u16(offset + 30) +
          data._u16(offset + 32);
      if ((flags & 0x2041) != 0 || method == 99) {
        throw const EpubException(EpubError.drm);
      }
      if (size > _maxAssetBytes ||
          (expanded += size) > _maxArchiveExpandedBytes) {
        throw _tooLarge;
      }
      // EPUB OCF limits ZIP methods to Store and Deflate and forbids links.
      if (next > dirSize ||
          data._u16(offset + 34) != 0 ||
          (data._u32(offset + 38) >> 16) & 0xf000 == 0xa000 ||
          (method != ZipFile.zipCompressionStore &&
              method != ZipFile.zipCompressionDeflate) ||
          (method == ZipFile.zipCompressionStore && packed != size) ||
          nameLength == 0 ||
          nameLength > _maxHrefLength ||
          localOffset + 30 > dirOffset) {
        throw _corrupted;
      }
      final nameBytes = Uint8List.sublistView(
        directory,
        nameOffset,
        nameOffset + nameLength,
      );
      final name = utf8.decode(nameBytes);
      final isDirectory = name.endsWith('/');
      final path = isDirectory ? name.substring(0, name.length - 1) : name;
      if (_invalidPathCharacter.hasMatch(path) ||
          _uriScheme.hasMatch(path) ||
          path
              .split('/')
              .any((part) => part.isEmpty || part == '.' || part == '..') ||
          _members.containsKey(name) ||
          (isDirectory && size != 0)) {
        throw _corrupted;
      }
      final member = _ZipMember(localOffset, flags, packed, size, crc, method);
      _members[name] = member;
      // Recovery opens only the container/OPF. A fresh import still checks
      // every local header and every member span before decoding any entry.
      if (!metadataOnly) {
        final start = _readMemberStart(member, nameBytes);
        spans.add((localOffset, start + packed));
      }
      offset = next;
    }
    if (offset != dirSize) throw _corrupted;
    spans.sort((a, b) => a.$1.compareTo(b.$1));
    for (var i = 1; i < spans.length; i++) {
      if (spans[i].$1 < spans[i - 1].$2) throw _corrupted;
    }
  }

  int _readMemberStart(_ZipMember member, List<int> nameBytes) {
    if (member.start case final start?) return start;
    final localOffset = member.offset;
    final header = ByteData.sublistView(_read(localOffset, 30));
    if (header._u32(0) != ZipFile.zipSignature) throw _corrupted;
    final localFlags = header._u16(6);
    if ((localFlags & 0x2041) != 0 || header._u16(8) == 99) {
      throw const EpubException(EpubError.drm);
    }
    final nameLength = nameBytes.length;
    final start = localOffset + 30 + nameLength + header._u16(28);
    if (localFlags != member.flags ||
        header._u16(8) != member.method ||
        header._u16(26) != nameLength ||
        start + member.packed > _directoryOffset ||
        !_matchBytes(_read(localOffset + 30, nameLength), nameBytes) ||
        ((localFlags & 8) == 0 &&
            (header._u32(14) != member.crc ||
                header._u32(18) != member.packed ||
                header._u32(22) != member.size))) {
      throw _corrupted;
    }
    return member.start = start;
  }

  Uint8List bytes(String path, {int limit = _maxAssetBytes}) {
    final member = _members[path];
    if (member == null || path.endsWith('/')) throw _corrupted;
    if (member.size > limit || member.packed > limit + 65536) throw _tooLarge;
    final start = member.start ?? _readMemberStart(member, utf8.encode(path));
    final data = _read(start, member.packed);
    final expanded = member.method == ZipFile.zipCompressionStore
        ? data
        : const ZLibDecoder().decodeBytes(
            data,
            raw: true,
            maxOutputSize: member.size,
          );
    if (expanded.length != member.size || getCrc32(expanded) != member.crc) {
      throw _corrupted;
    }
    return expanded;
  }

  XmlElement xml(String path, {bool xhtml = false}) {
    final data = bytes(path, limit: _maxXmlBytes);
    if ((_xmlBytes += data.length) > _maxTotalXmlBytes) throw _tooLarge;
    final events = <XmlEvent>[];
    var depth = 0;
    for (final event in parseEvents(
      _decodeMarkup(data),
      entityMapping: _SafeEntityMapping(xhtml),
      validateNesting: true,
      validateDocument: true,
    )) {
      if (++_xmlEvents > _maxXmlEvents) throw _tooLarge;
      switch (event) {
        case XmlStartElementEvent(:final isSelfClosing):
          if (depth + 1 > _maxXmlDepth || event.attributes.length > 256) {
            throw _tooLarge;
          }
          if (!isSelfClosing) depth++;
        case XmlEndElementEvent():
          depth--;
        case XmlDoctypeEvent(:final internalSubset):
          // Common legacy external XHTML/NCX doctypes are inert in package:xml.
          // No internal declarations are accepted, and no URI is dereferenced.
          if (internalSubset != null) throw _corrupted;
          continue;
        case XmlProcessingEvent() || XmlCommentEvent():
          continue;
        default:
          break;
      }
      events.add(event);
    }
    final roots = const XmlNodeDecoder()
        .convert(events)
        .whereType<XmlElement>();
    if (roots.length != 1) throw _corrupted;
    return roots.single;
  }
}

class _ZipMember {
  _ZipMember(
    this.offset,
    this.flags,
    this.packed,
    this.size,
    this.crc,
    this.method,
  );

  final int offset;
  final int flags;
  int? start;
  final int packed;
  final int size;
  final int crc;
  final int method;
}

extension _ZipFields on ByteData {
  int _u16(int offset) => getUint16(offset, Endian.little);
  int _u32(int offset) => getUint32(offset, Endian.little);
}

bool _matchBytes(Uint8List a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

String _decodeMarkup(Uint8List bytes) {
  if (bytes.length >= 2) {
    final marker = bytes[0] << 8 | bytes[1];
    final endian = switch (marker) {
      0xfeff || 0x003c => Endian.big,
      0xfffe || 0x3c00 => Endian.little,
      _ => null,
    };
    if (endian != null) {
      if (bytes.length.isOdd) throw _corrupted;
      final data = ByteData.sublistView(bytes);
      final start = marker == 0xfeff || marker == 0xfffe ? 2 : 0;
      final units = Uint16List((bytes.length - start) ~/ 2);
      for (var i = 0; i < units.length; i++) {
        units[i] = data.getUint16(start + i * 2, endian);
      }
      return String.fromCharCodes(units);
    }
  }
  return utf8.decode(bytes);
}

class _SafeEntityMapping extends XmlDefaultEntityMapping {
  _SafeEntityMapping(bool xhtml)
    : super(
        (xhtml
                ? const XmlDefaultEntityMapping.html5()
                : const XmlDefaultEntityMapping.xml())
            .entities,
      );

  static final _entity = RegExp(r'&([a-zA-Z0-9#]{1,32});');

  // Fixed lookup only, with a bounded search from each ampersand. For unknown
  // named entities keep the literal; never process DTD-defined substitutions.
  @override
  String decode(String input) => input.replaceAllMapped(
    _entity,
    (match) => decodeEntity(match[1]!) ?? match[0]!,
  );
}

typedef _EpubLink = ({String path, String fragment});

/// Resolve an OCF-relative URI in the archive namespace, not the host FS.
_EpubLink? _resolveLink(String base, String? href) {
  if (href == null || href.length > _maxHrefLength) return null;
  final value = href.trim();
  if (value.isEmpty ||
      value.startsWith('/') ||
      _uriScheme.hasMatch(value) ||
      _invalidPathCharacter.hasMatch(value)) {
    return null;
  }
  final hash = value.indexOf('#');
  final rawPath = hash < 0 ? value : value.substring(0, hash);
  if (rawPath.contains('?')) return null;
  try {
    final fragment = hash < 0
        ? ''
        : Uri.decodeComponent(value.substring(hash + 1));
    if (rawPath.isEmpty) {
      return base.isEmpty ? null : (path: base, fragment: fragment);
    }
    final parts = base.isEmpty ? <String>[] : (base.split('/')..removeLast());
    for (final part in rawPath.split('/')) {
      final segment = Uri.decodeComponent(part);
      if (segment.isEmpty ||
          segment.contains('/') ||
          _invalidPathCharacter.hasMatch(segment)) {
        return null;
      }
      if (segment == '.') continue;
      if (segment == '..') {
        if (parts.isEmpty) return null;
        parts.removeLast();
      } else {
        parts.add(segment);
      }
    }
    return parts.isEmpty ? null : (path: parts.join('/'), fragment: fragment);
  } on ArgumentError {
    // Invalid percent escapes cannot point to an OCF resource.
    return null;
  } on FormatException {
    return null;
  }
}
