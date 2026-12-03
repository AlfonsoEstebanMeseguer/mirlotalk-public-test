// Terms of use / Privacy policy, read from assets/legal/*.md and
// drawn with a small renderer (titles, headings, paragraphs, bullets). Lines
// starting with "> " are internal review notes and are never shown.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../domain/account/account.dart' show termsVersion;

/// Must match the "Versión" (version) line of both documents; stored when the user accepts.
const legalVersion = termsVersion;

/// The two legal documents.
enum LegalDoc { terms, privacy }

/// Where each document lives: its bundled asset and its route.
extension LegalDocAsset on LegalDoc {
  /// The bundled Markdown file for [languageCode]: the Spanish translation
  /// for Spanish, otherwise the English original, which prevails (D-108).
  String assetFor(String languageCode) => languageCode == 'es'
      ? switch (this) {
          LegalDoc.terms => 'assets/legal/terminos.md',
          LegalDoc.privacy => 'assets/legal/privacidad.md',
        }
      : switch (this) {
          LegalDoc.terms => 'assets/legal/en/terms.md',
          LegalDoc.privacy => 'assets/legal/en/privacy.md',
        };
  /// The route that shows it (reachable without an account).
  String get path => switch (this) {
        LegalDoc.terms => '/legal/terms',
        LegalDoc.privacy => '/legal/privacy',
      };
}

/// One block of a legal document, as [parseLegal] produces it.
sealed class LegalBlock {}

/// The document's title (`# `).
class LegalTitle extends LegalBlock {
  LegalTitle(this.text);
  final String text;
}

/// A section heading (`## `).
class LegalHeading extends LegalBlock {
  LegalHeading(this.text);
  final String text;
}

/// A paragraph.
class LegalParagraph extends LegalBlock {
  LegalParagraph(this.text);
  final String text;
}

/// A list item (`- `).
class LegalBullet extends LegalBlock {
  LegalBullet(this.text);
  final String text;
}

/// Pure: tested without widgets. Review notes ("> …") are dropped.
List<LegalBlock> parseLegal(String md) {
  final out = <LegalBlock>[];
  final para = <String>[];
  // Closes the paragraph being collected, if any.
  void flush() {
    if (para.isNotEmpty) out.add(LegalParagraph(para.join(' ')));
    para.clear();
  }

  for (final raw in md.split('\n')) {
    final line = raw.trimRight();
    if (line.startsWith('>')) {
      flush();
      continue;
    }
    if (line.trim().isEmpty) {
      flush();
    } else if (line.startsWith('## ')) {
      flush();
      out.add(LegalHeading(line.substring(3).trim()));
    } else if (line.startsWith('# ')) {
      flush();
      out.add(LegalTitle(line.substring(2).trim()));
    } else if (line.startsWith('- ')) {
      flush();
      out.add(LegalBullet(line.substring(2).trim()));
    } else {
      para.add(line.trim());
    }
  }
  flush();
  return out;
}

/// Shows one legal document (see the file header).
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.doc});
  final LegalDoc doc;

  /// Extra side margin that keeps lines near 70 characters on wide screens.
  static double _sideInset(BuildContext context) => ((MediaQuery.sizeOf(context).width - 680) / 2).clamp(0, double.infinity);

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(doc == LegalDoc.terms ? l10n.termsOfUse : l10n.privacyPolicy)),
      body: FutureBuilder<String>(
        future: rootBundle.loadString(doc.assetFor(Localizations.localeOf(context).languageCode)),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final blocks = parseLegal(snap.data!);
          // A reading column: comfortable leading, primary-colour body text and
          // a measure that stays readable on wide screens.
          return SelectionArea(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                  AppSpace.screen + _sideInset(context), 4, AppSpace.screen + _sideInset(context), 40 + MediaQuery.paddingOf(context).bottom),
              children: [
                if (!const {'en', 'es'}.contains(Localizations.localeOf(context).languageCode))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(l10n.legalSpanishOnly, style: AppType.footnote.copyWith(color: palette.textSecondary)),
                  ),
                for (final block in blocks)
                  switch (block) {
                    LegalTitle(:final text) => Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(text, style: AppType.largeTitle.copyWith(fontSize: 30, height: 36 / 30, color: palette.textPrimary)),
                      ),
                    LegalHeading(:final text) => Padding(
                        padding: const EdgeInsets.only(top: 26, bottom: 8),
                        child: Text(text, style: AppType.title2.copyWith(fontSize: 19, color: palette.textPrimary)),
                      ),
                    LegalParagraph(:final text) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(text, style: AppType.body.copyWith(height: 1.55, color: palette.textPrimary)),
                      ),
                    LegalBullet(:final text) => Padding(
                        padding: const EdgeInsetsDirectional.only(bottom: 6, start: 4),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Padding(
                            padding: const EdgeInsetsDirectional.only(top: 10, end: 10),
                            child: Container(width: 5, height: 5, decoration: BoxDecoration(color: palette.textSecondary, shape: BoxShape.circle)),
                          ),
                          Expanded(child: Text(text, style: AppType.body.copyWith(height: 1.55, color: palette.textPrimary))),
                        ]),
                      ),
                  },
              ],
            ),
          );
        },
      ),
    );
  }
}
