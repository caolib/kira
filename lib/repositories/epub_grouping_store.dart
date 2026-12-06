import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/app_logger.dart';
import '../utils/app_storage.dart';
import '../utils/json_helpers.dart';
import 'epub_library.dart';

/// Persistent display-only overrides. Book IDs, files and reading data stay intact.
///
/// Every read uses current preferences. Invalid records (including unknown
/// fields or conflicting membership) reject the entire operation, never fall
/// back to an empty state that a later edit could silently overwrite.
class EpubGroupingStore extends ChangeNotifier {
  EpubGroupingStore._() : _prefs = null;

  static final EpubGroupingStore _instance = EpubGroupingStore._();
  factory EpubGroupingStore() => _instance;

  @visibleForTesting
  EpubGroupingStore.forTesting({Future<SharedPreferences>? prefs})
    : _prefs = prefs;

  static const preferenceKey = 'local_bookshelf_epub_groups_v1';

  /// Validate a backup record before restoring it. No I/O or notifications.
  /// Invalid JSON, structure or membership throws [FormatException].
  static void validateRecord(String raw) => _decodeRecord(raw);

  static _GroupingState _decodeRecord(String raw) =>
      _GroupingState.fromJson(jsonDecode(raw));

  final Future<SharedPreferences>? _prefs;
  Future<SharedPreferences> get _preferences =>
      _prefs ?? AppStorage.sharedPreferences();
  Future<void>? _queue;
  bool _restoring = false;
  int _restoreEpoch = 0;

  // Only a library snapshot, not a preferences cache. It lets edits reject
  // stale/partial selections and validate the complete visible permutation.
  List<EpubBook>? _books;

  Future<List<EpubBookGroup>> groupBooks(List<EpubBook> books) {
    final snapshot = List<EpubBook>.unmodifiable(books);
    return _enqueue(() async {
      // Automatic display retains groupEpubBooks' permissive ID behavior.
      // Only persisted membership and editing selections require real hashes.
      final state = _read(await _preferences);
      final groups = _groupBooks(snapshot, state);
      _books = snapshot;
      return groups;
    });
  }

  /// Select at least two current works, including every visible volume.
  /// Hidden members of selected manual works move too, so reimports reconnect.
  /// A selected manual identity is retained; otherwise a new identity is made.
  Future<void> mergeGroups(
    List<EpubBookGroup> groups, {
    required String title,
  }) {
    final snapshot = groups.map(_snapshotGroup).toList(growable: false);
    return _mutate((state) {
      final name = _title(title);
      if (snapshot.length < 2 ||
          snapshot.map((group) => group.key).toSet().length !=
              snapshot.length) {
        throw ArgumentError('Select at least two distinct EPUB works');
      }
      final selected = _resolveGroups(state, snapshot);
      final manual = [for (final group in selected) ?state.find(group.key)];
      final members = <String>{
        for (final group in selected)
          for (final book in group.books) book.id,
        for (final record in manual) ...record.bookIds,
      };
      final visible = sortEpubVolumes([
        for (final group in selected) ...group.books,
      ]).map((book) => book.id).toSet();
      final hidden = members.difference(visible).toList()..sort();
      final id = manual.isEmpty ? _newId(state) : manual.first.id;
      final merged = _ManualGroup(
        id: id,
        title: name,
        bookIds: [...visible, ...hidden],
      );
      return _GroupingState(
        groups: [..._withoutMembers(state.groups, members), merged],
        detachedBookIds: state.detachedBookIds.difference(members),
      );
    });
  }

  /// Renaming an automatic work freezes its current visible membership.
  Future<void> renameGroup(EpubBookGroup group, String title) {
    final snapshot = _snapshotGroup(group);
    return _mutate((state) {
      final name = _title(title);
      final current = _resolveGroups(state, [snapshot]).single;
      final record = _recordFor(state, current);
      return _replace(state, record.copyWith(title: name));
    });
  }

