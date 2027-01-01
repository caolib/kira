import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

/// Native host platform checks that intentionally use dart:io [Platform].
///
/// This differs from [defaultTargetPlatform]-based capability checks, which
/// may be overridden in widget tests and are used by [AppPlatform].
bool get isDesktop =>
    !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);
