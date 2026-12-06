// Profile (Design 2.0, bento): public profile, target level, exams done, the
// daily streak (D-099), the feedback partners gave me (rubric averages, D-042).
// The recordings list is hidden until recording ships (Features.recordings).
// Plus the edit sheet.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/config/features.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/app_sheet.dart';
import '../../core/ui/kit.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/pico.dart';
import '../../core/ui/placeholder_screen.dart';
import '../../data/account/account_repository.dart';
import '../../data/profile/profile_repository.dart';
import '../../domain/account/account.dart';
import '../../domain/exam/models.dart';
import '../../domain/feedback/peer_rating.dart';
import '../agenda/agenda_common.dart' show Pill, agendaClockProvider, showError;
import '../home/home_screen.dart' show levelName, targetLevelProvider;
import '../onboarding/onboarding_screen.dart' show languageName, spokenLanguages;
import 'avatar/avatar_sheet.dart';
import 'avatar/user_avatar.dart';
import '../home/connected_streak.dart';
import 'streak_line.dart';

/// How many exams I have finished (0 offline).
final examsDoneProvider = FutureProvider.autoDispose<int>((ref) async => await ref.watch(accountRepositoryProvider)?.examsDone() ?? 0);
/// My recordings still available (empty offline).
final recordingsProvider =
    FutureProvider.autoDispose<List<RecordingItem>>((ref) async => await ref.watch(accountRepositoryProvider)?.recordings() ?? const []);
/// The rubric averages partners gave me (empty offline).
final feedbackReceivedProvider = FutureProvider.autoDispose<FeedbackSummary>(
    (ref) async => await ref.watch(accountRepositoryProvider)?.feedbackReceived() ?? const FeedbackSummary());

/// The Profile tab (see the file header).
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    final profile = ref.watch(myProfileProvider).value;
    if (ref.watch(accountRepositoryProvider) == null || profile == null) return PlaceholderScreen(title: l10n.profileTitle);
    final now = ref.watch(agendaClockProvider)();
    final done = ref.watch(examsDoneProvider).value;
    final recs = Features.recordings ? ref.watch(recordingsProvider) : const AsyncValue<List<RecordingItem>>.data([]);
    final feedback = ref.watch(feedbackReceivedProvider).value;
    final locale = Localizations.localeOf(context).toLanguageTag();
    Widget recordingRow(RecordingItem recording) => Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: palette.roleBSoft, borderRadius: BorderRadius.circular(AppRadii.input)),
              child: Icon(AppIcons.practice, size: 20, color: palette.roleB),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  l10n.recordingWith(
                    recording.level.code,
                    recording.partnerName ?? l10n.aPartner,
                  ),
                  style: AppType.headline.copyWith(color: palette.textPrimary),
                ),
                Text(
                  l10n.recordingMeta(DateFormat('EEE d MMM', locale).format(recording.startedAt.toLocal()), recording.duration.inMinutes),
                  style: AppType.footnote.copyWith(color: palette.textSecondary),
                ),
              ]),
            ),
            Text(l10n.deletesIn(recording.daysLeft(now)),
                style: AppType.footnote.copyWith(color: recording.daysLeft(now) <= 5 ? palette.danger : palette.textTertiary)),
          ]),
        );
    return LargeTitleList(
      title: l10n.profileTitle,
      onRefresh: () async {
        ref.invalidate(examsDoneProvider);
        ref.invalidate(streakProvider);
        ref.invalidate(recordingsProvider);
        ref.invalidate(feedbackReceivedProvider);
      },
      children: [
        const SizedBox(height: 16),
        Row(children: [
          Semantics(
            button: true,
            label: l10n.avatarTitle,
            child: Pressable(
              key: const Key('profile-avatar'),
              semanticButton: false,
              pressedScale: 0.94,
              onTap: () => AvatarSheet.show(context, hasPhoto: profile.avatarKey != null),
              child: Stack(clipBehavior: Clip.none, children: [
                UserAvatar(name: profile.username, userId: profile.id, avatarKey: profile.avatarKey, size: 84, background: palette.roleA, foreground: palette.onRole),
                PositionedDirectional(
                  end: -2,
                  bottom: -2,
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(color: palette.brand, shape: BoxShape.circle, border: Border.all(color: palette.background, width: 3)),
                    child: Icon(AppIcons.camera, size: 14, color: palette.onBrand),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(profile.username, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.title2.copyWith(color: palette.textPrimary)),
              const SizedBox(height: 2),
              Text(profile.languages.map((c) => languageName(l10n, c)).join(' · '),
                  style: AppType.body.copyWith(fontSize: 15, color: palette.textSecondary)),
              const SizedBox(height: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 16)),
                onPressed: () => showAppSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => EditProfileSheet(profile: profile),
                ),
                child: Text(l10n.editProfile),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 22),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Tile(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l10n.preparing, style: AppType.footnote.copyWith(color: palette.textSecondary)),
                  const SizedBox(height: 10),
                  LevelBadge(profile.targetLevel, size: 18),
                  const SizedBox(height: 8),
                  Text(levelName(l10n, profile.targetLevel), style: AppType.headline.copyWith(color: palette.textPrimary)),
                ]),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Tile(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l10n.examsDone, style: AppType.footnote.copyWith(color: palette.textSecondary)),
                  const Spacer(),
                  Text(done?.toString() ?? '–',
                      style: AppType.largeTitle.copyWith(
                          fontSize: 48, height: 1, letterSpacing: -1.4, fontFeatures: const [FontFeature.tabularFigures()], color: palette.textPrimary)),
                ]),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        const StreakLine(),
        // Days in a row the app was opened (2026-12-05), kept on the phone.
        if (ref.watch(connectedStreakProvider) case final days when days > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Text('🔥 ${l10n.homeConnectedDays(days)}',
                key: const Key('connected-streak'), style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w500)),
          ),
        const SizedBox(height: 12),
        _FeedbackTile(summary: feedback),
        if (Features.recordings) ...recs.when(
          loading: () => [SectionHeader(l10n.recordingsTitle), SkeletonList(label: l10n.loadingLabel, count: 1)],
          error: (_, _) => [SectionHeader(l10n.recordingsTitle), Text(l10n.errorGeneric)],
          data: (list) => [
            // iOS grouped section: header, the rows on one card, the notes below.
            GroupedSection(
              header: l10n.recordingsTitle,
              footer: list.isEmpty ? l10n.recordingsDeleted : '${l10n.playbackSoon}\n${l10n.recordingsDeleted}',
              dividerIndent: 68,
              children: list.isEmpty
                  ? [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(children: [
                          const Pico(size: 64, mood: PicoMood.sleep),
                          const SizedBox(width: 14),
                          Expanded(child: Text(l10n.noRecordings, style: AppType.body.copyWith(fontSize: 15, color: palette.textSecondary))),
                        ]),
                      ),
                    ]
                  : [for (final recording in list) recordingRow(recording)],
            ),
          ],
        ),
      ],
    );
  }
}

