import 'dart:async';

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/user/user_api.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_glyph.dart';
import '../theme/app_radius.dart';
import '../theme/app_spacing.dart';
import '../utils/app_logger.dart';
import '../utils/network_error.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_loading_indicator.dart';
import '../widgets/login_node_status.dart';

class RegisterPrefill {
  final String username;
  final String password;

  const RegisterPrefill({required this.username, required this.password});
}

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key, this.userApi});

  /// 允许离线测试注入仅由 fake adapter 驱动的 [UserApi]。
  final UserApi? userApi;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  /// 服务端 `GET /api/v3/member/securityquestionall/` 返回的固定题库兜底值。
  /// 提交注册时 `question` 需与服务端原文匹配，故原样保留繁体不进 l10n。
  static const _fallbackQuestions = [
    '我的老婆叫什麼？',
    '我的基友叫啥？',
    '我的好麻吉有幾個？',
    '我的父親(母親)叫什麽？',
  ];

  final _api = ApiClient();
  UserApi get _userApi => widget.userApi ?? _api.user;
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();
  final _answerCtrl = TextEditingController();

  List<String> _questions = [];
  String? _selectedQuestion;
  bool _loadingQuestions = true;
  bool _submitting = false;
  bool _obscure = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadQuestions();
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    _answerCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadQuestions({bool forceRefresh = false}) async {
    setState(() {
      _loadingQuestions = true;
      _error = null;
    });

    try {
      final questions = await _userApi.getSecurityQuestions(
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      final availableQuestions = questions.isNotEmpty
          ? questions
          : _fallbackQuestions;
      setState(() {
        _questions = availableQuestions;
        _selectedQuestion = availableQuestions.first;
        _loadingQuestions = false;
      });
    } catch (e, st) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: st,
          source: 'register_page.load_questions',
        ),
      );
      if (!mounted) return;
      setState(() {
        _questions = _fallbackQuestions;
        _selectedQuestion = _fallbackQuestions.first;
        _loadingQuestions = false;
        _error = null;
      });
    }
  }

  Future<void> _register() async {
    final l10n = AppLocalizations.of(context)!;
    final username = _usernameCtrl.text.trim();
    final password = _passwordCtrl.text;
    final confirmPassword = _confirmPasswordCtrl.text;
    final answer = _answerCtrl.text.trim();

    if (username.isEmpty ||
        password.isEmpty ||
        confirmPassword.isEmpty ||
        answer.isEmpty) {
      setState(() => _error = l10n.profileRegisterInfoRequired);
      return;
    }
    if (password != confirmPassword) {
      setState(() => _error = l10n.profilePasswordMismatch);
      return;
    }
    if (_selectedQuestion == null || _selectedQuestion!.isEmpty) {
      setState(() => _error = l10n.profileSecurityQuestionRequired);
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await _userApi.register(
        username: username,
        password: password,
        question: _selectedQuestion!,
        answer: answer,
      );
      if (!mounted) return;
      Navigator.pop(
        context,
        RegisterPrefill(username: username, password: password),
      );
    } catch (e, st) {
      unawaited(
        AppLogger.instance.recordWarning(
          e,
          stackTrace: st,
          source: 'register_page.submit',
        ),
      );
      if (!mounted) return;
      setState(() {
        _error = NetworkError.describe(
          e,
          fallback: l10n.profileRegisterFailed,
          l10n: l10n,
        );
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final screenWidth = MediaQuery.of(context).size.width;
    final contentWidth = screenWidth.clamp(0.0, 420.0);
    final hp = (screenWidth - contentWidth) / 2;

    return Scaffold(
      appBar: AppBar(
        leading: AppBackButton.implied(context),
        title: Text(l10n.profileRegisterHotMangaAccountButton),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(hp + 24, 24, hp + 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LoginNodeStatusCard(useCopyLogin: false),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _usernameCtrl,
              decoration: InputDecoration(
                labelText: l10n.profileUsernameLabel,
                prefixIcon: const Icon(AppGlyph.profile),
                border: OutlineInputBorder(borderRadius: AppRadius.mdR),
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _passwordCtrl,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: l10n.profilePasswordLabel,
                prefixIcon: const Icon(AppGlyph.lockOutline),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscure ? AppGlyph.visibilityOff : AppGlyph.visibility,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
                border: OutlineInputBorder(borderRadius: AppRadius.mdR),
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _confirmPasswordCtrl,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: l10n.profileConfirmPasswordLabel,
                prefixIcon: const Icon(AppGlyph.lockResetOutlined),
                border: OutlineInputBorder(borderRadius: AppRadius.mdR),
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_loadingQuestions)
              const Center(child: AppLoadingIndicator())
            else ...[
              DropdownButtonFormField<String>(
                icon: const Icon(AppGlyph.arrowDropDown),
                initialValue: _selectedQuestion,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l10n.profileSecurityQuestionLabel,
                  prefixIcon: const Icon(AppGlyph.helpOutline),
                  border: OutlineInputBorder(borderRadius: AppRadius.mdR),
                ),
                items: _questions
                    .map(
                      (q) => DropdownMenuItem<String>(
                        value: q,
                        child: Text(q, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() => _selectedQuestion = value),
              ),
              const SizedBox(height: AppSpacing.lg),
              TextField(
                controller: _answerCtrl,
                decoration: InputDecoration(
                  labelText: l10n.profileSecurityAnswerLabel,
                  helperText: l10n.profileSecurityAnswerHelper,
                  prefixIcon: const Icon(AppGlyph.shieldOutlined),
                  border: OutlineInputBorder(borderRadius: AppRadius.mdR),
                ),
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submitting ? null : _register(),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                _error!,
                style: TextStyle(color: cs.error),
                textAlign: TextAlign.center,
              ),
            ],
            if (!_loadingQuestions && _questions.isEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              TextButton.icon(
                onPressed: () => _loadQuestions(forceRefresh: true),
                icon: const Icon(AppGlyph.refresh),
                label: Text(l10n.profileReloadSecurityQuestionsButton),
              ),
            ],
            const SizedBox(height: AppSpacing.xxl),
            FilledButton(
              onPressed: _submitting || _loadingQuestions ? null : _register,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: AppRadius.mdR),
              ),
              child: _submitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      l10n.profileRegisterButton,
                      style: const TextStyle(fontSize: 16),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
