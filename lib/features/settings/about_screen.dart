// Settings › About (D-098): how to use the app, writing to MirloTalk, sharing
// it on Instagram, X and WhatsApp, what's new, and working for MirloTalk.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_links.dart';
import '../../core/config/env.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';

/// The About screen (see the file header).
class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    final hint = AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400);
    Widget chevron() => Icon(AppIcons.caretRight, size: 16, color: palette.textTertiary);
    Widget icon(IconData data) => Icon(data, color: palette.textSecondary);
    final text = shareText(l10n.shareMessage);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.aboutTitle)),
      body: ListView(padding: const EdgeInsets.all(AppSpace.screen), children: [
        GroupedSection(children: [
          ListTile(
            key: const Key('about-how-to'),
            leading: icon(AppIcons.bookOpen),
            title: Text(l10n.howToUse),
            trailing: chevron(),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const HowToUseScreen())),
          ),
          ListTile(
            key: const Key('about-contact'),
            leading: icon(AppIcons.chatText),
            title: Text(l10n.contactMirlo),
            onTap: () => mailSupport(context, ref, l10n.contactSubject),
          ),
          ListTile(
            key: const Key('about-whats-new'),
            leading: icon(AppIcons.sparkle),
            title: Text(l10n.whatsNew),
            trailing: chevron(),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const WhatsNewScreen())),
          ),
          ListTile(
            key: const Key('about-work'),
            leading: icon(AppIcons.briefcase),
            title: Text(l10n.workWithUs),
            trailing: chevron(),
            onTap: () => showDialog<void>(context: context, builder: (_) => const _WorkDialog()),
          ),
        ]),
        GroupedSection(header: l10n.shareSection, children: [
          ListTile(
            key: const Key('share-instagram'),
            leading: icon(AppIcons.instagram),
            title: Text(l10n.shareInstagram),
            subtitle: Text(l10n.shareInstagramHint, style: hint),
            onTap: () async {
              final copied = l10n.shareCopied;
              await Clipboard.setData(ClipboardData(text: text));
              if (context.mounted) showFeedback(context, copied);
              if (context.mounted) await openOrSay(context, ref, instagramUris);
            },
          ),
          ListTile(
            key: const Key('share-x'),
            leading: icon(AppIcons.xLogo),
            title: Text(l10n.shareX),
            onTap: () => openOrSay(context, ref, [xShareUri(text)]),
          ),
          ListTile(
            key: const Key('share-whatsapp'),
            leading: icon(AppIcons.whatsapp),
            title: Text(l10n.shareWhatsApp),
            onTap: () => openOrSay(context, ref, [whatsAppShareUri(text)]),
          ),
        ]),
        const SizedBox(height: 22),
        Text(l10n.buildLine(BuildInfo.label), textAlign: TextAlign.center, style: hint),
        // Discreet but always reachable: the licences (MIT, Apache-2.0, OFL) must ship with the app.
        Center(
          child: TextButton(
            key: const Key('settings-licenses'),
            onPressed: () => showLicensePage(context: context, applicationName: 'MirloTalk', applicationVersion: BuildInfo.label),
            child: Text(l10n.openSourceLicenses, style: hint.copyWith(decoration: TextDecoration.underline)),
          ),
        ),
      ]),
    );
  }
}

/// "Work for MirloTalk": no openings, an email to offer help.
class _WorkDialog extends ConsumerWidget {
  const _WorkDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AlertDialog(
      key: const Key('work-dialog'),
      title: Text(l10n.workWithUs),
      content: Text(l10n.workWithUsBody),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.closeLabel)),
        FilledButton(
          key: const Key('work-mail'),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () {
            Navigator.pop(context);
            mailSupport(context, ref, l10n.workSubject);
          },
          child: Text(l10n.writeToUs),
        ),
      ],
    );
  }
}

/// A numbered list of steps, each a title and a line, under a title bar.
class _StepsScreen extends StatelessWidget {
  const _StepsScreen({required this.title, required this.steps, this.header});
  final String title;
  final String? header;
  final List<(String?, String)> steps;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(padding: const EdgeInsets.all(AppSpace.screen), children: [
        if (header != null) SectionHeader(header!),
        for (final (i, (stepTitle, body)) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: palette.brandSoft, shape: BoxShape.circle),
                child: stepTitle == null
                    ? Icon(AppIcons.sparkle, size: 16, color: palette.onBrandSoft)
                    : Text('${i + 1}', style: AppType.headline.copyWith(fontSize: 14, color: palette.onBrandSoft)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (stepTitle != null) ...[
                    Text(stepTitle, style: AppType.headline.copyWith(color: palette.textPrimary)),
                    const SizedBox(height: 2),
                  ],
                  Text(body, style: AppType.body.copyWith(color: palette.textSecondary)),
                ]),
              ),
            ]),
          ),
      ]),
    );
  }
}

/// "How to use MirloTalk": the path from finding a partner to the feedback.
class HowToUseScreen extends StatelessWidget {
  const HowToUseScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return _StepsScreen(title: l.howToUse, steps: [
      (l.howTo1Title, l.howTo1Body),
      (l.howTo2Title, l.howTo2Body),
      (l.howTo3Title, l.howTo3Body),
      (l.howTo4Title, l.howTo4Body),
      (l.howTo5Title, l.howTo5Body),
      (l.howTo6Title, l.howTo6Body),
      (l.howTo7Title, l.howTo7Body),
    ]);
  }
}

/// "What's new": the highlights of this version.
class WhatsNewScreen extends StatelessWidget {
  const WhatsNewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return _StepsScreen(title: l.whatsNew, header: l.whatsNewVersion, steps: [
      for (final line in [l.whatsNew1, l.whatsNew2, l.whatsNew3, l.whatsNew4, l.whatsNew5, l.whatsNew6]) (null, line),
    ]);
  }
}
