import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import '../utils/comment_text.dart';
import '../utils/toast.dart';

/// 章节与漫画作品评论使用登录提示；小说另走 COPY 登录页。
bool checkCommentLogin(
  BuildContext context,
  AppLocalizations l10n,
  bool loggedIn,
) {
  if (loggedIn) return true;
  showToast(context, l10n.chapterCommentsLoginRequiredToPost, isError: true);
  return false;
}

bool checkPlusOneLength(
  BuildContext context,
  AppLocalizations l10n,
  String content,
) {
  if (CommentText.isValid(content)) return true;
  showToast(context, l10n.chapterCommentsPlusOneLengthInvalid, isError: true);
  return false;
}
