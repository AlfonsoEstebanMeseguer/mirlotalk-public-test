// Links out of the app (D-098): the store pages, the support email and the
// share intents of X, WhatsApp and Instagram. Everything opens in another app
// through url_launcher; nothing here calls our server.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/l10n.dart';
import '../theming/palette.dart';
import '../theming/tokens.dart';
import '../ui/kit.dart';

/// The support mailbox (Terms 5.1 and 10.2).
const supportEmail = 'soporte@mirlotalk.app';

/// The Android application id (android/app/build.gradle.kts).
const androidPackage = 'com.speakingp2p.speaking_p2p';

/// The numeric App Store id (App Store Connect › App Information › Apple ID),
/// passed with `--dart-define=APP_STORE_ID=…`. Empty: the iOS store links
/// (rating and the App Store link in the share text) are left out.
const appStoreId = String.fromEnvironment('APP_STORE_ID');

/// The Google Play page.
final playStoreUri = Uri.parse('https://play.google.com/store/apps/details?id=$androidPackage');

/// The App Store page, or null without [appStoreId].
Uri? get appStoreUri => appStoreId.isEmpty ? null : Uri.parse('https://apps.apple.com/app/id$appStoreId');

/// Where "Rate MirloTalk" goes on [platform]: the Play Store app (with the
/// web page as the fallback) or the App Store's review sheet. Empty when the
/// store is unknown (iOS without [appStoreId], other platforms).
List<Uri> rateUris(TargetPlatform platform) => switch (platform) {
      TargetPlatform.android => [Uri.parse('market://details?id=$androidPackage'), playStoreUri],
      TargetPlatform.iOS when appStoreId.isNotEmpty => [Uri.parse('itms-apps://itunes.apple.com/app/id$appStoreId?action=write-review'), appStoreUri!],
      _ => const [],
    };

/// A mailto: link to [supportEmail]; spaces stay `%20` (not `+`, which mail
/// apps show as is).
Uri supportMailUri(String subject) => Uri.parse('mailto:$supportEmail?subject=${Uri.encodeComponent(subject)}');

/// The text shared to X, WhatsApp and Instagram: [message] and the store links.
String shareText(String message) => [message, playStoreUri.toString(), if (appStoreUri != null) appStoreUri.toString()].join('\n');

/// X's post composer with [text].
Uri xShareUri(String text) => Uri.parse('https://x.com/intent/post?text=${Uri.encodeComponent(text)}');

/// WhatsApp's chat picker with [text].
Uri whatsAppShareUri(String text) => Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}');

/// Instagram: the app if it is there, the web otherwise. Instagram takes no
/// text from other apps, so the text goes to the clipboard first.
final instagramUris = [Uri.parse('instagram://app'), Uri.parse('https://www.instagram.com/')];

/// Opens a link in another app; false when nothing could open it.
typedef UrlOpener = Future<bool> Function(Uri uri);

/// The real opener; tests override it to record the links.
final urlOpenerProvider = Provider<UrlOpener>((ref) => (uri) async {
      try {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        return false;
      }
    });

/// Opens the first of [uris] that works; false when none did.
Future<bool> openFirst(WidgetRef ref, List<Uri> uris) async {
  final open = ref.read(urlOpenerProvider);
  for (final uri in uris) {
    if (await open(uri)) return true;
  }
  return false;
}

/// Opens [uris] or tells the user the link could not be opened.
Future<void> openOrSay(BuildContext context, WidgetRef ref, List<Uri> uris) async {
  final message = context.l10n.linkOpenFailed;
  if (!await openFirst(ref, uris) && context.mounted) showFeedback(context, message, kind: FeedbackKind.error);
}

/// Opens an email to support with [subject]; without a mail app, a dialog
/// shows the address with a copy button.
Future<void> mailSupport(BuildContext context, WidgetRef ref, String subject) async {
  if (await openFirst(ref, [supportMailUri(subject)]) || !context.mounted) return;
  final l10n = context.l10n;
  final palette = context.palette;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const Key('mail-fallback'),
      title: Text(l10n.mailFallbackTitle),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l10n.mailFallbackBody, style: AppType.body.copyWith(color: palette.textSecondary)),
        const SizedBox(height: 10),
        SelectableText(supportEmail, style: AppType.headline.copyWith(color: palette.textPrimary)),
      ]),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(const ClipboardData(text: supportEmail));
            if (dialogContext.mounted) Navigator.pop(dialogContext);
            if (context.mounted) showFeedback(context, l10n.copiedLabel);
          },
          child: Text(l10n.copyLabel),
        ),
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(l10n.closeLabel)),
      ],
    ),
  );
}
