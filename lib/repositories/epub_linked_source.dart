import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

/// A persisted original, never a path into the mobile file picker's cache.
enum EpubLinkKind { file, android, ios }

class EpubLink {
  const EpubLink(this.kind, this.token);

  final EpubLinkKind kind;
  final String token;

  static EpubLink? fromJson(Object? raw) {
    if (raw case {
      'kind': final String kind,
      'token': final String token,
    } when token.isNotEmpty && token.length <= 64 * 1024) {
      for (final value in EpubLinkKind.values) {
        if (value.name == kind) return EpubLink(value, token);
      }
    }
    return null;
  }

  Map<String, String> toJson() => {'kind': kind.name, 'token': token};
}

/// A selected file; mobile tickets are valid only for this picker session.
typedef EpubFileSelection = ({String name, String? path, String? ticket});

class EpubLinkedSourceAccess {
  const EpubLinkedSourceAccess();

  static const _channel = MethodChannel('io.github.caolib.kira/epub_source');

  EpubLinkKind? get _kind {
    if (Platform.isAndroid) return EpubLinkKind.android;
    if (Platform.isIOS) return EpubLinkKind.ios;
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      return EpubLinkKind.file;
    }
    return null;
  }

  bool get supported => _kind != null;

  Future<List<EpubFileSelection>> pick(String title) async {
    if (_kind == EpubLinkKind.android || _kind == EpubLinkKind.ios) {
      final files = await _channel.invokeListMethod<Object?>('pick');
      return [
        for (final file in files ?? const [])
          if (file case {
            'name': final String name,
            'ticket': final String ticket,
          })
            (name: name, path: null, ticket: ticket),
      ];
    }
    final files = await FilePicker.pickFiles(
      dialogTitle: title,
      type: FileType.custom,
      allowedExtensions: const ['epub'],
    );
    return [
      for (final file in files)
        (name: file.name, path: file.path, ticket: null),
    ];
  }

  Future<void> discardSelection(Iterable<String> tickets) async {
    final ids = tickets.toList();
    if (ids.isEmpty) return;
    await _channel.invokeMethod<void>('discardSelection', ids);
  }

  Future<void> stageSelection(String ticket, String path, int limit) =>
      _channel.invokeMethod<void>('stageSelection', {
        'ticket': ticket,
        'path': path,
        'limit': limit,
      });

  Future<EpubLink> linkSelection(String ticket) async {
    final kind = _kind;
    final token = await _channel.invokeMethod<String>('linkSelection', ticket);
    final link = EpubLink.fromJson({'kind': kind?.name, 'token': token});
    if (link == null) throw PlatformException(code: 'source_unavailable');
    return link;
  }

  Future<void> stage(EpubLink link, String path, int limit) =>
      _invoke('stage', link, {'path': path, 'limit': limit});

  Future<void> verify(EpubLink link, String digest, int size) =>
      _invoke('verify', link, {'digest': digest, 'size': size});

  Future<void> delete(EpubLink link, String digest, int size) =>
      _invoke('delete', link, {'digest': digest, 'size': size});

  Future<void> release(EpubLink link) async {
    if (link.kind == EpubLinkKind.android && _kind == link.kind) {
      await _invoke('release', link, const {});
    }
  }

  Future<void> _invoke(
    String method,
    EpubLink link,
    Map<String, Object> arguments,
  ) async {
    if (link.kind != _kind || link.kind == EpubLinkKind.file) {
      throw PlatformException(code: 'source_unavailable');
    }
    await _channel.invokeMethod<void>(method, {
      ...arguments,
      'token': link.token,
    });
  }
}
