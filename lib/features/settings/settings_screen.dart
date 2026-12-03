// Settings: an iOS grouped list under a large title. Account, Appearance,
// Language, Notifications, Storage, Help and About open their own screens
// (D-095..D-101); "Rate" opens the store; the subscription with a Standard / Pro comparison.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_links.dart';
import '../../core/config/env.dart';
import '../../core/config/features.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/telemetry/analytics_consent.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/app_sheet.dart';
import '../../core/ui/kit.dart';
import '../../core/ui/ui_sounds.dart';
import '../../core/l10n/errors.dart';
import '../../data/account/account_repository.dart';
import '../../data/auth/auth_repository.dart';
import '../../domain/account/account.dart';
import '../legal/legal_screen.dart' show LegalDoc, LegalDocAsset;
import 'language_screen.dart' show currentLanguageName;

/// The Settings screen (see the file header).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final l10n = context.l10n;
    final signedIn = ref.watch(authUserProvider).value != null;
    Widget chevron() => Icon(AppIcons.caretRight, size: 16, color: palette.textTertiary);
    final hint = AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400);
    return LargeTitleList(
      title: l10n.settingsTitle,
      children: [
        if (!signedIn) ...[
          SectionHeader(l10n.account),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(l10n.needsBackend, style: AppType.body.copyWith(color: palette.textSecondary))),
        ] else
          GroupedSection(children: [
            ListTile(
              key: const Key('settings-account'),
              leading: Icon(AppIcons.profile, color: palette.textSecondary),
              title: Text(l10n.accountTitle),
              subtitle: Text(l10n.accountRowHint, style: hint),
              trailing: chevron(),
              onTap: () => context.push('/settings/account'),
            ),
          ]),
        GroupedSection(children: [
          ListTile(
            key: const Key('settings-appearance'),
            leading: Icon(AppIcons.paintBrush, color: palette.textSecondary),
            title: Text(l10n.appearanceTitle),
            subtitle: Text(l10n.appearanceRowHint, style: hint),
            trailing: chevron(),
            onTap: () => context.push('/settings/appearance'),
          ),
          ListTile(
            key: const Key('settings-notifications'),
            leading: Icon(AppIcons.bell, color: palette.textSecondary),
            title: Text(l10n.notificationsSection),
            subtitle: Text(l10n.notificationsRowHint, style: hint),
            trailing: chevron(),
            onTap: () => context.push('/settings/notifications'),
          ),
          ListTile(
            key: const Key('settings-language'),
            leading: Icon(AppIcons.globe, color: palette.textSecondary),
            title: Text(l10n.languageTitle),
            subtitle: Text(currentLanguageName(context), style: hint),
            trailing: chevron(),
            onTap: () => context.push('/settings/language'),
          ),
          ListTile(
            key: const Key('settings-storage'),
            leading: Icon(AppIcons.database, color: palette.textSecondary),
            title: Text(l10n.storageTitle),
            subtitle: Text(l10n.storageRowHint, style: hint),
            trailing: chevron(),
            onTap: () => context.push('/settings/storage'),
          ),
          if (Features.nextGoals)
            ListTile(
              key: const Key('settings-next-goals'),
              leading: Icon(AppIcons.target, color: palette.textSecondary),
              title: Text(l10n.nextGoalsTitle),
              trailing: chevron(),
              onTap: () => context.push('/settings/next-goals'),
            ),
        ]),
        GroupedSection(children: [
          ListTile(
            key: const Key('settings-help'),
            leading: Icon(AppIcons.question, color: palette.textSecondary),
            title: Text(l10n.helpTitle),
            subtitle: Text(l10n.helpRowHint, style: hint),
            trailing: chevron(),
            onTap: () => context.push('/settings/help'),
          ),
          if (rateUris(defaultTargetPlatform).isNotEmpty)
            ListTile(
              key: const Key('settings-rate'),
              leading: Icon(AppIcons.star, color: palette.textSecondary),
              title: Text(l10n.rateMirlo),
              subtitle: Text(l10n.rateMirloHint, style: hint),
              onTap: () => openOrSay(context, ref, rateUris(defaultTargetPlatform)),
            ),
          ListTile(
            key: const Key('settings-about'),
            leading: Icon(AppIcons.info, color: palette.textSecondary),
            title: Text(l10n.aboutTitle),
            subtitle: Text(l10n.aboutRowHint, style: hint),
            trailing: chevron(),
            onTap: () => context.push('/settings/about'),
          ),
        ]),
        if (Features.subscriptions) ...[
          SectionHeader(l10n.subscription),
          const _SubscriptionCard(),
        ],
        GroupedSection(header: l10n.legalSection, children: [
          ListTile(
            key: const Key('settings-terms'),
            leading: Icon(AppIcons.books, color: palette.textSecondary),
            title: Text(l10n.termsOfUse),
            trailing: chevron(),
            onTap: () => context.push(LegalDoc.terms.path),
          ),
          ListTile(
            key: const Key('settings-privacy'),
            leading: Icon(AppIcons.lock, color: palette.textSecondary),
            title: Text(l10n.privacyPolicy),
            trailing: chevron(),
            onTap: () => context.push(LegalDoc.privacy.path),
          ),
          const _UsageStatsSwitch(),
          if (signedIn)
            ListTile(
              key: const Key('settings-blocked'),
              leading: Icon(AppIcons.close, color: palette.textSecondary),
              title: Text(l10n.blockedUsers),
              trailing: chevron(),
              onTap: () => context.push('/blocked'),
            ),
        ]),
        const SizedBox(height: 22),
        Text(l10n.notAffiliated, textAlign: TextAlign.center, style: AppType.footnote.copyWith(color: palette.textTertiary)),
        const SizedBox(height: 8),
        Text(l10n.buildLine(BuildInfo.label),
            key: const Key('settings-build'), textAlign: TextAlign.center, style: AppType.footnote.copyWith(color: palette.textTertiary)),
      ],
    );
  }
}

