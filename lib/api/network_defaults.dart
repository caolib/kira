/// 热辣 API 只允许在以下内置域名之间切换。网页与拷贝 API 不参与。
const hotApiHosts = [
  'mapi.hotmangasg.com',
  'mapi.hotmangasd.com',
  'mapi.hotmangasf.com',
  'mapi.elfgjfghkk.club',
  'mapi.fgjfghkkcenter.club',
  'mapi.fgjfghkk.club',
];

String get defaultHotApiHost => hotApiHosts[3];

const defaultCopyApiHost = 'api.copy202601.com';
const defaultCopyAppVersion = '3.1.1';

/// 默认 COPY versionCode，需与 [defaultCopyAppVersion] 配套调整。
/// 服务端对 version 与 versioncode 做交叉校验，升级 app version 时两者都要
/// 跟着改；高级设置里可手动覆盖。
const defaultCopyVersionCode = '85';

/// 默认拷贝登录域名（高级设置中可切换）。
const defaultCopyLoginHost = 'copy5000.com';

/// 已移除的历史拷贝登录域名，用于升级时清理旧配置。
const deprecatedCopyLoginHosts = {'copy4000.com'};

/// 可选的拷贝登录域名列表，用于高级设置中的切换。
const copyLoginHostOptions = [defaultCopyLoginHost];

/// 默认热辣网页域名（高级设置中可切换；用于登录页官网注册跳转与网络页测速）。
const defaultHotWebHost = 'manga2026.online';

/// 可选的热辣网页域名列表，用于高级设置中的切换。
const hotWebHostOptions = [defaultHotWebHost];

/// 默认 COPY App 版本号，用于 copy 接口请求头（User-Agent / version）。
const copyAppVersion = defaultCopyAppVersion;
