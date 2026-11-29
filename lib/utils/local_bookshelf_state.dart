import 'dart:async';

import 'app_logger.dart';
import 'app_storage.dart';

enum LocalBookshelfSection { comic, novel, imported }

/// Device-local presentation state, deliberately absent from BackupSchema.
class LocalBookshelfState {
  LocalBookshelfState({AppPreferences? preferences})
    : _preferences = preferences ?? AppStorage.preferences;

  static const storageKey = 'local_bookshelf_collapsed_sections_v1';
  static const defaultCollapsed = {
    LocalBookshelfSection.comic,
    LocalBookshelfSection.novel,
  };

  final AppPreferences _preferences;
  Future<void>? _pending;

  Future<T> _serial<T>(Future<T> Function() action) async {
    final previous = _pending;
    final done = Completer<void>();
    _pending = done.future;
    try {
      await previous;
      return await action();
    } finally {
      done.complete();
      if (identical(_pending, done.future)) _pending = null;
    }
  }

  Future<Set<LocalBookshelfSection>> readCollapsed() => _serial(() async {
    final names = await _preferences.getStringList(storageKey);
    if (names == null) return Set.of(defaultCollapsed);
    return {
      for (final section in LocalBookshelfSection.values)
        if (names.contains(section.name)) section,
    };
  });

  Future<void> saveCollapsed(Set<LocalBookshelfSection> collapsed) {
    final names = [
      for (final section in LocalBookshelfSection.values)
        if (collapsed.contains(section)) section.name,
    ];
    return _serial(() async {
      final original = await _preferences.getStringList(storageKey);
      try {
        if (!await _preferences.setStringList(storageKey, names)) {
          throw StateError('Failed to save local bookshelf folding state');
        }
      } catch (error, stack) {
        // The prefs plugin may update its cache before reporting a failed write.
        try {
          final restored = original == null
              ? await _preferences.remove(storageKey)
              : await _preferences.setStringList(storageKey, original);
          if (!restored) {
            throw StateError('Failed to restore local bookshelf folding state');
          }
        } catch (rollbackError, rollbackStack) {
          unawaited(
            AppLogger.instance.recordWarning(
              rollbackError,
              stackTrace: rollbackStack,
              source: 'local_bookshelf.fold_rollback',
            ),
          );
        }
        Error.throwWithStackTrace(error, stack);
      }
    });
  }
}
