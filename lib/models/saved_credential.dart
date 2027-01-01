import 'dart:collection';

import 'account_identity.dart';

class SavedCredential {
  final String username;
  final String password;
  final String? token;
  final String? loginSource;
  final String? userId;
  final String? nickname;
  final String? avatar;
  final String? accountId;
  final Map<String, dynamic> _extraFields;

  static const _knownFields = {
    'username',
    'password',
    'token',
    'login_source',
    'user_id',
    'nickname',
    'avatar',
    'account_id',
  };

  const SavedCredential({
    required this.username,
    required this.password,
    this.token,
    this.loginSource,
    this.userId,
    this.nickname,
    this.avatar,
    this.accountId,
    Map<String, dynamic> extraFields = const {},
  }) : _extraFields = extraFields;

  factory SavedCredential.fromJson(Map<String, dynamic> json) =>
      SavedCredential(
        username: json['username']?.toString() ?? '',
        password: json['password']?.toString() ?? '',
        token: json['token'] is String ? json['token'] : null,
        loginSource: json['login_source']?.toString(),
        userId: json['user_id']?.toString(),
        nickname: json['nickname']?.toString(),
        avatar: json['avatar']?.toString(),
        accountId: switch (json['account_id']) {
          final String value when value.trim().isNotEmpty => value.trim(),
          _ => null,
        },
        extraFields: Map.unmodifiable({
          for (final entry in json.entries)
            if (!_knownFields.contains(entry.key)) entry.key: entry.value,
        }),
      );

  Map<String, dynamic> toJson() => {
    ..._extraFields,
    'username': username,
    'password': password,
    if (token != null) 'token': token,
    if (loginSource != null) 'login_source': loginSource,
    if (userId != null) 'user_id': userId,
    if (nickname != null) 'nickname': nickname,
    if (avatar != null) 'avatar': avatar,
    if (accountId != null) 'account_id': accountId,
  };

  String get source => loginSource == 'copy' ? 'copy' : 'hotmanga';

  bool get hasIdentity =>
      username.trim().isNotEmpty || userId?.trim().isNotEmpty == true;

  /// A local COPY handle supports token-only accounts without inventing a
  /// server identity. Password-only legacy credentials still need a name.
  bool get hasAccountKey =>
      hasIdentity ||
      (source == 'copy' &&
          accountId?.trim().isNotEmpty == true &&
          token?.trim().isNotEmpty == true);

  AccountIdentity get identity => AccountIdentity(
    source: source,
    username: username,
    userId: userId,
    token: token,
    accountId: accountId,
  );

  /// Same-source nonempty login names are authoritative; incomplete identities
  /// may use a trusted user id, token or existing binding, never display data.
  bool sameAccount(SavedCredential other) => identity.matches(other.identity);

  SavedCredential copyWith({
    String? username,
    String? password,
    String? token,
    String? loginSource,
    String? userId,
    String? nickname,
    String? avatar,
    String? accountId,
    Map<String, dynamic>? extraFields,
  }) => SavedCredential(
    username: username ?? this.username,
    password: password ?? this.password,
    token: token ?? this.token,
    loginSource: loginSource ?? this.loginSource,
    userId: userId ?? this.userId,
    nickname: nickname ?? this.nickname,
    avatar: avatar ?? this.avatar,
    accountId: accountId ?? this.accountId,
    extraFields: extraFields ?? _extraFields,
  );
}

/// Read-only access for account reconciliation, not exported by UserManager.
extension SavedCredentialMetadata on SavedCredential {
  Map<String, dynamic> get extraFields => UnmodifiableMapView(_extraFields);
}