/// "Download my data" (D-093): asks the server to email the copy to the
/// account's address. One tap at a time; the server caps it at 3 a day.
class DataExportTile extends ConsumerStatefulWidget {
  const DataExportTile({super.key});

  @override
  ConsumerState<DataExportTile> createState() => _DataExportTileState();
}

class _DataExportTileState extends ConsumerState<DataExportTile> {
  bool _sending = false;

  Future<void> _request() async {
    final repo = ref.read(accountRepositoryProvider);
    if (repo == null || _sending) return;
    setState(() => _sending = true);
    try {
      await repo.requestDataExport();
      if (mounted) showFeedback(context, context.l10n.dataExportSent);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    return ListTile(
      key: const Key('settings-data-export'),
      leading: Icon(AppIcons.mail, color: palette.textSecondary),
      title: Text(l10n.dataExport),
      subtitle: Text(l10n.dataExportHint, style: AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400)),
      trailing: _sending ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : null,
      onTap: _sending ? null : _request,
    );
  }
}

/// Opt-out of product analytics (D-064). Errors from the server keep the old value.
class _UsageStatsSwitch extends ConsumerWidget {
  const _UsageStatsSwitch();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    return SwitchListTile(
      key: const Key('settings-usage-stats'),
      secondary: Icon(AppIcons.signal, color: palette.textSecondary),
      title: Text(l10n.shareUsageStats),
      subtitle: Text(l10n.shareUsageStatsHint, style: AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400)),
      value: ref.watch(analyticsConsentProvider),
      onChanged: (v) {
        ref.read(uiSoundsProvider).play(UiSound.toggle);
        ref.read(analyticsConsentProvider.notifier).set(v).catchError((Object e) {
          if (context.mounted) showError(context, e);
        });
      },
    );
  }
}

