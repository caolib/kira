import 'package:flutter_test/flutter_test.dart';
import 'package:kira/api/api_transport.dart';
import 'package:kira/models/user_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late UserManager user;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    user = UserManager();
    // 单例可能携带上次测试的内存态；清掉登录域名相关键后再 init 复位。
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('copy_login_custom_hosts');
    await prefs.setString('copy_login_host', defaultCopyLoginHost);
    await user.init();
  });

  test('内置域名仅保留 copy5000，且默认使用它', () {
    expect(copyLoginHostOptions, ['copy5000.com']);
    expect(user.copyLoginHostChoices, ['copy5000.com']);
    expect(user.copyLoginHost, 'copy5000.com');
  });

  test('初始化时清理已移除的 copy4000 域名', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('copy_login_host', 'copy4000.com');
    await prefs.setStringList('copy_login_custom_hosts', [
      'copy4000.com',
      'custom.example.test',
    ]);

    await user.init();

    expect(user.copyLoginHost, 'copy5000.com');
    expect(user.copyLoginHostChoices, ['copy5000.com', 'custom.example.test']);
    expect(prefs.getString('copy_login_host'), 'copy5000.com');
    expect(prefs.getStringList('copy_login_custom_hosts'), [
      'custom.example.test',
    ]);
  });

  group('addCustomCopyLoginHost', () {
    test('原样保留（不校验合法性）并持久化', () async {
      expect(
        await user.addCustomCopyLoginHost(' https://Copy5000.COM '),
        isTrue,
      );
      expect(await user.addCustomCopyLoginHost('copy6000.com:8443'), isTrue);
      expect(user.customCopyLoginHosts, [
        'https://Copy5000.COM',
        'copy6000.com:8443',
      ]);
      expect(user.copyLoginHostChoices, [
        ...copyLoginHostOptions,
        'https://Copy5000.COM',
        'copy6000.com:8443',
      ]);

      await user.init();
      expect(user.customCopyLoginHosts, [
        'https://Copy5000.COM',
        'copy6000.com:8443',
      ]);
    });

    test('空输入返回 false 且不入列表', () async {
      expect(await user.addCustomCopyLoginHost(''), isFalse);
      expect(await user.addCustomCopyLoginHost('   '), isFalse);
      expect(user.customCopyLoginHosts, isEmpty);
    });

    test('与内置或已有自定义域名重复返回 false', () async {
      expect(await user.addCustomCopyLoginHost(defaultCopyLoginHost), isFalse);
      expect(await user.addCustomCopyLoginHost('copy5000.com'), isFalse);
      expect(await user.addCustomCopyLoginHost('custom.example.test'), isTrue);
      expect(await user.addCustomCopyLoginHost('custom.example.test'), isFalse);
      expect(user.customCopyLoginHosts, ['custom.example.test']);
    });
  });

  group('removeCustomCopyLoginHost', () {
    test('删除指定域名并持久化', () async {
      await user.addCustomCopyLoginHost('custom.example.test');
      await user.addCustomCopyLoginHost('copy6000.com');

      await user.removeCustomCopyLoginHost('custom.example.test');
      expect(user.customCopyLoginHosts, ['copy6000.com']);

      await user.init();
      expect(user.customCopyLoginHosts, ['copy6000.com']);
    });

    test('删除当前启用的域名时回落到内置默认', () async {
      await user.addCustomCopyLoginHost('custom.example.test');
      await user.setCopyLoginHost('custom.example.test');

      await user.removeCustomCopyLoginHost('custom.example.test');
      expect(user.copyLoginHost, defaultCopyLoginHost);

      await user.init();
      expect(user.copyLoginHost, defaultCopyLoginHost);
      expect(user.customCopyLoginHosts, isEmpty);
    });
  });

  group('updateCustomCopyLoginHost', () {
    test('重命名并持久化；旧值为当前域名时同步切换', () async {
      await user.addCustomCopyLoginHost('custom.example.test');
      await user.setCopyLoginHost('custom.example.test');

      expect(
        await user.updateCustomCopyLoginHost(
          'custom.example.test',
          ' copy6000.com ',
        ),
        isTrue,
      );
      expect(user.customCopyLoginHosts, ['copy6000.com']);
      expect(user.copyLoginHost, 'copy6000.com');

      await user.init();
      expect(user.customCopyLoginHosts, ['copy6000.com']);
      expect(user.copyLoginHost, 'copy6000.com');
    });

    test('新值为空或重复返回 false 且保持原状', () async {
      await user.addCustomCopyLoginHost('custom.example.test');
      await user.addCustomCopyLoginHost('copy6000.com');

      expect(
        await user.updateCustomCopyLoginHost('custom.example.test', '  '),
        isFalse,
      );
      expect(
        await user.updateCustomCopyLoginHost(
          'custom.example.test',
          'copy6000.com',
        ),
        isFalse,
      );
      expect(
        await user.updateCustomCopyLoginHost(
          'custom.example.test',
          defaultCopyLoginHost,
        ),
        isFalse,
      );
      expect(user.customCopyLoginHosts, [
        'custom.example.test',
        'copy6000.com',
      ]);
      expect(user.copyLoginHost, defaultCopyLoginHost);
    });
  });

  group('init 清洗与迁移', () {
    test('持久化数据仅做去空白与去重，不做合法性过滤', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('copy_login_custom_hosts', [
        'custom.example.test',
        ' custom.example.test ', // 去空白后重复
        defaultCopyLoginHost, // 与内置重复
        'not a domain', // 不校验，原样保留
      ]);
      await user.init();

      expect(user.customCopyLoginHosts, [
        'custom.example.test',
        'not a domain',
      ]);
    });

    test('曾被选中的旧内置域名并入自定义列表，保持可切换', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('copy_login_host', 'www.mangacopy.com');
      await user.init();

      expect(user.copyLoginHost, 'www.mangacopy.com');
      expect(user.customCopyLoginHosts, contains('www.mangacopy.com'));
      expect(user.copyLoginHostChoices, contains('www.mangacopy.com'));

      // 删除后回落默认，且重启不再复活。
      await user.removeCustomCopyLoginHost('www.mangacopy.com');
      expect(user.copyLoginHost, defaultCopyLoginHost);
      await user.init();
      expect(user.customCopyLoginHosts, isEmpty);
      expect(user.copyLoginHost, defaultCopyLoginHost);
    });

    test('废弃项迁移写盘不包含仅内存补入的当前域名', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('copy_login_host', 'www.mangacopy.com');
      await prefs.setStringList('copy_login_custom_hosts', ['copy4000.com']);

      await user.init();

      expect(user.customCopyLoginHosts, ['www.mangacopy.com']);
      expect(prefs.getStringList('copy_login_custom_hosts'), isEmpty);
    });
  });

  group('setCopyLoginHost', () {
    test('原样保存任意输入，仅空值回落默认', () async {
      await user.setCopyLoginHost(' My.Host:8443 ');
      expect(user.copyLoginHost, 'My.Host:8443');

      await user.setCopyLoginHost('   ');
      expect(user.copyLoginHost, defaultCopyLoginHost);
    });
  });
}