  /// [bookIds] must be a complete permutation of the current visible volumes.
  /// Hidden members retain their relative slots, rather than losing their order.
  Future<void> reorderGroup(EpubBookGroup group, List<String> bookIds) {
    final snapshot = _snapshotGroup(group);
    final order = List<String>.of(bookIds);
    return _mutate((state) {
      final current = _resolveGroups(state, [snapshot]).single;
      final visible = current.books.map((book) => book.id).toSet();
      if (order.length != visible.length ||
          order.toSet().length != order.length ||
          !order.every(visible.contains)) {
        throw ArgumentError(
          'EPUB order must include every visible volume once',
        );
      }
      final record = _recordFor(state, current);
      final previous = record.order.isEmpty ? record.bookIds : record.order;
      var index = 0;
      final complete = [
        for (final id in previous)
          if (visible.contains(id)) order[index++] else id,
      ];
      return _replace(state, record.copyWith(order: complete));
    });
  }

  /// Detached volumes stay singletons until explicitly grouped again.
  /// Detaching from an automatic work leaves its other volumes automatic.
  Future<void> detachBooks(EpubBookGroup group, Set<String> bookIds) {
    final snapshot = _snapshotGroup(group);
    final ids = Set<String>.of(bookIds);
    return _mutate((state) {
      final current = _resolveGroups(state, [snapshot]).single;
      final visible = current.books.map((book) => book.id).toSet();
      if (ids.isEmpty || !ids.every(visible.contains)) {
        throw ArgumentError('Select existing visible EPUB volumes to detach');
      }
      return _GroupingState(
        groups: _withoutMembers(state.groups, ids),
        detachedBookIds: {...state.detachedBookIds, ...ids},
      );
    });
  }

  Future<void> _mutate(_GroupingState Function(_GroupingState) edit) {
    final epoch = _restoreEpoch;
    if (_restoring) {
      return Future<void>.error(
        StateError('EPUB grouping is paused for restore'),
      );
    }
    return _enqueue(() async {
      _checkRestore(epoch);
      final prefs = await _preferences;
      _checkRestore(epoch);
      final next = edit(_read(prefs));
      _checkRestore(epoch);
      await _commit(prefs, next);
      notifyListeners();
    });
  }

  void _checkRestore(int epoch) {
    if (_restoring || epoch != _restoreEpoch) {
      throw StateError('EPUB grouping edit was cancelled by restore');
    }
  }

  Future<T> _enqueue<T>(Future<T> Function() action) async {
    final previous = _queue;
    final done = Completer<void>();
    _queue = done.future;
    try {
      if (previous != null) await previous;
      return await action();
    } catch (error, stack) {
      _logFailure('operation', error, stack);
      rethrow;
    } finally {
      if (identical(_queue, done.future)) _queue = null;
      done.complete();
    }
  }

  Future<void> _commit(SharedPreferences prefs, _GroupingState next) async {
    final original = prefs.get(preferenceKey);
    // _read already validated the original preference type and structure.
    try {
      if (!await prefs.setString(preferenceKey, jsonEncode(next.toJson()))) {
        throw StateError('EPUB grouping persistence failed');
      }
    } catch (error, stack) {
      // The plugin may have updated its cache before reporting disk failure.
      // Restore the exact JSON (or absence), not a normalized reconstruction.
      try {
        final ok = switch (original) {
          null => await prefs.remove(preferenceKey),
          final String value => await prefs.setString(preferenceKey, value),
          _ => throw StateError('Invalid original EPUB grouping preference'),
        };
        if (!ok) throw StateError('EPUB grouping compensation failed');
      } catch (rollbackError, rollbackStack) {
        _logFailure('compensation', rollbackError, rollbackStack);
      }
      Error.throwWithStackTrace(error, stack);
    }
  }

  /// Close the write gate immediately; active writes finish, queued edits fail.
  Future<void> pauseForRestore() {
    _restoring = true;
    _restoreEpoch++;
    return flush();
  }

  void resumeAfterRestore() => _restoring = false;

  Future<void> flush() async {
    while (_queue != null) {
      await _queue;
    }
  }

  /// Validate current restored data and notify. This never writes preferences.
  Future<void> reloadFromPrefs() => _enqueue(() async {
    _read(await _preferences);
    notifyListeners();
  });

  List<EpubBookGroup> _resolveGroups(
    _GroupingState state,
    List<EpubBookGroup> requested,
  ) {
    for (final group in requested) {
      _validateBooks(group.books);
      if (group.books.isEmpty) {
        throw ArgumentError('An EPUB work must have visible volumes');
      }
    }
    // Before the first groupBooks call the supplied groups are the snapshot.
    // Call groupBooks after library changes to validate against the latest list.
    final available =
        _books ??
        <String, EpubBook>{
          for (final group in requested)
            for (final book in group.books) book.id: book,
        }.values.toList();
    final current = {
      for (final group in _groupBooks(available, state)) group.key: group,
    };
    return [
      for (final group in requested) _resolveGroup(current[group.key], group),
    ];
  }

