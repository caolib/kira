import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../models/remote_notice.dart';
import '../models/user_manager.dart';
import '../theme/app_glyph.dart';
import '../theme/app_icon_sizes.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../theme/ink_theme.dart';
import '../utils/app_logger.dart';
import '../utils/network_error.dart';
import '../utils/remote_notice_service.dart';
import '../utils/time_format.dart';
import '../utils/toast.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_loading_indicator.dart';
import '../widgets/app_sheet.dart';
import '../widgets/notice_card.dart';
import '../widgets/section_header.dart';
import '../widgets/setting_search_target.dart';
import '../widgets/settings_section.dart';
import '../widgets/startup_notice_dialog.dart';
import '../widgets/timeline_item.dart';

part 'notice_center/notice_content.dart';
part 'notice_center/notice_timeline.dart';

class NoticeCenterPage extends StatefulWidget {
  const NoticeCenterPage({super.key, RemoteNoticeService? service})
    : _service = service;

  final RemoteNoticeService? _service;

  @override
  State<NoticeCenterPage> createState() => _NoticeCenterPageState();
}

class _NoticeCenterPageState extends State<NoticeCenterPage> {
  late final RemoteNoticeService _service =
      widget._service ?? RemoteNoticeService();
  final _user = UserManager();

  List<RemoteNotice> _notices = const [];
  Set<String> _seenKeys = const {};
  Set<String> _expandedSeenKeys = const {};
  bool _loading = true;
  bool _refreshing = false;
  bool _expiredExpanded = false;
  String? _error;
  bool _searchTargetHandled = false;
  bool _announcementDialogOpen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final targetId = SettingSearchScope.targetOf(context);
    if (_searchTargetHandled || targetId != 'notice.remoteNoticeTitle') return;
    _searchTargetHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_openNoticeSettings(targetId: targetId));
    });
  }

  @override
  void initState() {
    super.initState();
    _user.addListener(_onUserChanged);
    unawaited(_load(refreshRemote: true));
  }

  @override
  void dispose() {
    _user.removeListener(_onUserChanged);
    super.dispose();
  }

  void _onUserChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load({bool refreshRemote = false}) async {
    if (!mounted) return;
    setState(() {
      if (refreshRemote) {
        _refreshing = true;
      } else {
        _loading = true;
      }
      _error = null;
    });

    try {
      final result = await _service.sync();
      final seenKeys = await _service.loadSeenKeys();
      if (!mounted) return;
      setState(() {
        _notices = result.notices;
        _seenKeys = seenKeys;
      });
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'notice_center',
        ),
      );
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      final detail = NetworkError.message(e, l10n: l10n);
      setState(() {
        _notices = const [];
        _seenKeys = const {};
        _error = refreshRemote
            ? l10n.noticeRefreshFailedDetail(detail)
            : l10n.noticeReadFailedDetail(detail);
      });
      if (refreshRemote) {
        showToast(
          context,
          l10n.noticeRefreshFailedDetail(detail),
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  Future<void> _markAllSeen() async {
    final notices = _activeUnreadNotices().toList();
    if (notices.isEmpty) return;

    final seenKeys = await _markSeen(notices);
    if (!mounted || seenKeys == null) return;
    setState(() {
      _seenKeys = seenKeys;
    });
    showToast(context, AppLocalizations.of(context)!.noticeAllMarkedRead);
  }

  Future<void> _handleNoticeTap(RemoteNotice notice) async {
    final seenKey = RemoteNoticeService.seenKeyFor(notice);
    if (!_seenKeys.contains(seenKey)) {
      final seenKeys = await _markSeen([notice]);
      if (!mounted || seenKeys == null) return;
      setState(() {
        _seenKeys = seenKeys;
        _expandedSeenKeys = {..._expandedSeenKeys, seenKey};
      });
      return;
    }

    setState(() {
      final next = {..._expandedSeenKeys};
      if (!next.add(seenKey)) {
        next.remove(seenKey);
      }
      _expandedSeenKeys = next;
    });
  }

  Future<Set<String>?> _markSeen(Iterable<RemoteNotice> notices) async {
    try {
      await _service.markSeen(notices);
      final seenKeys = await _service.loadSeenKeys();
      await _service.updateUnreadActiveCount(_notices);
      return seenKeys;
    } catch (e, stack) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: stack,
          source: 'notice_center',
        ),
      );
      if (mounted) {
        showToast(
          context,
          NetworkError.message(e, l10n: AppLocalizations.of(context)!),
          isError: true,
        );
      }
      return null;
    }
  }

  Future<void> _openAnnouncement() async {
    if (!mounted || _announcementDialogOpen) return;
    setState(() => _announcementDialogOpen = true);
    try {
      await showStartupNotice(context);
    } finally {
      if (mounted) setState(() => _announcementDialogOpen = false);
    }
  }

  Future<void> _openNoticeSettings({String? targetId}) async {
    final searchTarget = targetId ?? SettingSearchScope.targetOf(context);
    await showAppSheet<void>(
      context,
      title: AppLocalizations.of(context)!.noticeSettingsTooltip,
      child: SettingSearchScope(
        targetId: searchTarget,
        child: StatefulBuilder(
          builder: (context, setModalState) {
            final l10n = AppLocalizations.of(context)!;
            final tt = Theme.of(context).textTheme;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: SettingsSection(
                key: const ValueKey('notice-settings-card'),
                child: SettingAnchor(
                  id: 'notice.remoteNoticeTitle',
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(AppGlyph.notifications),
                    title: Text(l10n.remoteNoticeTitle),
                    subtitle: Text(l10n.remoteNoticeDesc, style: tt.bodySmall),
                    value: _user.remoteNoticeEnabled,
                    onChanged: (value) async {
                      await _user.setRemoteNoticeEnabled(value);
                      setModalState(() {});
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount = _activeUnreadNotices().length;

    return Scaffold(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(AppLocalizations.of(context)!.noticeCenterTitle),
        actions: [
          IconButton(
            tooltip: AppLocalizations.of(context)!.noticeSettingsTooltip,
            onPressed: _openNoticeSettings,
            icon: const Icon(AppGlyph.gear),
          ),
          if (unreadCount > 0)
            IconButton(
              tooltip: AppLocalizations.of(context)!.noticeMarkAllReadTooltip,
              onPressed: _markAllSeen,
              icon: const Icon(AppGlyph.finished),
            ),
          IconButton(
            tooltip: AppLocalizations.of(context)!.noticeRefreshTooltip,
            onPressed: _refreshing ? null : () => _load(refreshRemote: true),
            icon: _refreshing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(AppGlyph.refresh),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    final l10n = AppLocalizations.of(context)!;
    return RefreshIndicator(
      onRefresh: () => _load(refreshRemote: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: [
          SectionHeader(
            title: l10n.noticeAnnouncementsTitle,
            icon: AppGlyph.campaignOutlined,
          ),
          const SizedBox(height: AppSpacing.sm),
          NoticeCard(
            key: const ValueKey('startup-announcement-card'),
            type: RemoteNoticeType.caution,
            child: InkWell(
              onTap: _announcementDialogOpen ? null : _openAnnouncement,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: NoticeHeading(
                  type: RemoteNoticeType.caution,
                  title: l10n.startupNoticeTitle,
                  trailing: Icon(
                    AppGlyph.more,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    size: AppIconSize.lg,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
          SectionHeader(
            title: l10n.noticeRemoteSectionTitle,
            icon: AppGlyph.notifications,
          ),
          const SizedBox(height: AppSpacing.sm),
          ..._buildRemoteNotices(),
        ],
      ),
    );
  }

  void _toggleExpired() {
    setState(() {
      _expiredExpanded = !_expiredExpanded;
    });
  }

  bool _isUnreadActive(RemoteNotice notice, {String? seenKey}) {
    return notice.isActive(DateTime.now()) &&
        !_seenKeys.contains(seenKey ?? RemoteNoticeService.seenKeyFor(notice));
  }

  Iterable<RemoteNotice> _activeUnreadNotices() {
    return _notices.where(_isUnreadActive);
  }
}
