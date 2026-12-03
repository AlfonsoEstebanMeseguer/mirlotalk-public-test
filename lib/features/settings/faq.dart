// The Help screen's questions (D-098), grouped by topic. The answers describe
// what the app really does (code, DECISIONS.md and the legal documents);
// generated together with their l10n keys, so keep both in step.
import 'package:flutter/widgets.dart';

import '../../core/ui/kit.dart';
import '../../l10n/app_localizations.dart';

/// One topic of the FAQ: its title, icon and question / answer pairs.
class FaqTopic {
  const FaqTopic(this.id, this.title, this.icon, this.items);

  /// A stable id for keys in tests.
  final String id;
  final String title;
  final IconData icon;
  final List<(String question, String answer)> items;
}

/// Every topic in display order.
List<FaqTopic> faqTopics(AppLocalizations l) => [
      FaqTopic('general', l.faqTopicGeneral, AppIcons.info, [
        (l.faqGeneral1Q, l.faqGeneral1A),
        (l.faqGeneral2Q, l.faqGeneral2A),
        (l.faqGeneral3Q, l.faqGeneral3A),
        (l.faqGeneral4Q, l.faqGeneral4A),
      ]),
      FaqTopic('basics', l.faqTopicBasics, AppIcons.bookOpen, [
        (l.faqBasics1Q, l.faqBasics1A),
        (l.faqBasics2Q, l.faqBasics2A),
        (l.faqBasics3Q, l.faqBasics3A),
        (l.faqBasics4Q, l.faqBasics4A),
      ]),
      FaqTopic('account', l.faqTopicAccount, AppIcons.profile, [
        (l.faqAccount1Q, l.faqAccount1A),
        (l.faqAccount2Q, l.faqAccount2A),
        (l.faqAccount3Q, l.faqAccount3A),
        (l.faqAccount4Q, l.faqAccount4A),
        (l.faqAccount5Q, l.faqAccount5A),
        (l.faqAccount6Q, l.faqAccount6A),
      ]),
      FaqTopic('exam', l.faqTopicExam, AppIcons.practice, [
        (l.faqExam1Q, l.faqExam1A),
        (l.faqExam2Q, l.faqExam2A),
        (l.faqExam3Q, l.faqExam3A),
        (l.faqExam4Q, l.faqExam4A),
        (l.faqExam5Q, l.faqExam5A),
        (l.faqExam6Q, l.faqExam6A),
        (l.faqExam7Q, l.faqExam7A),
      ]),
      FaqTopic('matchmaking', l.faqTopicMatchmaking, AppIcons.search, [
        (l.faqMatchmaking1Q, l.faqMatchmaking1A),
        (l.faqMatchmaking2Q, l.faqMatchmaking2A),
        (l.faqMatchmaking3Q, l.faqMatchmaking3A),
        (l.faqMatchmaking4Q, l.faqMatchmaking4A),
        (l.faqMatchmaking5Q, l.faqMatchmaking5A),
      ]),
      FaqTopic('privacy', l.faqTopicPrivacy, AppIcons.lock, [
        (l.faqPrivacy1Q, l.faqPrivacy1A),
        (l.faqPrivacy2Q, l.faqPrivacy2A),
        (l.faqPrivacy3Q, l.faqPrivacy3A),
        (l.faqPrivacy4Q, l.faqPrivacy4A),
      ]),
      FaqTopic('safety', l.faqTopicSafety, AppIcons.flag, [
        (l.faqSafety1Q, l.faqSafety1A),
        (l.faqSafety2Q, l.faqSafety2A),
        (l.faqSafety3Q, l.faqSafety3A),
        (l.faqSafety4Q, l.faqSafety4A),
      ]),
      FaqTopic('technical', l.faqTopicTechnical, AppIcons.warning, [
        (l.faqTechnical1Q, l.faqTechnical1A),
        (l.faqTechnical2Q, l.faqTechnical2A),
        (l.faqTechnical3Q, l.faqTechnical3A),
        (l.faqTechnical4Q, l.faqTechnical4A),
        (l.faqTechnical5Q, l.faqTechnical5A),
      ]),
      FaqTopic('community', l.faqTopicCommunity, AppIcons.users, [
        (l.faqCommunity1Q, l.faqCommunity1A),
        (l.faqCommunity2Q, l.faqCommunity2A),
        (l.faqCommunity3Q, l.faqCommunity3A),
        (l.faqCommunity4Q, l.faqCommunity4A),
      ]),
    ];
