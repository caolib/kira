import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/chapter.dart';
import 'package:kira/utils/app_logger.dart';
import 'package:kira/utils/download_manager.dart';
import 'package:kira/utils/download_root.dart';
import 'package:kira/utils/novel_download_manager.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../test_helpers.dart';

const _key = 'download_save_directory';

class _Paths extends PathProviderPlatform {
  _Paths(this.documents);
  final String documents;

  @override
  Future<String> getApplicationDocumentsPath() async => documents;
}

// Simulate platforms that change storage before reporting a failed write.
class _Preferences extends InMemorySharedPreferencesStore {
  _Preferences() : super.empty();
  bool failNext = false;
  bool throwNext = false;

  bool _result(String key, bool saved) {
    if (key != 'flutter.$_key') return saved;
    if (throwNext) {
      throwNext = false;
      throw const FileSystemException('prefs unavailable');
    }
    if (failNext) {
      failNext = false;
      return false;
    }
    return saved;
  }

  @override
  Future<bool> setValue(String type, String key, Object value) async =>
      _result(key, await super.setValue(type, key, value));

  @override
  Future<bool> remove(String key) async =>
      _result(key, await super.remove(key));
}

Future<void> _seed(Directory root) async {
  final comics = <String, Object>{};
  for (final book in ['first', 'second']) {
    final chapter = Directory(p.join(root.path, book, 'ch'));
    await chapter.create(recursive: true);
    final cover = File(p.join(chapter.parent.path, 'cover.jpg'));
    final page = File(p.join(chapter.path, '001.jpg'));
    await page.writeAsString('page:$book');
    await cover.writeAsString('cover:$book');
    await File(p.join(chapter.parent.path, 'comic.json')).writeAsString(
      jsonEncode({
        'comic': {'name': book, 'path_word': book, 'cover': cover.path},
        'cover_path': cover.path,
      }),
    );
    await File(p.join(chapter.path, 'chapter.json')).writeAsString(
      jsonEncode(
        ChapterDetail(
          uuid: 'ch',
          index: 1,
          name: 'Chapter',
          contents: [page.path, ''],
          isDownloaded: true,
        ).toDownloadJson(),
      ),
    );
    comics[book] = {
      'ch': DownloadedChapterSummary(
        chapterUuid: 'ch',
        chapterName: 'Chapter',
        pageCount: 2,
        savedAt: DateTime.utc(2026),
        failedIndices: const [1],
      ).toJson(),
    };
  }
  await File(
    p.join(root.path, 'manifest.json'),
  ).writeAsString(jsonEncode({'version': 1, 'comics': comics}));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory sandbox;
  late Directory source;
  late Directory target;
  late DownloadManager manager;
  late PathProviderPlatform oldPaths;
  late _Preferences backend;
  late SharedPreferences prefs;

  setUp(() async {
    setupSecureCredentialStoreForTest();
    sandbox = await Directory.systemTemp.createTemp('kira_comic_migration_');
    oldPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _Paths(sandbox.path);
    SharedPreferences.setMockInitialValues({});
    backend = _Preferences();
    SharedPreferencesStorePlatform.instance = backend;
    prefs = await SharedPreferences.getInstance();
    await AppLogger.instance.init();
    source = Directory(p.join(sandbox.path, 'comic_downloads'));
    target = Directory(p.join(sandbox.path, 'target'))..createSync();
    await _seed(source);
    manager = DownloadManager.forTesting(rootDirectory: source);
    await manager.init();
  });

  tearDown(() async {
    manager.dispose();
    PathProviderPlatform.instance = oldPaths;
    SharedPreferences.setMockInitialValues({});
    await sandbox.delete(recursive: true);
    teardownSecureCredentialStoreForTest();
  });

  Future<void> checkLibrary(DownloadManager downloads, Directory root) async {
    expect(p.equals(downloads.rootPath!, root.path), isTrue);
    expect(downloads.localComicCount, 2);
    for (final book in ['first', 'second']) {
      final detail = await downloads.getDownloadedChapterDetail(book, 'ch');
      final page = p.join(root.path, book, 'ch', '001.jpg');
      expect(detail?.contents, [page, '']);
      expect(await File(page).readAsString(), 'page:$book');
      expect(downloads.failedCountOf(book, 'ch'), 1);
      final info = downloads.getLocalComicInfo(book)!;
      expect(info.coverPath, p.join(root.path, book, 'cover.jpg'));
      expect(info.comic.cover, info.coverPath);
    }
  }

  Future<void> checkColdStart(Directory root) async {
    // Recreate the prefs cache, not only the manager; use the real path selection.
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesStorePlatform.instance = backend;
    prefs = await SharedPreferences.getInstance();
    final rebuilt = DownloadManager.forTesting();
    try {
      await rebuilt.init();
      await checkLibrary(rebuilt, root);
    } finally {
      rebuilt.dispose();
    }
  }

  test(
    'copy, validate and commit before removing source; can move back',
    () async {
      final moved = <String>[];
      await manager.setSaveDirectory(
        target.path,
        onProgress: (value) {
          moved.add(value.pathWord);
          expect(value.current, moved.length);
          expect(value.total, 2);
          expect(prefs.getString(_key), isNull);
          expect(
            File(
              p.join(source.path, value.pathWord, 'ch', '001.jpg'),
            ).existsSync(),
            isTrue,
          );
        },
      );
      expect(moved, ['first', 'second']);
      expect(await source.list().isEmpty, isTrue);
      expect(prefs.getString(_key), manager.rootPath);
      await checkLibrary(manager, target);
      await checkColdStart(target);
      await manager.setSaveDirectory(null);
      expect(prefs.getString(_key), isNull);
      expect(await target.list().isEmpty, isTrue);
      await checkColdStart(source);
    },
  );

  test('preserves unrelated files and external cover references', () async {
    final note = File(p.join(source.path, 'first', 'ch', 'notes.txt'));
    await note.writeAsString('keep');
    final info = File(p.join(source.path, 'first', 'comic.json'));
    const url = 'https://example.org/cover.jpg';
    await info.writeAsString(
      jsonEncode({
        'comic': {'cover': url, 'path_word': 'first'},
      }),
    );
    await manager.setSaveDirectory(target.path);
    expect(await note.readAsString(), 'keep');
    expect(
      await File(p.join(target.path, 'first', 'ch', 'notes.txt')).exists(),
      isFalse,
    );
    expect(manager.getLocalComicInfo('first')?.comic.cover, url);
  });

  test(
    'a changed manifest cannot silently drop a chapter on restart',
    () async {
      final manifest = File(p.join(source.path, 'manifest.json'));
      final original = await manifest.readAsString();
      final changed = original.replaceFirst('"page_count":2', '"page_count":3');
      expect(changed, isNot(original));
      await manifest.writeAsString(changed);
      await expectLater(
        manager.setSaveDirectory(target.path),
        throwsFormatException,
      );
      expect(await manifest.readAsString(), changed);
      expect(await target.list().isEmpty, isTrue);
      await checkLibrary(manager, source);
    },
  );

  test('missing book does not publish an incomplete library', () async {
    await Directory(
      p.join(source.path, 'second'),
    ).rename(p.join(sandbox.path, 'unmounted'));
    await expectLater(
      manager.setSaveDirectory(target.path),
      throwsA(isA<FileSystemException>()),
    );
    expect(await target.list().isEmpty, isTrue);
    expect(await File(p.join(source.path, 'manifest.json')).exists(), isTrue);
    expect(await manager.getDownloadedChapterDetail('first', 'ch'), isNotNull);
  });

  test(
    'rejects an alias through a novel directory before creating the target',
    () async {
      final novels = await Directory(
        p.join(sandbox.path, 'novel_downloads'),
      ).create();
      final alias = await Link(
        p.join(sandbox.path, 'alias'),
      ).create(novels.path);
      await expectLater(
        manager.setSaveDirectory(p.join(alias.path, 'sub')),
        throwsArgumentError,
      );
      expect(await novels.list().isEmpty, isTrue);
      await checkLibrary(manager, source);
    },
  );

  test('a failed reset restores the previous custom path on disk', () async {
    await manager.setSaveDirectory(target.path);
    backend.failNext = true;
    await expectLater(
      manager.setSaveDirectory(null),
      throwsA(isA<DownloadDirectoryWriteFailed>()),
    );
    expect(manager.customSaveDirectory, manager.rootPath);
    expect(await source.list().isEmpty, isTrue);
    await checkColdStart(target);
  });

  test(
    'an unconfirmed prefs rollback retains both complete libraries',
    () async {
      backend.throwNext = true;
      backend.failNext = true;
      await expectLater(
        manager.setSaveDirectory(target.path),
        throwsA(isA<FileSystemException>()),
      );
      await checkLibrary(manager, source);
      final other = DownloadManager.forTesting(rootDirectory: target);
      try {
        await other.init();
        await checkLibrary(other, target);
      } finally {
        other.dispose();
      }
    },
  );

  for (final fault in ['out of space', 'truncated', 'same-length corruption']) {
    test('a $fault copy in the second book leaves no partial files', () async {
      manager.dispose();
      manager = DownloadManager.forTesting(
        migrationCopy: (from, to) async {
          if (p.basename(from.path) == '001.jpg' &&
              p.basename(from.parent.parent.path) == 'second') {
            await to.writeAsString(
              fault == 'same-length corruption' ? 'xxxx:second' : 'part',
            );
            if (fault == 'out of space') {
              throw const FileSystemException('out of space');
            }
            return;
          }
          await from.copy(to.path);
        },
      );
      await manager.init();
      final newPath = p.join(target.path, 'missing');
      await expectLater(
        manager.setSaveDirectory(newPath),
        throwsA(isA<FileSystemException>()),
      );
      expect(await target.list().isEmpty, isTrue);
      await checkColdStart(source);
    });
  }

  test(
    'concurrent relocation is refused and chapter reads wait for the committed path',
    () async {
      manager.dispose();
      final copying = Completer<void>();
      final resume = Completer<void>();
      manager = DownloadManager.forTesting(
        migrationCopy: (from, to) async {
          if (!copying.isCompleted) copying.complete();
          await resume.future;
          await from.copy(to.path);
        },
      );
      final move = manager.setSaveDirectory(target.path);
      await copying.future;
      final read = manager.getDownloadedChapterDetail('first', 'ch');
      try {
        await expectLater(manager.setSaveDirectory(null), throwsStateError);
        await expectLater(
          NovelDownloadManager().setSaveDirectory(target.path),
          throwsStateError,
        );
      } finally {
        resume.complete();
        await move;
      }
      expect(
        (await read)?.contents.first,
        p.join(target.path, 'first', 'ch', '001.jpg'),
      );
      await checkColdStart(target);
    },
  );

  test('write probe never truncates or removes an existing file', () async {
    final file = File(p.join(target.path, '.kira_write_probe'));
    await file.writeAsString('original');
    expect(await DownloadManager.isDirectoryWritable(target), isTrue);
    expect(await file.readAsString(), 'original');
    expect(await target.list().length, 1);
  });

  for (final name in ['manifest.json', 'second/keep.txt', 'other.txt']) {
    test(
      'rejects nonempty destination before migrating any book: $name',
      () async {
        final file = File(p.joinAll([target.path, ...name.split('/')]));
        await file.parent.create(recursive: true);
        await file.writeAsString('original');
        final moved = <String>[];
        await expectLater(
          manager.setSaveDirectory(
            target.path,
            onProgress: (value) => moved.add(value.pathWord),
          ),
          throwsA(isA<DownloadTargetNotEmpty>()),
        );
        expect(moved, isEmpty);
        expect(await file.readAsString(), 'original');
        expect(await target.list().length, 1);
        await checkLibrary(manager, source);
      },
    );
  }

  test(
    'rejects default and configured novel roots, ancestors and aliases before creating them',
    () async {
      final custom = p.join(target.path, 'novels');
      await prefs.setString(NovelDownloadManager.saveDirectoryKey, custom);
      for (final path in [
        p.join(sandbox.path, 'novel_downloads'),
        p.join(sandbox.path, 'novel_downloads', 'books'),
        custom,
        target.path,
        p.join(custom, 'nested'),
        p.join(target.path, 'elsewhere', '..', 'novels'),
        if (Platform.isWindows) custom.toUpperCase(),
        p.join(source.path, 'nested'),
        sandbox.path,
      ]) {
        await expectLater(
          manager.setSaveDirectory(path),
          throwsArgumentError,
          reason: path,
        );
      }
      expect(await target.list().isEmpty, isTrue);
      expect(await Directory(p.join(source.path, 'nested')).exists(), isFalse);
      await checkLibrary(manager, source);
    },
  );

  test(
    'unusable explicit target does not silently select the default',
    () async {
      final file = File(p.join(target.path, 'occupied'));
      await file.writeAsString('original');
      await expectLater(
        manager.setSaveDirectory(file.path),
        throwsA(isA<FileSystemException>()),
      );
      expect(prefs.getString(_key), isNull);
      expect(await file.readAsString(), 'original');
      await checkLibrary(manager, source);
    },
  );

  test(
    'invalid metadata in the second book aborts without altering the first',
    () async {
      final bad = File(p.join(source.path, 'second', 'comic.json'));
      await bad.writeAsString('{broken');
      await expectLater(
        manager.setSaveDirectory(target.path),
        throwsFormatException,
      );
      expect(await bad.readAsString(), '{broken');
      expect(await target.list().isEmpty, isTrue);
      expect(
        await manager.getDownloadedChapterDetail('first', 'ch'),
        isNotNull,
      );
      expect(prefs.getString(_key), isNull);
    },
  );

  test(
    'late manifest conflict preserves the new file and the old library',
    () async {
      final conflict = File(p.join(target.path, 'manifest.json'));
      await expectLater(
        manager.setSaveDirectory(
          target.path,
          onProgress: (value) {
            if (value.current == value.total) {
              conflict.writeAsStringSync('external');
            }
          },
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await conflict.readAsString(), 'external');
      expect(await target.list().length, 1);
      await checkLibrary(manager, source);
    },
  );

  for (final throws in [false, true]) {
    test(
      'prefs ${throws ? 'throw' : 'false'} restores old setting and all books',
      () async {
        backend.failNext = !throws;
        backend.throwNext = throws;
        await expectLater(
          manager.setSaveDirectory(target.path),
          throwsA(
            throws
                ? isA<FileSystemException>()
                : isA<DownloadDirectoryWriteFailed>(),
          ),
        );
        expect(manager.customSaveDirectory, isNull);
        expect(prefs.getString(_key), isNull);
        await prefs.reload();
        expect(prefs.getString(_key), isNull);
        expect(await target.list().isEmpty, isTrue);
        await checkLibrary(manager, source);
        await checkColdStart(source);
      },
    );
  }
}
