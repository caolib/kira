import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/backup/backup_codec.dart';
import 'package:kira/models/reader_settings.dart';
import 'package:kira/models/reader_tap_layout.dart';
import 'package:kira/utils/settings_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account_storage_test_support.dart';
import '../backup/backup_test_support.dart';
import '../test_helpers.dart';

ReaderTapNode _scroll() => const ReaderTapNode.leaf()
    .splitAt('', ReaderTapAxis.horizontal)
    .resizeAt('', 0.3)
    .withAction('0', ReaderTapAction.previousChapter);

ReaderTapNode _page() => const ReaderTapNode.leaf()
    .splitAt('', ReaderTapAxis.vertical)
    .resizeAt('', 0.7)
    .withAction('1', ReaderTapAction.none);

class _TapSettingsRuntime extends TestBackupRuntime {
  @override
  Future<void> reload(Set<BackupCategory> categories) async {
    await super.reload(categories);
    if (categories.contains(BackupCategory.settings)) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      await ReaderSettings().initFromPrefs(prefs);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const key = ReaderSettings.tapLayoutsKey;
  late AccountPreferencesPlatform platform;
  late ReaderSettings settings;

  setUp(() async {
    platform = AccountPreferencesPlatform()..install();
    setupSecureCredentialStoreForTest();
    ReaderSettings.resetForTest();
    settings = ReaderSettings();
    await settings.initFromPrefs(await SharedPreferences.getInstance());
  });

  tearDown(() {
    settings.resetPrefsCache();
    ReaderSettings.resetForTest();
    teardownSecureCredentialStoreForTest();
    platform.dispose();
  });

  test('拒绝冷启动无法解析的超深草稿，且不写盘或通知', () async {
    var node = const ReaderTapNode.leaf();
    var path = '';
    for (var i = 0; i < 70; i++) {
      node = node.splitAt(path, ReaderTapAxis.vertical);
      path += '0';
    }
    var notifications = 0;
    settings.addListener(() => notifications++);
    await expectLater(
      settings.setTapLayouts(ReaderTapLayouts(scroll: node)),
      throwsFormatException,
    );
    expect((await SharedPreferences.getInstance()).containsKey(key), isFalse);
    expect(settings.tapLayouts.scroll, isNull);
    expect(notifications, 0);
  });

  Future<void> coldBoot() async {
    final previous = settings;
    SharedPreferences.resetStatic();
    ReaderSettings.resetForTest();
    settings = ReaderSettings();
    expect(settings, isNot(same(previous)));
    await settings.initFromPrefs(await SharedPreferences.getInstance());
  }

  int Function() trackNotifications() {
    var notifications = 0;
    final observed = settings;
    void listener() => notifications++;
    observed.addListener(listener);
    addTearDown(() => observed.removeListener(listener));
    return () => notifications;
  }

  SettingsBackupService service() => SettingsBackupService(
    journal: MemoryBackupJournal(),
    runtime: _TapSettingsRuntime(),
    logger: TestBackupLogger(),
  );

  group('prefs persistence', () {
    test('missing layouts use directional defaults without writing prefs', () {
      expect(settings.tapLayouts.scroll, isNull);
      expect(settings.tapLayouts.page, isNull);
      expect(
        settings.tapLayouts
            .layoutFor(isPageMode: true, direction: 1)
            .actionAt(const Offset(0, 0)),
        ReaderTapAction.forward,
      );
      expect(platform.operations, isEmpty);
    });

    test(
      'both modes commit once and notify only after successful persistence',
      () async {
        final layouts = ReaderTapLayouts(scroll: _scroll(), page: _page());
        final notifications = trackNotifications();
        final started = Completer<void>();
        final release = Completer<void>();
        platform.beforeWrite = (physicalKey, value) async {
          if (physicalKey == 'flutter.$key') {
            started.complete();
            await release.future;
          }
        };
        final pending = settings.setTapLayouts(layouts);
        await started.future;
        expect(settings.tapLayouts.toJson(), const ReaderTapLayouts().toJson());
        expect(notifications(), 0);
        release.complete();
        await pending;
        expect(settings.tapLayouts, same(layouts));
        expect(notifications(), 1);
        expect(platform.operations, hasLength(1));
        expect(platform.operations.single.method, 'setString');
        expect(platform.operations.single.key, 'flutter.$key');
        final prefs = await SharedPreferences.getInstance();
        expect(jsonDecode(prefs.getString(key)!), layouts.toJson());

        platform.beforeWrite = null;
        await settings.setTapLayouts(
          ReaderTapLayouts.fromJson(layouts.toJson()),
        );
        expect(platform.operations, hasLength(1));
        expect(notifications(), 1);
      },
    );

    test(
      'nondefault layouts survive fresh instances and direction changes',
      () async {
        final layouts = ReaderTapLayouts(scroll: _scroll(), page: _page());
        await settings.setTapLayouts(layouts);
        for (var boot = 0; boot < 3; boot++) {
          await coldBoot();
          expect(settings.tapLayouts.toJson(), layouts.toJson());
        }
        await settings.setScrollDirection(1);
        expect(settings.tapLayouts.toJson(), layouts.toJson());
        expect(
          settings.tapLayouts
              .layoutFor(isPageMode: true, direction: settings.scrollDirection)
              .actionAt(const Offset(0.9, 0.5)),
          ReaderTapAction.none,
        );
        await coldBoot();
        expect(settings.scrollDirection, 1);
        expect(settings.tapLayouts.toJson(), layouts.toJson());
      },
    );

    test(
      'clearing either mode and both modes persists null rather than defaults',
      () async {
        final layouts = ReaderTapLayouts(scroll: _scroll(), page: _page());
        await settings.setTapLayouts(layouts);
        await settings.setTapLayouts(
          settings.tapLayouts.withLayout(isPageMode: true, layout: null),
        );
        await coldBoot();
        expect(settings.tapLayouts.scroll, isNotNull);
        expect(settings.tapLayouts.page, isNull);
        expect(
          settings.tapLayouts
              .layoutFor(isPageMode: true, direction: 1)
              .actionAt(const Offset(0, 0)),
          ReaderTapAction.forward,
        );
        await settings.setTapLayouts(
          settings.tapLayouts.withLayout(isPageMode: false, layout: null),
        );
        await coldBoot();
        expect(settings.tapLayouts.toJson(), const ReaderTapLayouts().toJson());
        final prefs = await SharedPreferences.getInstance();
        expect(jsonDecode(prefs.getString(key)!), {
          'version': 1,
          'scroll': null,
          'page': null,
        });
      },
    );

    test('explicit default saves missing or invalid records', () async {
      const defaults = ReaderTapLayouts();
      await settings.setTapLayouts(defaults);
      expect(platform.operations, hasLength(1));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(key), jsonEncode(defaults.toJson()));

      await prefs.setString(key, 'invalid JSON');
      await settings.initFromPrefs(prefs);
      platform.operations.clear();
      await settings.setTapLayouts(defaults);
      expect(platform.operations, hasLength(1));
      expect(prefs.getString(key), jsonEncode(defaults.toJson()));
      await coldBoot();
      expect(settings.tapLayouts.toJson(), defaults.toJson());
    });

    test(
      'reloading a missing key discards previous in-memory custom layouts',
      () async {
        await settings.setTapLayouts(
          ReaderTapLayouts(scroll: _scroll(), page: _page()),
        );
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(key);
        platform.operations.clear();
        await settings.initFromPrefs(prefs);
        expect(settings.tapLayouts.toJson(), const ReaderTapLayouts().toJson());
        expect(platform.operations, isEmpty);
      },
    );

    test(
      'bad JSON, schema and preference types fall back without rewriting',
      () async {
        final invalid = <Object>[
          'not JSON',
          jsonEncode({'version': 2}),
          jsonEncode({
            'version': 1,
            'page': {'action': 'none'},
          }),
          jsonEncode({
            'version': 1,
            'page': {
              'axis': 'vertical',
              'ratio': 1,
              'first': {'action': 'toggleToolbar'},
              'second': {'action': 'forward'},
            },
          }),
          true,
        ];
        for (final raw in invalid) {
          await settings.setTapLayouts(
            ReaderTapLayouts(scroll: _scroll(), page: _page()),
          );
          final prefs = await SharedPreferences.getInstance();
          if (raw is String) {
            await prefs.setString(key, raw);
          } else if (raw is bool) {
            await prefs.setBool(key, raw);
          }
          platform.operations.clear();
          await settings.initFromPrefs(prefs);
          expect(
            settings.tapLayouts.toJson(),
            const ReaderTapLayouts().toJson(),
          );
          expect(prefs.get(key), raw);
          expect(platform.operations, isEmpty);
        }
      },
    );

    test(
      'invalid draft rejects the whole two-mode save without side effects',
      () async {
        final original = ReaderTapLayouts(page: _page());
        await settings.setTapLayouts(original);
        final notifications = trackNotifications();
        platform.operations.clear();
        final draft = original.withLayout(
          isPageMode: false,
          layout: const ReaderTapNode.leaf(ReaderTapAction.none),
        );
        await expectLater(settings.setTapLayouts(draft), throwsArgumentError);
        expect(settings.tapLayouts, same(original));
        expect(notifications(), 0);
        expect(platform.operations, isEmpty);
      },
    );

    for (final hasPrevious in [false, true]) {
      for (final throws in [false, true]) {
        for (final nativeCacheChanges in [false, true]) {
          test(
            'write failure preserves state (previous=$hasPrevious, throws=$throws, nativeCache=$nativeCacheChanges)',
            () async {
              final original = hasPrevious
                  ? ReaderTapLayouts(scroll: _scroll())
                  : const ReaderTapLayouts();
              if (hasPrevious) await settings.setTapLayouts(original);
              final current = settings.tapLayouts;
              final prefs = await SharedPreferences.getInstance();
              final originalJson = prefs.getString(key);
              final next = ReaderTapLayouts(scroll: _scroll(), page: _page());
              final encoded = jsonEncode(next.toJson());
              platform.operations.clear();
              final notifications = trackNotifications();
              platform.failKey = key;
              platform.failValue = encoded;
              platform.throwOnFailure = throws;
              if (nativeCacheChanges) {
                platform.beforeWrite = (physicalKey, value) async {
                  // 模拟原生后端先改缓存、再报告写盘失败。reload 单独不足以修复。
                  if (physicalKey == 'flutter.$key' && value == encoded) {
                    platform.values[physicalKey] = encoded;
                  }
                };
              }
              await expectLater(
                settings.setTapLayouts(next),
                throws
                    ? throwsA(
                        isA<PlatformException>().having(
                          (error) => error.code,
                          'original code',
                          'injected',
                        ),
                      )
                    : throwsStateError,
              );
              expect(settings.tapLayouts, same(current));
              expect(notifications(), 0);
              expect(prefs.getString(key), originalJson);
              expect(platform.values['flutter.$key'], originalJson);
              expect(platform.operations, hasLength(2));
              expect(
                platform.operations.last.method,
                hasPrevious ? 'setString' : 'remove',
              );
              if (hasPrevious) {
                expect(platform.operations.last.value, originalJson);
              }
              await coldBoot();
              expect(settings.tapLayouts.toJson(), original.toJson());

              platform.beforeWrite = null;
              await settings.setTapLayouts(next);
              await coldBoot();
              expect(settings.tapLayouts.toJson(), next.toJson());
            },
          );
        }
      }
    }

    test(
      'compensation failure does not replace the original thrown error',
      () async {
        final original = ReaderTapLayouts(scroll: _scroll());
        await settings.setTapLayouts(original);
        final originalJson = jsonEncode(original.toJson());
        final next = ReaderTapLayouts(page: _page());
        platform.failKey = key;
        platform.failValue = jsonEncode(next.toJson());
        platform.throwOnFailure = true;
        platform.beforeWrite = (physicalKey, value) async {
          if (physicalKey == 'flutter.$key' && value == originalJson) {
            throw StateError('injected rollback failure');
          }
        };
        final notifications = trackNotifications();
        await expectLater(
          settings.setTapLayouts(next),
          throwsA(
            isA<PlatformException>().having(
              (error) => error.code,
              'original code',
              'injected',
            ),
          ),
        );
        expect(settings.tapLayouts, same(original));
        expect(notifications(), 0);
      },
    );

    test('failed queued save does not block the following save', () async {
      final first = ReaderTapLayouts(scroll: _scroll());
      final second = ReaderTapLayouts(scroll: _scroll(), page: _page());
      platform.failKey = key;
      platform.failValue = jsonEncode(first.toJson());
      final notifications = trackNotifications();
      final firstWrite = settings.setTapLayouts(first);
      final secondWrite = settings.setTapLayouts(second);
      await expectLater(firstWrite, throwsStateError);
      await secondWrite;
      expect(settings.tapLayouts, same(second));
      expect(notifications(), 1);
      await coldBoot();
      expect(settings.tapLayouts.toJson(), second.toJson());
    });
  });