  static EpubBookGroup _resolveGroup(
    EpubBookGroup? current,
    EpubBookGroup requested,
  ) {
    final expected = current?.books.map((book) => book.id).toSet();
    if (current == null ||
        expected!.length != requested.books.length ||
        !requested.books.every((book) => expected.contains(book.id))) {
      throw ArgumentError(
        'EPUB work is missing, stale or only partly selected',
      );
    }
    return current;
  }

  static _ManualGroup _recordFor(_GroupingState state, EpubBookGroup group) =>
      state.find(group.key) ??
      _ManualGroup(
        id: _newId(state),
        title: _title(group.title),
        bookIds: group.books.map((book) => book.id).toList(),
      );

  static _GroupingState _replace(_GroupingState state, _ManualGroup next) =>
      _GroupingState(
        groups: [..._withoutMembers(state.groups, next.bookIds.toSet()), next],
        detachedBookIds: state.detachedBookIds.difference(next.bookIds.toSet()),
      );

  static List<_ManualGroup> _withoutMembers(
    List<_ManualGroup> groups,
    Set<String> removed,
  ) => [
    for (final group in groups)
      if (group.bookIds.any((id) => !removed.contains(id)))
        group.copyWith(
          bookIds: group.bookIds.where((id) => !removed.contains(id)).toList(),
          order: group.order.where((id) => !removed.contains(id)).toList(),
        ),
  ];

  static List<EpubBookGroup> _groupBooks(
    List<EpubBook> books,
    _GroupingState state,
  ) {
    final byId = {for (final book in books) book.id: book};
    final claimed = <String>{};
    final groups = <EpubBookGroup>[];
    for (final record in state.groups) {
      claimed.addAll(record.bookIds);
      final visible = sortEpubVolumes([
        for (final id in record.bookIds) ?byId[id],
      ]);
      if (visible.isEmpty) continue;
      if (record.order.isNotEmpty) {
        final positions = {
          for (final (index, id) in record.order.indexed) id: index,
        };
        visible.sort((a, b) => positions[a.id]!.compareTo(positions[b.id]!));
      }
      groups.add(
        EpubBookGroup(
          key: record.key,
          title: record.title,
          books: List.unmodifiable(visible),
          isManual: true,
        ),
      );
    }
    for (final book in books) {
      if (state.detachedBookIds.contains(book.id)) {
        claimed.add(book.id);
        groups.add(
          EpubBookGroup(
            key: 'book:${book.id}',
            title: book.title,
            books: List.unmodifiable([book]),
          ),
        );
      }
    }
    groups.addAll(
      groupEpubBooks(
        books.where((book) => !claimed.contains(book.id)).toList(),
      ),
    );
    groups.sort((a, b) {
      final byTitle = a.title.compareTo(b.title);
      return byTitle == 0 ? a.key.compareTo(b.key) : byTitle;
    });
    return List.unmodifiable(groups);
  }

  static EpubBookGroup _snapshotGroup(EpubBookGroup group) => EpubBookGroup(
    key: group.key,
    title: group.title,
    books: List.unmodifiable(group.books),
    isManual: group.isManual,
  );

  static void _validateBooks(List<EpubBook> books) {
    final ids = <String>{};
    if (books.any(
      (book) => !EpubLibrary.isBookId(book.id) || !ids.add(book.id),
    )) {
      throw ArgumentError('EPUB volumes need distinct valid book IDs');
    }
  }

  static String _title(String value) {
    final title = value.trim();
    if (title.isEmpty) {
      throw ArgumentError('EPUB group title must not be empty');
    }
    return title;
  }

  static String _newId(_GroupingState state) {
    final random = Random.secure();
    String id;
    do {
      id = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
    } while (state.groups.any((group) => group.id == id));
    return id;
  }

  static _GroupingState _read(SharedPreferences prefs) {
    final raw = prefs.get(preferenceKey);
    if (raw == null) return const _GroupingState();
    if (raw is! String) {
      throw const FormatException('EPUB grouping preference must be JSON text');
    }
    return _decodeRecord(raw);
  }

