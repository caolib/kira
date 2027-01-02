import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../utils/comment_text.dart';
import 'text_controller_scope.dart';

/// 章节和作品评论的发表表单。提交、关窗与刷新时序由调用方控制。
Future<void> showCommentPostDialog(
  BuildContext context, {
  required String title,
  required String hintText,
  required String submitLabel,
  required ({bool submitting, String? errorText}) Function() readState,
  required VoidCallback clearError,
  required Future<void> Function(
    BuildContext,
    StateSetter,
    TextEditingController,
  )
  onSubmit,
  String? replyPreview,
  Widget? Function(BuildContext)? errorPanelBuilder,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showDialog<void>(
    context: context,
    // pop 后退出动画仍可能重建输入框，控制器与弹窗子树同寿。
    builder: (_) => TextControllerScope(
      builder: (_, controller) => StatefulBuilder(
        builder: (dialogContext, setLocal) {
          final (:submitting, :errorText) = readState();
          final canSubmit = !submitting && CommentText.isValid(controller.text);
          final errorPanel = errorPanelBuilder?.call(dialogContext);
          return AlertDialog(
            title: Text(title),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (replyPreview != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerLow,
                        borderRadius: AppRadius.resolve(
                          dialogContext,
                          AppRadius.mdR,
                        ),
                      ),
                      child: Text(
                        replyPreview,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  TextField(
                    controller: controller,
                    autofocus: true,
                    enabled: !submitting,
                    minLines: 3,
                    maxLines: 6,
                    maxLength: CommentText.maxLength,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(CommentText.maxLength),
                    ],
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      hintText: hintText,
                      helperText: l10n.chapterCommentsLengthHelper,
                      errorText: errorText,
                      border:
                          Theme.of(dialogContext).inputDecorationTheme.border ??
                          const OutlineInputBorder(),
                    ),
                    onChanged: (_) => setLocal(clearError),
                  ),
                  if (errorPanel != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    errorPanel,
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: submitting
                    ? null
                    : () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.cancelButton),
              ),
              FilledButton(
                onPressed: canSubmit
                    ? () => onSubmit(dialogContext, setLocal, controller)
                    : null,
                child: submitting
                    ? const SizedBox.square(
                        dimension: AppIconSize.md,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(submitLabel),
              ),
            ],
          );
        },
      ),
    ),
  );
}