  group('real settings backup round trip', () {
    test('tap layouts register as a portable string setting', () {
      expect(BackupSchema.categoryOf(key), BackupCategory.settings);
      expect(BackupSchema.typeOf(key), 'string');
    });

    for (final customScroll in [false, true]) {
      for (final customPage in [false, true]) {
        test(
          'export, parse, restore and cold boot preserve null modes (scroll=$customScroll, page=$customPage)',
          () async {
            final expected = ReaderTapLayouts(
              scroll: customScroll ? _scroll() : null,
              page: customPage ? _page() : null,
            );
            // 先写非默认值，再写目标值，确保双 null 也有实际落盘记录。
            await settings.setTapLayouts(
              ReaderTapLayouts(scroll: _scroll(), page: _page()),
            );
            await settings.setTapLayouts(expected);
            await coldBoot();
            final backup = service();
            final captured = (await backup.capture()).select({
              BackupCategory.settings,
            });
            expect(captured.preferences[key]?.type, 'string');
            expect(
              captured.preferences[key]?.value,
              jsonEncode(expected.toJson()),
            );
            final codec = BackupCodec();
            final encoded = await codec.encode(await codec.prepare(captured));
            final parsed = await codec.decode(encoded.bytes);
            expect(
              parsed.preferences[key]?.value,
              jsonEncode(expected.toJson()),
            );

            // 所有目标 null 字段都必须清除已有自定义值，而不是仅保留默认内存。
            final different = ReaderTapLayouts(
              scroll: _scroll().resizeAt('', 0.6),
              page: _page().resizeAt('', 0.4),
            );
            await settings.setTapLayouts(different);
            await coldBoot();
            await backup.restore(parsed, {BackupCategory.settings});
            expect(settings.tapLayouts.toJson(), expected.toJson());
            for (var boot = 0; boot < 2; boot++) {
              await coldBoot();
              expect(settings.tapLayouts.toJson(), expected.toJson());
            }
          },
        );
      }
    }

    test(
      'restoring an older backup without the key removes custom layouts',
      () async {
        await settings.setTapLayouts(
          ReaderTapLayouts(scroll: _scroll(), page: _page()),
        );
        await service().restore(
          backupDocument({}, categories: {BackupCategory.settings}),
          {BackupCategory.settings},
        );
        expect(settings.tapLayouts.toJson(), const ReaderTapLayouts().toJson());
        expect(
          (await SharedPreferences.getInstance()).containsKey(key),
          isFalse,
        );
        await coldBoot();
        expect(settings.tapLayouts.scroll, isNull);
        expect(settings.tapLayouts.page, isNull);
      },
    );
  });
}