/// "Lo que dicen de ti": the rubric averages, as four bars.
class _FeedbackTile extends StatelessWidget {
  const _FeedbackTile({required this.summary});
  final FeedbackSummary? summary;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final stats = summary;
    final names = {
      Criterion.grammar: l10n.criterionGrammar,
      Criterion.discourse: l10n.criterionDiscourse,
      Criterion.pronunciation: l10n.criterionPronunciation,
      Criterion.interaction: l10n.criterionInteraction,
    };
    return Tile(
      key: const Key('profile-feedback'),
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(l10n.feedbackReceived, style: AppType.headline.copyWith(color: palette.textPrimary))),
          if (stats != null && stats.count > 0) Text(l10n.ratingsCount(stats.count), style: AppType.footnote.copyWith(color: palette.textTertiary)),
        ]),
        const SizedBox(height: 4),
        if (stats == null || stats.count == 0)
          Text(l10n.feedbackReceivedEmpty, style: AppType.body.copyWith(fontSize: 15, color: palette.textSecondary))
        else
          for (final criterion in Criterion.values)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(children: [
                Expanded(flex: 5, child: Text(names[criterion]!, style: AppType.subhead.copyWith(color: palette.textPrimary))),
                Expanded(
                  flex: 4,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: (stats.averages[criterion] ?? 0) / PeerRating.max,
                      minHeight: 8,
                      color: palette.roleA,
                      backgroundColor: palette.overlay,
                    ),
                  ),
                ),
                SizedBox(
                  width: 36,
                  child: Text(stats.averages[criterion] == null ? '–' : stats.averages[criterion]!.toStringAsFixed(1),
                      textAlign: TextAlign.end, style: AppType.timer.copyWith(fontSize: 14, color: palette.textSecondary)),
                ),
              ]),
            ),
      ]),
    );
  }
}

/// The sheet that edits username, languages and target level.
class EditProfileSheet extends ConsumerStatefulWidget {
  const EditProfileSheet({super.key, required this.profile});
  final MyProfile profile;
  @override
  ConsumerState<EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends ConsumerState<EditProfileSheet> {
  late final _username = TextEditingController(text: widget.profile.username);
  late final Set<String> _langs = {...widget.profile.languages};
  late Level _level = widget.profile.targetLevel;
  bool _busy = false;

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  /// Saves the public profile; a taken username is shown on the form.
  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await ref.read(accountRepositoryProvider)!.updateProfile(username: _username.text.trim(), languages: _langs.toList(), targetLevel: _level);
      await ref.read(targetLevelProvider.notifier).set(_level);
      ref.invalidate(myProfileProvider);
      if (mounted) {
        showFeedback(context, context.l10n.profileSaved, kind: FeedbackKind.done);
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        showError(context, e);
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final validName = Validators.username.hasMatch(_username.text.trim());
    final langs = {...spokenLanguages, ...widget.profile.languages}.toList();
    // The fields scroll; Save stays pinned under them (the language list is long).
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(l10n.editProfile, style: AppType.title2.copyWith(color: palette.textPrimary)),
          const SizedBox(height: 12),
          TextField(
            controller: _username,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: l10n.usernameLabel,
              prefixText: '@',
              errorText: validName ? null : l10n.usernameRules,
            ),
          ),
          const SizedBox(height: 12),
          Text(l10n.languagesYouSpeak, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final code in langs)
              Pill(
                label: languageName(l10n, code),
                selected: _langs.contains(code),
                onTap: () => setState(() => _langs.contains(code) ? _langs.remove(code) : _langs.add(code)),
              ),
          ]),
          const SizedBox(height: 12),
          Text(l10n.targetLevelField, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            for (final lv in Level.values) Pill(label: lv.code, selected: _level == lv, onTap: () => setState(() => _level = lv)),
          ]),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: FilledButton(onPressed: _busy || !validName || _langs.isEmpty ? null : _save, child: Text(l10n.saveLabel)),
          ),
        ]),
      ),
    );
  }
}
