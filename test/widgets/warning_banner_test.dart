import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kira/theme/app_glyph.dart';
import 'package:kira/theme/app_status_colors.dart';
import 'package:kira/theme/ink_theme.dart';
import 'package:kira/widgets/warning_banner.dart';

import '../test_helpers.dart';

void main() {
  setUp(setupSecureCredentialStoreForTest);
  tearDown(teardownSecureCredentialStoreForTest);

  for (final brightness in Brightness.values) {
    for (final useInk in [false, true]) {
      testWidgets('$brightness 漫绘=$useInk：多行警告保留图标和完整说明', (tester) async {
        final base = ThemeData(brightness: brightness);
        final theme = useInk ? InkTheme.apply(base) : base;
        final ink = theme.extension<InkTheme>();
        const message = '并发下载可能导致请求失败，请酌情选择。';
        await tester.pumpWidget(
          wrapWithApp(
            const MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(2)),
              child: SizedBox(
                width: 320,
                child: WarningBanner(message: message),
              ),
            ),
            theme: theme,
          ),
        );
        final warning = AppStatusColors.warning(base.colorScheme);
        final icon = tester.widget<Icon>(find.byIcon(AppGlyph.warning));
        expect(icon.color, ink?.warning ?? warning);
        expect(
          tester.widget<Text>(find.text(message)).style?.color,
          ink?.ink ?? warning,
        );
        final box = tester.widget<Container>(
          find.descendant(
            of: find.byType(WarningBanner),
            matching: find.byType(Container),
          ),
        );
        final decoration = box.decoration! as BoxDecoration;
        expect(decoration.color, AppStatusColors.fill(ink?.ink ?? warning));
        expect(decoration.borderRadius == BorderRadius.zero, useInk);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
