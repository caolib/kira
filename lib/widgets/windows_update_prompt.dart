import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

/// About is the user's update flow; elsewhere, do not interrupt reading silently.
Future<bool> confirmWindowsUpdate(
  BuildContext context, {
  required bool isAboutCurrent,
}) async {
  if (!context.mounted) return false;
  final lifecycle = WidgetsBinding.instance.lifecycleState;
  if (isAboutCurrent &&
      (lifecycle == null || lifecycle == AppLifecycleState.resumed)) {
    return true;
  }
  final l10n = AppLocalizations.of(context)!;
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.updateReadyTitle),
          content: Text(l10n.updateReadyBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.laterButton),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.updateInstallNow),
            ),
          ],
        ),
      ) ??
      false;
}
