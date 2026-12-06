import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/repositories/epub_grouping_store.dart';
import 'package:kira/repositories/epub_library.dart';
import 'package:kira/utils/app_logger.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _PreferencesPlatform platform;
  late EpubGroupingStore store;
  late Directory logRoot;
  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');

  setUpAll(() async {
    logRoot = await Directory.systemTemp.createTemp('epub_grouping_test_logs_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, (_) async => logRoot.path);
    final initial = _PreferencesPlatform()..install();
    initial.values['flutter.app_logging_enabled'] = true;
    await AppLogger.instance.init();
    initial.dispose();
  });

  tearDownAll(() async {
    await AppLogger.instance.readEntries();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, null);
    await logRoot.delete(recursive: true);
  });

  setUp(() {
    platform = _PreferencesPlatform()..install();
    store = EpubGroupingStore.forTesting();
  });

  tearDown(() async {
    await store.flush();
    store.dispose();
    platform.dispose();
  });

  test('default factory is a singleton; testing stores are independent', () {
    expect(EpubGroupingStore(), same(EpubGroupingStore()));
    expect(store, isNot(same(EpubGroupingStore())));
    final other = EpubGroupingStore.forTesting();
    expect(store, isNot(same(other)));
    other.dispose();
  });

  test(
    'unclaimed books keep automatic behavior; volume sorting is public',
    () async {
      final one = _book(1, '星间旅记 第1卷');
      final two = _book(2, '星间旅记 第2卷');
      final special = _book(3, '星间旅记 SS');
      final standalone = _book(4, '独立作品');
      final other = _book(5, '另一系列', series: '别名', position: 0.5);
      final books = [special, two, standalone, one, other];
      final expected = groupEpubBooks(books);
      var notifications = 0;
      store.addListener(() => notifications++);
      final actual = await store.groupBooks(books);
      expect(_describe(actual), _describe(expected));
      expect(actual.every((group) => !group.isManual), isTrue);
      expect(sortEpubVolumes(books).map((book) => book.id), [
        other.id,
        one.id,
        two.id,
        special.id,
        standalone.id,
      ]);
      expect(platform.writes, 0);
      expect(notifications, 0);
    },
  );

  test(
    'automatic display keeps arbitrary in-memory IDs, but edits reject them',
    () async {
      const books = [
        EpubBook(id: 'dated', title: '独立作品'),
        EpubBook(id: 'undated', title: '另一本书'),
        EpubBook(id: 'first', title: '系列 第1卷'),
        EpubBook(id: 'latest', title: '系列 第2卷'),
        EpubBook(id: 'special', title: '系列 SS'),
      ];
      final expected = groupEpubBooks(books);
      var notifications = 0;
      store.addListener(() => notifications++);
      final groups = await store.groupBooks(books);
      expect(_describe(groups), _describe(expected));
      expect(groups.expand((group) => group.books), hasLength(5));
      await expectLater(
        store.renameGroup(groups.first, '不能持久化'),
        throwsArgumentError,
      );
      await expectLater(
        store.mergeGroups(groups, title: '不能持久化'),
        throwsArgumentError,
      );
      await expectLater(
        store.reorderGroup(
          groups.first,
          groups.first.books.map((book) => book.id).toList(),
        ),
        throwsArgumentError,
      );
      await expectLater(
        store.detachBooks(groups.first, {groups.first.books.first.id}),
        throwsArgumentError,
      );
      expect(platform.value, isNull);
      expect(platform.writes, 0);
      expect(notifications, 0);

      final realBooks = [_book(1, '真实甲'), _book(2, '真实乙')];
      await store.mergeGroups(
        await store.groupBooks(realBooks),
        title: '已覆盖作品',
      );
      final mixed = [...realBooks, ...books];
      final combined = await store.groupBooks(mixed);
      expect(
        _describe(combined.where((group) => !group.isManual).toList()),
        _describe(expected),
      );
      expect(
        combined.singleWhere((group) => group.isManual).books,
        hasLength(2),
      );
    },
  );

  test(
    'merge all visible volumes across authors and series; restart persists',
    () async {
      final books = [
        _book(1, '甲作品 第2卷', author: '甲'),
        _book(2, '甲作品 第1卷', author: '甲'),
        _book(3, '乙作品', author: '乙', series: '乙系列', position: 0.5),
      ];
      var notifications = 0;
      store.addListener(() => notifications++);
      await store.mergeGroups(
        await store.groupBooks(books),
        title: '  自定义作品  ',
      );
      expect(notifications, 1);
      var group = (await store.groupBooks(books)).single;
      expect(group.title, '自定义作品');
      expect(group.isManual, isTrue);
      expect(group.key, startsWith('manual:'));
      expect(group.books.map((book) => book.id), [
        books[2].id,
        books[1].id,
        books[0].id,
      ]);
      final key = group.key;
      final record = platform.value;
      expect(record, isA<String>());
      for (var restart = 0; restart < 3; restart++) {
        await store.flush();
        store.dispose();
        SharedPreferences.resetStatic();
        store = EpubGroupingStore.forTesting();
        group = (await store.groupBooks(books.reversed.toList())).single;
        expect(group.key, key);
        expect(group.title, '自定义作品');
        expect(group.isManual, isTrue);
        expect(platform.value, record);
      }
      expect(platform.writes, 1);
    },
  );

  test(
    'manual title never absorbs later imports or matching series volumes',
    () async {
      final a = _book(1, '作品 第1卷');
      final b = _book(2, '作品 第2卷');
      await store.renameGroup((await store.groupBooks([a, b])).single, '作品');
      final c = _book(3, '作品 第3卷');
      final d = _book(4, '作品 第4卷');
      final exact = _book(5, '作品', author: '他人');
      final groups = await store.groupBooks([a, b, c, d, exact]);
      expect(groups, hasLength(3));
      expect(
        groups.singleWhere((group) => group.isManual).books.map((b) => b.id),
        [a.id, b.id],
      );
      expect(
        groups
            .singleWhere((group) => group.books.contains(c))
            .books
            .map((b) => b.id),
        [c.id, d.id],
      );
      expect(
        groups.singleWhere((group) => group.books.contains(exact)).isManual,
        isFalse,
      );
    },
  );

  test(
    'rename and reorder retain manual identity and preserve a sole volume title',
    () async {
      final a = _book(1, '原书 第1卷');
      final b = _book(2, '原书 第2卷');
      final groups = await store.groupBooks([b, a]);
      await store.renameGroup(groups.single, '  手动名  ');
      final group = (await store.groupBooks([a, b])).single;
      final key = group.key;
      var notifications = 0;
      store.addListener(() => notifications++);
      await store.renameGroup(group, '另一个名字');
      await store.reorderGroup(group, [b.id, a.id]);
      await store.detachBooks(group, {a.id});
      expect(notifications, 3);
      var result = await store.groupBooks([b]);
      expect(result.single.key, key);
      expect(result.single.title, '另一个名字');
      expect(result.single.isManual, isTrue);
      store.dispose();
      store = EpubGroupingStore.forTesting();
      result = await store.groupBooks([a, b]);
      expect(result.singleWhere((g) => g.isManual).key, key);
      expect(result.singleWhere((g) => g.isManual).title, '另一个名字');
      expect(result.singleWhere((g) => !g.isManual).books.single.id, a.id);
      await store.detachBooks(result.singleWhere((g) => g.isManual), {b.id});
      expect(
        (await store.groupBooks([a, b])).every((g) => g.books.length == 1),
        isTrue,
      );
      expect(_json(platform.value)['groups'], isEmpty);
    },
  );

  test(
    'reorder automatic work promotes it and is not input-order dependent',
    () async {
      final a = _book(1, '原书 第1卷');
      final b = _book(2, '原书 第2卷');
      final group = (await store.groupBooks([a, b])).single;
      await store.reorderGroup(group, [b.id, a.id]);
      final result = (await store.groupBooks([b, a])).single;
      expect(result.isManual, isTrue);
      expect(result.title, group.title);
      expect(result.books.map((b) => b.id), [b.id, a.id]);
      final recreated = EpubGroupingStore.forTesting();
      addTearDown(recreated.dispose);
      expect(
        (await recreated.groupBooks([a, b])).single.books.map((b) => b.id),
        [b.id, a.id],
      );
    },
  );

  test(
    'detached automatic volumes stay single across missing files and restart',
    () async {
      final a = _book(1, '原书 第1卷');
      final b = _book(2, '原书 第2卷');
      final c = _book(3, '原书 第3卷');
      await store.detachBooks((await store.groupBooks([a, b])).single, {a.id});
      final before = platform.value;
      expect((await store.groupBooks([b, c])).single.books.map((b) => b.id), [
        b.id,
        c.id,
      ]);
      expect(await store.groupBooks([]), isEmpty);
      expect(platform.value, before);
      SharedPreferences.resetStatic();
      final reopened = EpubGroupingStore.forTesting();
      addTearDown(reopened.dispose);
      final groups = await reopened.groupBooks([c, b, a]);
      expect(groups, hasLength(2));
      expect(
        groups.singleWhere((g) => g.books.contains(a)).books.single.id,
        a.id,
      );
      expect(
        groups.singleWhere((g) => g.books.contains(b)).books.map((b) => b.id),
        [b.id, c.id],
      );
      expect(platform.value, before);
      await reopened.mergeGroups(groups, title: '明确重新合并');
      expect((await reopened.groupBooks([a, b, c])).single.books, hasLength(3));
      expect(_json(platform.value)['detachedBookIds'], isEmpty);
    },
  );

  test(
    'missing manual members survive reads and editing another visible member',
    () async {
      final a = _book(1, '原书 第1卷');
      final b = _book(2, '原书 第2卷');
      await store.renameGroup((await store.groupBooks([a, b])).single, '保留名称');
      final original = (await store.groupBooks([a, b])).single;
      final before = platform.value;
      expect(await store.groupBooks([]), isEmpty);
      expect(platform.value, before);
      final visible = (await store.groupBooks([a])).single;
      expect(visible.key, original.key);
      expect(visible.title, original.title);
      await store.renameGroup(visible, '文件缺失时改名');
      await store.reorderGroup(visible, [a.id]);
      SharedPreferences.resetStatic();
      final reopened = EpubGroupingStore.forTesting();
      addTearDown(reopened.dispose);
      final restored = (await reopened.groupBooks([b, a])).single;
      expect(restored.key, original.key);
      expect(restored.title, '文件缺失时改名');
      expect(restored.books.map((b) => b.id), [a.id, b.id]);
    },
  );

  test(
    'reorder a visible subset preserves missing ordered volume slots',
    () async {
      final a = _book(1, '原书 第1卷');
      final b = _book(2, '原书 第2卷');
      final c = _book(3, '原书 第3卷');
      await store.reorderGroup((await store.groupBooks([a, b, c])).single, [
        c.id,
        b.id,
        a.id,
      ]);
      final partial = (await store.groupBooks([a, c])).single;
      await store.reorderGroup(partial, [a.id, c.id]);
      final complete = (await store.groupBooks([c, a, b])).single;
      expect(complete.books.map((b) => b.id), [a.id, b.id, c.id]);
      await store.detachBooks(complete, {b.id});
      final remaining = (await store.groupBooks([a, c])).single;
      expect(remaining.books.map((b) => b.id), [a.id, c.id]);
      expect(_json(platform.value)['detachedBookIds'], [b.id]);
    },
  );

  test(
    'merge manual works carries missing members and removes old memberships',
    () async {
      final a = _book(1, '甲 第1卷');
      final b = _book(2, '甲 第2卷');
      final c = _book(3, '乙 第1卷', author: '乙');
      final d = _book(4, '乙 第2卷', author: '乙');
      final other = _book(5, '旁观作品');
      final initial = await store.groupBooks([a, b, c, d, other]);
      await store.renameGroup(
        initial.singleWhere((g) => g.books.contains(a)),
        '手动甲',
      );
      await store.renameGroup(
        initial.singleWhere((g) => g.books.contains(c)),
        '手动乙',
      );
      final visible = await store.groupBooks([a, c, other]);
      final selected = visible.where((g) => g.isManual).toList();
      final retainedKey = selected.first.key;
      await store.mergeGroups(selected, title: '跨作者合集');
      final json = _json(platform.value);
      final records = json['groups'];
      expect(records, hasLength(1));
      final reopened = EpubGroupingStore.forTesting();
      addTearDown(reopened.dispose);
      final result = await reopened.groupBooks([a, b, c, d, other]);
      final merged = result.singleWhere((g) => g.isManual);
      expect(result, hasLength(2));
      expect(merged.key, retainedKey);
      expect(merged.title, '跨作者合集');
      expect(
        merged.books.map((b) => b.id),
        unorderedEquals([a.id, b.id, c.id, d.id]),
      );
      expect(
        result.expand((g) => g.books).map((b) => b.id).toSet(),
        hasLength(5),
      );
      expect(result.expand((g) => g.books), hasLength(5));
    },
  );

  test(
    'default store reads replacement prefs each time, not a cached future',
    () async {
      final books = [_book(1, '甲'), _book(2, '乙')];
      final singleton = EpubGroupingStore();
      await singleton.mergeGroups(
        await singleton.groupBooks(books),
        title: '原后端',
      );
      platform.seed(
        jsonEncode(
          _state([
            _record('restored', '替换后端', books.map((b) => b.id).toList()),
          ]),
        ),
      );
      SharedPreferences.resetStatic();
      final result = (await singleton.groupBooks(books)).single;
      expect(result.key, 'manual:restored');
      expect(result.title, '替换后端');
      platform.values.clear();
      SharedPreferences.resetStatic();
      expect(await singleton.groupBooks(books), hasLength(2));
      await singleton.reloadFromPrefs();
    },
  );

  test(
    'a fresh store can edit supplied groups before its first groupBooks',
    () async {
      final books = [_book(1, '甲'), _book(2, '乙')];
      await store.mergeGroups(groupEpubBooks(books), title: '直接操作');
      final group = (await store.groupBooks(books)).single;
      final fresh = EpubGroupingStore.forTesting();
      addTearDown(fresh.dispose);
      await fresh.renameGroup(group, '重建后操作');
      expect((await store.groupBooks(books)).single.title, '重建后操作');
    },
  );

  test(
    'invalid and duplicate operations leave preferences untouched and do not notify',
    () async {
      final a = _book(1, '原书 第1卷');
      final b = _book(2, '原书 第2卷');
      final c = _book(3, '独立作品');
      final groups = await store.groupBooks([a, b, c]);
      final series = groups.singleWhere((g) => g.books.length == 2);
      final single = groups.singleWhere((g) => g.books.length == 1);
      final partial = EpubBookGroup(
        key: series.key,
        title: series.title,
        books: [a],
      );
      final duplicate = EpubBookGroup(
        key: series.key,
        title: series.title,
        books: [a, a],
      );
      var notifications = 0;
      store.addListener(() => notifications++);
      final invalid = <Future<void> Function()>[
        () => store.mergeGroups([], title: '名字'),
        () => store.mergeGroups([series], title: '名字'),
        () => store.mergeGroups([series, series], title: '名字'),
        () => store.mergeGroups(groups, title: ' \n '),
        () => store.mergeGroups([partial, single], title: '名字'),
        () => store.renameGroup(series, ' \t '),
        () => store.renameGroup(partial, '名字'),
        () => store.renameGroup(duplicate, '名字'),
        () => store.reorderGroup(series, [a.id]),
        () => store.reorderGroup(series, [a.id, a.id]),
        () => store.reorderGroup(series, [a.id, c.id]),
        () => store.reorderGroup(series, [a.id, b.id, c.id]),
        () => store.detachBooks(series, {}),
        () => store.detachBooks(series, {c.id}),
        () => store.renameGroup(
          EpubBookGroup(key: 'missing', title: '不存在', books: [a]),
          '名字',
        ),
      ];
      for (final operation in invalid) {
        await expectLater(operation(), throwsArgumentError);
      }
      expect(notifications, 0);
      expect(platform.writes, 0);
      expect(platform.value, isNull);
      await store.renameGroup(series, '正确操作');
      expect(notifications, 1);
    },
  );

  test(
    'stale work after detach or import is rejected; identical successful edits notify',
    () async {
      final a = _book(1, '原书 第1卷');
      final b = _book(2, '原书 第2卷');
      await store.renameGroup((await store.groupBooks([a, b])).single, '名称');
      final group = (await store.groupBooks([a, b])).single;
      await store.detachBooks(group, {b.id});
      final before = platform.value;
      await expectLater(
        store.reorderGroup(group, [a.id, b.id]),
        throwsArgumentError,
      );
      await expectLater(store.detachBooks(group, {b.id}), throwsArgumentError);
      expect(platform.value, before);
      final current = (await store.groupBooks([
        a,
        b,
      ])).singleWhere((g) => g.isManual);
      var notifications = 0;
      store.addListener(() => notifications++);
      await store.renameGroup(current, current.title);
      await store.renameGroup(current, current.title);
      expect(notifications, 2);

      final fresh = EpubGroupingStore.forTesting();
      addTearDown(fresh.dispose);
      await (await SharedPreferences.getInstance()).remove(
        EpubGroupingStore.preferenceKey,
      );
      final old = (await fresh.groupBooks([a, b])).single;
      await fresh.groupBooks([a, b, _book(3, '原书 第3卷')]);
      await expectLater(fresh.renameGroup(old, '部分作品'), throwsArgumentError);
    },
  );

  for (final existing in [false, true]) {
    for (final throwOnFailure in [false, true]) {
      test(
        'default prefs write ${throwOnFailure ? 'throw' : 'false'} compensates ${existing ? 'exact original JSON' : 'absent key'}',
        () async {
          final books = [_book(1, '甲'), _book(2, '乙')];
          String? original;
          if (existing) {
            original =
                '  ${jsonEncode(_state([_record('old', '原始名', books.map((b) => b.id).toList())]))}  ';
            platform.seed(original);
          }
          final groups = await store.groupBooks(books);
          var notifications = 0;
          store.addListener(() => notifications++);
          platform.failWrites = 1;
          platform.throwOnFailure = throwOnFailure;
          final operation = existing
              ? store.renameGroup(groups.single, '失败名称')
              : store.mergeGroups(groups, title: '失败名称');
          await expectLater(
            operation,
            throwOnFailure
                ? throwsA(
                    isA<PlatformException>().having(
                      (e) => e.code,
                      'code',
                      'injected',
                    ),
                  )
                : throwsStateError,
          );
          expect(notifications, 0);
          expect(platform.value, original);
          expect(
            (await SharedPreferences.getInstance()).get(
              EpubGroupingStore.preferenceKey,
            ),
            original,
          );
          SharedPreferences.resetStatic();
          final recreated = EpubGroupingStore.forTesting();
          addTearDown(recreated.dispose);
          final result = await recreated.groupBooks(books);
          expect(result, hasLength(existing ? 1 : 2));
          if (existing) expect(result.single.title, '原始名');
          final retry = existing
              ? store.renameGroup(result.single, '重试成功')
              : store.mergeGroups(result, title: '重试成功');
          await retry;
          expect(notifications, 1);
          expect((await recreated.groupBooks(books)).single.title, '重试成功');
        },
      );
    }
  }

  test(
    'write exception preserves the original object and stack trace',
    () async {
      final books = [_book(1, '甲'), _book(2, '乙')];
      final delegate = await SharedPreferences.getInstance();
      final controlled = _ControlledPreferences(delegate);
      store.dispose();
      store = EpubGroupingStore.forTesting(prefs: Future.value(controlled));
      final originalError = StateError('injected original error');
      final originalStack = StackTrace.fromString('original-write-stack');
      controlled.nextError = originalError;
      controlled.nextStack = originalStack;
      Object? caught;
      StackTrace? stack;
      try {
        await store.mergeGroups(groupEpubBooks(books), title: '失败');
      } catch (error, trace) {
        caught = error;
        stack = trace;
      }
      expect(caught, same(originalError));
      expect(stack.toString(), originalStack.toString());
      expect(platform.value, isNull);
      expect(delegate.get(EpubGroupingStore.preferenceKey), isNull);
      await store.mergeGroups(groupEpubBooks(books), title: '成功');
      expect((await store.groupBooks(books)).single.title, '成功');
    },
  );

  test(
    'compensation failure does not replace the original write error',
    () async {
      final books = [_book(1, '甲'), _book(2, '乙')];
      final controlled = _ControlledPreferences(
        await SharedPreferences.getInstance(),
      );
      store.dispose();
      store = EpubGroupingStore.forTesting(prefs: Future.value(controlled));
      final original = StateError('original failure');
      controlled.nextError = original;
      controlled.failRemoval = true;
      var notifications = 0;
      store.addListener(() => notifications++);
      await expectLater(
        store.mergeGroups(groupEpubBooks(books), title: '失败'),
        throwsA(same(original)),
      );
      expect(notifications, 0);
      final logs = await AppLogger.instance.readEntries();
      expect(
        logs.any(
          (entry) =>
              entry.source == 'epub.grouping' &&
              entry.message.contains('compensation failed'),
        ),
        isTrue,
      );
    },
  );

  test(
    'concurrent edits serialize, publish after disk success and flush drains',
    () async {
      final a = _book(1, '原书 第1卷');
      final b = _book(2, '原书 第2卷');
      await store.renameGroup((await store.groupBooks([a, b])).single, '原名');
      final group = (await store.groupBooks([a, b])).single;
      final controlled = _ControlledPreferences(
        await SharedPreferences.getInstance(),
      );
      store.dispose();
      store = EpubGroupingStore.forTesting(prefs: Future.value(controlled));
      await store.groupBooks([a, b]);
      final gate = Completer<void>();
      controlled.writeGate = gate;
      var notifications = 0;
      store.addListener(() => notifications++);
      final first = store.renameGroup(group, '串行改名');
      await controlled.started.future;
      final second = store.reorderGroup(group, [b.id, a.id]);
      var flushed = false;
      final flush = store.flush().then((_) => flushed = true);
      await Future<void>.delayed(Duration.zero);
      expect(controlled.writes, 1);
      expect(notifications, 0);
      expect(flushed, isFalse);
      expect(_json(platform.value)['groups'], [
        _record(group.key.substring('manual:'.length), '原名', [a.id, b.id]),
      ]);
      gate.complete();
      await Future.wait([first, second]);
      await flush;
      expect(flushed, isTrue);
      expect(controlled.writes, 2);
      expect(notifications, 2);
      final finalGroup = (await store.groupBooks([a, b])).single;
      expect(finalGroup.title, '串行改名');
      expect(finalGroup.books.map((b) => b.id), [b.id, a.id]);
    },
  );

  test('a failed queued edit does not poison a concurrent successor', () async {
    final a = _book(1, '原书 第1卷');
    final b = _book(2, '原书 第2卷');
    await store.renameGroup((await store.groupBooks([a, b])).single, '原名');
    final group = (await store.groupBooks([a, b])).single;
    platform.failWrites = 1;
    final failed = expectLater(
      store.renameGroup(group, '失败'),
      throwsStateError,
    );
    final succeeds = store.renameGroup(group, '后续成功');
    await Future.wait([failed, succeeds]);
    expect((await store.groupBooks([a, b])).single.title, '后续成功');
  });

  test(
    'restore drains active write, rejects queued edits and allows readonly reload',
    () async {
      final a = _book(1, '原书 第1卷');
      final b = _book(2, '原书 第2卷');
      await store.renameGroup((await store.groupBooks([a, b])).single, '原名');
      final group = (await store.groupBooks([a, b])).single;
      final controlled = _ControlledPreferences(
        await SharedPreferences.getInstance(),
      );
      store.dispose();
      store = EpubGroupingStore.forTesting(prefs: Future.value(controlled));
      await store.groupBooks([a, b]);
      final gate = Completer<void>();
      controlled.writeGate = gate;
      var notifications = 0;
      store.addListener(() => notifications++);
      final active = store.renameGroup(group, '在途写入');
      await controlled.started.future;
      final pending = [
        expectLater(store.reorderGroup(group, [b.id, a.id]), throwsStateError),
        expectLater(store.detachBooks(group, {a.id}), throwsStateError),
        expectLater(store.renameGroup(group, '旧名称'), throwsStateError),
      ];
      final pause = store.pauseForRestore();
      await expectLater(store.renameGroup(group, '暂停期间'), throwsStateError);
      gate.complete();
      await active;
      await Future.wait(pending);
      await pause;
      expect(controlled.writes, 1);
      expect(notifications, 1);
      final restored = jsonEncode(
        _state([
          _record('restored', '恢复名称', [a.id, b.id]),
        ]),
      );
      platform.seed(restored);
      await controlled.delegate.reload();
      await store.reloadFromPrefs();
      expect(platform.value, restored);
      expect(controlled.writes, 1);
      expect(notifications, 2);
      final result = (await store.groupBooks([a, b])).single;
      expect(result.key, 'manual:restored');
      expect(result.title, '恢复名称');
      await expectLater(store.detachBooks(result, {a.id}), throwsStateError);
      store.resumeAfterRestore();
      await store.renameGroup(result, '恢复后新操作');
      expect((await store.groupBooks([a, b])).single.title, '恢复后新操作');
    },
  );

  test(
    'restore epoch rejects old queued snapshots even if resumed early',
    () async {
      final a = _book(1, '原书 第1卷');
      final b = _book(2, '原书 第2卷');
      final delayed = Completer<SharedPreferences>();
      store.dispose();
      store = EpubGroupingStore.forTesting(prefs: delayed.future);
      final queued = expectLater(
        store.renameGroup(groupEpubBooks([a, b]).single, '旧名称'),
        throwsStateError,
      );
      final pause = store.pauseForRestore();
      store.resumeAfterRestore();
      delayed.complete(await SharedPreferences.getInstance());
      await queued;
      await pause;
      expect(platform.writes, 0);
      await store.renameGroup(groupEpubBooks([a, b]).single, '新的操作');
      expect(platform.writes, 1);
    },
  );

  test(
    'restore also cancels edits already waiting for initial preferences',
    () async {
      final a = _book(1, '原书 第1卷');
      final b = _book(2, '原书 第2卷');
      final delayed = Completer<SharedPreferences>();
      store.dispose();
      store = EpubGroupingStore.forTesting(prefs: delayed.future);
      final old = expectLater(
        store.renameGroup(groupEpubBooks([a, b]).single, '旧名称'),
        throwsStateError,
      );
      await Future<void>.delayed(Duration.zero);
      final paused = store.pauseForRestore();
      delayed.complete(await SharedPreferences.getInstance());
      await old;
      await paused;
      expect(platform.writes, 0);
      expect(platform.value, isNull);
      store.resumeAfterRestore();
    },
  );

  final idA = _book(1, '甲').id;
  final idB = _book(2, '乙').id;
  final malformed = <String, Object>{
    'non-string preference': 1,
    'malformed JSON': '{',
    'non-object JSON': '[]',
    'unsupported version': jsonEncode({..._state([]), 'version': 2}),
    'string version': jsonEncode({..._state([]), 'version': '1'}),
    'missing groups': jsonEncode({'version': 1, 'detachedBookIds': []}),
    'null groups': jsonEncode({..._state([]), 'groups': null}),
    'unknown root field': jsonEncode({..._state([]), 'futureData': []}),
    'non-object record': jsonEncode(_state([1])),
    'empty title': jsonEncode(
      _state([
        _record('a', ' ', [idA]),
      ]),
    ),
    'non-string title': jsonEncode(
      _state([
        {
          ..._record('a', '甲', [idA]),
          'title': 1,
        },
      ]),
    ),
    'empty identity': jsonEncode(
      _state([
        _record('', '甲', [idA]),
      ]),
    ),
    'unknown group field': jsonEncode(
      _state([
        {
          ..._record('a', '甲', [idA]),
          'futureData': true,
        },
      ]),
    ),
    'empty membership': jsonEncode(_state([_record('a', '甲', [])])),
    'invalid book ID': jsonEncode(
      _state([
        _record('a', '甲', ['invalid']),
      ]),
    ),
    'duplicate members': jsonEncode(
      _state([
        _record('a', '甲', [idA, idA]),
      ]),
    ),
    'duplicate identities': jsonEncode(
      _state([
        _record('a', '甲', [idA]),
        _record('a', '乙', [idB]),
      ]),
    ),
    'conflicting members': jsonEncode(
      _state([
        _record('a', '甲', [idA]),
        _record('b', '乙', [idA]),
      ]),
    ),
    'partial order': jsonEncode(
      _state([
        _record('a', '甲', [idA, idB], order: [idA]),
      ]),
    ),
    'duplicate order': jsonEncode(
      _state([
        _record('a', '甲', [idA, idB], order: [idA, idA]),
      ]),
    ),
    'foreign ordered member': jsonEncode(
      _state([
        _record('a', '甲', [idA], order: [idB]),
      ]),
    ),
    'non-list detached IDs': jsonEncode({
      ..._state([]),
      'detachedBookIds': null,
    }),
    'duplicate detached IDs': jsonEncode(_state([], detached: [idA, idA])),
    'conflicting detached ID': jsonEncode(
      _state(
        [
          _record('a', '甲', [idA]),
        ],
        detached: [idA],
      ),
    ),
  };
  for (final entry in malformed.entries) {
    test(
      'rejects ${entry.key} without silently overwriting bad records',
      () async {
        platform.seed(entry.value);
        final books = [_book(1, '甲'), _book(2, '乙')];
        var notifications = 0;
        store.addListener(() => notifications++);
        await expectLater(store.groupBooks(books), throwsFormatException);
        await expectLater(store.reloadFromPrefs(), throwsFormatException);
        await expectLater(
          store.mergeGroups(groupEpubBooks(books), title: '不应覆盖'),
          throwsFormatException,
        );
        expect(platform.value, entry.value);
        expect(platform.writes, 0);
        expect(notifications, 0);
        if (entry.value case final String raw) {
          expect(
            () => EpubGroupingStore.validateRecord(raw),
            throwsFormatException,
          );
        }
        platform.seed(jsonEncode(_state([])));
        SharedPreferences.resetStatic();
        await store.reloadFromPrefs();
        expect(notifications, 1);
        expect(platform.writes, 0);
        await store.mergeGroups(groupEpubBooks(books), title: '修复记录后可操作');
        expect(notifications, 2);
      },
    );
  }

  test(
    'a backed-up manual group is valid before any file is reimported',
    () async {
      final a = _book(1, '甲');
      final b = _book(2, '乙');
      final record = jsonEncode(
        _state([
          _record('backup-id', '备份名', [a.id, b.id], order: [b.id, a.id]),
        ]),
      );
      platform.seed(record);
      expect(() => EpubGroupingStore.validateRecord(record), returnsNormally);
      expect(
        () => EpubGroupingStore.validateRecord(jsonEncode(_state([]))),
        returnsNormally,
      );
      await store.pauseForRestore();
      await store.reloadFromPrefs();
      expect(await store.groupBooks([]), isEmpty);
      expect(platform.value, record);
      expect(platform.writes, 0);
      store.resumeAfterRestore();
      final one = (await store.groupBooks([a])).single;
      expect(one.key, 'manual:backup-id');
      expect(one.title, '备份名');
      final all = (await store.groupBooks([a, b])).single;
      expect(all.books.map((b) => b.id), [b.id, a.id]);
      expect(platform.value, record);
    },
  );
}

