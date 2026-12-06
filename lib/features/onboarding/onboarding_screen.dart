// Onboarding in three screens, as in the sketches (the eight steps of
// CLAUDE.md §3 in order): 1 public profile (username, languages),
// 2 private data (birth date, email), 3 target level + terms. No phone (D-065).
// Avatar is optional and comes later from the profile (needs the photo picker).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/app_languages.dart';
import '../../core/l10n/errors.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/pico.dart';
import '../../data/auth/auth_repository.dart';
import '../../data/profile/profile_repository.dart';
import '../../domain/account/account.dart';
import '../../domain/exam/models.dart';
import '../agenda/agenda_common.dart' show Pill;
import '../legal/legal_screen.dart' show LegalDoc, LegalDocAsset;
import '../home/home_screen.dart' show levelName;

/// Typing pause before asking the server whether a username is free.
const _usernameCheckDelay = Duration(milliseconds: 400);

/// The languages someone can say they speak: the app's own languages (one
/// variant each, no regional languages or dialects, D-101). The first ones
/// show at once; the rest behind "Other language".
const _mainLanguages = ['es', 'en', 'fr', 'it', 'de', 'pt'];
final _moreLanguages = [for (final code in appLanguageNames.keys) if (!_mainLanguages.contains(code)) code];

/// All the languages offered, in order.
List<String> get spokenLanguages => [..._mainLanguages, ..._moreLanguages];

/// The name of the language [code], written in that language (as Settings >
/// Language shows it). Catalan, Basque and Galician are no longer offered but
/// older profiles may still list them; any other unknown code shows as is.
String languageName(AppLocalizations l10n, String code) =>
    appLanguageNames[code] ??
    switch (code) {
      'ca' => l10n.langCa,
      'eu' => l10n.langEu,
      'gl' => l10n.langGl,
      _ => code,
    };

enum _UsernameState { empty, invalid, checking, available, taken }

