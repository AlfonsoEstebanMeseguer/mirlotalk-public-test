// Settings › Help (D-098): two shortcuts on top (recover the account, write
// to MirloTalk) and the FAQ by topic, each question a fold-out row.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_links.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/app_sheet.dart';
import '../../core/ui/kit.dart';
import '../../data/auth/auth_repository.dart';
import '../../domain/account/account.dart';
import 'account_screen.dart' show ForgotPasswordDialog;
import 'faq.dart';

/// The Help screen (see the file header).
class HelpScreen extends ConsumerWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.helpTitle)),
      body: ListView(padding: const EdgeInsets.fromLTRB(AppSpace.screen, 8, AppSpace.screen, 24), children: [
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: _Shortcut(
                key: const Key('help-recover'),
                icon: AppIcons.lifebuoy,
                label: l10n.recoverAccount,
                onTap: () => showAppSheet<void>(context: context, isScrollControlled: true, builder: (_) => const RecoverAccountSheet()),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Shortcut(
                key: const Key('help-contact'),
                icon: AppIcons.chatText,
                label: l10n.contactMirlo,
                onTap: () => mailSupport(context, ref, l10n.contactSubject),
              ),
            ),
          ]),
        ),
        SectionHeader(l10n.helpFaqSection),
        for (final topic in faqTopics(l10n))
          GroupedSection(
            key: Key('faq-${topic.id}'),
            header: topic.title,
            dividerIndent: 16,
            children: [
              for (final (question, answer) in topic.items)
                Theme(
                  // No ExpansionTile borders: the grouped section draws the dividers.
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    title: Text(question, style: AppType.body.copyWith(color: palette.textPrimary, fontWeight: FontWeight.w600)),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    iconColor: palette.textSecondary,
                    collapsedIconColor: palette.textTertiary,
                    children: [Text(answer, style: AppType.body.copyWith(color: palette.textSecondary))],
                  ),
                ),
            ],
          ),
      ]),
    );
  }
}

/// A big tappable card with an icon over its label.
class _Shortcut extends StatelessWidget {
  const _Shortcut({super.key, required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      child: Tile(
        padding: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.input),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: palette.brandSoft, shape: BoxShape.circle),
                child: Icon(icon, color: palette.onBrandSoft, size: 22),
              ),
              const SizedBox(height: 10),
              Text(label, style: AppType.headline.copyWith(fontSize: 15, color: palette.textPrimary)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// "Recover account": what to do for each way of signing in, and the
/// support email for anything else.
class RecoverAccountSheet extends ConsumerWidget {
  const RecoverAccountSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    final user = ref.watch(authUserProvider).value;
    final emailAccount = user != null && user.method == SignInMethod.email;
    Widget block(String title, String body, {Widget? action}) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: AppType.headline.copyWith(color: palette.textPrimary)),
            const SizedBox(height: 4),
            Text(body, style: AppType.body.copyWith(color: palette.textSecondary)),
            if (action != null) ...[const SizedBox(height: 10), action],
          ]),
        );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(AppSpace.screen, 0, AppSpace.screen, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ScreenTitle(l10n.recoverAccount),
          const SizedBox(height: 16),
          block(
            l10n.recoverEmailTitle,
            l10n.recoverEmailBody,
            action: emailAccount
                ? OutlinedButton(
                    key: const Key('recover-forgot'),
                    onPressed: () => showDialog<void>(context: context, builder: (_) => ForgotPasswordDialog(initialEmail: user.email)),
                    child: Text(l10n.forgotPasswordRow),
                  )
                : null,
          ),
          block(l10n.recoverProviderTitle, l10n.recoverProviderBody),
          block(
            l10n.recoverOtherTitle,
            l10n.recoverOtherBody,
            action: FilledButton.icon(
              key: const Key('recover-mail'),
              onPressed: () => mailSupport(context, ref, l10n.recoverSubject),
              icon: const Icon(AppIcons.mail, size: 18),
              label: Text(l10n.writeToUs),
            ),
          ),
        ]),
      ),
    );
  }
}