EpubBook _book(
  int number,
  String title, {
  String author = '作者',
  String? series,
  double? position,
}) => EpubBook(
  id: 'epub-${number.toRadixString(16).padLeft(64, '0')}',
  title: title,
  author: author,
  seriesTitle: series,
  seriesPosition: position,
);

List<Object> _describe(List<EpubBookGroup> groups) => [
  for (final group in groups)
    [group.key, group.title, group.books.map((b) => b.id).toList()],
];

Map<String, Object?> _state(
  List<Object?> groups, {
  List<String> detached = const [],
}) => {'version': 1, 'groups': groups, 'detachedBookIds': detached};

Map<String, Object?> _record(
  String id,
  String title,
  List<String> bookIds, {
  List<String> order = const [],
}) => {'id': id, 'title': title, 'bookIds': bookIds, 'order': order};

Map<String, dynamic> _json(Object? raw) {
  if (raw is! String) throw StateError('Missing JSON');
  final result = jsonDecode(raw);
  if (result is! Map<String, dynamic>) throw StateError('Invalid JSON');
  return result;
}

/// Exercises AppStorage's default plugin path, including a separate disk map.
/// Failed writes deliberately change disk/cache first, requiring compensation.
class _PreferencesPlatform {
  static const channel = MethodChannel('plugins.flutter.io/shared_preferences');
  static const key = 'flutter.${EpubGroupingStore.preferenceKey}';
  final values = <String, Object>{};
  int writes = 0;
  int failWrites = 0;
  bool throwOnFailure = false;
  Object? get value => values[key];