/// The onboarding (see the file header).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.today});

  /// Injected in tests so the age rule is deterministic.
  final DateTime? today;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;

  /// The last step change went forward (Continue) rather than back.
  bool _forward = true;

  /// Shows [step], remembering which way the flow went (for the entrance).
  void _goTo(int step) => setState(() {
        _forward = step > _step;
        _step = step;
      });
  bool _busy = false;
  String? _error;

  // step 1
  final _username = TextEditingController();
  _UsernameState _usernameState = _UsernameState.empty;
  Timer? _debounce;
  final Set<String> _languages = {};
  bool _showMoreLanguages = false;

  // step 2
  final _day = TextEditingController();
  final _month = TextEditingController();
  final _year = TextEditingController();

  // step 3
  Level? _level;
  bool _terms = false;

  DateTime get _today => widget.today ?? DateTime.now();

  @override
  void dispose() {
    _debounce?.cancel();
    for (final controller in [_username, _day, _month, _year]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Validates the username as it is typed and, after a pause, asks whether it
  /// is still free (a hint only: the server decides).
  void _onUsernameChanged(String raw) {
    final username = raw.trim().toLowerCase();
    _debounce?.cancel();
    if (username.isEmpty) return setState(() => _usernameState = _UsernameState.empty);
    if (!Validators.username.hasMatch(username)) return setState(() => _usernameState = _UsernameState.invalid);
    setState(() => _usernameState = _UsernameState.checking);
    _debounce = Timer(_usernameCheckDelay, () async {
      final repo = ref.read(profileRepositoryProvider);
      final free = repo == null ? true : await repo.isUsernameAvailable(username).catchError((_) => true);
      if (!mounted || _username.text.trim().toLowerCase() != username) return;
      setState(() => _usernameState = free ? _UsernameState.available : _UsernameState.taken);
    });
  }

  DateTime? get _birth => Validators.date(int.tryParse(_day.text), int.tryParse(_month.text), int.tryParse(_year.text));

  /// Whether the current step is complete.
  bool get _canContinue => switch (_step) {
        0 => _usernameState == _UsernameState.available && _languages.isNotEmpty,
        1 => _birth != null && Validators.isOldEnough(_birth!, _today),
        _ => _level != null && _terms,
      };

  /// Goes to the next step, or completes the onboarding on the last one; a
  /// failure is shown on the step.
  Future<void> _next() async {
    if (_step < 2) return _goTo(_step + 1);
    final repo = ref.read(profileRepositoryProvider);
    if (repo == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await repo.completeOnboarding(OnboardingData(
        username: _username.text.trim().toLowerCase(),
        languages: _languages.toList(),
        targetLevel: _level!,
        birthDate: _birth!,
        termsVersion: termsVersion,
      ));
      ref.invalidate(myProfileProvider); // the router moves on when the profile exists
    } catch (e) {
      if (!mounted) return;
      final code = e is AppFailure ? e.code : '';
      setState(() {
        _error = errorText(context.l10n, e);
        if (code == 'username_taken' || code == 'conflict') {
          _forward = false;
          _step = 0;
          _usernameState = _UsernameState.taken;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final caption = [l10n.visibleToOthers, l10n.privateOnlyYou, l10n.canChangeLater][_step];
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.screen, 16, AppSpace.screen, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // One track whose fill springs to the current step.
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: ColoredBox(
                color: palette.overlay,
                child: SpringValue(
                  value: (_step + 1) / 3,
                  builder: (context, fraction, _) => FractionallySizedBox(
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: fraction.clamp(0.0, 1.0),
                    child: ColoredBox(color: palette.link, child: const SizedBox(height: 4)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(children: [
              if (_step == 1) Padding(padding: const EdgeInsetsDirectional.only(end: 6), child: Icon(AppIcons.lock, size: 13, color: palette.textSecondary)),
              Flexible(child: Overline('${l10n.stepOf(_step + 1)} · $caption')),
            ]),
            const SizedBox(height: 6),
            // Continue brings the next step in from the right, Back from the
            // left (the direction of travel). It simply appears under reduced motion.
            Expanded(
              child: SpringIn(
                key: ValueKey(_step),
                from: Offset(_forward ? 0.3 : -0.3, 0),
                child: SingleChildScrollView(child: [_publicStep, _privateStep, _levelStep][_step]()),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, key: const Key('onboarding-error'), style: AppType.body.copyWith(color: palette.danger)),
              ),
            Row(children: [
              if (_step > 0) ...[
                OutlinedButton(onPressed: _busy ? null : () => _goTo(_step - 1), child: Text(l10n.backLabel)),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton(
                  key: const Key('onboarding-next'),
                  onPressed: _canContinue && !_busy ? _next : null,
                  child: _busy
                      ? SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2, color: palette.onBrand))
                      : Text(_step == 2 ? l10n.startLabel : l10n.continueLabel),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  /// A step's title, with the step counter.
  Widget _title(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 22),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Text(text, style: AppType.largeTitle.copyWith(color: context.palette.textPrimary))),
          Pico(size: 64, mood: _step == 2 ? PicoMood.celebrate : PicoMood.wave, level: _step == 2 ? _level : null),
        ]),
      );

  /// A field label.
  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(text, style: AppType.headline.copyWith(fontSize: 15, color: context.palette.textPrimary)),
      );

  /// Step 1: username and languages (public).
  Widget _publicStep() {
    final palette = context.palette;
    final l10n = context.l10n;
    final (helper, color) = switch (_usernameState) {
      _UsernameState.available => (l10n.usernameAvailable, palette.success),
      _UsernameState.taken => (l10n.errorUsernameTaken, palette.danger),
      _UsernameState.invalid => (l10n.usernameRules, palette.danger),
      _ => (l10n.usernameRules, palette.textSecondary),
    };
    final languages = [..._mainLanguages, if (_showMoreLanguages) ..._moreLanguages];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _title(l10n.publicProfileTitle),
      _label(l10n.usernameLabel),
      TextField(
        key: const Key('onboarding-username'),
        controller: _username,
        autocorrect: false,
        inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))],
        onChanged: _onUsernameChanged,
        decoration: InputDecoration(
          prefixText: '@ ',

          suffixIcon: switch (_usernameState) {
            _UsernameState.available => Icon(AppIcons.check, color: palette.success),
            _UsernameState.checking => const Padding(padding: EdgeInsets.all(14), child: CircularProgressIndicator(strokeWidth: 2)),
            _ => null,
          },
        ),
      ),
      Padding(padding: const EdgeInsetsDirectional.only(top: 8, bottom: 20, start: 4), child: Text(helper, style: AppType.footnote.copyWith(color: color))),
      _label(l10n.languagesYouSpeak),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final code in languages)
          Pill(
            label: languageName(l10n, code),
            selected: _languages.contains(code),
            onTap: () => setState(() => _languages.contains(code) ? _languages.remove(code) : _languages.add(code)),
          ),
        if (!_showMoreLanguages)
          ActionChip(label: Text(l10n.otherLanguage), onPressed: () => setState(() => _showMoreLanguages = true)),
      ]),
    ]);
  }

  /// Step 2: the birth date (private, D-066).
  Widget _privateStep() {
    final palette = context.palette;
    final l10n = context.l10n;
    final email = ref.watch(authUserProvider).value?.email ?? '';
    final birth = _birth;
    final anyDate = _day.text.isNotEmpty && _month.text.isNotEmpty && _year.text.length == 4;
    final dateError = anyDate && birth == null
        ? l10n.invalidDate
        : (birth != null && !Validators.isOldEnough(birth, _today) ? l10n.errorUnderage : null);
    Widget num(TextEditingController controller, String label, int max, Key key) => Expanded(
          flex: max == 4 ? 4 : 3,
          child: TextField(
            key: key,
            controller: controller,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(max)],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: label),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _title(l10n.accountDataTitle),
      _label(l10n.birthDate),
      Row(children: [
        num(_day, l10n.dayLabel, 2, const Key('onboarding-day')),
        const SizedBox(width: 8),
        num(_month, l10n.monthLabel, 2, const Key('onboarding-month')),
        const SizedBox(width: 8),
        num(_year, l10n.yearLabel, 4, const Key('onboarding-year')),
      ]),
      Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 18),
        child: Text(dateError ?? l10n.minAgeHint, style: AppType.footnote.copyWith(color: dateError == null ? palette.textSecondary : palette.danger)),
      ),
      _label(l10n.emailLabel),
      TextField(
        controller: TextEditingController(text: email),
        enabled: false,
        decoration: InputDecoration(filled: true, fillColor: palette.surfaceMuted),
      ),
      Padding(padding: const EdgeInsetsDirectional.only(top: 8, start: 4), child: Text(l10n.linkedToAccount, style: AppType.footnote.copyWith(color: palette.textSecondary))),
    ]);
  }

  /// Step 3: the target level and the Terms and Privacy Policy.
  Widget _levelStep() {
    final palette = context.palette;
    final l10n = context.l10n;
    const minutes = {Level.b1: '12–17', Level.b2: '14', Level.c1: '15'};
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _title(l10n.whichExamTitle),
      RadioGroup<Level>(
        groupValue: _level,
        onChanged: (v) => setState(() => _level = v),
        child: Column(children: [
          for (final lv in Level.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Pressable(
                key: Key('onboarding-level-${lv.code}'),
                pressedScale: 0.98,
                semanticButton: false,
                onTap: () => setState(() => _level = lv),
                child: AnimatedContainer(
                  duration: AppMotion.smooth,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(AppRadii.card),
                    border: Border.all(color: _level == lv ? palette.level(lv) : Colors.transparent, width: 2),
                  ),
                  child: Row(children: [
                    LevelBadge(lv, size: 18),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(levelName(l10n, lv), style: AppType.headline.copyWith(color: palette.textPrimary)),
                        Text(l10n.speakingMinutes(minutes[lv]!), style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400)),
                      ]),
                    ),
                    Radio<Level>(value: lv),
                  ]),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 8),
      CheckboxListTile(
        key: const Key('onboarding-terms'),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _terms,
        onChanged: (v) => setState(() => _terms = v ?? false),
        title: Text(l10n.acceptTerms, style: AppType.subhead.copyWith(color: palette.textPrimary, fontWeight: FontWeight.w400)),
      ),
      // Read before signing: both documents open in the app.
      Wrap(spacing: 4, children: [
        TextButton(key: const Key('onboarding-read-terms'), onPressed: () => context.push(LegalDoc.terms.path), child: Text(l10n.readTerms)),
        TextButton(key: const Key('onboarding-read-privacy'), onPressed: () => context.push(LegalDoc.privacy.path), child: Text(l10n.readPrivacy)),
      ]),
    ]);
  }
}