/// My entitlement, for the subscription card (null offline).
final entitlementProvider = FutureProvider.autoDispose<Entitlement?>((ref) async => ref.watch(accountRepositoryProvider)?.entitlement());

// Store prices arrive with RevenueCat (D-020); until then, the plan prices.
const _standardPrice = '8,00 €';
const _proPrice = '10,00 €';

/// What Pro adds (D-037). The purchase button waits for the store.
class _ProSheet extends StatelessWidget {
  const _ProSheet();
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(AppSpace.screen, 0, AppSpace.screen, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: palette.pro.withValues(alpha: 0.16), shape: BoxShape.circle),
              child: Icon(AppIcons.crown, color: palette.pro),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(l10n.proTitle, style: AppType.title2.copyWith(color: palette.textPrimary))),
          ]),
          const SizedBox(height: 6),
          Text(l10n.proPrice, style: AppType.body.copyWith(color: palette.textSecondary)),
          const SizedBox(height: 14),
          for (final feature in [l10n.proFeature1, l10n.proFeature2, l10n.proFeature3, l10n.proFeature4])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(AppIcons.checkCircle, size: 20, color: palette.success),
                const SizedBox(width: 12),
                Expanded(child: Text(feature, style: AppType.body.copyWith(color: palette.textPrimary))),
              ]),
            ),
          const SizedBox(height: 16),
          FilledButton(onPressed: null, child: Text(l10n.proStoreSoon)),
        ]),
      ),
    );
  }
}

class _SubscriptionCard extends ConsumerWidget {
  const _SubscriptionCard();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    if (ref.watch(accountRepositoryProvider) == null) return Text(l10n.needsBackend, style: AppType.body.copyWith(color: palette.textSecondary));
    final entitlement = ref.watch(entitlementProvider).value;
    final active = entitlement?.active(DateTime.now()) ?? false;
    final pro = entitlement?.isPro(DateTime.now()) ?? false;
    final trialLeft = entitlement != null && !active && entitlement.trialUsedAt == null;
    Widget plan(String name, String price, List<String> features, {required bool current, required bool isPro}) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.surfaceMuted,
              borderRadius: BorderRadius.circular(AppRadii.input + 2),
              border: Border.all(color: current ? (isPro ? palette.pro : palette.brand) : Colors.transparent, width: 2),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (isPro) ...[Icon(AppIcons.crown, size: 14, color: palette.pro), const SizedBox(width: 6)],
                Flexible(child: Text(name, style: AppType.headline.copyWith(fontSize: 15, color: palette.textPrimary))),
              ]),
              Text(l10n.perMonth(price), style: AppType.footnote.copyWith(color: palette.textSecondary)),
              const SizedBox(height: 8),
              for (final feature in features)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('· $feature', style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400)),
                ),
            ]),
          ),
        );
    return Tile(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(active ? (pro ? l10n.planPro : l10n.planStandard) : l10n.planMonthly,
                style: AppType.headline.copyWith(color: palette.textPrimary)),
          ),
          StatusDot(
            text: active ? l10n.subActive : (trialLeft ? l10n.trialAvailable : l10n.subInactive),
            color: active ? palette.success : palette.textSecondary,
            style: AppType.footnote.copyWith(fontWeight: FontWeight.w700),
          ),
        ]),
        // A far-future period end is the "everyone has paid" dev switch: no fake date.
        if (active && entitlement!.periodEnd != null && entitlement.periodEnd!.year < 2100) ...[
          const SizedBox(height: 6),
          Text('${l10n.nextPayment} · ${MaterialLocalizations.of(context).formatMediumDate(entitlement.periodEnd!.toLocal())} · ${pro ? _proPrice : _standardPrice}',
              style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400)),
        ],
        const SizedBox(height: 14),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            plan(l10n.planStandardShort, _standardPrice, [l10n.planStdFeature1, l10n.planStdFeature2], current: active && !pro, isPro: false),
            const SizedBox(width: 10),
            plan(l10n.planProShort, _proPrice, [l10n.planProFeature1, l10n.planProFeature2], current: pro, isPro: true),
          ]),
        ),
        if (!pro) ...[
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const Key('upgrade-pro'),
            style: FilledButton.styleFrom(backgroundColor: palette.pro, foregroundColor: palette.onRole),
            onPressed: () => showAppSheet<void>(context: context, isScrollControlled: true, builder: (_) => const _ProSheet()),
            icon: const Icon(AppIcons.crown, size: 18),
            label: Text(l10n.upgradePro),
          ),
        ],
      ]),
    );
  }
}

