import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_radius.dart';

/// Carries a stable setting ID through a destination page (or its settings sheet).
class SettingSearchScope extends InheritedWidget {
  const SettingSearchScope({
    super.key,
    required this.targetId,
    required super.child,
  });

  final String? targetId;

  static String? targetOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<SettingSearchScope>()
      ?.targetId;

  static bool targets(BuildContext context, String id) =>
      targetOf(context) == id;

  @override
  bool updateShouldNotify(SettingSearchScope oldWidget) =>
      targetId != oldWidget.targetId;
}

/// Reveals a concrete control without invoking it or changing its preference.
class SettingAnchor extends StatefulWidget {
  const SettingAnchor({super.key, required this.id, required this.child});

  final String id;
  final Widget child;

  @override
  State<SettingAnchor> createState() => _SettingAnchorState();
}

class _SettingAnchorState extends State<SettingAnchor> {
  bool _targeted = false;
  bool _highlighted = false;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final targeted = SettingSearchScope.targets(context, widget.id);
    if (targeted == _targeted) return;
    _targeted = targeted;
    _timer?.cancel();
    _highlighted = targeted;
    if (targeted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_targeted) return;
        // A single immediate reveal also works on low-refresh/e-ink displays.
        unawaited(Scrollable.ensureVisible(context, alignment: 0.25));
        _timer = Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _highlighted = false);
        });
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_highlighted) return widget.child;
    final cs = Theme.of(context).colorScheme;
    return Container(
      key: ValueKey('setting-highlight-${widget.id}'),
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: cs.primary, width: 2),
        borderRadius: AppRadius.mdR,
      ),
      child: widget.child,
    );
  }
}

/// Small settings lists need eager children when revealing an off-screen anchor.
/// Ordinary visits retain the existing lazy list behavior.
class SettingsListView extends StatelessWidget {
  const SettingsListView({super.key, this.padding, required this.children});

  final EdgeInsetsGeometry? padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (SettingSearchScope.targetOf(context) == null) {
      return ListView(padding: padding, children: children);
    }
    return SingleChildScrollView(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}
