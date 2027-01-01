import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../api/api_client.dart';
import '../l10n/app_localizations.dart';
import '../models/copy_account_store.dart';
import '../models/user_manager.dart';
import '../routing/app_router.dart';
import '../theme/app_glyph.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../theme/ink_theme.dart';
import '../utils/app_logger.dart';
import '../utils/network_error.dart';
import '../utils/screen_layout.dart';
import '../utils/toast.dart';
import '../widgets/account_avatar.dart';
import '../widgets/app_back_button.dart';
import '../widgets/select_tile.dart';
import '../widgets/setting_search_target.dart';
import '../widgets/setting_tile_group.dart';

class AccountCenterPage extends StatefulWidget {
  const AccountCenterPage({super.key});

  @override
  State<AccountCenterPage> createState() => _AccountCenterPageState();
}

class _AccountCenterPageState extends State<AccountCenterPage> {
  final _user = UserManager();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _user.addListener(_onChanged);
  }

  @override
  void dispose() {
    _user.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _toast(String message, {bool isError = false}) {
    if (mounted) showToast(context, message, isError: isError);
  }

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy || !mounted) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    try {
      await action();
    } on CopyAccountStorageException {
      _toast(l10n.copyAccountStorageFailed, isError: true);
    } catch (error, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          error,
          stackTrace: stack,
          source: 'account_center.action',
        ),
      );
      _toast(
        l10n.userInfoRefreshFailedDetail(NetworkError.message(error)),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  SavedCredential? get _current => _user.currentCredential;
  List<CopyAccountSession> get _copyAccounts => _user.copyAccount.accounts;

  List<SavedCredential> get _primaryAccounts {
    final result = <SavedCredential>[];
    for (final credential in [?_current, ..._user.savedCredentials]) {
      if (credential.token?.isNotEmpty != true) continue;
      if (result.any((item) => item.sameAccount(credential))) continue;
      if (credential.source == 'copy' &&
          _copyAccounts.any(
            (item) => credential.identity.matches(item.identity),
          )) {
        continue;
      }
      result.add(credential);
    }
    return result;
  }

  bool _isCurrent(SavedCredential credential) =>
      _current?.sameAccount(credential) == true;

  bool _copyIsCurrent(CopyAccountSession account) =>
      _current?.identity.matches(account.identity) == true;

  String _name(
    String username,
    String? nickname,
    String? id,
    String? accountId,
  ) {
    if (username.trim().isNotEmpty) return username.trim();
    if (nickname?.trim().isNotEmpty == true) return nickname!.trim();
    if (id?.trim().isNotEmpty == true) return id!.trim();
    final fallback = AppLocalizations.of(context)!.accountProfileMissing;
    final key = accountId ?? '';
    return key.isEmpty
        ? fallback
        : '$fallback · ${key.substring(key.length > 6 ? key.length - 6 : 0)}';
  }

  String _credentialName(SavedCredential account) => _name(
    account.username,
    account.nickname,
    account.userId,
    account.accountId,
  );
  String _copyName(CopyAccountSession account) =>
      _name(account.username, account.nickname, account.userId, account.id);
  String _credentialKey(SavedCredential account) =>
      'primary-${account.source}-${account.source == 'copy' && account.accountId?.isNotEmpty == true ? account.accountId : (account.username.isNotEmpty ? account.username : account.userId)}';
  String _copyKey(CopyAccountSession account) => 'copy-${account.id}';
  String _sourceLabel(AppLocalizations l10n, SavedCredential account) =>
      account.source == 'copy'
      ? l10n.profileCopyCredentialLabel
      : l10n.profileHotCredentialLabel;

  Widget _comicSelect(AppLocalizations l10n) {
    final primary = _primaryAccounts;
    final copies = _copyAccounts;
    final selectedCopy = copies.where(_copyIsCurrent).firstOrNull;
    final current = _current;
    final selected = selectedCopy != null
        ? _copyKey(selectedCopy)
        : current == null
        ? 'none'
        : _credentialKey(current);
    return IgnorePointer(
      ignoring: _busy,
      child: SelectTile<String>(
        arrowIcon: AppGlyph.expand,
        checkIcon: AppGlyph.check,
        key: const ValueKey('comic-account-select'),
        value: selected,
        // 账号名可能很长，下拉最多显示 15 个字符，超出省略。
        menuMaxCharacters: 15,
        items: [
          if (current == null)
            SelectItem('none', l10n.accountCenterNotLoggedIn),
          for (final account in primary)
            SelectItem(_credentialKey(account), _credentialName(account)),
          for (final account in copies)
            SelectItem(_copyKey(account), _copyName(account)),
          SelectItem('add', l10n.addAccountButton),
        ],
        onChanged: (value) {
          if (_busy || value == selected) return;
          if (value == 'add') {
            unawaited(_login());
            return;
          }
          final credential = primary
              .where((item) => _credentialKey(item) == value)
              .firstOrNull;
          if (credential != null) {
            unawaited(_switchToCredential(credential));
            return;
          }
          final copy = copies
              .where((item) => _copyKey(item) == value)
              .firstOrNull;
          if (copy != null) unawaited(_useCopyAsPrimary(copy));
        },
      ),
    );
  }

  Widget _novelSelect(AppLocalizations l10n) {
    final copies = _copyAccounts;
    final selected = _user.copyAccount.session;
    return IgnorePointer(
      ignoring: _busy,
      child: SelectTile<String>(
        arrowIcon: AppGlyph.expand,
        checkIcon: AppGlyph.check,
        key: const ValueKey('novel-account-select'),
        value: selected == null ? 'none' : _copyKey(selected),
        // 账号名可能很长，下拉最多显示 15 个字符，超出省略。
        menuMaxCharacters: 15,
        items: [
          if (selected == null)
            SelectItem('none', l10n.accountCenterNotLoggedIn),
          for (final account in copies)
            SelectItem(_copyKey(account), _copyName(account)),
          SelectItem('add', l10n.addAccountButton),
        ],
        onChanged: (value) {
          if (_busy) return;
          if (value == 'add') {
            unawaited(_login(copyOnly: true));
            return;
          }
          final account = copies
              .where((item) => _copyKey(item) == value)
              .firstOrNull;
          if (account != null && account.id != selected?.id) {
            unawaited(_selectCopy(account));
          }
        },
      ),
    );
  }

  Widget _accountSelectTile(IconData icon, String title, Widget select) {
    return ListTile(
      leading: Icon(icon),
      title: LayoutBuilder(
        builder: (context, constraints) {
          final painter = TextPainter(
            text: TextSpan(
              text: title,
              style: DefaultTextStyle.of(context).style,
            ),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          // 先留足标题宽度；大字号下改为上下排列，不让胶囊挤碎标题。
          if (constraints.maxWidth < painter.width + AppSpacing.lg + 96) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title),
                const SizedBox(height: AppSpacing.sm),
                Align(alignment: Alignment.centerRight, child: select),
              ],
            );
          }
          return Row(
            children: [
              Text(title),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Align(alignment: Alignment.centerRight, child: select),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hp = ScreenLayout.horizontalPadding(MediaQuery.sizeOf(context).width);
    return Scaffold(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(l10n.accountCenterTitle),
      ),
      body: SettingsListView(
        padding: EdgeInsets.fromLTRB(hp, AppSpacing.md, hp, AppSpacing.xl),
        children: [
          _SectionLabel(l10n.accountCenterActiveLabel),
          SettingTileGroup(
            children: [
              SettingAnchor(
                id: 'account.accountCenterComicAccount',
                child: _accountSelectTile(
                  AppGlyph.comic,
                  l10n.accountCenterComicAccount,
                  _comicSelect(l10n),
                ),
              ),
              SettingAnchor(
                id: 'account.accountCenterNovelAccount',
                child: _accountSelectTile(
                  AppGlyph.novel,
                  l10n.accountCenterNovelAccount,
                  _novelSelect(l10n),
                ),
              ),
            ],
          ),
          Padding(
            key: const ValueKey('novel-account-copy-only-hint'),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.xs,
              AppSpacing.lg,
              0,
            ),
            child: Row(
              children: [
                Icon(
                  AppGlyph.about,
                  size: 14,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    l10n.accountCenterNovelCopyOnlyHint,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _SectionLabel(l10n.accountCenterSavedLabel),
          SettingTileGroup(
            children: [
              for (final account in _primaryAccounts)
                _AccountTile(
                  key: ValueKey(_credentialKey(account)),
                  title: _credentialName(account),
                  avatar: account.avatar,
                  badge: _sourceLabel(l10n, account),
                  selectedLabel: _isCurrent(account)
                      ? l10n.accountCenterComicAccount
                      : '',
                  busy: _busy,
                  onView: () => _viewCredential(account),
                  onRefresh: () => _refreshCredential(account),
                  onCopy: () => _copyToken(account.token),
                  onLogout: () => _removeCredential(account),
                ),
              for (final account in _copyAccounts)
                _AccountTile(
                  key: ValueKey(_copyKey(account)),
                  title: _copyName(account),
                  avatar: account.avatar,
                  badge: l10n.profileCopyCredentialLabel,
                  selectedLabel: [
                    if (_copyIsCurrent(account)) l10n.accountCenterComicAccount,
                    if (account.id == _user.copyAccount.activeId)
                      l10n.accountCenterNovelAccount,
                  ].join(' · '),
                  busy: _busy,
                  onView: () => _viewCopy(account),
                  onRefresh: () => _refreshCopy(account),
                  onCopy: () => _copyToken(account.token),
                  onLogout: () => _removeCopy(account),
                ),
              SettingAnchor(
                id: 'account.addAccountButton',
                child: ListTile(
                  key: const ValueKey('add-account'),
                  leading: const Icon(AppGlyph.personAddAlt1),
                  title: Text(l10n.addAccountButton),
                  onTap: _busy ? null : _login,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 账号密码保存在本机凭据存储；列表中的凭据不含密码（COPY 走令牌登录），
  /// 主账号需要回到 [_user.savedCredentials] 里按身份取回已保存的密码。
  String _savedPasswordFor(SavedCredential account) {
    if (account.source == 'copy') return '';
    if (account.password.isNotEmpty) return account.password;
    for (final credential in [
      ?_user.currentCredential,
      ..._user.savedCredentials,
    ]) {
      if (credential.source == 'copy') continue;
      if (credential.sameAccount(account) && credential.password.isNotEmpty) {
        return credential.password;
      }
    }
    if (_user.savedUsername == account.username &&
        _user.savedPassword?.isNotEmpty == true) {
      return _user.savedPassword!;
    }
    return '';
  }

  Future<void> _viewCredential(SavedCredential account) => _showAccountView(
    username: _credentialName(account),
    password: _savedPasswordFor(account),
    token: account.token,
  );

  /// 密码只来自同源的同一身份；只读备份重载后两库的令牌/绑定可暂时不同，
  /// 但已确认的登录名仍能准确关联。昵称和头像不参与判断。
  String _savedCopyPassword(CopyAccountSession account) {
    if (account.token.isEmpty) return '';
    for (final credential in [
      ?_user.currentCredential,
      ..._user.savedCredentials,
    ]) {
      if (credential.source != 'copy' || credential.password.isEmpty) continue;
      if (credential.identity.matches(account.identity)) {
        return credential.password;
      }
    }
    return '';
  }

  Future<void> _viewCopy(CopyAccountSession account) => _showAccountView(
    username: _copyName(account),
    password: _savedCopyPassword(account),
    token: account.token,
    // 令牌才是拷贝账号真正的凭证，即使已经存了密码也一并展示。
    alwaysShowToken: true,
  );

  Future<void> _showAccountView({
    required String username,
    required String password,
    String? token,
    bool alwaysShowToken = false,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    // 有保存密码时只展示 用户名 + 密码；没有密码（令牌登录）时用令牌代替
    // 密码展示，因为那才是本机实际保存的凭证。
    final hasToken = token?.isNotEmpty == true;
    final showToken = hasToken && (alwaysShowToken || password.isEmpty);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.accountViewTitle),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _AccountViewField(
                label: l10n.accountViewUsernameLabel,
                value: username,
                l10n: l10n,
              ),
              const SizedBox(height: AppSpacing.md),
              _AccountViewField(
                label: l10n.accountViewPasswordLabel,
                value: password.isEmpty
                    ? l10n.accountViewPasswordUnavailable
                    : password,
                obscure: password.isNotEmpty,
                l10n: l10n,
              ),
              if (showToken) ...[
                const SizedBox(height: AppSpacing.md),
                _AccountViewField(
                  label: l10n.accountViewTokenLabel,
                  value: token!,
                  obscure: true,
                  l10n: l10n,
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.closeButton),
          ),
        ],
      ),
    );
  }

  /// 登录页返回后按实际结果提示：新账号只在原来未登录时才接管当前选择，
  /// 已有选择时只是入库，说「账号已切换」会误导用户。
  Future<void> _login({bool copyOnly = false}) async {
    final l10n = AppLocalizations.of(context)!;
    final result = await context.pushNamed<bool>(
      AppRoutes.login,
      queryParameters: copyOnly ? {'copyOnly': 'true'} : const {},
    );
    if (result != true) return;
    final String? name;
    if (copyOnly) {
      final session = _user.copyAccount.session;
      name = session == null ? null : _copyName(session);
    } else {
      final credential = _user.currentCredential;
      name = credential == null ? null : _credentialName(credential);
    }
    _toast(
      name == null
          ? l10n.accountAddedToast
          : (copyOnly
                ? l10n.accountCenterNovelBoundToast(name)
                : l10n.accountSwitchedToast),
    );
  }

  Future<void> _copyToken(String? token) => _guard(() async {
    final l10n = AppLocalizations.of(context)!;
    if (token == null || token.isEmpty) {
      _toast(l10n.tokenUnavailableToast, isError: true);
      return;
    }
    await Clipboard.setData(ClipboardData(text: token));
    _toast(l10n.tokenCopiedToast);
  });

  Future<void> _refreshCredential(SavedCredential account) => _guard(() async {
    final l10n = AppLocalizations.of(context)!;
    final refreshed = await _user.refreshCredential(account);
    _toast(
      refreshed ? l10n.userInfoRefreshedToast : l10n.userInfoRefreshFailedToast,
      isError: !refreshed,
    );
  });

  Future<void> _refreshCopy(CopyAccountSession account) => _guard(() async {
    final l10n = AppLocalizations.of(context)!;
    final refreshed = await _user.refreshCopyCredential(
      account,
      api: ApiClient().user,
    );
    _toast(
      refreshed ? l10n.userInfoRefreshedToast : l10n.userInfoRefreshFailedToast,
      isError: !refreshed,
    );
  });

  Future<void> _switchToCredential(SavedCredential account) => _guard(() async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await _user.switchToCredential(account);
    _toast(
      ok ? l10n.accountSwitchedToast : l10n.switchAccountFailedToast,
      isError: !ok,
    );
  });

  // Manual comic selection deliberately differs from a new COPY login: it
  // selects comics only and preserves the separately chosen novel account.
  Future<void> _useCopyAsPrimary(CopyAccountSession account) =>
      _switchToCredential(
        SavedCredential(
          username: account.username,
          password: '',
          token: account.token,
          loginSource: 'copy',
          userId: account.userId,
          nickname: account.nickname,
          avatar: account.avatar,
          accountId: account.id,
        ),
      );

  Future<void> _selectCopy(CopyAccountSession account) => _guard(() async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await _user.copyAccount.selectAccount(account.id);
    _toast(
      ok ? l10n.accountSwitchedToast : l10n.switchAccountFailedToast,
      isError: !ok,
    );
  });

  Future<void> _removeCredential(SavedCredential account) async {
    final l10n = AppLocalizations.of(context)!;
    if (!await _confirm(l10n.logoutTitle, l10n.logoutConfirmContent)) {
      return;
    }
    await _guard(() async {
      if (_isCurrent(account)) await _user.logout();
      await _user.removeSavedCredential(
        account.username,
        loginSource: account.source,
        userId: account.userId,
        accountId: account.accountId,
        token: account.token,
      );
    });
  }

  Future<void> _removeCopy(CopyAccountSession account) async {
    final l10n = AppLocalizations.of(context)!;
    if (!await _confirm(
      l10n.logoutTitle,
      l10n.accountCenterRemoveConfirm(_copyName(account)),
    )) {
      return;
    }
    await _guard(() async {
      // 资料刷新可能在确认框打开期间把旧句柄合并；删除时重新定位同一身份。
      final current = _user.copyAccount.byId(
        _user.copyAccount.resolveAccountId(account.id),
      );
      if (current == null ||
          (account.hasIdentity && !account.sameAccount(current))) {
        return;
      }
      await _user.copyAccount.removeAccount(current.id!);
      if (_copyIsCurrent(current)) await _user.logout();
      await _user.removeSavedCredential(
        current.username,
        loginSource: 'copy',
        userId: current.userId,
        accountId: current.id,
        token: current.token,
      );
    });
  }

  Future<bool> _confirm(String title, String content) async {
    final l10n = AppLocalizations.of(context)!;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(title),
            content: Text(content),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.cancelButton),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: InkTheme.maybeOf(ctx)?.dangerButtonStyle,
                child: Text(l10n.confirmButton),
              ),
            ],
          ),
        ) ==
        true;
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.xs,
      AppSpacing.xs,
      AppSpacing.xs,
      AppSpacing.sm,
    ),
    child: Text(
      text,
      style: AppTypography.meta(
        Theme.of(context).textTheme,
      )?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

enum _AccountAction { view, refresh, copy, logout }

/// 只读展示一个字段，密码/令牌默认打码，可切换显示并复制。
class _AccountViewField extends StatefulWidget {
  const _AccountViewField({
    required this.label,
    required this.value,
    required this.l10n,
    this.obscure = false,
  });

  final String label;
  final String value;
  final AppLocalizations l10n;
  final bool obscure;

  @override
  State<_AccountViewField> createState() => _AccountViewFieldState();
}

class _AccountViewFieldState extends State<_AccountViewField> {
  late bool _hidden = widget.obscure;
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  )..selection = TextSelection.collapsed(offset: widget.value.length);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      readOnly: true,
      obscureText: _hidden,
      enableInteractiveSelection: true,
      decoration: InputDecoration(
        labelText: widget.label,
        isDense: true,
        border: OutlineInputBorder(borderRadius: AppRadius.mdR),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.obscure)
              IconButton(
                tooltip: widget.label,
                icon: Icon(
                  _hidden ? AppGlyph.visibilityOff : AppGlyph.visibility,
                ),
                onPressed: () => setState(() => _hidden = !_hidden),
              ),
            IconButton(
              tooltip: widget.l10n.copyButton,
              icon: const Icon(AppGlyph.copyText),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: widget.value));
                if (context.mounted) {
                  showToast(context, widget.l10n.accountViewCopiedToast);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    super.key,
    required this.title,
    required this.avatar,
    required this.badge,
    required this.selectedLabel,
    required this.busy,
    required this.onView,
    required this.onRefresh,
    required this.onCopy,
    required this.onLogout,
  });

  final String title;
  final String? avatar;
  final String badge;
  final String selectedLabel;
  final bool busy;
  final VoidCallback onView;
  final VoidCallback onRefresh;
  final VoidCallback onCopy;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      leading: AccountAvatar(avatar: avatar),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: cs.secondaryContainer,
              borderRadius: AppRadius.fullR,
            ),
            child: Text(
              badge,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: cs.onSecondaryContainer),
            ),
          ),
          if (selectedLabel.isNotEmpty)
            Text(
              selectedLabel,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: cs.primary),
            ),
        ],
      ),
      trailing: PopupMenuButton<_AccountAction>(
        icon: const Icon(AppGlyph.moreHorizRounded),
        enabled: !busy,
        onSelected: (action) {
          switch (action) {
            case _AccountAction.view:
              onView();
            case _AccountAction.refresh:
              onRefresh();
            case _AccountAction.copy:
              onCopy();
            case _AccountAction.logout:
              onLogout();
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: _AccountAction.view,
            child: Text(l10n.accountViewTitle),
          ),
          PopupMenuItem(
            value: _AccountAction.refresh,
            child: Text(l10n.refreshUserButton),
          ),
          PopupMenuItem(
            value: _AccountAction.copy,
            child: Text(l10n.copyTokenButton),
          ),
          PopupMenuItem(
            value: _AccountAction.logout,
            child: Text(
              l10n.logoutTitle,
              style: TextStyle(color: InkTheme.maybeOf(context)?.danger),
            ),
          ),
        ],
      ),
    );
  }
}