/// Irreversible: sign in again (fresh session, the server checks < 5 min) plus
/// the phrase ELIMINAR / DELETE, which the server checks as well. Email accounts
/// type the password here; Google / Apple accounts get the provider's sheet
/// when they confirm (D-062).
class DeleteAccountDialog extends ConsumerStatefulWidget {
  const DeleteAccountDialog({super.key});
  @override
  ConsumerState<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<DeleteAccountDialog> {
  final _password = TextEditingController();
  final _phrase = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _phrase.dispose();
    super.dispose();
  }

  SignInMethod get _method => ref.read(authUserProvider).value?.method ?? SignInMethod.email;

  /// Deletes the account after re-authenticating (see
  /// [AccountRepository.deleteAccount]); a failure is shown in the dialog.
  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final usesPassword = _method == SignInMethod.email;
      await ref.read(accountRepositoryProvider)!.deleteAccount(password: usesPassword ? _password.text : null, phrase: _phrase.text.trim());
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          // Closing the provider's sheet is not an error worth a red line.
          _error = e is AppFailure && e.code == 'sign_in_cancelled' ? null : errorText(context.l10n, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final phraseOk = _phrase.text.trim().toUpperCase() == l10n.deletePhrase;
    final method = ref.watch(authUserProvider).value?.method ?? SignInMethod.email;
    final usesPassword = method == SignInMethod.email;
    return AlertDialog(
      title: Text(l10n.deleteAccount),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l10n.deleteAccountBody),
          const SizedBox(height: 12),
          if (usesPassword)
            TextField(
              controller: _password,
              obscureText: true,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: l10n.yourPassword),
            )
          else
            Text(l10n.deleteReauthWith(method.label), key: const Key('delete-reauth-note'), style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400)),
          const SizedBox(height: 10),
          TextField(
            controller: _phrase,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(labelText: l10n.deletePhraseHint(l10n.deletePhrase)),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: palette.danger))),
        ]),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(l10n.cancelLabel)),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: palette.danger, foregroundColor: palette.onDanger, minimumSize: const Size(0, 40)),
          onPressed: _busy || !phraseOk || (usesPassword && _password.text.isEmpty) ? null : _delete,
          child: Text(l10n.deleteForever),
        ),
      ],
    );
  }
}

/// Email accounts only: the current password (a fresh sign-in) and a new one
/// of at least 8 characters. Forgetting the current one goes through the
/// reset code on the login screen instead.
class ChangePasswordDialog extends ConsumerStatefulWidget {
  const ChangePasswordDialog({super.key});
  @override
  ConsumerState<ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends ConsumerState<ChangePasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  /// Saves the new password; a failure is shown in the dialog.
  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).changePassword(_current.text, _next.text);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final done = context.l10n.passwordChanged;
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(context.l10n, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final ready = _current.text.isNotEmpty && _next.text.length >= 8;
    return AlertDialog(
      title: Text(l10n.changePassword),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            key: const Key('change-password-current'),
            controller: _current,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: l10n.currentPasswordLabel),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('change-password-new'),
            controller: _next,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: l10n.newPasswordLabel, helperText: l10n.passwordTooShort),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: palette.danger))),
        ]),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(l10n.cancelLabel)),
        FilledButton(
          key: const Key('change-password-save'),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: _busy || !ready ? null : _save,
          child: Text(l10n.saveLabel),
        ),
      ],
    );
  }
}
