import 'package:flutter/material.dart';

import 'ink_theme.dart';

/// Semantic status color tokens (success / warning / danger / neutral).
///
/// Material 3's [ColorScheme] has no success or warning role, so pages used to
/// hard-code [Colors.green] / [Colors.orange] for things like latency tiers —
/// values that ignore dark mode and drift from page to page. These tokens keep
/// the app's status vocabulary in one place and stay legible on both surfaces.
///
/// Use them only for state that genuinely carries a good/degraded/bad meaning;
/// for everything else prefer the plain [ColorScheme] roles.
@immutable
class AppStatusColors {
  const AppStatusColors._();

  static const Color _successLight = Color(0xFF2E7D32); // green 800
  static const Color _successDark = Color(0xFF81C784); // green 300
  static const Color _warningLight = Color(0xFFE65100); // orange 900
  static const Color _warningDark = Color(0xFFFFB74D); // orange 300

  static bool _isDark(ColorScheme cs) => cs.brightness == Brightness.dark;

  /// 漫绘界面使用印刷色，阅读正文仍从原主题取色。
  static Color successOf(BuildContext context) =>
      InkTheme.maybeOf(context)?.success ??
      success(Theme.of(context).colorScheme);

  static Color warningOf(BuildContext context) =>
      InkTheme.maybeOf(context)?.warning ??
      warning(Theme.of(context).colorScheme);

  static Color infoOf(BuildContext context) =>
      InkTheme.maybeOf(context)?.info ?? Theme.of(context).colorScheme.primary;

  static Color hotOf(BuildContext context) =>
      InkTheme.maybeOf(context)?.ink ?? hotAccent;

  /// Healthy / connected / low latency.
  static Color success(ColorScheme cs) =>
      _isDark(cs) ? _successDark : _successLight;

  /// Degraded but usable — high latency, weak connection.
  static Color warning(ColorScheme cs) =>
      _isDark(cs) ? _warningDark : _warningLight;

  /// 通知中心的警告橙，保持既有通知的浅深色配色。
  static Color noticeWarning(ColorScheme cs) =>
      _isDark(cs) ? _warningDark : const Color(0xFFEF6C00);

  /// 通知中心的重要通知紫。
  static Color noticeImportant(ColorScheme cs) =>
      _isDark(cs) ? const Color(0xFFBA68C8) : const Color(0xFF7B1FA2);

  /// Failed / unreachable. Follows the scheme's error role.
  static Color danger(ColorScheme cs) => cs.error;

  /// Unknown / not measured yet.
  static Color neutral(ColorScheme cs) => cs.onSurfaceVariant;

  /// Tinted fill for pills and cards carrying a status color.
  static Color fill(Color base, {double alpha = 0.12}) =>
      base.withValues(alpha: alpha);

  /// "热门评论" 角标的火焰橙——评论子系统的品牌化强调色(非语义状态)。
  /// 曾以同值同名常量在 chapter/comic 两套评论里各定义一份,收编于此。
  static const Color hotAccent = Color(0xFFFF7A2F);

  /// 预览版(Beta)渠道徽标的琥珀色:不随明暗主题变化,保持稳定的预警观感。
  static const Color betaAccent = Color(0xFFFFC107); // amber 500
  static const Color onBetaAccent = Color(0xFFFF6F00); // amber 900

  /// 书架「更新」角标的实心红底与前景色。
  ///
  /// 刻意不跟随 [ColorScheme.error]：M3 的 error 在暗色下会变成浅粉底
  /// (#FFB4AB) + 深红字，小面积角标失去警示感。这里固定使用亮色模式的
  /// 深红 + 白字，深浅色观感一致（产品特例，不参与全局深浅色适配）。
  static const Color updateAccent = Color(0xFFBA1A1A);
  static const Color onUpdateAccent = Color(0xFFFFFFFF);

  /// 书架「未读」角标的实心深蓝底与前景色。
  ///
  /// 与 [updateAccent] 形成冷暖对比，同样固定深底白字以保证亮暗模式与
  /// 各类封面底色上的可读性，且不随红/粉主题色变化而与「更新」撞色。
  static const Color unreadAccent = Color(0xFF1565C0);
  static const Color onUnreadAccent = Color(0xFFFFFFFF);
}
