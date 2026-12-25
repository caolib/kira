import 'package:flutter_test/flutter_test.dart';
import 'package:kira/models/user_manager.dart';
import 'package:kira/utils/network_proxy.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('proxy endpoint rule does not fall back to direct connection', () {
    const httpProxy = NetworkProxyEndpoint(
      host: '127.0.0.1',
      port: 7890,
      type: NetworkProxyType.http,
    );
    const socksProxy = NetworkProxyEndpoint(
      host: '127.0.0.1',
      port: 7891,
      type: NetworkProxyType.socks,
    );

    expect(httpProxy.findProxyRule, 'PROXY 127.0.0.1:7890');
    expect(socksProxy.findProxyRule, 'SOCKS 127.0.0.1:7891');
  });

  test('manual proxy mode uses the configured proxy only', () async {
    final user = UserManager();
    await user.init();
    await user.setManualProxy(
      host: '127.0.0.1',
      port: 7890,
      type: NetworkProxyType.http,
    );

    expect(
      NetworkProxy.findProxy(Uri.parse('https://www.google.com/')),
      'PROXY 127.0.0.1:7890',
    );
  });

  test('mirror download hosts bypass the configured proxy', () async {
    final user = UserManager();
    await user.init();
    await user.setManualProxy(
      host: '127.0.0.1',
      port: 7890,
      type: NetworkProxyType.http,
    );
    await user.addCustomUpdateMirrorPrefix('https://my.mirror');
    addTearDown(() async {
      await user.removeCustomUpdateMirrorPrefix('https://my.mirror');
      await user.setUpdateMirrorPrefix(UserManager.defaultUpdateMirrorPrefix);
    });

    // 当前选中的镜像、内置备选与已添加的自定义镜像都直连，只有其余流量走代理。
    expect(
      NetworkProxy.findProxy(Uri.parse('https://gh-proxy.org/file.apk')),
      'DIRECT',
    );
    expect(
      NetworkProxy.findProxy(Uri.parse('https://ghproxy.net/file.apk')),
      'DIRECT',
    );
    expect(
      NetworkProxy.findProxy(Uri.parse('https://my.mirror/file.apk')),
      'DIRECT',
    );
    expect(
      NetworkProxy.findProxy(Uri.parse('https://www.google.com/')),
      'PROXY 127.0.0.1:7890',
    );
  });

  test('direct proxy mode bypasses any proxy', () async {
    SharedPreferences.setMockInitialValues({
      'network_proxy_mode': NetworkProxyMode.direct.index,
      'network_proxy_host': '127.0.0.1',
      'network_proxy_port': 7890,
    });

    final user = UserManager();
    await user.init();

    expect(user.networkProxyMode, NetworkProxyMode.direct);
    expect(
      NetworkProxy.findProxy(Uri.parse('https://www.google.com/')),
      'DIRECT',
    );
  });

  test(
    'unknown persisted proxy mode falls back to system proxy mode',
    () async {
      SharedPreferences.setMockInitialValues({'network_proxy_mode': 99});

      final user = UserManager();
      await user.init();

      expect(user.networkProxyMode, NetworkProxyMode.system);
    },
  );

  test('directFindProxy 无视手动代理配置', () async {
    final user = UserManager();
    await user.init();
    await user.setManualProxy(
      host: '127.0.0.1',
      port: 7890,
      type: NetworkProxyType.http,
    );
    final uri = Uri.parse('https://www.google.com/');

    // 接口登录的「先直连」一趟就是靠这条规则绕开手动代理的。
    expect(NetworkProxy.findProxy(uri), 'PROXY 127.0.0.1:7890');
    expect(NetworkProxy.directFindProxy(uri), 'DIRECT');
  });

  test('parses macOS scutil --proxy output for HTTPS, HTTP and SOCKS', () {
    const httpsOutput = '''
<dictionary> {
  HTTPEnable : 1
  HTTPPort : 7890
  HTTPProxy : 127.0.0.1
  HTTPSEnable : 1
  HTTPSPort : 7891
  HTTPSProxy : 127.0.0.1
}
''';
    final https = NetworkProxy.parseMacOsScutilProxy(httpsOutput);
    expect(https?.host, '127.0.0.1');
    expect(https?.port, 7891);
    expect(https?.type, NetworkProxyType.http);

    const socksOutput = '''
<dictionary> {
  HTTPEnable : 0
  HTTPSEnable : 0
  SOCKSEnable : 1
  SOCKSPort : 1080
  SOCKSProxy : 127.0.0.1
}
''';
    final socks = NetworkProxy.parseMacOsScutilProxy(socksOutput);
    expect(socks?.host, '127.0.0.1');
    expect(socks?.port, 1080);
    expect(socks?.type, NetworkProxyType.socks);

    expect(
      NetworkProxy.parseMacOsScutilProxy(
        '<dictionary> {\n  HTTPEnable : 0\n}\n',
      ),
      isNull,
    );
  });
}
