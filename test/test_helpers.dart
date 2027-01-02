import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/l10n/app_localizations.dart';
import 'package:kira/models/secure_credential_store.dart';

/// Call in setUp() for isolated tests that trigger UserManager.init().
///
/// Replaces the prefs-backed SecureCredentialStore with an in-memory store
/// that neither reads nor migrates legacy preferences. Persistence regressions
/// must use the default store with mocked SharedPreferences instead.
void setupSecureCredentialStoreForTest() {
  SecureCredentialStore.setInstance(InMemorySecureCredentialStore());
}

/// Call in tearDown() to restore the default prefs-backed instance.
void teardownSecureCredentialStoreForTest() {
  SecureCredentialStore.resetInstance();
}

/// Call in setUp() when mounting the app's production network listener.
///
/// Widget tests have no native connectivity plugin. Mock both the initial
/// query and change stream; keep the production subscription and assertions.
void setupConnectivityForTest() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const query = MethodChannel('dev.fluttercommunity.plus/connectivity');
  const changes = EventChannel('dev.fluttercommunity.plus/connectivity_status');
  messenger.setMockMethodCallHandler(query, (call) async {
    if (call.method == 'check') return ['wifi'];
    throw UnsupportedError('Unexpected connectivity method: ${call.method}');
  });
  messenger.setMockStreamHandler(
    changes,
    MockStreamHandler.inline(onListen: (_, events) => events.success(['wifi'])),
  );
  addTearDown(() {
    messenger.setMockMethodCallHandler(query, null);
    messenger.setMockStreamHandler(changes, null);
  });
}

/// Wraps [child] in a [MaterialApp] that has localization wired up.
///
/// Pages and widgets read copy through `AppLocalizations.of(context)!`. A bare
/// `MaterialApp` has no delegate for it, so `.of()` returns null and the widget
/// throws `Null check operator used on a null value` the moment it builds —
/// which is what every widget test here used to hit.
///
/// Defaults to `zh` (the template ARB) so tests can assert on Chinese strings.
/// Pass [locale] explicitly when checking the Traditional Chinese mirror.
///
/// Pass `wrapInScaffold: false` when [child] already provides its own
/// [Scaffold], as full pages do.
Widget wrapWithApp(
  Widget child, {
  bool wrapInScaffold = true,
  ThemeData? theme,
  ScrollBehavior? scrollBehavior,
  TransitionBuilder? builder,
  Locale locale = const Locale('zh'),
}) {
  return MaterialApp(
    theme: theme,
    scrollBehavior: scrollBehavior,
    builder: builder,
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: wrapInScaffold ? Scaffold(body: child) : child,
  );
}
