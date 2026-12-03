// Settings › Account (D-095): the MirloTalk ID (the username), the email, the
// password (change it, or a reset code when forgotten), the data copy, signing
// out and deleting the account. Google and Apple accounts have no password:
// the screen says who protects their sign-in instead.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/errors.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';
import '../../data/account/account_repository.dart';
import '../../data/auth/auth_repository.dart';
import '../../data/profile/profile_repository.dart';
import '../../domain/account/account.dart';
import 'settings_screen.dart' show ChangePasswordDialog, DataExportTile, DeleteAccountDialog;

/// The Account screen (see the file header).
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final l10n = context.l10n;
    final user = ref.watch(authUserProvider).value;
    final username = ref.watch(myProfileProvider).value?.username;
    final method = user?.method ?? SignInMethod.email;
    final hint = AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400);
    Widget chevron() => Icon(AppIcons.caretRight, size: 16, color: palette.textTertiary);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.accountTitle)),
      body: ListView(padding: const EdgeInsets.all(AppSpace.screen), children: [
        GroupedSection(children: [
          ListTile(
            key: const Key('account-id'),
            leading: Icon(AppIcons.idBadge, color: palette.textSecondary),
            title: Text(l10n.mirlotalkId),
            subtitle: Text(username ?? '—', style: AppType.body.copyWith(color: palette.textPrimary)),
            trailing: username == null
                ? null
                : IconButton(
                    key: const Key('account-id-copy'),
                    tooltip: l10n.copyLabel,
                    icon: Icon(AppIcons.copy, size: 20, color: palette.textSecondary),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: username));
                      if (context.mounted) showFeedback(context, l10n.copiedLabel);
                    },
                  ),
          ),
          ListTile(
            key: const Key('account-email'),
            leading: Icon(AppIcons.mail, color: palette.textSecondary),
            title: Text(l10n.emailLabel),
            subtitle: Text(user?.email ?? l10n.emailHiddenByApple, style: AppType.body.copyWith(color: palette.textPrimary)),
          ),
        ]),
        Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 0), child: Text(l10n.mirlotalkIdHint, style: hint)),
        GroupedSection(header: l10n.signInSection, children: [
          if (method == SignInMethod.email) ...[
            ListTile(
              key: const Key('settings-change-password'),
              leading: Icon(AppIcons.password, color: palette.textSecondary),
              title: Text(l10n.passwordRow),
              trailing: chevron(),
              onTap: () => showDialog<void>(context: context, builder: (_) => const ChangePasswordDialog()),
            ),
            ListTile(
              key: const Key('account-forgot-password'),
              leading: Icon(AppIcons.key, color: palette.textSecondary),
              title: Text(l10n.forgotPasswordRow),
              trailing: chevron(),
              onTap: () => showDialog<void>(context: context, builder: (_) => ForgotPasswordDialog(initialEmail: user?.email)),
            ),
          ] else
            ListTile(
              key: const Key('account-provider-note'),
              leading: Icon(method == SignInMethod.apple ? AppIcons.apple : AppIcons.google, color: palette.textSecondary),
              title: Text(l10n.providerAccountTitle(method.label)),
              subtitle: Text(l10n.providerAccountBody(method.label), style: hint),
            ),
        ]),
        if (ref.watch(accountRepositoryProvider) != null) GroupedSection(header: l10n.yourDataSection, children: const [DataExportTile()]),
        GroupedSection(header: l10n.sessionSection, children: [
          ListTile(
            key: const Key('account-sign-out'),
            leading: Icon(AppIcons.leave, color: palette.textSecondary),
            title: Text(l10n.signOut),
            onTap: () {
              Navigator.of(context).maybePop();
              ref.read(authRepositoryProvider).signOut();
            },
          ),
          if (ref.watch(accountRepositoryProvider) != null)
            ListTile(
              key: const Key('account-delete'),
              leading: Icon(AppIcons.trash, color: palette.danger),
              title: Text(l10n.deleteAccount, style: AppType.body.copyWith(color: palette.danger)),
              onTap: () => showDialog<void>(context: context, builder: (_) => const DeleteAccountDialog()),
            ),
        ]),
      ]),
    );
  }
}

/// "I forgot my password" while signed in: an email field, then the reset
/// code (D-079). The answer is the same whether the email has an account or
/// not. The code can only be typed here for this account's own email: a
/// reset code signs in, and switching accounts from Settings would surprise.
class ForgotPasswordDialog extends ConsumerStatefulWidget {
  const ForgotPasswordDialog({super.key, this.initialEmail});

  /// The account's email, filled in to start with.
  final String? initialEmail;

  @override
  ConsumerState<ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends ConsumerState<ForgotPasswordDialog> {
  late final _email = TextEditingController(text: widget.initialEmail ?? '');
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  bool get _emailOk => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.text.trim());

  /// Whether the code went to this account's own email.
  bool get _ownEmail => widget.initialEmail != null && _email.text.trim().toLowerCase() == widget.initialEmail!.trim().toLowerCase();

  bool get _resetReady => RegExp(r'^\d{6,10}$').hasMatch(_code.text.trim()) && _password.text.length >= 8;

  Future<void> _run(Future<void> Function(AuthRepository repo) call) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await call(ref.read(authRepositoryProvider));
    } catch (e) {
      if (mounted) setState(() => _error = errorText(context.l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() => _run((repo) async {
        await repo.sendPasswordReset(_email.text.trim());
        if (mounted) setState(() => _sent = true);
      });

  Future<void> _reset() => _run((repo) async {
        await repo.resetPassword(_email.text.trim(), _code.text.trim(), _password.text);
        if (!mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        final done = context.l10n.passwordChanged;
        Navigator.of(context).pop();
        messenger.showSnackBar(SnackBar(content: Text(done)));
      });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final note = AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400);
    final canReset = _sent && _ownEmail;
    return AlertDialog(
      title: Text(l10n.resetPasswordTitle),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!_sent) ...[
            Text(l10n.forgotPasswordBody, style: note),
            const SizedBox(height: 12),
            TextField(
              key: const Key('forgot-email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: l10n.emailLabel),
            ),
          ] else ...[
            Text(l10n.resetCodeSentTo(_email.text.trim()), key: const Key('forgot-sent'), style: note),
            if (canReset) ...[
              const SizedBox(height: 12),
              TextField(
                key: const Key('forgot-code'),
                controller: _code,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: l10n.codeLabel),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('forgot-new-password'),
                controller: _password,
                obscureText: true,
                autofillHints: const [AutofillHints.newPassword],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: l10n.newPasswordLabel, helperText: l10n.passwordTooShort),
              ),
            ] else ...[
              const SizedBox(height: 10),
              Text(l10n.forgotPasswordOtherAccount, key: const Key('forgot-other-account'), style: note),
            ],
            const SizedBox(height: 10),
            Text(l10n.checkSpam, style: AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400)),
          ],
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: palette.danger))),
        ]),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(_sent && !canReset ? l10n.closeLabel : l10n.cancelLabel)),
        if (!_sent)
          FilledButton(
            key: const Key('forgot-send'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: _busy || !_emailOk ? null : _send,
            child: Text(l10n.sendCode),
          )
        else if (canReset)
          FilledButton(
            key: const Key('forgot-save'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: _busy || !_resetReady ? null : _reset,
            child: Text(l10n.changePassword),
          ),
      ],
    );
  }
}
