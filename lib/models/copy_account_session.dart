import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'account_identity.dart';

/// Only COPY credentials may enter this store. The primary account is separate.
///
/// [id] is a stable, non-secret handle, independent of the token. Accounts
/// without a known server identity receive a local handle when saved. Bindings
/// (「轻小说用哪个账号」) keep that handle when profile fields are later filled in.
@immutable
class CopyAccountSession {
  final String token;
  final String? accountId;
  final String userId;
  final String username;
  final String nickname;
  final String avatar;

  /// User-chosen note for telling accounts apart in 账号中心. Server identity
  /// stays authoritative; the label is only a display aid.
  final String label;

  /// Historical local handles proven to name this account. Kept with the
  /// account so deleting it also invalidates queued downloads' old bindings.
  final List<String> mergedAccountIds;

  const CopyAccountSession({
    required this.token,
    this.accountId,
    this.userId = '',
    this.username = '',
    this.nickname = '',
    this.avatar = '',
    this.label = '',
    this.mergedAccountIds = const [],
  });

  CopyAccountSession copyWith({
    String? token,
    String? accountId,
    String? userId,
    String? username,
    String? nickname,
    String? avatar,
    String? label,
    List<String>? mergedAccountIds,
  }) => CopyAccountSession(
    token: token ?? this.token,
    accountId: accountId ?? this.accountId,
    userId: userId ?? this.userId,
    username: username ?? this.username,
    nickname: nickname ?? this.nickname,
    avatar: avatar ?? this.avatar,
    label: label ?? this.label,
    mergedAccountIds: mergedAccountIds == null
        ? this.mergedAccountIds
        : List.unmodifiable(mergedAccountIds),
  );

  /// Stable, opaque identity for bindings. Prefer the server id; fall back to
  /// a digest of the login name for entries saved before `user_id` was
  /// recorded. The digest keeps the account list itself free of plaintext
  /// usernames — a record is only persisted when a token exists anyway.
  static String? identityOf({String userId = '', String username = ''}) {
    final id = userId.trim();
    if (id.isNotEmpty) return 'u:$id';
    final name = username.trim();
    if (name.isEmpty) return null;
    return 'n:${sha256.convert(utf8.encode(name)).toString().substring(0, 32)}';
  }

  AccountIdentity get identity => AccountIdentity(
    source: 'copy',
    username: username,
    userId: userId,
    token: token,
    accountId: id,
  );

  bool sameAccount(CopyAccountSession other) =>
      identity.matches(other.identity);

  bool acceptsProfile({String userId = '', String username = ''}) {
    final name = username.trim();
    if (name.isNotEmpty && this.username.trim().isNotEmpty) {
      return name == this.username.trim();
    }
    final id = userId.trim();
    return id.isEmpty || this.userId.trim().isEmpty || id == this.userId.trim();
  }

  bool get hasIdentity =>
      userId.trim().isNotEmpty || username.trim().isNotEmpty;

  /// Older records keep their derived id. Once saved, the pinned account id
  /// takes precedence even when a later login provides more profile fields.
  String? get id {
    final savedId = accountId?.trim();
    return savedId?.isNotEmpty == true
        ? savedId
        : identityOf(userId: userId, username: username);
  }

  factory CopyAccountSession.fromJson(Map<String, dynamic> json) {
    final token = json['token'];
    if (token is! String || token.trim().isEmpty) {
      throw const FormatException('Invalid COPY session');
    }
    final accountId = json['account_id'];
    final aliases = json['merged_account_ids'];
    final mergedAccountIds = aliases is List
        ? aliases
              .whereType<String>()
              .map((id) => id.trim())
              .where((id) => id.isNotEmpty)
              .toSet()
              .toList()
        : <String>[];
    mergedAccountIds.sort();
    return CopyAccountSession(
      token: token.trim(),
      accountId: accountId is String && accountId.trim().isNotEmpty
          ? accountId.trim()
          : null,
      userId: json['user_id']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      nickname: json['nickname']?.toString() ?? '',
      avatar: json['avatar']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      mergedAccountIds: List.unmodifiable(mergedAccountIds),
    );
  }

  Map<String, dynamic> toJson() => {
    'token': token,
    if (accountId != null) 'account_id': accountId,
    'user_id': userId,
    'username': username,
    'nickname': nickname,
    'avatar': avatar,
    'label': label,
    if (mergedAccountIds.isNotEmpty) 'merged_account_ids': mergedAccountIds,
  };

  /// Identity is the membership key: a re-login of the same person updates
  /// that entry (and its token/label) instead of duplicating the list.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CopyAccountSession && id != null && other.id == id;

  @override
  int get hashCode => id?.hashCode ?? identityHashCode(this);
}
