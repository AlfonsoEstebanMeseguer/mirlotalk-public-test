// Welcome / login (Design 2.0 "Welcome"): brand, A–B hero with Pico, the
// promise, the level as a segmented control, then the ways in. Google and
// Apple sign in natively (D-062) and double as sign-up: a new account lands
// in the onboarding. Email + password (D-022) is confirmed with a 6-digit
// code from the email, and a forgotten password is reset with another (D-079).
// A provider the build is not configured for says "coming soon" instead of
// failing; Apple is iOS-only.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/errors.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/brand.dart';
import '../../core/ui/kit.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/pico.dart';
import '../../core/ui/ui_sounds.dart';
import '../../data/auth/auth_repository.dart';
import '../../domain/account/account.dart';
import '../../domain/exam/models.dart';
import '../home/home_screen.dart' show targetLevelProvider;
import '../legal/legal_screen.dart' show LegalDoc, LegalDocAsset;

/// The page on screen. [_Mode.confirm] and [_Mode.reset] ask for the code
/// just emailed.
enum _Mode { welcome, signIn, signUp, confirm, forgot, reset }

/// Seconds before a code can be sent again (Auth's `max_frequency`).
const _resendCooldown = 60;

/// Welcome and sign-in (see the file header).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  _Mode _mode = _Mode.welcome;
  bool _busy = false;
  bool _showPassword = false;
  String? _message;
  int _cooldown = 0;
  Timer? _cooldownTimer;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _email.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  void _go(_Mode m) => setState(() {
        _mode = m;
        _message = null;
      });

  /// Where the back button leads from the current page.
  _Mode get _back => switch (_mode) {
        _Mode.confirm => _Mode.signUp,
        _Mode.forgot => _Mode.signIn,
        _Mode.reset => _Mode.forgot,
        _ => _Mode.welcome,
      };

  /// Opens the code page [m] for a code that was just sent.
  void _toCode(_Mode m) {
    _code.clear();
    if (m == _Mode.reset) _password.clear();
    _go(m);
    _startCooldown();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _cooldown = _resendCooldown);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldown--);
      if (_cooldown <= 0) t.cancel();
    });
  }

  /// Runs [action] with the spinner on; a failure is shown under the form.
  Future<void> _run(Future<void> Function(AuthRepository repo) action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final l10n = context.l10n;
    try {
      await action(ref.read(authRepositoryProvider));
      // Navigation happens in the router redirect when the session changes.
    } catch (e) {
      if (mounted) {
        ref.read(uiSoundsProvider).play(UiSound.error);
        setState(() => _message = errorText(l10n, e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Shows [text] in a snackbar, replacing the one on screen.
  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Google / Apple. Navigation happens in the router redirect when the
  /// session changes; closing the provider's sheet is silent.
  Future<void> _withProvider(String name, bool available, Future<void> Function() signIn) async {
    if (!available) return showFeedback(context, context.l10n.providerSoon(name));
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final l10n = context.l10n;
    try {
      await signIn();
    } on AppFailure catch (e) {
      if (e.code != 'sign_in_cancelled' && mounted) showFeedback(context, errorText(l10n, e), kind: FeedbackKind.error);
    } catch (e) {
      if (mounted) showFeedback(context, errorText(l10n, e), kind: FeedbackKind.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Validates the form on screen and does what its button says.
  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final email = _email.text;
    switch (_mode) {
      case _Mode.signUp:
        await _run((repo) async {
          if (await repo.signUp(email, _password.text) == SignUpOutcome.confirmEmail && mounted) _toCode(_Mode.confirm);
        });
      case _Mode.signIn:
        await _run((repo) async {
          try {
            await repo.signIn(email, _password.text);
          } on AppFailure catch (e) {
            if (e.code != 'email_not_confirmed') rethrow;
            // An account that never entered its code: send a fresh one. If
            // that is rate limited, the last code still works.
            try {
              await repo.resendSignUpCode(email);
            } on AppFailure catch (_) {}
            if (mounted) _toCode(_Mode.confirm);
          }
        });
      case _Mode.forgot:
        await _run((repo) async {
          await repo.sendPasswordReset(email);
          if (mounted) _toCode(_Mode.reset);
        });
      case _Mode.confirm:
        await _run((repo) => repo.confirmSignUp(email, _code.text));
      case _Mode.reset:
        await _run((repo) => repo.resetPassword(email, _code.text, _password.text));
      case _Mode.welcome:
        break;
    }
  }

  /// Sends the code of the page on screen again.
  Future<void> _resend() async {
    final l10n = context.l10n;
    final email = _email.text;
    await _run((repo) async {
      await (_mode == _Mode.reset ? repo.sendPasswordReset(email) : repo.resendSignUpCode(email));
      if (!mounted) return;
      _startCooldown();
      _snack(l10n.codeResent);
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _mode == _Mode.welcome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(_back);
      },
      child: Scaffold(
        body: SafeArea(
          // The forms are one level deeper: they come in from the right and go
          // back out to the right; the welcome page answers from the left
          // (the same path both ways). Only a cross-fade under reduced motion.
          child: DirectionalSwitcher(
            forward: _mode != _Mode.welcome,
            child: switch (_mode) {
              _Mode.welcome => _welcome(),
              _Mode.signIn || _Mode.signUp => _emailForm(),
              _Mode.forgot => _forgotForm(),
              _Mode.confirm || _Mode.reset => _codeForm(),
            },
          ),
        ),
      ),
    );
  }

  /// The Google and Apple buttons this build has configured.
  Widget _providers() {
    final l10n = context.l10n;
    final palette = context.palette;
    final repo = ref.watch(authRepositoryProvider);
    // Apple is offered on iOS only (D-062); Google everywhere.
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (ios) ...[
        FilledButton.icon(
          key: const Key('login-apple'),
          style: FilledButton.styleFrom(backgroundColor: palette.inverse, foregroundColor: palette.onInverse),
          onPressed: _busy ? null : () => _withProvider('Apple', repo.appleAvailable, repo.signInWithApple),
          icon: const Icon(AppIcons.apple, size: 22),
          label: Text(l10n.continueWithApple),
        ),
        const SizedBox(height: 10),
      ],
      FilledButton.icon(
        key: const Key('login-google'),
        style: FilledButton.styleFrom(backgroundColor: palette.surfaceMuted, foregroundColor: palette.textPrimary),
        onPressed: _busy ? null : () => _withProvider('Google', repo.googleAvailable, repo.signInWithGoogle),
        icon: const Icon(AppIcons.google, size: 20),
        label: Text(l10n.continueWithGoogle),
      ),
    ]);
  }

  /// The welcome page: the brand, the level picker and the sign-in buttons.
  Widget _welcome() {
    final l10n = context.l10n;
    final palette = context.palette;
    final level = ref.watch(targetLevelProvider);
    return ListView(key: const ValueKey('welcome'), padding: const EdgeInsets.fromLTRB(AppSpace.screen, 16, AppSpace.screen, 24), children: [
      const BrandRow(),
      const SizedBox(height: 28),
      const AbHero(height: 150, mood: PicoMood.wave),
      const SizedBox(height: 28),
      Text(l10n.loginHeadline, style: AppType.largeTitle.copyWith(color: palette.textPrimary)),
      const SizedBox(height: 10),
      Text(l10n.loginSubtitle, style: AppType.body.copyWith(fontSize: 17, color: palette.textSecondary)),
      const SizedBox(height: 22),
      AppSegmented<Level>(
        items: [for (final lv in Level.values) SegmentItem(lv, lv.code, dot: palette.level(lv), key: Key('login-level-${lv.code}'))],
        selected: level,
        onChanged: (v) => ref.read(targetLevelProvider.notifier).set(v),
      ),
      const SizedBox(height: 14),
      _providers(),
      const SizedBox(height: 10),
      // Email is the third way in: tinted, so the platform sign-ins lead.
      FilledButton.icon(
        key: const Key('login-email-signup'),
        style: FilledButton.styleFrom(backgroundColor: palette.brandSoft, foregroundColor: palette.onBrandSoft),
        onPressed: () => _go(_Mode.signUp),
        icon: const Icon(AppIcons.mail, size: 20),
        label: Text(l10n.signUpWithEmail),
      ),
      const SizedBox(height: 12),
      Center(
        child: TextButton(
          key: const Key('login-go-signin'),
          onPressed: () => _go(_Mode.signIn),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '${l10n.haveAccountQuestion} ', style: AppType.body.copyWith(color: palette.textSecondary)),
            TextSpan(text: l10n.signIn, style: AppType.headline.copyWith(color: palette.link)),
          ])),
        ),
      ),
      const SizedBox(height: 8),
      Text(l10n.notAffiliated, textAlign: TextAlign.center, style: AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400)),
      const _LegalLinks(),
    ]);
  }

  /// The email and password form (sign in or sign up, D-022).
  Widget _emailForm() {
    final l10n = context.l10n;
    final palette = context.palette;
    final signUp = _mode == _Mode.signUp;
    return _page([
      ..._header(signUp ? l10n.createAccountTitle : l10n.welcomeBack, signUp ? l10n.createAccountSubtitle : l10n.welcomeBackSubtitle,
          signUp ? PicoMood.wave : PicoMood.idle),
      _emailField(),
      const SizedBox(height: 12),
      _passwordField(isNew: signUp),
      if (!signUp)
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            key: const Key('login-forgot'),
            onPressed: _busy ? null : () => _go(_Mode.forgot),
            child: Text(l10n.forgotPassword),
          ),
        ),
      ..._messageAndSubmit(signUp ? l10n.createAccount : l10n.signIn),
      const SizedBox(height: 22),
      Row(children: [
        Expanded(child: Divider(color: palette.border)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(l10n.orContinueWith, style: AppType.footnote.copyWith(color: palette.textTertiary)),
        ),
        Expanded(child: Divider(color: palette.border)),
      ]),
      const SizedBox(height: 16),
      _providers(),
      const SizedBox(height: 12),
      if (signUp)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Text(l10n.signUpLegalNote, textAlign: TextAlign.center, style: AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400)),
        ),
      const _LegalLinks(),
      Center(
        child: TextButton(
          key: const Key('login-switch'),
          onPressed: _busy ? null : () => _go(signUp ? _Mode.signIn : _Mode.signUp),
          child: Text(signUp ? l10n.haveAccount : l10n.noAccountYet),
        ),
      ),
    ]);
  }

  /// Forgotten password: the email the reset code goes to.
  Widget _forgotForm() {
    final l10n = context.l10n;
    return _page([
      ..._header(l10n.resetPasswordTitle, l10n.resetPasswordSubtitle, PicoMood.idle),
      _emailField(),
      ..._messageAndSubmit(l10n.sendCode),
    ]);
  }

  /// The code just emailed: to confirm the account, or with a new password
  /// to reset it.
  Widget _codeForm() {
    final l10n = context.l10n;
    final palette = context.palette;
    final reset = _mode == _Mode.reset;
    final email = _email.text.trim();
    return _page([
      ..._header(reset ? l10n.newPasswordTitle : l10n.confirmEmailTitle, reset ? l10n.resetCodeSentTo(email) : l10n.codeSentTo(email),
          PicoMood.idle),
      TextFormField(
        key: const Key('login-code'),
        controller: _code,
        keyboardType: TextInputType.number,
        autofillHints: const [AutofillHints.oneTimeCode],
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
        textInputAction: reset ? TextInputAction.next : TextInputAction.done,
        decoration: InputDecoration(labelText: l10n.codeLabel, prefixIcon: const Icon(AppIcons.lock)),
        validator: (v) => RegExp(r'^\d{6,10}$').hasMatch(v ?? '') ? null : l10n.invalidCodeFormat,
        onFieldSubmitted: reset ? null : (_) => _submit(),
      ),
      if (reset) ...[
        const SizedBox(height: 12),
        _passwordField(isNew: true),
      ],
      ..._messageAndSubmit(reset ? l10n.changePassword : l10n.confirmCode),
      const SizedBox(height: 12),
      Center(
        child: TextButton(
          key: const Key('login-resend'),
          onPressed: _busy || _cooldown > 0 ? null : _resend,
          child: Text(_cooldown > 0 ? l10n.resendCodeIn(_cooldown) : l10n.resendCode),
        ),
      ),
      Text(l10n.checkSpam, textAlign: TextAlign.center, style: AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400)),
    ]);
  }

  /// A form page under the back button and the logo.
  Widget _page(List<Widget> children) {
    return Form(
      key: _form,
      child: ListView(key: ValueKey(_mode), padding: const EdgeInsets.fromLTRB(AppSpace.screen, 8, AppSpace.screen, 24), children: [
        Row(children: [
          RoundIconButton(icon: AppIcons.back, tooltip: context.l10n.backLabel, onPressed: () => _go(_back), size: 44),
          const Spacer(),
          const AppLogo(size: 26),
        ]),
        const SizedBox(height: 24),
        ...children,
      ]),
    );
  }

  /// The title with Pico, and the line under it.
  List<Widget> _header(String title, String subtitle, PicoMood mood) => [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: ScreenTitle(title)),
          Pico(size: 72, mood: mood, level: ref.watch(targetLevelProvider)),
        ]),
        const SizedBox(height: 6),
        Text(subtitle, key: const Key('login-subtitle'), style: AppType.body.copyWith(color: context.palette.textSecondary)),
        const SizedBox(height: 24),
      ];

  Widget _emailField() {
    final l10n = context.l10n;
    final last = _mode == _Mode.forgot;
    return TextFormField(
      key: const Key('login-email'),
      controller: _email,
      keyboardType: TextInputType.emailAddress,
      autofillHints: const [AutofillHints.email],
      textInputAction: last ? TextInputAction.done : TextInputAction.next,
      decoration: InputDecoration(labelText: l10n.emailLabel, prefixIcon: const Icon(AppIcons.mail)),
      validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v?.trim() ?? '') ? null : l10n.invalidEmail,
      onFieldSubmitted: last ? (_) => _submit() : null,
    );
  }

  /// The password field; [isNew] for one being chosen (sign-up and reset).
  Widget _passwordField({required bool isNew}) {
    final l10n = context.l10n;
    return TextFormField(
      key: const Key('login-password'),
      controller: _password,
      obscureText: !_showPassword,
      autofillHints: [isNew ? AutofillHints.newPassword : AutofillHints.password],
      decoration: InputDecoration(
        labelText: _mode == _Mode.reset ? l10n.newPasswordLabel : l10n.passwordLabel,
        helperText: isNew ? l10n.passwordTooShort : null,
        prefixIcon: const Icon(AppIcons.lock),
        suffixIcon: IconButton(
          tooltip: _showPassword ? l10n.hidePassword : l10n.showPassword,
          icon: Icon(_showPassword ? AppIcons.eyeOff : AppIcons.eye),
          onPressed: () => setState(() => _showPassword = !_showPassword),
        ),
      ),
      validator: (v) => (v ?? '').length >= 8 ? null : l10n.passwordTooShort,
      onFieldSubmitted: (_) => _submit(),
    );
  }

  /// The failure, if any, and the page's main button labelled [label].
  List<Widget> _messageAndSubmit(String label) {
    final palette = context.palette;
    return [
      if (_message != null)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Tile(
            color: palette.surfaceMuted,
            padding: const EdgeInsets.all(14),
            child: Text(_message!, key: const Key('login-message'), style: AppType.body.copyWith(color: palette.textPrimary)),
          ),
        ),
      const SizedBox(height: 20),
      FilledButton(
        key: const Key('login-submit'),
        onPressed: _busy ? null : _submit,
        child: _busy
            ? SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: palette.onBrand))
            : Text(label),
      ),
    ];
  }
}

/// "Terms of use · Privacy policy", readable before signing up.
class _LegalLinks extends StatelessWidget {
  const _LegalLinks();
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final style = TextButton.styleFrom(foregroundColor: palette.textSecondary, textStyle: AppType.footnote.copyWith(fontWeight: FontWeight.w600));
    // Wraps onto two lines with large text instead of overflowing.
    return Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
      TextButton(style: style, onPressed: () => context.push(LegalDoc.terms.path), child: Text(l10n.termsOfUse)),
      Text('·', style: AppType.footnote.copyWith(color: palette.textTertiary)),
      TextButton(style: style, onPressed: () => context.push(LegalDoc.privacy.path), child: Text(l10n.privacyPolicy)),
    ]);
  }
}
