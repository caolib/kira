/// 拷贝账号的登录通道。声明顺序即选择器里的展示顺序。
enum CopyLoginChannel {
  /// 网页接口登录：直接调官网桌面站登录表单打的那个接口
  /// （`POST {copyLoginHost}/api/kb/web/login`），与 [web] 同一个地址，
  /// 只是省掉 WebView。
  webApi,

  /// App 接口登录：直接调官方 App 的 `/api/v3/login`。
  app,

  /// 官网网页登录：应用内 WebView 自动填表，由网页自己提交登录后取 token。
  web,
}