  static void _logFailure(String action, Object error, StackTrace stack) {
    unawaited(
      AppLogger.instance.recordWarning(
        error,
        stackTrace: stack,
        source: 'epub.grouping',
        context: {'action': action},
      ),
    );
  }
}

class _GroupingState {
  const _GroupingState({
    this.groups = const [],
    this.detachedBookIds = const {},
  });

  final List<_ManualGroup> groups;
  final Set<String> detachedBookIds;

  _ManualGroup? find(String key) =>
      groups.where((group) => group.key == key).firstOrNull;

  Map<String, Object?> toJson() => {
    'version': 1,
    'groups': groups.map((group) => group.toJson()).toList(),
    'detachedBookIds': detachedBookIds.toList()..sort(),
  };

  factory _GroupingState.fromJson(Object? value) {
    final json = _object(value);
    _fields(json, {'version', 'groups', 'detachedBookIds'});
    if (json['version'] is! int || jsonInt(json, 'version') != 1) {
      throw const FormatException('Unsupported EPUB grouping version');
    }
    if (json['groups'] is! List) {
      throw const FormatException('EPUB groups must be a list');
    }
    final groups = jsonList(json, 'groups').map(_ManualGroup.fromJson).toList();
    final ids = <String>{};
    final members = <String>{};
    for (final group in groups) {
      if (!ids.add(group.id) || group.bookIds.any((id) => !members.add(id))) {
        throw const FormatException(
          'Conflicting EPUB group identity or member',
        );
      }
    }
    final detached = _bookIds(json, 'detachedBookIds');
    if (detached.any(members.contains)) {
      throw const FormatException(
        'An EPUB cannot be both grouped and detached',
      );
    }
    return _GroupingState(groups: groups, detachedBookIds: detached.toSet());
  }
}

class _ManualGroup {
  const _ManualGroup({
    required this.id,
    required this.title,
    required this.bookIds,
    this.order = const [],
  });

  final String id;
  final String title;
  final List<String> bookIds;
  final List<String> order;
  String get key => 'manual:$id';

  _ManualGroup copyWith({
    String? title,
    List<String>? bookIds,
    List<String>? order,
  }) => _ManualGroup(
    id: id,
    title: title ?? this.title,
    bookIds: bookIds ?? this.bookIds,
    order: order ?? this.order,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'bookIds': bookIds,
    'order': order,
  };

  factory _ManualGroup.fromJson(Object? value) {
    final json = _object(value);
    _fields(json, {'id', 'title', 'bookIds'}, optional: {'order'});
    final id = _string(json, 'id');
    final title = _string(json, 'title');
    final books = _bookIds(json, 'bookIds');
    if (books.isEmpty) {
      throw const FormatException('A manual EPUB group must retain members');
    }
    final order = json.containsKey('order')
        ? _bookIds(json, 'order')
        : <String>[];
    if (order.isNotEmpty &&
        (order.length != books.length || !order.every(books.contains))) {
      throw const FormatException(
        'EPUB group order must be a full permutation',
      );
    }
    return _ManualGroup(id: id, title: title, bookIds: books, order: order);
  }
}

Map<String, dynamic> _object(Object? value) {
  final json = jsonMap({'value': value}, 'value');
  if (json == null) {
    throw const FormatException('EPUB grouping record must be an object');
  }
  return json;
}

void _fields(
  Map<String, dynamic> json,
  Set<String> required, {
  Set<String> optional = const {},
}) {
  if (!required.every(json.containsKey) ||
      json.keys.any(
        (key) => !required.contains(key) && !optional.contains(key),
      )) {
    throw const FormatException('Missing or unknown EPUB grouping fields');
  }
}

String _string(Map<String, dynamic> json, String key) {
  final value = jsonString(json, key);
  if (json[key] is! String || value.isEmpty || value.trim() != value) {
    throw const FormatException(
      'EPUB grouping text must be nonempty and trimmed',
    );
  }
  return value;
}

List<String> _bookIds(Map<String, dynamic> json, String key) {
  if (json[key] is! List) {
    throw const FormatException('EPUB book IDs must be a list');
  }
  final result = <String>[];
  final known = <String>{};
  for (final value in jsonList(json, key)) {
    if (value is! String || !EpubLibrary.isBookId(value) || !known.add(value)) {
      throw const FormatException('EPUB book IDs must be valid and distinct');
    }
    result.add(value);
  }
  return result;
}