  void seed(Object value) => values[key] = value;

  void install() {
    SharedPreferences.resetStatic();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getAll') return Map.of(values);
          final args = call.arguments;
          if (args is! Map || args['key'] is! String) {
            throw StateError('Missing preference key');
          }
          final target = args['key'];
          if (call.method == 'remove') {
            values.remove(target);
            return true;
          }
          if (call.method.startsWith('set')) {
            writes++;
            final value = args['value'];
            if (value != null && target is String) values[target] = value;
            if (failWrites > 0) {
              failWrites--;
              if (throwOnFailure) throw PlatformException(code: 'injected');
              return false;
            }
            return true;
          }
          throw StateError('Unexpected preferences method');
        });
  }

  void dispose() {
    SharedPreferences.resetStatic();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  }
}

class _ControlledPreferences implements SharedPreferences {
  _ControlledPreferences(this.delegate);
  final SharedPreferences delegate;
  final started = Completer<void>();
  Completer<void>? writeGate;
  Object? nextError;
  StackTrace? nextStack;
  bool failRemoval = false;
  int writes = 0;

  @override
  Object? get(String key) => delegate.get(key);

  @override
  Future<bool> remove(String key) async {
    if (failRemoval) return false;
    return delegate.remove(key);
  }

  @override
  Future<bool> setString(String key, String value) async {
    writes++;
    if (!started.isCompleted) started.complete();
    final gate = writeGate;
    writeGate = null;
    if (gate != null) await gate.future;
    final error = nextError;
    final stack = nextStack ?? StackTrace.current;
    nextError = null;
    nextStack = null;
    await delegate.setString(key, value);
    if (error != null) Error.throwWithStackTrace(error, stack);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
